// All env vars are LISAN_-prefixed (except APP_KEY) so they can't collide with
// unrelated ILMU_* / GROQ_* variables that may exist in the host environment
// (e.g. a dev machine running other ILMU tooling injects ILMU_BASE_URL, which
// would silently override our .env since process env wins over dotenv).

const required = (name) => {
  const value = process.env[name];
  if (!value) {
    console.error(`Missing required env var: ${name}`);
    process.exit(1);
  }
  return value;
};

export const appKey = required('APP_KEY');

export const ilmu = {
  baseUrl: process.env.LISAN_ILMU_BASE_URL || 'https://api.ilmu.ai/v1',
  apiKey: required('LISAN_ILMU_API_KEY'),
  chatFast: process.env.LISAN_ILMU_CHAT_FAST || 'ilmu-mini-v3.3',
  chatMark: process.env.LISAN_ILMU_CHAT_MARK || 'ilmu-v3.1',
  asr: process.env.LISAN_ILMU_ASR || 'ilmu-asr-v4.2',
  tts: process.env.LISAN_ILMU_TTS || 'ilmu-tts-v2.1',
};

export const groq = {
  baseUrl: process.env.LISAN_GROQ_BASE_URL || 'https://api.groq.com/openai/v1',
  apiKey: process.env.LISAN_GROQ_API_KEY || '',
  whisper: process.env.LISAN_GROQ_WHISPER || 'whisper-large-v3-turbo',
  chatFallback: process.env.LISAN_GROQ_CHAT_FALLBACK || 'openai/gpt-oss-20b',
};
