// Fluency metrics, all computed deterministically in code.
// "AI where judgement matters, code where fairness matters": no number here
// comes from a model. Input is the Groq Whisper word/segment timing data.

// Plain-language labels use fixed thresholds so they are stable and explainable.
const THRESHOLDS = {
  wordsPerMinute: {
    // Typical comfortable speaking range for a prepared secondary-school answer.
    slow: 90,
    fast: 160,
    labels: { slow: 'a bit slow', good: 'good pace', fast: 'a bit fast' },
  },
  longPauseSeconds: 2.0,
  manyLongPauses: 3,
  longPauseLabels: { few: 'few long pauses', many: 'many long pauses' },
  unclearLogprob: -1.0,
};

const FILLERS = new Set(['um', 'umm', 'uh', 'er', 'erm', 'ah', 'hmm']);

/**
 * computeFluency({words, segments, duration, text}) → metrics or null.
 *   words: [{word, start, end}] (Groq Whisper)
 *   segments: [{start, end, avg_logprob}] (Groq Whisper)
 *   duration: total audio seconds
 *   text: the transcript shown to the user (fillers counted here)
 * Returns null when there is no usable timing data (e.g. Groq failed).
 */
export function computeFluency({ words = [], segments = [], duration = null, text = '' } = {}) {
  const hasTiming = words.length >= 2 && words.every((w) => Number.isFinite(w.start) && Number.isFinite(w.end));
  if (!hasTiming) {
    return null;
  }

  // --- words per minute, over actual speech time ---
  const firstStart = words[0].start;
  const lastEnd = words[words.length - 1].end;
  const speechSeconds = Math.max(lastEnd - firstStart, 1e-6);
  const wordsPerMinute = Math.round((words.length / speechSeconds) * 60);

  // --- long pauses: gaps > 2.0s between consecutive words ---
  const longPauses = [];
  for (let i = 1; i < words.length; i++) {
    const gap = words[i].start - words[i - 1].end;
    if (gap > THRESHOLDS.longPauseSeconds) {
      longPauses.push({ after: words[i - 1].word, seconds: Math.round(gap * 10) / 10 });
    }
  }

  // --- fillers: whole-word, case-insensitive, in the shown transcript ---
  const tokens = String(text ?? '')
    .toLowerCase()
    .split(/[^a-z']+/)
    .filter(Boolean);
  const fillers = tokens.filter((t) => FILLERS.has(t)).length;

  // --- unclear segments: low ASR confidence (Groq only; ILMU reports 0) ---
  const unclearSegments = segments
    .filter((s) => Number.isFinite(s.avg_logprob) && s.avg_logprob < THRESHOLDS.unclearLogprob)
    .map((s) => ({ start: s.start, end: s.end }));

  return {
    wordsPerMinute,
    wordsPerMinuteLabel: wpmLabel(wordsPerMinute),
    speechSeconds: Math.round(speechSeconds * 10) / 10,
    longPauses,
    longPausesCount: longPauses.length,
    longPausesLabel: longPauses.length > THRESHOLDS.manyLongPauses
      ? THRESHOLDS.longPauseLabels.many
      : THRESHOLDS.longPauseLabels.few,
    fillers,
    fillersLabel: fillers === 0 ? 'no fillers' : fillers <= 4 ? 'a few fillers' : 'many fillers',
    unclearSegments,
    unclearSegmentsCount: unclearSegments.length,
    duration,
  };
}

function wpmLabel(wpm) {
  const { slow, fast, labels } = THRESHOLDS.wordsPerMinute;
  if (wpm < slow) return labels.slow;
  if (wpm > fast) return labels.fast;
  return labels.good;
}
