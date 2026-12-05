# Deploying the Lisan backend (Render)

Render free tier is enough: the backend is a single Node process, and audio
buffers in memory (never on disk).

## 1. Push to GitHub

```bash
cd lisan
git remote add origin git@github.com:<you>/lisan.git   # once
git push -u origin master
```

`backend/.env` is gitignored — real keys never reach GitHub.

## 2. Create the Web Service (dashboard)

New Web Service → connect the repo →

- **Root directory:** `backend`
- **Build command:** `npm install`
- **Start command:** `npm start`
- **Health check path:** `/health`

Or just use the repo's `render.yaml` (Blueprint) — same values.

## 3. Environment variables (Render dashboard → Environment)

| Key | Value |
|---|---|
| `APP_KEY` | **generate a new random key** — different from your local one |
| `LISAN_ILMU_API_KEY` | your ILMU key |
| `LISAN_GROQ_API_KEY` | your Groq key |
| `LISAN_ILMU_BASE_URL` | `https://api.ilmu.ai/v1` (default, set anyway) |
| `LISAN_ILMU_CHAT_FAST` | `ilmu-mini-v3.3` |
| `LISAN_ILMU_CHAT_MARK` | `ilmu-v3.1` |
| `LISAN_ILMU_ASR` | `ilmu-asr-v4.2` |
| `LISAN_ILMU_TTS` | `ilmu-tts-v2.1` |
| `LISAN_GROQ_BASE_URL` | `https://api.groq.com/openai/v1` |
| `LISAN_GROQ_WHISPER` | `whisper-large-v3-turbo` |
| `LISAN_GROQ_CHAT_FALLBACK` | `openai/gpt-oss-20b` |

Generate the deployed APP_KEY with e.g.:

```bash
python -c "import secrets; print(secrets.token_urlsafe(32))"
```

The server exits at startup if `APP_KEY` or `LISAN_ILMU_API_KEY` is missing —
check Render's Logs tab if the service won't boot.

## 4. Verify from a phone browser

Open `https://<your-app>.onrender.com/health` → expect `{"ok":true}`.

The first request after idle is slow (~30-60 s): the free tier sleeps the
instance. The app's `warmUp()` exists for exactly this — it calls `/health`
(with a 60 s timeout) before the test starts.

## 5. Run the app against the deployed backend

USB debugging on, phone connected:

```bash
cd app
flutter run --dart-define=API_BASE=https://<your-app>.onrender.com \
            --dart-define=APP_KEY=<deployed key>
```

Checkpoint:

1. **"Examiner says hello"** → you should hear the ILMU voice (a real-sounding
   examiner), not the robotic phone voice. If it sounds robotic, the /api/tts
   call failed or timed out (8 s) and it fell back to flutter_tts.
2. **Record an answer** with a deliberate "um…", a filler or two, and a
   ~3-second silence in the middle. After stopping: transcript (with the
   "um"), WPM + label, 1 long pause, fillers ≥ 1.

## 6. Test the fallback deliberately

- **Wrong APP_KEY**: rerun flutter with a wrong `--dart-define=APP_KEY`, tap
  "Examiner says hello" → request 401s → phone TTS voice speaks. (Everything
  is still functional; nothing hangs.)
- **No network**: turn Wi-Fi off, tap the button → phone voice again. Turn
  Wi-Fi back on before testing the mic (transcription needs the network).

## Notes

- `trust proxy 1` is set in Express so Render's forwarding proxy doesn't
  break the per-IP rate limiting (all requests would otherwise share the
  proxy IP and hit the 40/min cap as one client).
- After deploy, run `node --env-file=backend/.env backend/scripts/smoke.js
  https://<your-app>.onrender.com` from your laptop to hit the live routes.
