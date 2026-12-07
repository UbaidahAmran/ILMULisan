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

test('a first line with part 0 is accepted (field dropped, line kept)', () => {
  const cleaned = validateMarkHistory([
    { speaker: 'interlocutor', part: 0, text: 'Good morning. What is your name?' },
    { speaker: 'student', part: 1, text: 'My name is Danish.' },
  ]);
  assert.equal(cleaned.length, 2);
  assert.equal(cleaned[0].part, undefined); // bad part stripped
  assert.equal(cleaned[1].text, 'My name is Danish.');
});

test('a line with no part at all is accepted', () => {
  const cleaned = validateMarkHistory([
    { speaker: 'student', text: 'I play futsal with my friends.' },
  ]);
  assert.equal(cleaned.length, 1);
  assert.equal(cleaned[0].part, undefined);
});

test('a part-0 line plus an empty line together are handled', () => {
  const cleaned = validateMarkHistory([
    { speaker: 'interlocutor', part: 0, text: 'Question?' },
    { speaker: 'student', part: 0, text: '   ' }, // empty: dropped
    { speaker: 'student', part: 2, text: 'I answered properly.' },
  ]);
  assert.equal(cleaned.length, 2);
  assert.equal(cleaned.filter((l) => l.speaker === 'student').length, 1);
});
