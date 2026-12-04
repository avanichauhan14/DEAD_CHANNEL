# Tech Stack

## Frontend

- **Language:** Vanilla HTML + JavaScript (ES2017 async/await, no build step, no framework)
- **Styling:** Tailwind CSS via CDN
- **Supabase client:** `@supabase/supabase-js@2` via CDN
- **Served by:** any static HTTP server (VS Code Live Server or `python -m http.server 5500`)
- **Config:** `shared/config.js` (copied from `config.example.js`, never committed). Exposes `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `AI_API_URL` as public values only. Secret keys must never appear here.
- **API surface:** `shared/api.js` exports `window.DeadChannelAPI` — all Supabase and FastAPI calls go through this module. `shared/supabase-client.js` manages auth state and exposes `window.DeadChannelAuth`.

## Backend

- **Language:** Python 3.11+
- **Framework:** FastAPI + Uvicorn (run on `127.0.0.1:8000`)
- **AI orchestration:** LangGraph `StateGraph` with `SqliteSaver` checkpointing for each of the four director agents
- **LLM:** Groq (`ChatGroq` via `langchain-groq`), model configurable via `GROQ_MODEL` env var, defaults to `openai/gpt-oss-20b`
- **Video generation:** Google Veo 3.1 via `google-genai`, model configurable via `VEO_MODEL` env var, defaults to `veo-3.1-lite-generate-001`
- **Job queue:** Durable SQLite table (`jobs.db`) with a background worker thread; jobs survive server restarts (`processing` → `queued` recovery on startup)
- **Config:** `video_generation/.env` (copied from `.env.example`, never committed). `ai_core.py` provides `get_configured_env()` which rejects placeholder values so the server fails loudly when misconfigured.

### Key Python modules

| File | Role |
|---|---|
| `server.py` | FastAPI app, CORS, JWT auth via Supabase, job queue management, all HTTP endpoints |
| `ai_core.py` | Lazy Groq/Veo clients, `generate_storyboard()`, `generate_veo_clip()`, `parse_json_response()` |
| `backend_news.py` | LangGraph news director (also provides `system_prompt` imported by `server.py`) |
| `backend_entertainment.py` | LangGraph entertainment director |
| `backend_movie.py` | LangGraph movie trailer director |
| `backend_sports.py` | LangGraph sports director |
| `frontend_*.py` | Standalone Streamlit UIs for each director (development/testing only) |

### FastAPI endpoints

| Method | Path | Purpose |
|---|---|---|
| `GET` | `/health` | Liveness check; reports env config and worker state |
| `POST` | `/api/broadcasts/generate` | Generate storyboard + enqueue Veo render job (202) |
| `GET` | `/api/broadcasts/{id}` | Poll broadcast status and retrieve script/video |
| `POST` | `/api/broadcasts/{id}/retry` | Re-enqueue failed video renders |
| `POST` | `/api/awards/generate-quips` | Generate AI host quips for all award categories |

Authentication: every endpoint (except `/health`) requires a Supabase JWT as `Authorization: Bearer <token>`. The server verifies it via `auth.get_user()` with the anon key.

## Database: Supabase (Postgres)

Schema is defined in `DEADCHANNEL/schema.sql` (idempotent, safe to re-run).

### Tables

| Table | Purpose |
|---|---|
| `profiles` | Extends `auth.users`; stores username, city, bio, interests, notification prefs |
| `friendships` | Bilateral friend requests (`pending` / `accepted` / `declined`); unique pair index prevents duplicates |
| `channels` | Four genre channels (news / entertainment / movie / sports) |
| `squads` | Friend groups with invite codes and Group TV state |
| `squad_members` | M2M junction with roles (owner / admin / member) |
| `broadcasts` | AI broadcast records with status lifecycle: `queued → scripting → rendering → script_ready / ready / failed` |
| `award_ceremonies` | Per-squad ceremonies with status (`live` / `closed`) |
| `award_categories` | Categories within a ceremony (slug, quip, sort order) |
| `award_nominees` | Nominees per category |
| `award_votes` | Secret-ballot votes; unique on `(category_id, voter_id)` |
| `messages` | Squad chat + 1-on-1 DMs; `CHECK` enforces exactly one of `squad_id` / `recipient_id` |
| `saved_tapes` | User bookmarks for broadcasts |

### Security model

- Row Level Security is enabled on every table.
- Security-definer functions (`is_squad_member`, `are_friends`, `shares_squad`) are used inside RLS policies to prevent privilege escalation.
- The frontend only receives the **anon key**. The **service role key** lives on the FastAPI server only and is used for Storage uploads and broadcast status updates.
- Rate-limit tables (`invite_code_attempts`, `profile_search_attempts`) guard RPCs with advisory locks.

### Realtime

- `subscribeMessages` — INSERT on `messages` filtered by `squad_id`
- `subscribeSquadChanges` — UPDATE on `squads` (Group TV state)
- `subscribeFriendships` — all events on `friendships`
- `subscribeAwardUpdates` — Supabase Broadcast channel for vote signals

## Environment variables

| Variable | Where | Secret? |
|---|---|---|
| `SUPABASE_URL` | frontend + backend | No |
| `SUPABASE_ANON_KEY` | frontend + backend | No |
| `SUPABASE_SERVICE_ROLE_KEY` | backend only | **Yes** |
| `GROQ_API_KEY` | backend only | **Yes** |
| `GEMINI_API_KEY` | backend only | **Yes** |
| `GROQ_MODEL` | backend (optional) | No |
| `VEO_MODEL` | backend (optional) | No |
| `FRONTEND_ORIGIN` | backend | No |
| `AI_API_URL` | frontend config | No |

## Local development

```bash
# 1. Provision Supabase: run DEADCHANNEL/schema.sql then seed.sql in SQL Editor

# 2. Backend
cd video_generation
python -m venv .venv && .venv\Scripts\activate
pip install -r requirements.txt
uvicorn server:app --host 127.0.0.1 --port 8000

# 3. Frontend
cd stitch_dead_channel_retro_tv_app
python -m http.server 5500
# open http://127.0.0.1:5500/index.html

# 4. Optional: standalone Streamlit director
streamlit run frontend_news.py
```
