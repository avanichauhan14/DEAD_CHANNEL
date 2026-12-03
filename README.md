# DEAD CHANNEL

Retro CRT social AI-TV web application powered by a 14-screen Stitch frontend, Supabase (Auth, Postgres with RLS, Storage, Realtime), FastAPI, LangGraph, Groq, and Google Veo 3.1.

---

## Folder Structure

```text
DEAD_CHANNEL/
├── DEADCHANNEL/                        # Supabase Postgres schema, RLS, RPCs, and seed data
│   ├── schema.sql
│   └── seed.sql
├── stitch_dead_channel_retro_tv_app/   # Retro CRT frontend (14 standalone HTML screens)
│   ├── index.html
│   ├── shared/
│   │   ├── config.example.js           # Safe public template -> copy to shared/config.js
│   │   ├── supabase-client.js
│   │   └── api.js
│   ├── dead_channel_tv/code.html
│   ├── dead_channel_create_your_broadcast/code.html
│   ├── dead_channel_awards/code.html
│   └── ... (all 14 screens + prototype)
├── video_generation/                   # FastAPI AI server, LangGraph directors & Streamlit apps
│   ├── .env.example                    # Safe backend env template -> copy to .env
│   ├── ai_core.py                      # Lazy Groq/Gemini clients, JSON parser, Veo 3.1 helper
│   ├── server.py                       # FastAPI server + durable SQLite job queue
│   ├── backend_*.py                    # 4 LangGraph director agents (news, entertainment, movie, sports)
│   ├── frontend_*.py                   # Standalone Streamlit interfaces
│   └── requirements.txt
└── .gitignore
```

---

## Dependencies

- **Backend:** Python 3.11+ with packages in `video_generation/requirements.txt` (`fastapi`, `uvicorn[standard]`, `python-dotenv`, `pydantic`, `langgraph`, `langgraph-checkpoint-sqlite`, `langchain-core`, `langchain-groq`, `google-genai`, `supabase`, `streamlit`).
- **Frontend:** Vanilla HTML/JS + Tailwind CDN + `@supabase/supabase-js@2` (served via any static HTTP server, e.g. VS Code Live Server or `python -m http.server 5500`).
- **Database & Storage:** Supabase project (Postgres + Auth + Storage + Realtime).

---

## Environment Variables & Config Templates

Never commit `video_generation/.env` or `stitch_dead_channel_retro_tv_app/shared/config.js`. Both are excluded in `.gitignore`.

### 1. Backend (`video_generation/.env`)
Copy `video_generation/.env.example` to `video_generation/.env` and fill in your credentials:

| Variable | Scope | Description |
|---|---|---|
| `SUPABASE_URL` | Server | Supabase Project URL |
| `SUPABASE_ANON_KEY` | Server | Supabase anon/publishable key (JWT verification) |
| `SUPABASE_SERVICE_ROLE_KEY` | **Server-only** | Supabase service role secret (DB/Storage writes) |
| `GROQ_API_KEY` | **Server-only** | Groq API key for LangGraph storyboards & Awards quips |
| `GEMINI_API_KEY` | **Server-only** | Google Gemini API key for Veo 3.1 video rendering |
| `GROQ_MODEL` *(optional)* | Server | Defaults to `openai/gpt-oss-20b` |
| `VEO_MODEL` *(optional)* | Server | Defaults to `veo-3.1-lite-generate-001` |
| `FRONTEND_ORIGIN` | Server | Allowed CORS origin (e.g. `http://127.0.0.1:5500`) |

### 2. Frontend (`stitch_dead_channel_retro_tv_app/shared/config.js`)
After cloning, recreate `shared/config.js` from the template:

```bash
# macOS / Linux / Git Bash
cp stitch_dead_channel_retro_tv_app/shared/config.example.js stitch_dead_channel_retro_tv_app/shared/config.js

# PowerShell
Copy-Item stitch_dead_channel_retro_tv_app/shared/config.example.js stitch_dead_channel_retro_tv_app/shared/config.js
```

Fill in **only** public values (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `AI_API_URL`). **Never** place `SUPABASE_SERVICE_ROLE_KEY`, `GROQ_API_KEY`, or `GEMINI_API_KEY` in `shared/config.js`.

---

## Setup & Local Run

1. **Provision Supabase:**
   - Open your Supabase **SQL Editor** and run `DEADCHANNEL/schema.sql`, then `DEADCHANNEL/seed.sql`.
2. **Start FastAPI AI Backend:**
   ```bash
   cd video_generation
   python -m venv .venv
   # Activate venv (.venv\Scripts\activate on Windows, source .venv/bin/activate on macOS/Linux)
   pip install -r requirements.txt
   uvicorn server:app --host 127.0.0.1 --port 8000
   ```
   Verify `GET http://127.0.0.1:8000/health` returns `"ok": true`.
3. **Serve Frontend:**
   ```bash
   cd stitch_dead_channel_retro_tv_app
   python -m http.server 5500
   ```
   Open `http://127.0.0.1:5500/index.html`. (Without Supabase credentials, the UI runs in offline preview mode.)
4. **Optional Standalone Streamlit Directors:**
   ```bash
   cd video_generation
   streamlit run frontend_news.py
   ```
