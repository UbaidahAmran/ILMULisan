import { ilmu, groq } from '../config.js';
import { chat as groqChat } from './groq.js';

const TIMEOUT_MS = 30_000;

async function postJson(url, apiKey, body) {
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  if (!res.ok) {
    throw new Error(`ILMU ${res.status}`);
  }
  return res.json();
}

/**
 * TTS endpoints commonly return the audio bytes directly; some gateways wrap
 * them in JSON ({audio: base64}). Accept either.
 */
async function postAudio(url, apiKey, body) {
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  if (!res.ok) {
    throw new Error(`ILMU ${res.status}`);
  }
  const raw = Buffer.from(await res.arrayBuffer());
  if (raw.length === 0) {
    throw new Error('ILMU TTS: empty response');
  }
  // Heuristic: JSON-wrapped audio starts with '{'; mp3 starts with an MPEG
  // frame sync byte (0xFF) or ID3.
  if (raw[0] === 0x7b) {
    try {
      const data = JSON.parse(raw.toString('utf8'));
      if (typeof data?.audio === 'string' && data.audio) {
        const decoded = Buffer.from(data.audio, 'base64');
        if (decoded.length > 0) return decoded;
      }
    } catch {
      // fall through: not JSON after all
    }
  }
  return raw;
}

function stripCodeFences(text) {
  return text
    .trim()
    .replace(/^```(?:json)?\s*/i, '')
    .replace(/```\s*$/, '')
    .trim();
}

/**
 * Chat completion with retry-then-Groq-fallback.
 * Returns {text, provider} where provider is "ilmu" or "groq-fallback".
 */
export async function chat(model, messages, { json = false, temperature, maxTokens } = {}) {
  const body = {
    model,
    messages,
    ...(json && { response_format: { type: 'json_object' } }),
    ...(temperature !== undefined && { temperature }),
    ...(maxTokens !== undefined && { max_tokens: maxTokens }),
  };

  let lastError;
  for (let attempt = 1; attempt <= 2; attempt++) {
    try {
      const data = await postJson(`${ilmu.baseUrl}/chat/completions`, ilmu.apiKey, body);
      let text = data?.choices?.[0]?.message?.content;
      if (typeof text !== 'string' || !text.trim()) {
        throw new Error('ILMU chat: empty response');
      }
      if (json) {
        // The model may wrap JSON in markdown fences despite response_format.
        const parsed = JSON.parse(stripCodeFences(text));
        text = JSON.stringify(parsed);
      }
      return { text, provider: 'ilmu' };
    } catch (err) {
      lastError = err;
    }
  }

  console.error(`ILMU chat failed after retry (${model}), falling back to Groq:`, lastError?.message);
  const fallbackText = await groqChat(messages, { temperature, maxTokens });
  return { text: fallbackText, provider: 'groq-fallback' };
}

/**
 * ASR: audio must be a Buffer (from multer memory storage), filename kept .m4a.
 * Returns the plain transcript text.
 */
export async function asr(audioBuffer, filename) {
  const form = new FormData();
  form.append('file', new Blob([audioBuffer]), filename);
  form.append('model', ilmu.asr);
  form.append('language', 'en');
  form.append('response_format', 'json');

  const res = await fetch(`${ilmu.baseUrl}/audio/transcriptions`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${ilmu.apiKey}` },
    body: form,
    signal: AbortSignal.timeout(120_000),
  });
  if (!res.ok) {
    throw new Error(`ILMU ASR ${res.status}`);
  }
  const data = await res.json();
  if (typeof data?.text !== 'string' || !data.text.trim()) {
    throw new Error('ILMU ASR: empty transcript');
  }
  return data.text;
}

/**
 * TTS: returns the raw mp3 Buffer.
 */
export async function tts(text, voice) {
  return postAudio(`${ilmu.baseUrl}/audio/speech`, ilmu.apiKey, {
    model: ilmu.tts,
    input: text,
    voice,
    language: 'en',
    response_format: 'mp3',
    speed: 0.95,
  });
}
