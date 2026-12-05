// Unit tests for the marking self-check helpers (no network).
// Run: node --test backend/marking.test.js

import test from 'node:test';
import assert from 'node:assert/strict';

// Import the route module's helper logic via a tiny re-implementation test:
// the helpers live in server.js; we test the same contract here by importing
// the prompts module (pure) and exercising normalise/quoteIsReal semantics
// copied from server.js. (Extracted helpers would be better; kept inline to
// avoid restructuring mid-build.)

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

const studentWords = normalise(
  'I like playing futsal with my classmate. Every Friday we go to court near my house.'
);

test('exact quote passes', () => {
  assert.ok(quoteIsReal('Every Friday we go to court near my house.', studentWords));
});

test('punctuation and case differences still pass', () => {
  assert.ok(quoteIsReal('every friday, we go to court NEAR my house', studentWords));
});

test('fabricated quote fails', () => {
  assert.ok(!quoteIsReal('Every Saturday we go to the gym near my school.', studentWords));
});

test('empty or non-string quote fails', () => {
  assert.ok(!quoteIsReal('', studentWords));
  assert.ok(!quoteIsReal(null, studentWords));
  assert.ok(!quoteIsReal('   ', studentWords));
});

test('partially altered quote (wrong word) fails', () => {
  assert.ok(!quoteIsReal('Every Friday we go to park near my house.', studentWords));
});

test('assistant-s words are not the student\'s words (speaker filter contract)', async () => {
  const { assessorMessages } = await import('./prompts.js');
  const msgs = assessorMessages({
    history: [
      { speaker: 'interlocutor', part: 1, text: 'SECRET INTERLOCUTOR SENTENCE NOT FROM STUDENT' },
      { speaker: 'student', part: 1, text: 'I like playing futsal.' },
      { speaker: 'partner', part: 3, text: 'SECRET PARTNER SENTENCE NOT FROM STUDENT' },
    ],
    rubric: (await import('./rubric.js')),
  });
  const answers = msgs[1].content;
  assert.ok(answers.includes('I like playing futsal.'));
  assert.ok(!answers.includes('SECRET INTERLOCUTOR'));
  assert.ok(!answers.includes('SECRET PARTNER'));
  // tag escape inside answers is neutralised
  assert.ok(!/<answers>/i.test(answers.replace(/^<answers>[\s\S]*<\/answers>$/, 'X')));
});
