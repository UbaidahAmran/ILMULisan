# Lisan: brief

## What it is
Lisan is an Android app (Flutter) that lets Malaysian secondary school students practise the SPM English Speaking Test (paper 1119/3) with a full cast of AI agents — an interlocutor, an AI discussion partner, an assessor, a director and a coach — then get a practice report and a study plan. The name means "spoken / tongue".

## Who it's for
Form 4–5 students preparing for SPM, mostly practising alone on their phones, often in noisy homes, sometimes code-switching into BM. The look should be friendly and appealing to teenagers, not formal.
Real user for this hackathon: a Form 4 student I know (with parental consent), plus an English teacher who will mark sample tests to check Lisan's marking.

## The problem
IELTS and Hong Kong DSE students already have AI speaking-exam simulators. SPM students (about 400,000 a year) have none in the SPM format. Most practise alone without anyone to play examiner or partner, and get no feedback before the real test.

## The cast: five AI agents, each with its own job, decisions and limits

Exam rules stay fixed in code. Agents make judgement calls inside those rules — and each has a hard NEVER list.

- **Director Dex** — runs the exam, never heard ("the calm voice in the headset"). Keeps time, gives turns, decides at each key moment: follow up, ask for more, steer the partner, or move on. Quick calls by rule; hard calls with ilmu-mini-v3.3. Every decision is logged with a reason. NEVER breaks official part order or time limits.
- **Puan Rohana** (interlocutor; warm, clear, by the book) — asks questions in official SPM wording (fixed text from the bank), speaks Dex's chosen follow-ups. After the test gives the Overall Spoken Performance band 0–6. Voice: ILMU voice_1. NEVER gives hints, opinions or feedback during the test.
- **Encik Hafiz** (assessor; quiet, careful on paper) — silent during the test. Marks Grammar, Vocabulary and Communicative Competence 0–6 with evidence quotes; checks every quote against what the student actually said and re-marks if one is wrong. NEVER marks accent, only how clearly the student is understood.
- **Coach Lis** (cheerful, honest) — after the test: plans the next test, writes today's 3 quests and a schedule up to exam day, using tools (history, question themes, days left). Voice: voice_3 (mascot voice, distinct from Puan Rohana and Aina). NEVER calls an answer perfect when it isn't.
- **Aina** (AI partner, Candidate B, a Form 5 Malaysian student; "your classmate in the hot seat") — chatty, average or shy personality. Talks, agrees, disagrees and asks questions; follows Dex's cues. Voice: voice_4. NEVER answers for the student or gives the answers.

**Code (not agents):** the test builder picks fresh questions from the SPM bank; guardrails enforce part order, timing, quest checks and all numbers.

## How a session works (about 10 minutes)
1. Part 1 Interview: Puan Rohana asks 3 personal questions (plus 1 AI follow-up chosen by Dex).
2. Part 2 Long turn: a topic with 4 prompts, 30 s preparation, up to 90 s speaking, then 1 rounding-off question.
3. Part 3 Discussion: a situation with 5 options; the student discusses with Aina for 3 exchanges and tries to agree.
4. Report: bands 0–6 as in SPM 1119/3 — Overall Spoken Performance (Puan Rohana), Grammar, Vocabulary and Communicative Competence (Encik Hafiz), each with evidence; a fluency & clarity card (words per minute, long pauses, fillers, unclear parts); strengths, and 3 tips each backed by an exact quote of what the student said.
5. Coach Lis plans the next test, today's 3 quests and a schedule up to exam day.

## Core design principle
"AI where judgement matters, code where fairness matters."
- The exam structure, wording of fixed lines, timings and every number (fluency metrics, bands, medians) are decided in code.
- The AI only writes allowed lines (Dex's hard calls, Puan Rohana's spoken follow-ups, Aina's turns) and the marking judgement.
- If any AI call fails, fixed fallback lines keep the exam moving. The app must never get stuck.

## Architecture
Flutter Android app → Node/Express backend (keys live only here) → ILMU API (https://api.ilmu.ai/v1):
- ilmu-mini-v3.3: Dex's hard calls, Puan Rohana's spoken lines, Aina's turns
- ilmu-v3.1: marking (JSON), run 3 times, median taken
- ilmu-asr-v4.2: transcript of the student's answers
- ilmu-tts-v2.1: voices — interlocutor (Puan Rohana) voice_1, partner (Aina) voice_4, coach (Coach Lis) voice_3. Encik Hafiz and Dex are never heard.
Groq Whisper runs alongside ASR only to get word timestamps for fluency metrics (ILMU ASR doesn't return them). Groq chat and phone TTS are fallbacks.

Progress, XP, streaks and history are stored ON THE PHONE only (no server database). The server still stores nothing about students.

## Non-negotiables (security and privacy; I study information security)
- No API keys in the app or repo. Server-side env vars only; .env is gitignored.
- Backend: app-key header, per-IP rate limits, size limits, strict input validation, generic error messages.
- Prompt-injection guard: the student's speech is wrapped as data, and no agent ever leaves its role.
- Marking self-check: evidence quotes are kept only if the student really said them; Encik Hafiz re-marks if one is wrong.
- Users are under 18: collect no names, IC numbers or contact details. Audio is deleted right after transcription. Nothing about a student is stored on the server.
- Always label results "AI practice estimate, not an official SPM grade."

## Hackathon constraints (ILMUcode: Jom Bina, YTL AI Labs)
- Built during build week with ILMUcode. Commit small and often; history is checked.
- Deliverables by Tue 8 Dec 11:59am: GitHub repo with an APK release, a 2-minute demo video, proof a real user used it.
- Judging: working product 40%, real user 30%, creativity 20%, demo 10%. Reliability beats extra features.
- The app must keep working until 14 Dec (and Finals in January).

## Out of scope this week
iOS, Play Store release, user accounts, BM and Arabic speaking tests (show as "coming soon"), server-side storage of student data.

## How we'll work
I'll give you numbered prompts one at a time. Each ends with a checkpoint I'll test before moving on. Don't add features I haven't asked for; ask if something is unclear.
