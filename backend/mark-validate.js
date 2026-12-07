// Marking-history validation, extracted so it can be unit-tested.
// Up to 120 lines; empty-text lines are DROPPED (a silent moment
// shouldn't reject the whole request). Returns the cleaned lines.
// Throws an error with status 422 and message "no_answers" when no
// non-empty student line remains — nothing to mark.

const SPEAKERS = new Set(['interlocutor', 'examiner', 'partner', 'student']);

export class MarkValidationError extends Error {
  constructor(message, status = 400) {
    super(message);
    this.status = status;
  }
}

export function validateMarkHistory(history) {
  if (!Array.isArray(history) || history.length === 0 || history.length > 120) {
    throw new MarkValidationError('history must be a non-empty array of at most 120 lines');
  }
  const cleaned = [];
  for (const [i, line] of history.entries()) {
    if (!SPEAKERS.has(line.speaker)) {
      throw new MarkValidationError(`history[${i}].speaker must be interlocutor, partner or student`);
    }
    if (typeof line.text !== 'string' || line.text.length > 2000) {
      throw new MarkValidationError(`history[${i}].text must be a string of at most 2000 chars`);
    }
    if (line.part !== undefined && ![1, 2, 3].includes(line.part)) {
      throw new MarkValidationError(`history[${i}].part must be 1, 2 or 3`);
    }
    if (!line.text.trim()) continue; // drop empty lines
    cleaned.push(line);
  }
  if (!cleaned.some((l) => l.speaker === 'student')) {
    throw new MarkValidationError('no_answers', 422);
  }
  return cleaned;
}
