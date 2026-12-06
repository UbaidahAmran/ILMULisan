import { groq } from '../config.js';

const TIMEOUT_MS = 30_000;

export async function chat(messages, { json = false, temperature, maxTokens } = {}) {
  const body = {
    model: groq.chatFallback,
    messages,
    ...(json && { response_format: { type: 'json_object' } }),
    ...(temperature !== undefined && { temperature }),
    ...(maxTokens !== undefined && { max_tokens: maxTokens }),
  };
  const res = await fetch(`${groq.baseUrl}/chat/completions`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${groq.apiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  if (!res.ok) {
    throw new Error(`groq chat ${res.status}`);
  }
  const data = await res.json();
  let text = data?.choices?.[0]?.message?.content;
  if (typeof text !== 'string' || !text.trim()) {
    throw new Error('groq chat: empty response');
  }
  if (json) {
    // The model may wrap JSON in markdown fences despite response_format;
    // strip them so every JSON.parse caller succeeds. Same as ilmu.js.
    const parsed = JSON.parse(stripCodeFences(text));
    text = JSON.stringify(parsed);
  }
  return text;
}

function stripCodeFences(text) {
  return text
    .trim()
    .replace(/^```(?:json)?\s*/i, '')
    .replace(/```\s*$/, '')
    .trim();
}

/**
 * Whisper with word + segment timestamps (used only for fluency metrics).
 * audio must be a Buffer; filename kept .m4a so the gateway detects the codec.
 * The prompt biases the decoder to keep fillers ("um", "like") in the transcript.
 */
export async function whisperTimestamps(audioBuffer, filename) {
  const form = new FormData();
  form.append('file', new Blob([audioBuffer]), filename);
  form.append('model', groq.whisper);
  form.append('language', 'en');
  form.append('response_format', 'verbose_json');
  form.append('timestamp_granularities[]', 'word');
  form.append('timestamp_granularities[]', 'segment');
  form.append(
    'prompt',
    'Umm, let me think, like, hmm... Okay, er, I think'
  );

  const res = await fetch(`${groq.baseUrl}/audio/transcriptions`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${groq.apiKey}` },
    body: form,
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  if (!res.ok) {
    throw new Error(`groq whisper ${res.status}`);
  }
  const data = await res.json();
  const words = (data.words ?? []).map((w) => ({
    word: w.word,
    start: w.start,
    end: w.end,
  }));
  return {
    words,
    segments: (data.segments ?? []).map((s) => ({
      start: s.start,
      end: s.end,
      avg_logprob: s.avg_logprob,
    })),
    duration: data.duration,
  };
}
