import 'dotenv/config';
import { timingSafeEqual } from 'node:crypto';
import express from 'express';
import rateLimit from 'express-rate-limit';
import multer from 'multer';

import { appKey, ilmu, groq } from './config.js';
import * as ilmuService from './services/ilmu.js';
import * as groqService from './services/groq.js';
import { turnMessages } from './prompts.js';
import { computeFluency } from './fluency.js';

const app = express();
app.set('trust proxy', 1);

const apiLimiter = rateLimit({
  windowMs: 60 * 1000,
  limit: 40,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
});

const audioUpload = multer({
  storage: multer.memoryStorage(),
  limits: { files: 1, fileSize: 5 * 1024 * 1024 },
});

app.get('/health', (req, res) => {
  res.json({ ok: true });
});

function requireAppKey(req, res, next) {
  const provided = req.get('x-app-key');
  const matches =
    provided &&
    provided.length === appKey.length &&
    timingSafeEqual(Buffer.from(provided), Buffer.from(appKey));
  if (matches) {
    next();
  } else {
    res.status(401).json({ error: 'invalid app key' });
  }
}

const api = express.Router();
// Rate limit first, then app-key check, so key guessing is also capped at 40/min.
api.use(apiLimiter);
api.use(requireAppKey);
api.use(express.json({ limit: '64kb' }));
app.use('/api', api);
// JSON 404 for unknown API routes (mounted after the router, so it never
// shadows future routes added to `api`).
app.use('/api', (req, res) => {
  res.status(404).json({ error: 'not found' });
});

// ---------- validation helpers ----------

function bad(message) {
  const err = new Error(message);
  err.status = 400;
  throw err;
}

function validateTurn(body) {
  const { role, part, context = {}, history = [] } = body ?? {};
  if (role !== 'examiner' && role !== 'partner') {
    bad(`role must be "examiner" or "partner"`);
  }
  if (![1, 2, 3].includes(part)) {
    bad(`part must be 1, 2 or 3`);
  }
  if (!Array.isArray(history) || history.length > 40) {
    bad(`history must be an array of at most 40 lines`);
  }
  for (const [i, line] of history.entries()) {
    if (!['examiner', 'partner', 'student'].includes(line.speaker)) {
      bad(`history[${i}].speaker must be examiner, partner or student`);
    }
    if (typeof line.text !== 'string' || !line.text.trim()) {
      bad(`history[${i}].text must be a non-empty string`);
    }
    if (line.text.length > 2000) {
      bad(`history[${i}].text exceeds 2000 chars`);
    }
    if (line.part !== undefined && ![1, 2, 3].includes(line.part)) {
      bad(`history[${i}].part must be 1, 2 or 3`);
    }
  }
  if (context.options !== undefined) {
    if (!Array.isArray(context.options) || context.options.length > 6) {
      bad(`context.options must be an array of at most 6 items`);
    }
    if (context.options.some((o) => typeof o !== 'string' || !o.trim() || o.length > 300)) {
      bad(`context.options entries must be non-empty strings of at most 300 chars`);
    }
  }
  for (const key of ['topic', 'situation']) {
    if (context[key] !== undefined) {
      if (typeof context[key] !== 'string' || context[key].length > 1000) {
        bad(`context.${key} must be a string of at most 1000 chars`);
      }
    }
  }
  if (context.partnerTurn !== undefined) {
    if (typeof context.partnerTurn !== 'number' || !Number.isInteger(context.partnerTurn) || context.partnerTurn < 1 || context.partnerTurn > 10) {
      bad(`context.partnerTurn must be an integer 1-10`);
    }
  }
  return { role, part, context, history };
}

// Voices: Puan Rohana (interlocutor) voice_1, Aina (partner) voice_4,
// Coach Lis voice_3. Encik Hafiz and Dex are never heard.
const TTS_VOICE = { interlocutor: 'voice_1', partner: 'voice_4', coach: 'voice_3' };

// ---------- routes ----------

// AI examiner/partner line for the current turn.
api.post('/turn', async (req, res, next) => {
  try {
    const { role, part, context, history } = validateTurn(req.body);
    const messages = turnMessages({ role, part, context, history });
    const { text, provider } = await ilmuService.chat(ilmu.chatFast, messages, {
      temperature: 0.7,
    });
    let line = text.trim();
    if (
      (line.startsWith('"') && line.endsWith('"')) ||
      (line.startsWith("'") && line.endsWith("'"))
    ) {
      line = line.slice(1, -1).trim();
    }
    const words = line.split(/\s+/).filter(Boolean);
    if (words.length > 70) {
      line = words.slice(0, 70).join(' ');
    }
    res.json({ text: line, provider });
  } catch (err) {
    next(err);
  }
});

// Student audio → transcript (+ word timestamps for fluency metrics).
// Multer's field name is "audio" — the app must send multipart field "audio".
api.post('/transcribe', (req, res, next) => {
  audioUpload.single('audio')(req, res, (err) => {
    if (err) {
      // 400 from multer (wrong field name, >5MB, >1 file): log why for
      // debugging, keep the message for the client (it's not sensitive).
      console.error(
        `[POST /api/transcribe] multer rejected: ${err.message}; received fields:`,
        Object.keys(req.body ?? {})
      );
      err.status = 400;
      return next(err);
    }
    handleTranscribe(req, res, next).catch(next);
  });
});

// Diagnostic line for 4xx rejections: what arrived, never the audio itself.
function logTranscribe4xx(file, reason) {
  console.error(
    `[POST /api/transcribe] 4xx: ${reason}; received field "${file.fieldname}", ` +
      `mimetype "${file.mimetype}", originalname "${file.originalname}", ` +
      `size ${file.size} bytes`
  );
}

async function handleTranscribe(req, res, next) {
  try {
    const file = req.file;
    if (!file) {
      bad('multipart field "audio" (m4a) is required');
    }
    // Android recorders often report application/octet-stream or audio/mp4
    // rather than audio/m4a — the client mimetype is a hint, not a gate;
    // the ASR providers sniff the actual bytes.
    const allowedMime = [
      /^audio\//,
      /^video\/mp4$/,
      /^application\/octet-stream$/,
      /^application\/mp4$/,
      /^video\/quicktime$/,
    ];
    if (file.mimetype && !allowedMime.some((re) => re.test(file.mimetype))) {
      logTranscribe4xx(file, `rejected mimetype ${file.mimetype}`);
      bad('file must be audio');
    }
    // Always forward a .m4a filename: providers infer the codec from the
    // extension, and Android's temp path may not carry it.
    const safeName = (file.originalname || 'audio').replace(/[^\w.\- ]+/g, '_');
    const filename = safeName.toLowerCase().endsWith('.m4a') ? safeName : `${safeName}.m4a`;

    const [ilmuResult, groqResult] = await Promise.allSettled([
      ilmuService.asr(file.buffer, filename),
      groqService.whisperTimestamps(file.buffer, filename),
    ]);

    const ilmuText = ilmuResult.status === 'fulfilled' ? ilmuResult.value : null;
    const groqOk = groqResult.status === 'fulfilled';
    const timestamps = groqOk
      ? groqResult.value
      : { words: [], segments: [], duration: null };

    if (ilmuResult.status === 'rejected') {
      console.error('ILMU ASR failed:', ilmuResult.reason?.message);
    }
    if (groqResult.status === 'rejected') {
      console.error('Groq Whisper failed:', groqResult.reason?.message);
    }

    if (!ilmuText && !groqOk) {
      const err = new Error('transcription failed');
      err.status = 502;
      throw err;
    }

    // Fillers are counted in whichever transcript the user sees, so the
    // metric matches what they're reading on screen.
    const shownText = ilmuText ?? timestamps.words.map((w) => w.word).join(' ');
    const fluency = computeFluency({
      words: timestamps.words,
      segments: timestamps.segments,
      duration: timestamps.duration,
      text: shownText,
    });

    res.json({
      text: shownText,
      provider: ilmuText ? 'ilmu' : 'groq-fallback',
      words: timestamps.words,
      segments: timestamps.segments,
      duration: timestamps.duration,
      fluency,
    });
  } catch (err) {
    next(err);
  }
}

// Text → spoken mp3 (examiner voice_2 / partner voice_4).
api.post('/tts', async (req, res, next) => {
  try {
    const { text, speaker } = req.body ?? {};
    if (typeof text !== 'string' || !text.trim()) {
      bad('text is required');
    }
    if (text.length > 600) {
      bad('text must be at most 600 chars');
    }
    const voice = TTS_VOICE[speaker];
    if (!voice) {
      bad('speaker must be "interlocutor", "partner" or "coach"');
    }
    try {
      const audio = await ilmuService.tts(text, voice);
      res.set('Content-Type', 'audio/mpeg');
      res.set('Content-Length', audio.length);
      res.end(audio);
    } catch (err) {
      console.error('ILMU TTS failed, client should use phone TTS:', err.message);
      res.status(502).json({ error: 'tts unavailable' });
    }
  } catch (err) {
    next(err);
  }
});

// Central error handler: log full error server-side, never leak internals on 5xx.
// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  const status = err.status || 500;
  console.error(`[${req.method} ${req.originalUrl}]`, err);
  if (status >= 500) {
    res.status(500).json({ error: 'server error' });
  } else {
    res.status(status).json({ error: err.message });
  }
});

const port = process.env.PORT || 3000;
app.listen(port, () => {
  console.log(`lisan backend listening on :${port}`);
});
