/**
 * Smoke test: calls every route with a sample recording.
 *
 * Prerequisites:
 *   - .env with real keys in backend/ (or env vars set)
 *   - a sample recording at backend/samples/sample.m4a (gitignored)
 *
 * Usage: node scripts/smoke.js [baseUrl]   (default http://localhost:3000)
 */
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const baseUrl = process.argv[2] || 'http://localhost:3000';
const here = path.dirname(fileURLToPath(import.meta.url));
const samplePath = path.join(here, '..', 'samples', 'sample.m4a');

const appKey = process.env.APP_KEY;
if (!appKey) {
  console.error('APP_KEY env var is required');
  process.exit(1);
}

const headers = { 'x-app-key': appKey };

async function call(name, fn) {
  try {
    const result = await fn();
    console.log(`PASS ${name}`, JSON.stringify(result).slice(0, 200));
    return true;
  } catch (err) {
    console.error(`FAIL ${name}:`, err.message);
    return false;
  }
}

let passed = 0;
let total = 0;

total++;
passed += await call('GET /health', async () => {
  const res = await fetch(`${baseUrl}/health`);
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return { ...(await res.json()) };
});

total++;
passed += await call('POST /api/turn', async () => {
  const res = await fetch(`${baseUrl}/api/turn`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      role: 'examiner',
      part: 1,
      context: { topic: 'hobbies' },
      history: [{ speaker: 'student', part: 1, text: 'I like playing football.' }],
    }),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}: ${await res.text()}`);
  const data = await res.json();
  if (typeof data.text !== 'string' || !data.text) throw new Error('no text in response');
  return { text: data.text.slice(0, 80), provider: data.provider };
});

total++;
passed += await call('POST /api/transcribe', async () => {
  const audio = await readFile(samplePath);
  const form = new FormData();
  form.append('audio', new Blob([audio], { type: 'audio/mp4' }), 'sample.m4a');
  const res = await fetch(`${baseUrl}/api/transcribe`, {
    method: 'POST',
    headers,
    body: form,
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}: ${await res.text()}`);
  const data = await res.json();
  if (typeof data.text !== 'string' || !data.text) throw new Error('no transcript');
  return {
    text: data.text.slice(0, 80),
    provider: data.provider,
    words: data.words?.length ?? 0,
    duration: data.duration,
    fluency: data.fluency
      ? `${data.fluency.wordsPerMinute} wpm (${data.fluency.wordsPerMinuteLabel}), ${data.fluency.longPausesCount} long pauses, ${data.fluency.fillers} fillers`
      : null,
  };
});

total++;
passed += await call('POST /api/tts', async () => {
  const res = await fetch(`${baseUrl}/api/tts`, {
    method: 'POST',
    headers: { ...headers, 'Content-Type': 'application/json' },
    body: JSON.stringify({ text: 'Good morning. Can you tell me about your hobbies?', speaker: 'examiner' }),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}: ${await res.text()}`);
  const buf = Buffer.from(await res.arrayBuffer());
  if (buf.length < 100) throw new Error(`suspiciously small audio (${buf.length} bytes)`);
  return { bytes: buf.length, contentType: res.headers.get('content-type') };
});

console.log(`\n${passed}/${total} passed`);
process.exit(passed === total ? 0 : 1);
