// Prompt-rendering tests (pure, no network).
// Run: node --test backend/prompts.test.js

import test from 'node:test';
import assert from 'node:assert/strict';

import { turnMessages } from './prompts.js';

test("renderTranscript with partnerName 'Haziq' labels partner lines with HAZIQ, no AINA, student is CANDIDATE A", () => {
  const messages = turnMessages({
    role: 'partner',
    part: 1,
    context: { partnerName: 'Haziq', personality: 'average', cue: 'What do you do after school?' },
    history: [
      { speaker: 'interlocutor', part: 1, text: 'What do you usually do after school?' },
      { speaker: 'partner', part: 1, text: 'I go home and rest.' },
      { speaker: 'student', part: 1, text: 'I play futsal with my friends.' },
    ],
  });
  const user = messages[1].content;
  assert.ok(user.includes('CANDIDATE B (HAZIQ'), 'partner labelled with HAZIQ');
  assert.ok(!user.includes('AINA'), 'no AINA anywhere');
  assert.ok(user.includes('CANDIDATE A (THE STUDENT)'), 'student labelled CANDIDATE A');

  // The never-name rule is in the partner's system prompt.
  const system = messages[0].content;
  assert.ok(system.includes('Haziq is YOU'), 'never-name rule present');
  assert.ok(system.includes('Never call Candidate A'), 'never call by name');
});

test('interlocutor transcripts also label with the partner name', () => {
  const messages = turnMessages({
    role: 'interlocutor',
    part: 1,
    context: { partnerName: 'Priya' },
    history: [{ speaker: 'partner', part: 1, text: 'My name is Priya.' }],
  });
  const user = messages[1].content;
  assert.ok(user.includes('CANDIDATE B (PRIYA'));
  assert.ok(!user.includes('AINA'));
});

test('default partnerName is Aina when none given', () => {
  const messages = turnMessages({
    role: 'interlocutor',
    part: 1,
    context: {},
    history: [{ speaker: 'partner', part: 1, text: 'Hi.' }],
  });
  assert.ok(messages[1].content.includes('CANDIDATE B (AINA'));
});
