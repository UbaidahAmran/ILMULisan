// Unit tests for fluency metrics with hand-made word arrays.
// Run: node --test backend/fluency.test.js (or npm test)

import test from 'node:test';
import assert from 'node:assert/strict';
import { computeFluency } from './fluency.js';

const w = (word, start, end) => ({ word, start, end });
const seg = (start, end, avg_logprob) => ({ start, end, avg_logprob });

test('no pauses: steady speech, good pace, no fillers', () => {
  // 10 words evenly over 4s = 150 wpm, gaps of 0s
  const words = [
    w('I', 0.0, 0.2), w('usually', 0.2, 0.6), w('play', 0.6, 0.9), w('football', 0.9, 1.5),
    w('with', 1.5, 1.7), w('my', 1.7, 1.8), w('friends', 1.8, 2.4), w('at', 2.4, 2.5),
    w('the', 2.5, 2.6), w('field', 2.6, 3.2),
  ];
  const f = computeFluency({ words, segments: [seg(0, 3.2, -0.3)], duration: 4.0, text: 'I usually play football with my friends at the field.' });
  assert.equal(f.wordsPerMinute, 188); // 10 words / 3.2s * 60
  assert.equal(f.wordsPerMinuteLabel, 'a bit fast');
  assert.equal(f.longPausesCount, 0);
  assert.deepEqual(f.longPauses, []);
  assert.equal(f.longPausesLabel, 'few long pauses');
  assert.equal(f.fillers, 0);
  assert.equal(f.fillersLabel, 'no fillers');
  assert.equal(f.unclearSegmentsCount, 0);
  assert.equal(f.speechSeconds, 3.2);
});

test('three long pauses: detected with after-word and rounded seconds', () => {
  const words = [
    w('Well', 0.0, 0.3),
    w('I', 3.5, 3.6),          // gap 3.2s after "Well"
    w('think', 3.6, 4.0),
    w('um', 4.0, 4.2),
    w('we', 9.1, 9.2),          // gap 4.9s after "um"
    w('should', 9.2, 9.6),
    w('exercise', 9.6, 10.4),
    w('more', 12.8, 13.1),      // gap 2.4s after "exercise"
    w('often', 13.1, 13.5),
  ];
  const f = computeFluency({ words, segments: [], duration: 14.0, text: 'Well I think um we should exercise more often' });
  assert.equal(f.longPausesCount, 3);
  assert.deepEqual(f.longPauses, [
    { after: 'Well', seconds: 3.2 },
    { after: 'um', seconds: 4.9 },
    { after: 'exercise', seconds: 2.4 },
  ]);
  // Threshold is strictly > 3, so 3 pauses is still "few".
  assert.equal(f.longPausesLabel, 'few long pauses');
});

test('four long pauses label as many', () => {
  const words = [
    w('a', 0.0, 0.2), w('b', 2.5, 2.7), w('c', 5.2, 5.4),
    w('d', 8.0, 8.2), w('e', 10.9, 11.1),
  ];
  const f = computeFluency({ words, segments: [], duration: 12.0, text: 'a b c d e' });
  assert.equal(f.longPausesCount, 4);
  assert.equal(f.longPausesLabel, 'many long pauses');
});

test('a pause of exactly 2.0s is NOT long (strictly greater)', () => {
  const words = [w('one', 0.0, 1.0), w('two', 3.0, 3.5)];
  const f = computeFluency({ words, segments: [], duration: 4.0, text: 'one two' });
  assert.equal(f.longPausesCount, 0);
});

test('fillers: whole words, case-insensitive, not substrings', () => {
  // "hmm" and "Ah" are fillers; "summer", "however", "each" are not,
  // and "uhh"/"umm-" variants outside the set are not either.
  const words = [w('Um', 0.0, 0.2), w('I', 0.2, 0.3), w('went', 0.3, 0.6), w('hmm', 0.6, 0.8)];
  const f = computeFluency({ words, segments: [], duration: 2.0, text: 'Um I went hmm, and Ah, summer? However each one was, er, fine. Umm okay.' });
  // fillers in text: Um, hmm, Ah, er, Umm = 5
  assert.equal(f.fillers, 5);
  assert.equal(f.fillersLabel, 'many fillers');
});

test('empty input returns null', () => {
  assert.equal(computeFluency({}), null);
  assert.equal(computeFluency({ words: [], segments: [], duration: 0, text: '' }), null);
  assert.equal(computeFluency(), null);
});

test('single word returns null (no speech-time measurable)', () => {
  const f = computeFluency({ words: [w('hello', 0.5, 1.0)], segments: [], duration: 1.5, text: 'hello' });
  assert.equal(f, null);
});

test('missing timings (Groq failed) returns null', () => {
  const f = computeFluency({ words: [{ word: 'x' }], segments: [], duration: 3, text: 'x' });
  assert.equal(f, null);
});

test('unclear segments: only avg_logprob < -1.0', () => {
  const words = [w('a', 0.0, 0.2), w('b', 0.3, 0.5), w('c', 0.6, 0.8)];
  const segments = [
    seg(0.0, 0.5, -0.4),   // clear
    seg(0.5, 0.8, -1.0),   // exactly -1.0: not unclear (strictly less than)
    seg(0.8, 1.2, -1.25),  // unclear
    seg(1.2, 1.5, -2.0),   // unclear
  ];
  const f = computeFluency({ words, segments, duration: 2.0, text: 'a b c' });
  assert.equal(f.unclearSegmentsCount, 2);
  assert.deepEqual(f.unclearSegments, [{ start: 0.8, end: 1.2 }, { start: 1.2, end: 1.5 }]);
});

test('wpm labels hit all three bands', () => {
  const mk = (n, span) => Array.from({ length: n }, (_, i) => w(`w${i}`, i * span, i * span + span / 2));
  // 10 words over 6s -> 100 wpm: good pace
  assert.equal(computeFluency({ words: mk(10, 0.6), segments: [], text: '' }).wordsPerMinuteLabel, 'good pace');
  // 10 words over 10s -> 60 wpm: a bit slow
  assert.equal(computeFluency({ words: mk(10, 1.0), segments: [], text: '' }).wordsPerMinuteLabel, 'a bit slow');
  // 20 words over 5s -> 240 wpm: a bit fast
  assert.equal(computeFluency({ words: mk(20, 0.25), segments: [], text: '' }).wordsPerMinuteLabel, 'a bit fast');
});
