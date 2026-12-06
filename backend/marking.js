// Marking aggregation, extracted from the routes so it can be unit-tested.
// Rules (all deterministic in code):
// 1. Bands: median of the 3 runs per criterion (interlocutor: overall).
//    A bad quote in one run NEVER replaces the runs — the medians stand.
// 2. Every band is clamped to an integer 0-6 (Math.round, then clamp).
//    Runs whose band is missing or out of range are ignored entirely.
// 3. With 2 valid runs, use the LOWER of the two — never round a student
//    up. Confidence is "low" when fewer than 3 runs succeeded, or the
//    runs differ by more than 1.
// Evidence/better-versions: taken from the first run whose quotes ALL
// verify; only if none verify, one extra run for evidence; quotes that
// still don't match are dropped (never shown).

// Round to an integer and validate. Fractional in-range bands round
// (4.4 -> 4); a band already outside 0-6 marks the whole run as invalid
// (a nonsense "9" must not become a 6). null/undefined are invalid
// (Number(null) is 0 — reject explicitly). null = ignore the run.
const clampBand = (value) => {
  if (value === null || value === undefined) return null;
  const n = Number(value);
  if (!Number.isFinite(n) || n < 0 || n > 6) return null;
  return Math.min(6, Math.max(0, Math.round(n)));
};

// All valid (clamped, in-range) bands from the runs, in run order.
function validBands(runs, key) {
  return runs
    .map((r) => clampBand(key ? r?.criteria?.[key]?.band : r?.band))
    .filter((b) => b !== null);
}

// Aggregate: median with 3 runs, LOWER of the two with 2, the single
// value with 1. null when no valid runs.
function aggregateBand(runs, key) {
  const bands = validBands(runs, key);
  if (bands.length === 0) return { band: null, confidence: 'low', bandCount: 0 };
  bands.sort((a, b) => a - b);
  let band;
  if (bands.length === 1) {
    band = bands[0];
  } else if (bands.length === 2) {
    band = bands[0]; // the LOWER — don't round a student up
  } else {
    band = bands[Math.floor(bands.length / 2)];
  }
  const spread = Math.max(...bands) - Math.min(...bands);
  const confidence = bands.length < 3 || spread > 1 ? 'low' : 'ok';
  return { band, confidence, bandCount: bands.length };
}

// ---- evidence self-check ----

function normalise(text) {
  return String(text)
    .toLowerCase()
    .replace(/[^a-z0-9\s']/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function studentText(history) {
  return (history ?? [])
    .filter((l) => l.speaker === 'student')
    .map((l) => normalise(l.text))
    .join('\n');
}

function quoteIsReal(quote, haystack) {
  return typeof quote === 'string' && quote.trim().length > 0 && haystack.includes(normalise(quote));
}

function runQuotesAllVerify(run, ownWords) {
  const criteriaOk = Object.values(run?.criteria ?? {}).every((c) =>
    (c?.evidence ?? []).every((q) => quoteIsReal(q, ownWords)),
  );
  const betterOk = (run?.betterVersions ?? []).every((b) => quoteIsReal(b?.original, ownWords));
  return criteriaOk && betterOk;
}

/**
 * Pick the evidence source: the first run whose quotes all verify; if
 * none, an extra run (via reRun) may be tried once. Returns
 * { sourceRun, reMarked, note } — quotes are filtered by the caller.
 */
async function pickEvidenceRun(runs, ownWords, reRun) {
  for (const run of runs) {
    if (runQuotesAllVerify(run, ownWords)) {
      return { sourceRun: run, reMarked: false, note: null };
    }
  }
  // None verify: one extra attempt for evidence only.
  if (reRun) {
    try {
      const redo = await reRun();
      if (runQuotesAllVerify(redo, ownWords)) {
        return { sourceRun: redo, reMarked: true, note: 'Evidence re-checked against the candidate\'s own words.' };
      }
      // Even the re-run has bad quotes: use it but the caller drops them.
      return { sourceRun: redo, reMarked: true, note: 'Some evidence quotes could not be verified and were removed.' };
    } catch (_) {
      // re-run failed: fall through to first run with filtering
    }
  }
  return {
    sourceRun: runs[0],
    reMarked: false,
    note: 'Some evidence quotes could not be verified and were removed.',
  };
}

export { clampBand, validBands, aggregateBand, normalise, studentText, quoteIsReal, pickEvidenceRun, runQuotesAllVerify };
