import 'dotenv/config';
import { timingSafeEqual } from 'node:crypto';
import express from 'express';
import rateLimit from 'express-rate-limit';
import multer from 'multer';

import { appKey, ilmu, groq } from './config.js';
import * as ilmuService from './services/ilmu.js';
import * as groqService from './services/groq.js';
import {
  turnMessages,
  dexMessages,
  actionAllowedInPart,
  dexPartnerMessages,
  partnerActionAllowed,
  assessorMessages,
  interlocutorMarkMessages,
  coachMessages,
  stretchMessages,
} from './prompts.js';
import { computeFluency } from './fluency.js';
import { dexRuleDecision } from './dex-rules.js';
import * as rubric from './rubric.js';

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
  const normRole = role === 'examiner' ? 'interlocutor' : role;
  if (normRole !== 'interlocutor' && normRole !== 'partner') {
    bad(`role must be "interlocutor" or "partner"`);
  }
  if (![1, 2, 3].includes(part)) {
    bad(`part must be 1, 2 or 3`);
  }
  if (!Array.isArray(history) || history.length > 40) {
    bad(`history must be an array of at most 40 lines`);
  }
  for (const [i, line] of history.entries()) {
    if (!['interlocutor', 'examiner', 'partner', 'student'].includes(line.speaker)) {
      bad(`history[${i}].speaker must be interlocutor, partner or student`);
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
  for (const key of ['personality', 'cue']) {
    if (context[key] !== undefined) {
      if (typeof context[key] !== 'string' || context[key].length > 300) {
        bad(`context.${key} must be a string of at most 300 chars`);
      }
    }
  }
  if (context.personality !== undefined && !['chatty', 'average', 'shy'].includes(context.personality)) {
    bad(`context.personality must be chatty, average or shy`);
  }
  for (const key of ['partnerName', 'partnerTask']) {
    if (context[key] !== undefined) {
      if (typeof context[key] !== 'string' || context[key].length > 60) {
        bad(`context.${key} must be a string of at most 60 chars`);
      }
    }
  }
  return { role: normRole, part, context, history };
}

// Voices: Puan Rohana (interlocutor) voice_1, Aina (partner) voice_4,
// Coach Lis voice_3. Encik Hafiz and Dex are never heard.
// Voices: Puan Rohana (interlocutor) voice_1, Coach Lis voice_3. Partners:
// female voice_4, male voice_2 (Puan Rohana's voice_1 is never a partner).
const FEMALE_PARTNERS = new Set(['Aina', 'Mei Ling', 'Priya']);
function partnerVoice(name) {
  return FEMALE_PARTNERS.has(name) ? 'voice_4' : 'voice_2';
}
const TTS_VOICE = { interlocutor: 'voice_1', coach: 'voice_3' };

// ---------- routes ----------

// Puan Rohana's or Aina's next spoken line.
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

// Director Dex's next-exam-action decision. Rules first; AI only for the
// hard calls; guardrail default keeps the exam moving if anything fails.
api.post('/dex/decide', async (req, res, next) => {
  try {
    const {
      part,
      lastAnswer = '',
      wordCount = 0,
      secondsLeft = 999,
      followUpsUsed = 0,
      partnerPersonality = 'average',
      history = [],
    } = req.body ?? {};

    if (![1, 2, 3].includes(part)) {
      bad('part must be 1, 2 or 3');
    }
    if (typeof lastAnswer !== 'string' || lastAnswer.length > 2000) {
      bad('lastAnswer must be a string of at most 2000 chars');
    }
    if (typeof wordCount !== 'number' || !Number.isInteger(wordCount) || wordCount < 0) {
      bad('wordCount must be a non-negative integer');
    }
    if (typeof secondsLeft !== 'number' || !Number.isFinite(secondsLeft)) {
      bad('secondsLeft must be a number');
    }
    if (typeof followUpsUsed !== 'number' || !Number.isInteger(followUpsUsed) || followUpsUsed < 0) {
      bad('followUpsUsed must be a non-negative integer');
    }
    if (!['chatty', 'average', 'shy'].includes(partnerPersonality)) {
      bad('partnerPersonality must be chatty, average or shy');
    }
    if (!Array.isArray(history) || history.length > 40) {
      bad('history must be an array of at most 40 lines');
    }

    const log = (d) =>
      console.log(`[dex p${part}] ${d.action} (${d.source}): ${d.reason}`);

    // 1. Rules first — fast, deterministic, logged as "rule" (order
    //    matters; see dex-rules.js).
    const ruleDecision = dexRuleDecision({ secondsLeft, followUpsUsed, wordCount });
    if (ruleDecision) {
      log(ruleDecision);
      return res.json(ruleDecision);
    }

    // 2. Hard call: AI with a 4s budget. Any failure, invalid choice or
    //    timeout falls through to the guardrail default.
    try {
      const messages = dexMessages({
        part,
        lastAnswer,
        wordCount,
        secondsLeft,
        followUpsUsed,
        partnerPersonality,
        history,
      });
      const aiCall = ilmuService.chat(ilmu.chatFast, messages, {
        json: true,
        temperature: 0.2,
      });
      const fourSeconds = new Promise((_, reject) =>
        setTimeout(() => reject(new Error('AI decision exceeded 4s')), 4000)
      );
      const { text } = await Promise.race([aiCall, fourSeconds]);
      const parsed = JSON.parse(text);
      const action = String(parsed.action ?? '');
      const reason = String(parsed.reason ?? 'no reason given').slice(0, 200);
      if (actionAllowedInPart(action, part)) {
        const d = decision(action, reason, 'ai');
        log(d);
        return res.json(d);
      }
      const d = decision('move_on', `AI chose "${action}" which is not allowed in part ${part}; guardrail applied`, 'guardrail');
      log(d);
      return res.json(d);
    } catch (err) {
      const d = decision('move_on', `AI decision failed (${err.message ?? 'error'}); guardrail applied`, 'guardrail');
      log(d);
      return res.json(d);
    }
  } catch (err) {
    next(err);
  }
});

// Dex's pick of the PARTNER's next move in Part 3 (discussion or decision
// phase). Rules first, AI for hard calls, guardrail default.
const DEFAULT_PARTNER_MOVE = { discussion: 'respond_and_move_on', decision: 'agree_and_add' };
const MOVE_CUES = {
  respond_and_move_on: 'Reply briefly to Candidate A, then bring up another option from the mind map.',
  ask_A_direct_question: 'Ask Candidate A a direct question about one of the options.',
  challenge_A: 'Politely disagree with Candidate A and defend a different option.',
  agree_and_add: "Agree with Candidate A's choice and add one short supporting reason.",
  negotiate: 'Politely suggest a different option instead.',
  ask_reason: 'Ask Candidate A why they prefer their choice.',
};
api.post('/dex/partner-move', async (req, res, next) => {
  try {
    const { phase = 'discussion', partnerName = 'Aina', history = [] } = req.body ?? {};
    if (!['discussion', 'decision'].includes(phase)) {
      bad('phase must be "discussion" or "decision"');
    }
    if (typeof partnerName !== 'string' || partnerName.length > 60) {
      bad('partnerName must be a string of at most 60 chars');
    }
    if (!Array.isArray(history) || history.length > 40) {
      bad('history must be an array of at most 40 lines');
    }

    const defaultMove = DEFAULT_PARTNER_MOVE[phase];
    const fallback = () => {
      const d = {
        action: defaultMove,
        reason: 'guardrail default',
        source: 'guardrail',
        cue: MOVE_CUES[defaultMove],
      };
      console.log(`[dex/partner-move ${phase}] ${d.action} (guardrail)`);
      return d;
    };

    try {
      const messages = dexPartnerMessages({ phase, history });
      const aiCall = ilmuService.chat(ilmu.chatFast, messages, {
        json: true,
        temperature: 0.2,
      });
      const fourSeconds = new Promise((_, reject) =>
        setTimeout(() => reject(new Error('AI decision exceeded 4s')), 4000)
      );
      const { text } = await Promise.race([aiCall, fourSeconds]);
      const parsed = JSON.parse(text);
      const action = String(parsed.action ?? '');
      const reason = String(parsed.reason ?? 'no reason given').slice(0, 200);
      if (partnerActionAllowed(action, phase)) {
        const d = {
          action,
          reason,
          source: 'ai',
          cue: MOVE_CUES[action] ?? 'Reply briefly and keep the discussion moving.',
        };
        console.log(`[dex/partner-move ${phase}] ${d.action} (ai): ${d.reason}`);
        return res.json(d);
      }
      const d = {
        action: defaultMove,
        reason: `AI chose "${action}" which is not allowed; guardrail applied`,
        source: 'guardrail',
        cue: MOVE_CUES[defaultMove],
      };
      console.log(`[dex/partner-move ${phase}] ${d.action} (guardrail)`);
      return res.json(d);
    } catch (err) {
      console.error(`[dex/partner-move ${phase}] AI failed: ${err.message ?? err}`);
      return res.json(fallback());
    }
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
    let voice;
    if (speaker === 'partner') {
      // Female partners voice_4, male partners voice_2 (by name).
      const name = req.body?.partnerName;
      voice = typeof name === 'string' && name.trim() ? partnerVoice(name.trim()) : 'voice_4';
    } else {
      voice = TTS_VOICE[speaker];
      if (!voice) {
        bad('speaker must be "interlocutor", "partner" or "coach"');
      }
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

// ---------- marking (Encik Hafiz + Puan Rohana, ilmu-v3.1) ----------

function validateMarkHistory(history) {
  if (!Array.isArray(history) || history.length === 0 || history.length > 60) {
    bad('history must be a non-empty array of at most 60 lines');
  }
  for (const [i, line] of history.entries()) {
    if (!['interlocutor', 'examiner', 'partner', 'student'].includes(line.speaker)) {
      bad(`history[${i}].speaker must be interlocutor, partner or student`);
    }
    if (typeof line.text !== 'string' || !line.text.trim() || line.text.length > 2000) {
      bad(`history[${i}].text must be a non-empty string of at most 2000 chars`);
    }
    if (line.part !== undefined && ![1, 2, 3].includes(line.part)) {
      bad(`history[${i}].part must be 1, 2 or 3`);
    }
  }
}

// Median of 3 marks per criterion; confidence low if the runs differ by > 1.
function medianBands(runs, key) {
  const bands = runs.map((r) => Number(r?.criteria?.[key]?.band)).filter(Number.isFinite);
  if (bands.length === 0) return null;
  bands.sort((a, b) => a - b);
  const mid = bands[Math.floor(bands.length / 2)];
  const spread = Math.max(...bands) - Math.min(...bands);
  return { band: mid, confidence: spread > 1 ? 'low' : 'ok' };
}

// The evidence self-check: a quote is kept only if the student really said
// it. Verified against CANDIDATE lines from the speaker field (never the
// rendered label), case/punctuation-tolerant.
function studentText(history) {
  return history
    .filter((l) => l.speaker === 'student')
    .map((l) => normalise(l.text))
    .join('\n');
}

function normalise(text) {
  return String(text)
    .toLowerCase()
    .replace(/[^a-z0-9\s']/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function quoteIsReal(quote, haystack) {
  return typeof quote === 'string' && quote.trim().length > 0 && haystack.includes(normalise(quote));
}

// POST /api/mark/assessor: Encik Hafiz — analytic bands with evidence.
api.post('/mark/assessor', async (req, res, next) => {
  try {
    const { history } = req.body ?? {};
    validateMarkHistory(history);
    const messages = assessorMessages({ history, rubric });

    // 3 independent runs in parallel (temperature 0.2), median per criterion.
    const runOnce = async () => {
      const { text } = await ilmuService.chat(ilmu.chatMark, messages, {
        json: true,
        temperature: 0.2,
      });
      return JSON.parse(text);
    };
    const settled = await Promise.allSettled([runOnce(), runOnce(), runOnce()]);
    const runs = settled.filter((s) => s.status === 'fulfilled').map((s) => s.value);
    if (runs.length === 0) {
      const err = new Error('marking failed');
      err.status = 502;
      throw err;
    }

    const ownWords = studentText(history);
    let reMarked = false;
    let reMarkNote = null;

    // Evidence self-check: any quote not in the student's own words triggers
    // one re-mark; still-wrong quotes are dropped (never shown as evidence).
    const hasBadQuote = (run) =>
      Object.values(run?.criteria ?? {}).some((c) =>
        (c?.evidence ?? []).some((q) => !quoteIsReal(q, ownWords))
      ) || (run?.betterVersions ?? []).some((b) => !quoteIsReal(b?.original, ownWords));

    let finalRuns = runs;
    if (hasBadQuote(runs[0])) {
      reMarked = true;
      console.log('[mark/assessor] re-marked: evidence quote not in candidate words');
      try {
        const redo = await runOnce();
        finalRuns = [redo];
        reMarkNote = 'Evidence re-checked against the candidate\'s own words.';
      } catch (_) {
        // keep original runs; bad quotes get dropped below
        reMarkNote = 'Evidence re-check unavailable; unverifiable quotes dropped.';
      }
    }

    // Build the result from the (re-)marked run, dropping bad quotes.
    const pickCriterion = (key, title) => {
      const med = medianBands(finalRuns, key);
      const detail = finalRuns[0]?.criteria?.[key] ?? {};
      const evidence = (detail.evidence ?? []).filter((q) => quoteIsReal(q, ownWords));
      return {
        title,
        band: med?.band ?? null,
        confidence: med?.confidence ?? 'low',
        descriptor: detail.descriptor ?? '',
        comment: detail.comment ?? '',
        evidence,
      };
    };

    const betterVersions = (finalRuns[0]?.betterVersions ?? [])
      .filter((b) => quoteIsReal(b?.original, ownWords) && typeof b?.better === 'string' && b.better.trim())
      .slice(0, 3)
      .map((b) => ({ original: b.original, better: b.better }));

    res.json({
      marker: 'Encik Hafiz',
      criteria: {
        grammar: pickCriterion('grammar', 'Grammar'),
        vocabulary: pickCriterion('vocabulary', 'Vocabulary'),
        communicativeCompetence: pickCriterion('communicativeCompetence', 'Communicative Competence'),
      },
      betterVersions,
      reMarked,
      ...(reMarkNote ? { reMarkNote } : {}),
      runsUsed: finalRuns.length,
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/mark/interlocutor: Puan Rohana — overall band 0-6.
api.post('/mark/interlocutor', async (req, res, next) => {
  try {
    const { history } = req.body ?? {};
    validateMarkHistory(history);
    const messages = interlocutorMarkMessages({ history, rubric });

    const runOnce = async () => {
      const { text } = await ilmuService.chat(ilmu.chatMark, messages, {
        json: true,
        temperature: 0.2,
      });
      return JSON.parse(text);
    };
    const settled = await Promise.allSettled([runOnce(), runOnce(), runOnce()]);
    const runs = settled.filter((s) => s.status === 'fulfilled').map((s) => s.value);
    if (runs.length === 0) {
      const err = new Error('marking failed');
      err.status = 502;
      throw err;
    }

    const bands = runs.map((r) => Number(r?.band)).filter(Number.isFinite).sort((a, b) => a - b);
    const band = bands[Math.floor(bands.length / 2)] ?? null;
    const spread = bands.length > 0 ? Math.max(...bands) - Math.min(...bands) : 3;

    const reason =
      runs.find((r) => Number(r?.band) === band)?.reason ??
      runs.find((r) => typeof r?.reason === 'string' && r.reason.trim())?.reason ??
      'No reason given.';

    console.log(`[mark/interlocutor] overall band ${band} (runs: ${bands.join(',')})`);
    res.json({
      marker: 'Puan Rohana',
      band,
      confidence: spread > 1 ? 'low' : 'ok',
      reason,
      runsUsed: runs.length,
    });
  } catch (err) {
    next(err);
  }
});

// ---------- Coach Lis ----------

// Quest whitelist: every type here is checkable by the app in code during
// the test. Anything the AI invents outside this list is replaced.
const QUEST_TYPES = new Set([
  'part2_30s',
  'part2_fill',
  'ask_partner',
  'respond_partner',
  'agree_disagree',
  'linking_words',
  'long_answer',
  'no_long_pause',
]);

const DEFAULT_QUESTS = [
  { type: 'part2_30s', title: 'Speak for 30 seconds in your Part 2 long turn' },
  { type: 'ask_partner', title: 'Ask your partner a question in Part 3' },
  { type: 'linking_words', title: 'Use 2 linking words like however or for example' },
];

function defaultCoachPlan(daysLeft, nickname) {
  const schedule = [];
  const today = new Date();
  const days = Math.min(Math.max(daysLeft, 1), 14);
  for (let i = 0; i < days; i++) {
    const d = new Date(today.getTime() + i * 86400000);
    const iso = d.toISOString().slice(0, 10);
    schedule.push({
      date: iso,
      activity: i % 2 === 0 ? 'Full practice test' : 'Quick Part 2 practice',
    });
  }
  return {
    source: 'default',
    message: `Okay ${nickname || 'student'}, let's keep going! Do a full practice test today, focus on your Part 2 long turn, and use linking words like "however" and "for example". You're building real exam stamina.`,
    nextTest: { theme: 'People & Culture', partnerPersonality: 'average', focusPart: 2 },
    quests: DEFAULT_QUESTS.map((q) => ({ ...q })),
    schedule,
  };
}

// POST /api/coach/plan: Coach Lis's plan for the next test.
api.post('/coach/plan', async (req, res, next) => {
  try {
    const {
      reports = [],
      themes = [],
      daysLeft = 30,
      nickname = '',
    } = req.body ?? {};

    if (!Array.isArray(reports) || reports.length > 5) {
      bad('reports must be an array of at most 5 summaries');
    }
    if (!Array.isArray(themes) || themes.length > 20) {
      bad('themes must be an array of at most 20 strings');
    }
    if (typeof daysLeft !== 'number' || !Number.isInteger(daysLeft) || daysLeft < 1 || daysLeft > 365) {
      bad('daysLeft must be an integer 1-365');
    }
    if (typeof nickname !== 'string' || nickname.length > 40) {
      bad('nickname must be a string of at most 40 chars');
    }

    try {
      const messages = coachMessages({ reports, themes, daysLeft, nickname });
      const { text } = await ilmuService.chat(ilmu.chatMark, messages, {
        json: true,
        temperature: 0.4,
      });
      const parsed = JSON.parse(text);

      // Quest whitelist: replace anything the AI invented that code can't check.
      let quests = (parsed.quests ?? [])
        .filter((q) => q && QUEST_TYPES.has(q.type))
        .slice(0, 3)
        .map((q) => ({ type: q.type, title: String(q.title ?? q.type).slice(0, 120) }));
      let replacedQuests = 3 - quests.length;
      if (quests.length < 3) {
        const used = new Set(quests.map((q) => q.type));
        for (const fallback of DEFAULT_QUESTS) {
          if (quests.length >= 3) break;
          if (!used.has(fallback.type)) {
            quests.push({ ...fallback });
          }
        }
        quests = quests.slice(0, 3);
      } else {
        replacedQuests = 0;
      }

      // Sanitize the rest.
      const nextTest = parsed.nextTest ?? {};
      const personality = ['chatty', 'average', 'shy'].includes(nextTest.partnerPersonality)
        ? nextTest.partnerPersonality
        : 'average';
      const focusPart = [1, 2, 3].includes(nextTest.focusPart) ? nextTest.focusPart : 2;

      const schedule = Array.isArray(parsed.schedule)
        ? parsed.schedule
            .filter((s) => typeof s?.date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(s.date) && typeof s?.activity === 'string' && s.activity.trim())
            .slice(0, 14)
            .map((s) => ({ date: s.date, activity: String(s.activity).slice(0, 200) }))
        : [];

      const message = String(parsed.message ?? '')
        .slice(0, 400)
        .trim() || defaultCoachPlan(daysLeft, nickname).message;

      console.log(`[coach/plan] ai plan ok (quests replaced: ${replacedQuests}, schedule entries: ${schedule.length})`);
      res.json({
        source: 'ai',
        message,
        nextTest: {
          theme: String(nextTest.theme ?? 'People & Culture').slice(0, 100),
          partnerPersonality: personality,
          focusPart,
        },
        quests,
        schedule,
      });
    } catch (err) {
      console.error(`[coach/plan] AI failed, using default plan: ${err.message ?? err}`);
      res.json(defaultCoachPlan(daysLeft, nickname));
    }
  } catch (err) {
    next(err);
  }
});

// ---------- Stretch It! mini-game ----------

// Code fallback score: word count + linking words, deterministic.
function stretchFallbackScore(original, attempt) {
  const words = String(attempt).split(/\s+/).filter(Boolean).length;
  const linking = (String(attempt).toLowerCase().match(/\b(however|for example|in my opinion|on the other hand|therefore|also|because|which|and then|moreover)\b/g) ?? []).length;
  const originalWords = String(original).split(/\s+/).filter(Boolean).length;
  // Rewards: length beyond the original + linking words, capped at 30.
  const growth = Math.max(0, words - originalWords);
  const score = Math.min(30, Math.round(growth * 1.5 + linking * 3));
  return { score, tip: 'Add one more detail and a linking word like "because".' };
}

// POST /api/game/stretch: score a Stretch It! attempt (0-30 XP + tip).
api.post('/game/stretch', async (req, res, next) => {
  try {
    const { original = '', attempt = '' } = req.body ?? {};
    if (typeof original !== 'string' || original.length > 600) {
      bad('original must be a string of at most 600 chars');
    }
    if (typeof attempt !== 'string' || attempt.length > 2000) {
      bad('attempt must be a string of at most 2000 chars');
    }
    if (!attempt.trim()) {
      bad('attempt must not be empty');
    }

    try {
      const messages = stretchMessages({ original, attempt });
      // 6s budget: the game must not hang; code fallback otherwise.
      const aiCall = ilmuService.chat(ilmu.chatFast, messages, {
        json: true,
        temperature: 0.3,
      });
      const budget = new Promise((_, reject) =>
        setTimeout(() => reject(new Error('stretch scoring exceeded 6s')), 6000)
      );
      const { text } = await Promise.race([aiCall, budget]);
      const parsed = JSON.parse(text);
      let score = Number(parsed.score);
      if (!Number.isInteger(score) || score < 0 || score > 30) {
        score = Math.max(0, Math.min(30, Math.round(score) || 0));
      }
      const tip = String(parsed.tip ?? '').slice(0, 120).trim() ||
        'Add one more detail and a linking word like "because".';
      console.log(`[game/stretch] score ${score} (ai)`);
      res.json({ score, tip, source: 'ai' });
    } catch (err) {
      const fallback = stretchFallbackScore(original, attempt);
      console.log(`[game/stretch] fallback score ${fallback.score} (${err.message ?? 'error'})`);
      res.json({ ...fallback, source: 'code' });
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
