// Content integrity: the SPM bank and rubric must not contain placeholder
// text anywhere. The app speaks bank questions aloud through TTS and the
// markers mark against the rubric's descriptors — a "PLACEHOLDER" string
// in either would reach the student verbatim.
// Run: node --test backend/content.test.js

import test from 'node:test';
import assert from 'node:assert/strict';

import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const here = path.dirname(fileURLToPath(import.meta.url));

function checkNoPlaceholders(file, what) {
  const source = readFileSync(path.join(here, file), 'utf8');
  // Ignore the comments that explain the placeholder convention itself.
  const codeOnly = source
    .split('\n')
    .filter((l) => !l.trim().startsWith('//') && !l.trim().startsWith('*') && !l.trim().startsWith('/*'))
    .join('\n');
  const hits = codeOnly.match(/PLACEHOLDER/gi) ?? [];
  assert.deepEqual(
    hits,
    [],
    `${what} still contains ${hits.length} PLACEHOLDER string(s) — replace them with the real SPM content before shipping.`,
  );
}

test('question bank contains no PLACEHOLDER items', () => {
  // The bank lives in the Flutter app (bank.dart); check it from here too
  // so a single npm test guards both sides. backend/ and app/ are siblings.
  const bankPath = path.join(here, '..', 'app', 'lib', 'content', 'bank.dart');
  try {
    const source = readFileSync(bankPath, 'utf8');
    const codeOnly = source
      .split('\n')
      .filter((l) => !l.trim().startsWith('//'))
      .join('\n');
    const hits = codeOnly.match(/PLACEHOLDER/gi) ?? [];
    assert.deepEqual(hits, [], `bank.dart still contains ${hits.length} PLACEHOLDER string(s)`);
  } catch (err) {
    if (err.code === 'ENOENT') return; // app folder not present (CI without app)
    throw err;
  }
});

test('rubric descriptors contain no PLACEHOLDER text', () => {
  checkNoPlaceholders('rubric.js', 'the rubric');
});

test('rubric exports a full 0-6 band range for every criterion', async () => {
  const rubric = await import('./rubric.js');
  for (const [key, criterion] of Object.entries(rubric.CRITERIA_DESCRIPTORS)) {
    for (let band = 0; band <= 6; band++) {
      assert.ok(
        criterion.bands[band],
        `rubric.CRITERIA_DESCRIPTORS.${key}.bands is missing band ${band}`,
      );
      assert.ok(
        String(criterion.bands[band]).length > 10,
        `rubric.CRITERIA_DESCRIPTORS.${key}.bands[${band}] looks empty`,
      );
    }
  }
  assert.equal(rubric.ASSESSOR_CRITERIA.length, 3);
  assert.equal(rubric.INTERLOCUTOR_CRITERION, 'overall');
});
