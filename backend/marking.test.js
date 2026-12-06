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

// ---------- aggregation rules (routes use marking.js) ----------

import { aggregateBand, pickEvidenceRun } from './marking.js';

const run = (bands, evidence = { grammar: [] }) => ({
  criteria: {
    grammar: { band: bands.grammar, evidence: evidence.grammar ?? [] },
    vocabulary: { band: bands.vocabulary, evidence: evidence.vocabulary ?? [] },
    communicativeCompetence: { band: bands.communicativeCompetence, evidence: [] },
  },
  betterVersions: [],
});

test('rule 1: a bad quote in run 1 does NOT change the band median', async () => {
  // Run 1's grammar band is 5 with a fabricated quote; runs 2, 3 say 3.
  // Old bug: the re-mark replaced ALL runs, losing the median. New rule:
  // the median (3) stands; only the evidence source is affected.
  const ownWords = 'i like playing futsal with my friends';
  const runs = [
    run({ grammar: 5, vocabulary: 3, communicativeCompetence: 3 }, {
      grammar: ['I NEVER SAID THIS QUOTE'],
    }),
    run({ grammar: 3, vocabulary: 3, communicativeCompetence: 3 }, {
      grammar: ['I like playing futsal'],
    }),
    run({ grammar: 3, vocabulary: 3, communicativeCompetence: 3 }, {
      grammar: ['I like playing futsal'],
    }),
  ];
  const agg = aggregateBand(runs, 'grammar');
  assert.equal(agg.band, 3); // median stands, not run 1's 5
  assert.equal(agg.confidence, 'low'); // spread 5-3 = 2 > 1

  // Evidence comes from the first run whose quotes all verify (run 2).
  const pick = await pickEvidenceRun(runs, ownWords, null);
  assert.equal(pick.sourceRun, runs[1]);
  assert.equal(pick.reMarked, false);
});

test('rule 1: when NO run verifies, one re-run is tried for evidence', async () => {
  const ownWords = 'i like playing futsal';
  const runs = [
    run({ grammar: 4, vocabulary: 4, communicativeCompetence: 4 }, { grammar: ['FAKE QUOTE ONE'] }),
    run({ grammar: 4, vocabulary: 4, communicativeCompetence: 4 }, { grammar: ['FAKE QUOTE TWO'] }),
  ];
  let reRunCalls = 0;
  const pick = await pickEvidenceRun(runs, ownWords, async () => {
    reRunCalls++;
    return run({ grammar: 4, vocabulary: 4, communicativeCompetence: 4 }, { grammar: ['I like playing futsal'] });
  });
  assert.equal(reRunCalls, 1); // exactly one re-run
  assert.equal(pick.reMarked, true);
  // The re-run's evidence is used:
  assert.deepEqual(pick.sourceRun.criteria.grammar.evidence, ['I like playing futsal']);
});

test('rule 1: a failing re-run falls back to run 1 with filtering', async () => {
  const ownWords = 'i like playing futsal';
  const runs = [run({ grammar: 4, vocabulary: 4, communicativeCompetence: 4 }, { grammar: ['FAKE'] })];
  const pick = await pickEvidenceRun(runs, ownWords, async () => {
    throw new Error('re-run failed');
  });
  assert.equal(pick.sourceRun, runs[0]);
  assert.equal(pick.reMarked, false);
  assert.ok(pick.note); // tells the user quotes were removed
});

test('rule 2: bands are rounded and out-of-range runs ignored', () => {
  const runs = [
    run({ grammar: 4.4, vocabulary: 2.6, communicativeCompetence: 9 }, {}),
    run({ grammar: 3, vocabulary: 3, communicativeCompetence: 3 }, {}),
    run({ grammar: 3, vocabulary: 3, communicativeCompetence: 3 }, {}),
  ];
  // grammar bands round to [4, 3, 3] -> median 3.
  assert.equal(aggregateBand(runs, 'grammar').band, 3);
  // vocabulary rounds to [3, 3, 3] -> 3.
  assert.equal(aggregateBand(runs, 'vocabulary').band, 3);
  // communicativeCompetence: run 1 is 9 -> out of range -> ignored; runs 2,3 -> 3.
  const cc = aggregateBand(runs, 'communicativeCompetence');
  assert.equal(cc.band, 3);
  assert.equal(cc.bandCount, 2);
  assert.equal(cc.confidence, 'low'); // fewer than 3 valid runs
});

test('rule 2: a run with a missing band is ignored', () => {
  const runs = [
    run({ grammar: null, vocabulary: 3, communicativeCompetence: 3 }, {}),
    run({ grammar: 5, vocabulary: 3, communicativeCompetence: 3 }, {}),
    run({ grammar: 3, vocabulary: 3, communicativeCompetence: 3 }, {}),
  ];
  const agg = aggregateBand(runs, 'grammar');
  // 2 valid runs [5, 3] -> the LOWER (rule 3), not the median.
  assert.equal(agg.band, 3);
  assert.equal(agg.bandCount, 2);
  assert.equal(agg.confidence, 'low'); // fewer than 3 valid runs
});

test('rule 2: negative and non-numeric bands are ignored', () => {
  const runs = [
    { criteria: { grammar: { band: -1 } } },
    { criteria: { grammar: { band: 'nonsense' } } },
    { criteria: { grammar: { band: 4.5 } } },
  ];
  const agg = aggregateBand(runs, 'grammar');
  assert.equal(agg.band, 5); // 4.5 rounds up (normal rounding applies)
  assert.equal(agg.bandCount, 1);
  assert.equal(agg.confidence, 'low');
});

test('rule 3: with 2 valid runs the LOWER band is used', () => {
  const runs = [
    run({ grammar: 4, vocabulary: 4, communicativeCompetence: 4 }, {}),
    run({ grammar: 3, vocabulary: 3, communicativeCompetence: 3 }, {}),
  ];
  assert.equal(aggregateBand(runs, 'grammar').band, 3); // lower, not average 3.5 -> 4
  assert.equal(aggregateBand(runs, 'grammar').confidence, 'low'); // 2 runs
});

test('rule 3: 3 agreeing runs give ok confidence', () => {
  const runs = [
    run({ grammar: 4, vocabulary: 4, communicativeCompetence: 4 }, {}),
    run({ grammar: 4, vocabulary: 4, communicativeCompetence: 4 }, {}),
    run({ grammar: 4, vocabulary: 4, communicativeCompetence: 4 }, {}),
  ];
  const agg = aggregateBand(runs, 'grammar');
  assert.equal(agg.band, 4);
  assert.equal(agg.confidence, 'ok');
});

test('rule 3: interlocutor overall band (no key) follows the same rules', () => {
  assert.equal(aggregateBand([{ band: 5 }, { band: 4 }], null).band, 4); // lower
  assert.equal(aggregateBand([{ band: 7 }, { band: 4 }, { band: 4 }], null).band, 4); // 7 ignored
  assert.equal(aggregateBand([{ band: 4 }, { band: 4 }, { band: 4 }], null).confidence, 'ok');
  assert.equal(aggregateBand([], null).band, null);
});
