// Unit tests for Director Dex's deterministic rules (rule order matters).
// Run: node --test backend/dex-rules.test.js

import test from 'node:test';
import assert from 'node:assert/strict';

import { dexRuleDecision } from './dex-rules.js';

test('short answer, no follow-up yet, time available → ask_more', () => {
  const d = dexRuleDecision({ secondsLeft: 120, followUpsUsed: 0, wordCount: 3 });
  assert.equal(d.action, 'ask_more');
  assert.equal(d.source, 'rule');
});

test('SHORT ANSWER AFTER ONE FOLLOW-UP → move_on (the bug: endless ask_more)', () => {
  // A student who keeps answering briefly must not be asked for more on
  // every answer: the follow-up budget beats the short-answer rule.
  const d = dexRuleDecision({ secondsLeft: 120, followUpsUsed: 1, wordCount: 3 });
  assert.equal(d.action, 'move_on');
  assert.equal(d.source, 'rule');
  assert.match(d.reason, /follow-up/);
});

test('substantial answer, no follow-up, time available → no rule (AI decides)', () => {
  const d = dexRuleDecision({ secondsLeft: 120, followUpsUsed: 0, wordCount: 30 });
  assert.equal(d, null);
});

test('secondsLeft < 15 beats everything, including a short answer', () => {
  const d = dexRuleDecision({ secondsLeft: 10, followUpsUsed: 0, wordCount: 2 });
  assert.equal(d.action, 'move_on');
  assert.match(d.reason, /seconds left/);
});

test('rule order: secondsLeft beats followUpsUsed', () => {
  const d = dexRuleDecision({ secondsLeft: 5, followUpsUsed: 2, wordCount: 50 });
  assert.equal(d.action, 'move_on');
  assert.match(d.reason, /seconds left/);
});

test('rule order: followUpsUsed beats wordCount < 8', () => {
  const d = dexRuleDecision({ secondsLeft: 120, followUpsUsed: 2, wordCount: 2 });
  assert.equal(d.action, 'move_on');
  assert.match(d.reason, /follow-up/);
});

test('boundary: exactly 15 s left → not the time rule', () => {
  const d = dexRuleDecision({ secondsLeft: 15, followUpsUsed: 0, wordCount: 30 });
  assert.equal(d, null);
});

test('boundary: exactly 8 words → not the short-answer rule', () => {
  const d = dexRuleDecision({ secondsLeft: 120, followUpsUsed: 0, wordCount: 8 });
  assert.equal(d, null);
});
