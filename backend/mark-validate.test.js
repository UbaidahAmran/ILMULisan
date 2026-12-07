// Marking-history validation tests.
// Run: node --test backend/mark-validate.test.js

import test from 'node:test';
import assert from 'node:assert/strict';

import { validateMarkHistory, MarkValidationError } from './mark-validate.js';

const student = (text) => ({ speaker: 'student', part: 1, text });
const interlocutor = (text) => ({ speaker: 'interlocutor', part: 1, text });

test('a history with one empty student line marks fine (empty dropped)', () => {
  const cleaned = validateMarkHistory([
    interlocutor('What do you do after school?'),
    student('   '),
    student('I play futsal with my friends.'),
  ]);
  assert.equal(cleaned.length, 2);
  assert.ok(cleaned.every((l) => l.text.trim().length > 0));
});

test('100 lines mark fine (limit 120)', () => {
  const history = [];
  for (let i = 0; i < 50; i++) {
    history.push(interlocutor(`Question ${i}?`));
    history.push(student(`Answer number ${i} to the question.`));
  }
  assert.equal(history.length, 100);
  const cleaned = validateMarkHistory(history);
  assert.equal(cleaned.length, 100);
});

test('no student lines at all -> 422 no_answers', () => {
  assert.throws(
    () => validateMarkHistory([interlocutor('What is your name?')]),
    (err) => err instanceof MarkValidationError && err.status === 422 && err.message === 'no_answers',
  );
});

test('student lines present but all empty -> 422 no_answers', () => {
  assert.throws(
    () => validateMarkHistory([interlocutor('Question?'), student('  ')]),
    (err) => err.status === 422 && err.message === 'no_answers',
  );
});

test('over 120 lines rejected with 400', () => {
  const history = Array.from({ length: 121 }, (_, i) => student(`Answer ${i}`));
  assert.throws(
    () => validateMarkHistory(history),
    (err) => err.status === 400,
  );
});

test('bad speaker still 400', () => {
  assert.throws(
    () => validateMarkHistory([{ speaker: 'alien', text: 'hello' }]),
    (err) => err.status === 400,
  );
});
