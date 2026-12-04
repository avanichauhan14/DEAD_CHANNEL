# Project Structure

```
DEAD_CHANNEL/
├── .gitignore
├── README.md
├── .kiro/
│   └── steering/           # This folder: product.md, tech.md, structure.md
│
├── DEADCHANNEL/            # Supabase Postgres schema & seed data
│   ├── README.md
│   ├── schema.sql          # Complete idempotent schema: tables, RLS, RPCs, triggers
│   ├── seed.sql            # Seed data: 4 channels + 11 canonical award categories
│   └── _.gitignore
│
├── stitch_dead_channel_retro_tv_app/   # Frontend (vanilla HTML/JS + Tailwind)
│   ├── index.html
│   ├── dead_channel_design_system.md   # Colors, fonts, spacing, voice/tone, component catalog
│   │
│   ├── shared/
│   │   ├── config.example.js           # Template config (copy to config.js, excluded from git)
│   │   ├── supabase-client.js          # window.DeadChannelAuth — session, user, client
│   │   └── api.js                      # window.DeadChannelAPI — all Supabase/FastAPI calls
│   │
│   ├── dead_channel_tv/code.html                           # TV screen (main home)
│   ├── dead_channel_create_your_broadcast/code.html        # Prompt entry form
│   ├── dead_channel_squad/code.html                        # Squad hub & member list
│   ├── dead_channel_squad_chat/code.html                   # Real-time squad chat
│   ├── dead_channel_create_group/code.html                 # Create squad wizard
│   ├── dead_channel_awards/code.html                       # Award ceremony voting UI
│   ├── dead_channel_saved/code.html                        # Saved tapes library
│   ├── dead_channel_profile/code.html                      # User profile
│   ├── dead_channel_login/code.html                        # Login + signup
│   ├── dead_channel_interactive_prototype/code.html        # Prototype/demo mode
│   │
│   ├── onboarding_1_welcome/code.html
│   ├── onboarding_2_profile_setup/code.html
│   ├── onboarding_3_interests/code.html
│   ├── onboarding_4_add_friends/code.html
│   ├── onboarding_5_start_watching/code.html
│   │
│   └── whatsapp_image_2026_11_27_at_1_08_54_am_192490.jpg/
│       └── screen.jpeg                                     # Design reference screenshot
│
└── video_generation/       # FastAPI + LangGraph directors + Streamlit frontends
    ├── .env.example        # Template env (copy to .env, excluded from git)
    ├── requirements.txt    # Python dependencies
    │
    ├── server.py           # FastAPI server + job queue + all HTTP endpoints
    ├── ai_core.py          # Lazy Groq/Veo clients, storyboard generation, JSON parser
    │
    ├── backend_news.py         # LangGraph news director + system_prompt
    ├── backend_entertainment.py
    ├── backend_movie.py
    ├── backend_sports.py
    │
    ├── frontend_news.py        # Standalone Streamlit UI (development/testing)
    ├── frontend_entertainment.py
    ├── frontend_movie.py
    ├── frontend_sports.py
    │
    ├── news_chatbot.db     # LangGraph SqliteSaver checkpoints (auto-created)
    ├── jobs.db             # Durable video job queue (auto-created)
    └── generated_videos/   # Temporary Veo output folder (auto-created, excluded from git)
```

## Key directories explained

### `/DEADCHANNEL/`

Contains the Postgres schema and seed data. Run `schema.sql` first, then `seed.sql`. Both are idempotent.

**What's inside:**
- `schema.sql` — tables, RLS policies, security-definer functions, triggers, RPCs, Realtime config
- `seed.sql` — 4 channel rows (News 24, Hollywood Tonight, Premiere Reels, Sportscenter 80) + 11 award categories per squad

### `/stitch_dead_channel_retro_tv_app/`

The frontend. Served via any static HTTP server. All 14 screens are standalone HTML files plus 5 onboarding screens.

**What's inside:**
- `shared/config.example.js` — public config template (copy to `config.js`)
- `shared/supabase-client.js` — auth state and Supabase client singleton
- `shared/api.js` — all API calls; exposes `window.DeadChannelAPI`
- `dead_channel_design_system.md` — colors, typography, spacing, voice, component patterns
- `dead_channel_tv/code.html` — the main TV screen (home)
- `dead_channel_create_your_broadcast/code.html` — broadcast creation form
- `dead_channel_squad/code.html` — squad hub
- `dead_channel_squad_chat/code.html` — real-time squad chat
- `dead_channel_awards/code.html` — award ceremony voting
- `dead_channel_saved/code.html` — saved tapes library
- `dead_channel_profile/code.html` — user profile editor
- `onboarding_*.html` — 5-screen onboarding flow

Each `.html` file is a complete standalone page with inline `<script>` tags calling `DeadChannelAPI`.

### `/video_generation/`

The Python backend. FastAPI server with a durable SQLite job queue and four LangGraph director agents.

**What's inside:**
- `server.py` — FastAPI app + CORS + JWT auth + endpoints
- `ai_core.py` — shared helpers for Groq/Veo
- `backend_{genre}.py` — LangGraph agents; each exports `system_prompt` and `chatbot`
- `frontend_{genre}.py` — standalone Streamlit UIs (not used by the web app)
- `jobs.db` — durable job queue (survives restarts)
- `generated_videos/` — temporary Veo output (cleaned after upload to Supabase Storage)

## File naming conventions

- **Frontend pages:** `{screen_name}/code.html` (Stitch export artifact naming)
- **Shared JS modules:** `snake_case.js`
- **Python modules:** `snake_case.py`
- **Config templates:** `config.example.js`, `.env.example` (copy to `config.js` and `.env`)
- **Steering docs:** `lowercase.md` in `.kiro/steering/`

## Never commit these files

Listed in `.gitignore`:
- `stitch_dead_channel_retro_tv_app/shared/config.js`
- `video_generation/.env`
- `video_generation/generated_videos/`
- `video_generation/*.db`
- Python `__pycache__`, `.venv`, `.pytest_cache`
- System files: `.DS_Store`, `Thumbs.db`
