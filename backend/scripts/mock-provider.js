/**
 * Mock ILMU + Groq provider for local testing (no real keys needed).
 * Serves:
 *   POST /v1/chat/completions          (ILMU, fails on demand)
 *   POST /v1/audio/transcriptions      (ILMU ASR, fails on demand)
 *   POST /v1/audio/speech              (ILMU TTS, fails on demand)
 *   POST /openai/v1/chat/completions   (Groq fallback)
 *   POST /openai/v1/audio/transcriptions (Groq Whisper)
 * Failure control: pass ?fail=chat|asr|tts to the server start, or set env MOCK_FAIL.
 * Run: node scripts/mock-provider.js [port] [fail-mode]
 */
import express from 'express';

const port = Number(process.argv[2] || 3999);
const failMode = process.argv[3] || process.env.MOCK_FAIL || '';

const app = express();
app.use(express.json({ limit: '10mb' }));

app.post('/v1/chat/completions', (req, res) => {
  if (failMode === 'chat') return res.status(500).json({ error: 'mock ILMU chat failure' });
  const isJson = req.body?.response_format?.type === 'json_object';
  const content = isJson
    ? '```json\n{"band": "B1", "note": "fenced json"}\n```'
    : '"What do you enjoy about that hobby?"';
  res.json({ choices: [{ message: { content } }] });
});

app.post('/v1/audio/transcriptions', (req, res) => {
  if (failMode === 'asr') return res.status(500).json({ error: 'mock ILMU ASR failure' });
  res.json({ text: 'I like playing football with my friends at the field near my house.' });
});

app.post('/v1/audio/speech', (req, res) => {
  if (failMode === 'tts') return res.status(500).json({ error: 'mock ILMU TTS failure' });
  // Fake mp3 bytes: a valid-looking MPEG frame header + padding.
  const buf = Buffer.alloc(2048);
  buf[0] = 0xff; buf[1] = 0xfb; buf[2] = 0x90; buf[3] = 0x00;
  res.set('Content-Type', 'audio/mpeg').end(buf);
});

app.post('/openai/v1/chat/completions', (req, res) => {
  res.json({ choices: [{ message: { content: '"Okay, and why is that important to you?"' } }] });
});

app.post('/openai/v1/audio/transcriptions', (req, res) => {
  res.json({
    text: 'I like playing football with my friends.',
    duration: 4.2,
    words: [
      { word: 'I', start: 0.0, end: 0.2 },
      { word: 'like', start: 0.3, end: 0.5 },
      { word: 'playing', start: 0.6, end: 1.0 },
      { word: 'football', start: 1.1, end: 1.6 },
      { word: 'with', start: 1.7, end: 1.9 },
      { word: 'my', start: 2.0, end: 2.1 },
      { word: 'friends.', start: 2.2, end: 2.6 },
    ],
    segments: [{ start: 0.0, end: 2.6, avg_logprob: -0.35 }],
  });
});

app.listen(port, () => {
  console.log(`mock provider on :${port} (fail=${failMode || 'none'})`);
});
