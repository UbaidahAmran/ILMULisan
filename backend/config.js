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
  baseUrl: process.env.ILMU_BASE_URL || 'https://api.ilmu.ai/v1',
  apiKey: required('ILMU_API_KEY'),
  chatFast: process.env.ILMU_CHAT_FAST || 'ilmu-mini-v3.3',
  chatMark: process.env.ILMU_CHAT_MARK || 'ilmu-v3.1',
  asr: process.env.ILMU_ASR || 'ilmu-asr-v4.2',
  tts: process.env.ILMU_TTS || 'ilmu-tts-v2.1',
};

export const groq = {
  baseUrl: process.env.GROQ_BASE_URL || 'https://api.groq.com/openai/v1',
  apiKey: process.env.GROQ_API_KEY || '',
  whisper: process.env.GROQ_WHISPER || 'whisper-large-v3-turbo',
  chatFallback: process.env.GROQ_CHAT_FALLBACK || 'openai/gpt-oss-20b',
};
