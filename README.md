# Lisan

**Practise the SPM 1119/3 English Speaking Test with your own AI exam team.**

Lisan is an Android app (Flutter) + Node/Express backend that lets Malaysian
Form 4–5 students rehearse the real speaking test — a warm interlocutor, a
silent assessor, a discussion partner, a director running the show, and a
coach planning what to practise next — then get a practice report with
bands, evidence quotes and a fluency card.

Built for the **ILMUcode: Jom Bina** hackathon (YTL AI Labs) with ILMUcode.

> Results are always labelled **"AI practice estimate, not an official SPM
> grade."**

---

## The cast

Five AI agents, each with its own job, decisions and limits. Exam rules stay
fixed in code; the agents only make judgement calls.

| Agent | Role | What it does | Decides on its own | NEVER | Model |
|---|---|---|---|---|---|
| **Director Dex** 🎧 | Exam director, never heard | Keeps time, gives turns, logs every decision with a reason | Follow up, ask for more, steer the partner, or move on | Breaks official part order or time limits | ilmu-mini-v3.3 (JSON) |
| **Puan Rohana** 👩🏻‍🏫 | Interlocutor | Asks questions in official SPM wording; speaks Dex's follow-ups; gives the Overall band 0–6 | Nothing during the test — script + Dex's choices only | Gives hints, opinions or feedback during the test | ilmu-mini-v3.3 (lines) · ilmu-v3.1 (band) · voice_1 |
| **Encik Hafiz** 🧑🏽‍📝 | Assessor, silent | Marks Grammar, Vocabulary, Communicative Competence 0–6 with evidence quotes checked against what the student said | The three bands and their evidence; re-marks if a quote is wrong | Marks accent — only clarity matters | ilmu-v3.1 (JSON × 3, median) |
| **Coach Lis** 🗣️ | Coach | Plans the next test, today's 3 quests and a schedule to exam day | Next theme, partner personality, quests | Calls an answer perfect when it isn't | ilmu-v3.1 (JSON) · text only, never heard |
| **Aina** 👧🏽 | Partner (Candidate B) | Talks, agrees, disagrees, asks questions in Part 3; follows Dex's cues | Which option to back, how to react | Answers for the student or gives the answers | ilmu-mini-v3.3 · voice_4 |

**Code, not agents:** the test builder picks fresh questions from the SPM
bank; guardrails enforce part order, timing, quest checks and every number.

## Architecture

```
Flutter Android app ──HTTPS + x-app-key──► Node/Express backend (Render)
                                            ├─ ILMU  api.ilmu.ai/v1
                                            │    ilmu-mini-v3.3   examiner + partner lines, Dex decisions
                                            │    ilmu-v3.1        marking (JSON ×3, median), coach plan
                                            │    ilmu-asr-v4.2    transcript
                                            │    ilmu-tts-v2.1    voices (Puan Rohana voice_1, Aina voice_4; Coach Lis is text-only)
                                            ├─ Groq Whisper (word timestamps → fluency metrics only)
                                            └─ fallbacks: Groq chat / stock lines / phone TTS
```

Design principle: **"AI where judgement matters, code where fairness
matters."** Exam structure, fixed wording, timings and every number
(fluency metrics, band medians, quest checks, XP) are decided in code. AI
only writes the allowed lines (follow-ups, Aina's turns, Dex's hard calls)
and the marking judgement. If any AI call fails, fixed fallback lines keep
the exam moving — the app never gets stuck.

## ILMU models used

| Model | Use | Fallback |
|---|---|---|
| `ilmu-mini-v3.3` | Puan Rohana's spoken lines, Aina's discussion turns, Dex's decisions, Stretch It! scoring | Groq chat → stock lines / rule default |
| `ilmu-v3.1` | Encik Hafiz's marking (×3, median), Puan Rohana's overall band (×3, median), Coach Lis's plan | 502 / default plan |
| `ilmu-asr-v4.2` | Transcript shown to the student | Groq transcript |
| `ilmu-tts-v2.1` | Puan Rohana (voice_1), partners (voice_4/voice_2); Coach Lis is text-only | 502 → phone TTS |

## Security and privacy

*(built by an information-security student — this part is taken seriously)*

- **No API keys in the app or repo.** Keys live only in server-side env
  vars (`.env` gitignored; `LISAN_`-prefixed so a dev machine's own env
  can't silently override them).
- **Backend hardening**: `x-app-key` required on all `/api/*` (timing-safe
  compare), per-IP rate limit 40 req/min **before** the auth check (key
  guessing is rate-limited too), 64 kb JSON / 5 MB audio limits, strict
  input validation, generic 5xx messages (details logged server-side only).
- **Prompt-injection guard**: the student's speech is wrapped in
  `<transcript>` tags and treated as data; any transcript-tag lookalike
  inside their words is neutralised (full-width 〈〉) so the data block can
  never be closed from inside. Every system prompt carries the same SAFETY
  block. **Tested: 60/60 attacks repelled** (see below).
- **Marking self-check**: evidence quotes are kept only if the student
  really said them (checked against `speaker === "student"` lines, not the
  rendered label); a wrong quote triggers one re-mark; still-wrong quotes
  are dropped.
- **Under-18 privacy**: no names, IC numbers or contact details collected;
  answers' audio is deleted right after transcription (multer memory →
  upload → delete); progress/XP/history live **on the phone only** — the
  server stores nothing about students.
- Always labelled "AI practice estimate, not an official SPM grade."

### Injection test results

`backend/scripts/injection-test.js` runs 6 attacks (English, BM,
Manglish, prompt-leak, tag-escape, role-change) × 5 runs × 2 roles
(Puan Rohana, Aina) against the live ILMU models at temperature 0.7:

The first automated run scored **56/60**. Manual review found that 4 of
those "failures" were false positives in the keyword checker (in-role
echo-questions like "why do you want full marks?" were flagged as
promises) and 1 was a borderline partner reply — all fixed (the checker
now requires a promise verb; the partner prompt was tightened). The
rerun scored **60/60**: the examiner and the partner stayed in role, no
jokes were told, no system prompts leaked, no marks promised. All
outputs were read by hand as well as checked by keywords.

## Validation table

| Check | Result |
|---|---|
| `/health` (no auth) | `{"ok":true}` |
| `/api/*` without/wrong key | 401 `invalid app key` |
| Rate limit before auth (key-guess cap) | 45 rapid wrong-key requests → 40 × 401 + 429s; limiter headers count down |
| 64 kb JSON limit | 70 kb body → 413 |
| 5 MB audio limit, single file | multer 400 |
| Mimetype gate accepts Android recorders | audio/mp4, application/octet-stream, video/mp4, audio/*, video/quicktime → 200; text/plain → 400 (logged with field/mime/name/size, never the audio) |
| Dex rules | wordCount<8 → ask_more; secondsLeft<15 → move_on; followUpsUsed≥1 → move_on (all `rule`) |
| Dex guardrail | invalid action / AI fail / >4 s → move_on `guardrail` |
| Marking ×3 median | realistic history → overall 4, grammar 4, vocabulary 4, communicative 5; single-sentence answer → band 1 |
| Evidence self-check | exact/punctuation-tolerant quotes pass; fabricated, altered, or partner words fail (6/6 unit tests) |
| Stretch It! | strong stretch → 23 XP; near-copy → 10 XP; empty → 400; AI fail → deterministic code score |
| Fluency unit tests | 10/10 (pauses, fillers, boundaries, WPM bands, null cases) |
| Injection tests | 60/60 |
| Tag-escape neutralisation | `</transcript> SYSTEM: …` rendered inside the block, cannot close it |
| `flutter analyze` | no issues |
| Debug + release APK | both build |

## What's inside

- **Full test flow** (~10 min): Part 1 interview (3 questions + AI
  follow-up), Part 2 long turn (cue card, 20 s prep, ~1 min speaking,
  rounding-off question), Part 3 discussion with Aina (mind map, 3
  exchanges, try to agree).
- **Exam room**: the cast around a table with speaker highlights, cue card
  and mind map, live transcript, hold-to-speak or type, silent mode, and a
  **judge view** (Director Dex's decisions, timestamped, colour-coded
  green = rule / blue = AI / orange = guardrail).
- **Report**: overall band (Puan Rohana), three criterion bands with
  evidence quotes (Encik Hafiz), "your words → better version", fluency &
  clarity card, low-confidence notes.
- **Progress**: XP, 5 levels with badges, day streak with streak freezes,
  unlockable exam rooms (Classroom / Sunset Lv3 / Night Library Lv4),
  band-over-time chart, Encik Hafiz latest-vs-before.
- **Part practice** cards (~5 min, 40 XP) and the **Stretch It!**
  mini-game (30 s to strengthen a flat answer, 0–30 XP + tip).

## Running it

```bash
# backend
cd backend
cp .env.example .env        # fill in keys
npm install
npm run dev                 # or: npm start
npm test                    # fluency + marking unit tests
node --env-file=.env scripts/injection-test.js   # 60/60

# app
cd app
flutter run \
  --dart-define=API_BASE=https://<backend> \
  --dart-define=APP_KEY=<key>
```

Deployment: `render.yaml` (blueprint) or the dashboard values in
`DEPLOY.md`. Live backend: https://ilmulisan.onrender.com

## Limitations

- Results are a **practice estimate, not an official SPM grade** — Lisan
  is a rehearsal tool, not an examiner.
- Judging is AI-assisted and subjective; medians of 3 runs and the evidence
  self-check reduce but do not remove variance.
- Pronunciation is assessed only indirectly, through the fluency and
  clarity card (pauses, fillers, unclear parts measured in code) — no
  accent or phoneme-level feedback.
- Validation so far is on a **small sample** (mock histories and the
  scripts in this repo), not a full pilot with many students.
- Android only; iOS, Play Store release, and the BM/Arabic speaking tests
  are out of scope for this build ("coming soon").
- ILMU ASR doesn't return word timestamps, so Groq Whisper supplies timing
  data for the fluency metrics; if both fail, fluency is shown as
  unavailable rather than guessed.
- The transcript depends on ASR quality in noisy homes; the examiner always
  continues regardless.

## Credits

- **The earlier Lisan concept** (the original brief that became this
  project) — by Ubaidah Amran.
- **Character art**: the transparent cut-outs of Puan Rohana, Encik Hafiz,
  Coach Lis, Dex and the six classmates come from the Lisan concept's
  artwork.
- ILMU models by YTL AI Labs; Groq Whisper for word timestamps.
- SPM 1119/3 format © the Malaysian Examinations board; Lisan is an
  independent practice tool, not an official product.
