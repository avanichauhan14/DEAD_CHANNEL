"""FastAPI integration server for DEAD CHANNEL AI video broadcasts."""

from __future__ import annotations

import os
import random
import shutil
import sqlite3
import threading
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Literal

from dotenv import load_dotenv
from fastapi import FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from langchain_core.messages import HumanMessage, SystemMessage
from pydantic import BaseModel, Field
from supabase import Client, create_client

import ai_core
from backend_entertainment import system_prompt as ENTERTAINMENT_PROMPT
from backend_movie import system_prompt as MOVIE_PROMPT
from backend_news import system_prompt as NEWS_PROMPT
from backend_sports import system_prompt as SPORTS_PROMPT

BASE_DIR = Path(__file__).resolve().parent
ENV_PATH = BASE_DIR / ".env"
if ENV_PATH.is_file():
    load_dotenv(dotenv_path=ENV_PATH, override=True)

JOBS_DB_PATH = BASE_DIR / "jobs.db"

DIRECTORS: dict[str, str] = {
    "news": NEWS_PROMPT,
    "entertainment": ENTERTAINMENT_PROMPT,
    "movie": MOVIE_PROMPT,
    "sports": SPORTS_PROMPT,
}

GENRE_TAGS: dict[str, str] = {
    "news": "BREAKING NEWS",
    "entertainment": "SPECIAL REPORT",
    "movie": "OFFICIAL TRAILER",
    "sports": "LIVE MATCH",
}


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def _parse_cors_origins() -> list[str]:
    raw = os.getenv(
        "FRONTEND_ORIGIN",
        "http://127.0.0.1:5500,http://localhost:5500,http://127.0.0.1:3000,http://localhost:3000",
    )
    origins: list[str] = []
    for origin in raw.split(","):
        cleaned = origin.strip().rstrip("/")
        if not cleaned:
            continue
        if cleaned not in origins:
            origins.append(cleaned)
        if cleaned.startswith("http://127.0.0.1:"):
            alias = cleaned.replace("http://127.0.0.1:", "http://localhost:", 1)
            if alias not in origins:
                origins.append(alias)
        elif cleaned.startswith("http://localhost:"):
            alias = cleaned.replace("http://localhost:", "http://127.0.0.1:", 1)
            if alias not in origins:
                origins.append(alias)
    return origins


def get_auth_supabase() -> Client:
    url = ai_core.get_configured_env("SUPABASE_URL")
    anon = ai_core.get_configured_env("SUPABASE_ANON_KEY")
    if not url or not anon:
        raise HTTPException(status_code=503, detail="Supabase auth is not configured on the AI server.")
    return create_client(url, anon)


def get_service_supabase() -> Client:
    url = ai_core.get_configured_env("SUPABASE_URL")
    service_key = ai_core.get_configured_env("SUPABASE_SERVICE_ROLE_KEY")
    if not url or not service_key:
        raise HTTPException(status_code=503, detail="Supabase service role is not configured on the AI server.")
    return create_client(url, service_key)


def _extract_bearer_token(authorization: str | None) -> str:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(status_code=401, detail="Missing or invalid Authorization Bearer token.")
    token = authorization.split(" ", 1)[1].strip()
    if not token:
        raise HTTPException(status_code=401, detail="Empty Bearer token.")
    return token


def require_user_id(authorization: str | None) -> str:
    token = _extract_bearer_token(authorization)
    try:
        auth_client = get_auth_supabase()
        res = auth_client.auth.get_user(token)
        user = getattr(res, "user", None)
        if not user or not getattr(user, "id", None):
            raise HTTPException(status_code=401, detail="Invalid or expired Supabase session.")
        return str(user.id)
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=401, detail=f"Authentication failed: {exc}") from exc


# ---------------- Durable SQLite Job Queue ----------------
_db_lock = threading.Lock()
_wake_event = threading.Event()
_stop_event = threading.Event()
_worker_thread: threading.Thread | None = None


def _connect_jobs_db() -> sqlite3.Connection:
    conn = sqlite3.connect(str(JOBS_DB_PATH), check_same_thread=False)
    conn.row_factory = sqlite3.Row
    return conn


def init_jobs_db() -> None:
    with _db_lock:
        conn = _connect_jobs_db()
        try:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS video_jobs (
                    broadcast_id TEXT PRIMARY KEY,
                    user_id TEXT NOT NULL,
                    visual_prompt TEXT NOT NULL,
                    duration_sec INTEGER NOT NULL DEFAULT 4,
                    aspect_ratio TEXT NOT NULL DEFAULT '16:9',
                    status TEXT NOT NULL DEFAULT 'queued',
                    attempts INTEGER NOT NULL DEFAULT 0,
                    max_attempts INTEGER NOT NULL DEFAULT 3,
                    last_error TEXT,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                )
                """
            )
            conn.commit()
        finally:
            conn.close()


def recover_interrupted_jobs() -> int:
    """Reset jobs left in 'processing' after a crash/restart back to 'queued'."""
    now = _utc_now_iso()
    with _db_lock:
        conn = _connect_jobs_db()
        try:
            cur = conn.execute(
                """
                UPDATE video_jobs
                SET status = 'queued', updated_at = ?
                WHERE status = 'processing'
                """,
                (now,),
            )
            conn.commit()
            return cur.rowcount
        finally:
            conn.close()


def enqueue_video_job(
    broadcast_id: str,
    user_id: str,
    visual_prompt: str,
    duration_sec: int = 4,
    aspect_ratio: str = "16:9",
) -> dict[str, Any]:
    now = _utc_now_iso()
    with _db_lock:
        conn = _connect_jobs_db()
        try:
            conn.execute(
                """
                INSERT INTO video_jobs (
                    broadcast_id, user_id, visual_prompt, duration_sec, aspect_ratio,
                    status, attempts, max_attempts, last_error, created_at, updated_at
                )
                VALUES (?, ?, ?, ?, ?, 'queued', 0, 3, NULL, ?, ?)
                ON CONFLICT(broadcast_id) DO UPDATE SET
                    visual_prompt = excluded.visual_prompt,
                    duration_sec = excluded.duration_sec,
                    aspect_ratio = excluded.aspect_ratio,
                    status = 'queued',
                    last_error = NULL,
                    updated_at = excluded.updated_at
                """,
                (broadcast_id, user_id, visual_prompt, duration_sec, aspect_ratio, now, now),
            )
            conn.commit()
            row = conn.execute(
                "SELECT * FROM video_jobs WHERE broadcast_id = ?", (broadcast_id,)
            ).fetchone()
            result = dict(row) if row else {}
        finally:
            conn.close()
    _wake_event.set()
    return result


def get_job_row(broadcast_id: str) -> dict[str, Any] | None:
    with _db_lock:
        conn = _connect_jobs_db()
        try:
            row = conn.execute(
                "SELECT * FROM video_jobs WHERE broadcast_id = ?", (broadcast_id,)
            ).fetchone()
            return dict(row) if row else None
        finally:
            conn.close()


def _claim_next_job() -> dict[str, Any] | None:
    now = _utc_now_iso()
    with _db_lock:
        conn = _connect_jobs_db()
        try:
            row = conn.execute(
                """
                SELECT * FROM video_jobs
                WHERE status = 'queued'
                ORDER BY created_at ASC
                LIMIT 1
                """
            ).fetchone()
            if not row:
                return None
            conn.execute(
                """
                UPDATE video_jobs
                SET status = 'processing', attempts = attempts + 1, updated_at = ?
                WHERE broadcast_id = ?
                """,
                (now, row["broadcast_id"]),
            )
            conn.commit()
            updated = conn.execute(
                "SELECT * FROM video_jobs WHERE broadcast_id = ?", (row["broadcast_id"],)
            ).fetchone()
            return dict(updated) if updated else None
        finally:
            conn.close()


def _cleanup_temp_video(mp4_path: Path) -> None:
    """Remove temporary local MP4 and its job-scoped folder after successful Storage upload."""
    try:
        mp4_path.unlink(missing_ok=True)
        parent = mp4_path.parent
        if parent != ai_core.OUTPUT_DIR and parent.is_dir():
            shutil.rmtree(parent, ignore_errors=True)
    except OSError:
        pass


def _finish_job(broadcast_id: str, status: str, last_error: str | None = None) -> None:
    now = _utc_now_iso()
    with _db_lock:
        conn = _connect_jobs_db()
        try:
            conn.execute(
                """
                UPDATE video_jobs
                SET status = ?, last_error = ?, updated_at = ?
                WHERE broadcast_id = ?
                """,
                (status, last_error, now, broadcast_id),
            )
            conn.commit()
        finally:
            conn.close()


def process_single_job(job: dict[str, Any]) -> None:
    broadcast_id = job["broadcast_id"]
    user_id = job["user_id"]
    svc = get_service_supabase()
    try:
        mp4_path = ai_core.generate_veo_clip(
            video_prompt=job["visual_prompt"],
            job_id=broadcast_id,
            duration_seconds=int(job.get("duration_sec") or 4),
            aspect_ratio=str(job.get("aspect_ratio") or "16:9"),
        )
        storage_path = f"{user_id}/{broadcast_id}.mp4"
        with open(mp4_path, "rb") as f:
            mp4_bytes = f.read()

        svc.storage.from_("broadcasts").upload(
            path=storage_path,
            file=mp4_bytes,
            file_options={"content-type": "video/mp4", "upsert": "true"},
        )
        svc.table("broadcasts").update(
            {
                "video_path": storage_path,
                "duration_sec": int(job.get("duration_sec") or 4),
                "status": "ready",
                "error_message": None,
            }
        ).eq("id", broadcast_id).execute()
        _finish_job(broadcast_id, "completed", None)
        _cleanup_temp_video(mp4_path)
    except Exception as exc:
        err_msg = str(exc)[:500]
        try:
            svc.table("broadcasts").update(
                {
                    "status": "script_ready",
                    "error_message": err_msg,
                }
            ).eq("id", broadcast_id).execute()
        except Exception:
            pass
        _finish_job(broadcast_id, "failed", err_msg)


def _worker_loop() -> None:
    while not _stop_event.is_set():
        job = _claim_next_job()
        if job is not None:
            process_single_job(job)
            continue
        _wake_event.wait(timeout=2.0)
        _wake_event.clear()


@asynccontextmanager
async def lifespan(_: FastAPI):
    global _worker_thread
    init_jobs_db()
    recover_interrupted_jobs()
    _stop_event.clear()
    _worker_thread = threading.Thread(target=_worker_loop, name="veo-job-worker", daemon=True)
    _worker_thread.start()
    try:
        yield
    finally:
        _stop_event.set()
        _wake_event.set()
        if _worker_thread and _worker_thread.is_alive():
            _worker_thread.join(timeout=3.0)


app = FastAPI(title="DEAD CHANNEL AI Broadcast Server", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=_parse_cors_origins(),
    allow_credentials=False,
    allow_methods=["GET", "POST", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type"],
)


# ---------------- Pydantic Schemas ----------------
class GenerateBroadcastRequest(BaseModel):
    genre: Literal["news", "entertainment", "movie", "sports", "surprise"] = "news"
    story_prompt: str = Field(..., min_length=5, max_length=2000)
    vibe: str = Field(default="Funny", max_length=40)
    extra_details: str | None = Field(default=None, max_length=500)
    squad_id: str | None = None
    visibility: Literal["public", "squad", "private"] = "public"


def _extract_headline(script_json: dict[str, Any], story_prompt: str) -> str:
    scenes = script_json.get("scenes") or []
    first = scenes[0] if scenes and isinstance(scenes[0], dict) else {}
    on_screen = first.get("on_screen_text")
    if isinstance(on_screen, dict) and on_screen.get("headline"):
        return str(on_screen["headline"])[:140]
    if first.get("voiceover"):
        return str(first["voiceover"])[:140]
    dialogue = first.get("dialogue")
    if isinstance(dialogue, list) and dialogue and isinstance(dialogue[0], dict) and dialogue[0].get("line"):
        return str(dialogue[0]["line"])[:140]
    if script_json.get("title"):
        return str(script_json["title"])[:140]
    return story_prompt.strip()[:140]


def _extract_visual_prompt(script_json: dict[str, Any], genre: str, story_prompt: str) -> tuple[str, int, str]:
    scenes = script_json.get("scenes") or []
    first = scenes[0] if scenes and isinstance(scenes[0], dict) else {}
    visual = str(first.get("visual_prompt") or f"1980s retro {genre} TV broadcast: {story_prompt.strip()}")
    raw_dur = first.get("duration_sec") or 4
    try:
        dur = max(4, min(8, int(raw_dur)))
    except (TypeError, ValueError):
        dur = 4
    aspect = str(script_json.get("aspect_ratio") or "16:9")
    if aspect not in ("16:9", "9:16"):
        aspect = "16:9"
    return visual, dur, aspect


def _is_squad_member_srv(svc: Client, squad_id: str, user_id: str) -> bool:
    res = (
        svc.table("squad_members")
        .select("user_id")
        .eq("squad_id", squad_id)
        .eq("user_id", user_id)
        .limit(1)
        .execute()
    )
    return bool(res.data)


# ---------------- Endpoints ----------------
@app.get("/health")
def health_check() -> dict[str, Any]:
    return {
        "ok": True,
        "worker_running": bool(_worker_thread and _worker_thread.is_alive()),
        "env_configured": {
            "supabase": bool(
                ai_core.is_env_configured("SUPABASE_URL")
                and ai_core.is_env_configured("SUPABASE_ANON_KEY")
                and ai_core.is_env_configured("SUPABASE_SERVICE_ROLE_KEY")
            ),
            "groq": ai_core.is_env_configured("GROQ_API_KEY"),
            "gemini": ai_core.is_env_configured("GEMINI_API_KEY"),
        },
        "models": {
            "groq": ai_core.get_groq_model(),
            "veo": ai_core.get_veo_model(),
        },
    }


@app.post("/api/broadcasts/generate", status_code=202)
def generate_broadcast(
    payload: GenerateBroadcastRequest,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    user_id = require_user_id(authorization)
    if not ai_core.is_env_configured("GROQ_API_KEY"):
        raise HTTPException(status_code=503, detail="Groq AI is not configured on the AI server.")
    svc = get_service_supabase()

    if payload.squad_id and not _is_squad_member_srv(svc, payload.squad_id, user_id):
        raise HTTPException(status_code=403, detail="You are not a member of this squad.")

    resolved_genre = (
        random.choice(["news", "entertainment", "movie", "sports"])
        if payload.genre == "surprise"
        else payload.genre
    )
    director_prompt = DIRECTORS[resolved_genre]

    ch_res = (
        svc.table("channels")
        .select("id, title")
        .eq("genre", resolved_genre)
        .order("sort_order")
        .limit(1)
        .execute()
    )
    channel_row = ch_res.data[0] if ch_res.data else None
    channel_id = channel_row["id"] if channel_row else None

    initial_title = (channel_row["title"] if channel_row else None) or resolved_genre.title()
    tag = GENRE_TAGS.get(resolved_genre, "AI BROADCAST")

    ins = (
        svc.table("broadcasts")
        .insert(
            {
                "creator_id": user_id,
                "channel_id": channel_id,
                "squad_id": payload.squad_id,
                "genre": resolved_genre,
                "vibe": payload.vibe.strip() or "Funny",
                "story_prompt": payload.story_prompt.strip(),
                "extra_details": payload.extra_details.strip() if payload.extra_details else None,
                "title": initial_title,
                "tag": tag,
                "headline": payload.story_prompt.strip()[:140],
                "status": "scripting",
                "visibility": payload.visibility,
            }
        )
        .execute()
    )
    if not ins.data:
        raise HTTPException(status_code=500, detail="Failed to create broadcast record.")
    broadcast_id = ins.data[0]["id"]

    try:
        script_json = ai_core.generate_storyboard(
            system_prompt=director_prompt,
            story=payload.story_prompt,
            vibe=payload.vibe,
            extra_details=payload.extra_details,
        )
    except Exception as exc:
        svc.table("broadcasts").update(
            {"status": "failed", "error_message": str(exc)[:500]}
        ).eq("id", broadcast_id).execute()
        raise HTTPException(status_code=502, detail=f"Storyboard generation failed: {exc}") from exc

    if script_json.get("error"):
        err_reason = str(script_json["error"])[:500]
        svc.table("broadcasts").update(
            {"status": "failed", "error_message": err_reason}
        ).eq("id", broadcast_id).execute()
        raise HTTPException(status_code=400, detail=err_reason)

    title = str(script_json.get("title") or initial_title)[:120]
    headline = _extract_headline(script_json, payload.story_prompt)
    visual_prompt, duration_sec, aspect_ratio = _extract_visual_prompt(
        script_json, resolved_genre, payload.story_prompt
    )

    svc.table("broadcasts").update(
        {
            "title": title,
            "headline": headline,
            "script_json": script_json,
            "duration_sec": duration_sec,
            "status": "rendering",
            "error_message": None,
        }
    ).eq("id", broadcast_id).execute()

    enqueue_video_job(
        broadcast_id=broadcast_id,
        user_id=user_id,
        visual_prompt=visual_prompt,
        duration_sec=duration_sec,
        aspect_ratio=aspect_ratio,
    )

    return {
        "id": broadcast_id,
        "status": "rendering",
        "genre": resolved_genre,
        "title": title,
        "tag": tag,
        "headline": headline,
        "script_json": script_json,
    }


@app.get("/api/broadcasts/{broadcast_id}")
def get_broadcast_status(
    broadcast_id: str,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    user_id = require_user_id(authorization)
    svc = get_service_supabase()

    res = svc.table("broadcasts").select("*").eq("id", broadcast_id).limit(1).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Broadcast not found.")
    row = res.data[0]

    allowed = (
        row.get("visibility") == "public"
        or row.get("creator_id") == user_id
        or (row.get("squad_id") and _is_squad_member_srv(svc, row["squad_id"], user_id))
    )
    if not allowed:
        raise HTTPException(status_code=403, detail="Not authorized to view this broadcast.")

    job = get_job_row(broadcast_id)
    return {
        "id": row["id"],
        "status": row["status"],
        "video_path": row.get("video_path"),
        "error_message": row.get("error_message"),
        "title": row.get("title"),
        "tag": row.get("tag"),
        "headline": row.get("headline"),
        "script_json": row.get("script_json"),
        "attempts": job["attempts"] if job else 0,
    }


@app.post("/api/broadcasts/{broadcast_id}/retry", status_code=202)
def retry_broadcast_video(
    broadcast_id: str,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    user_id = require_user_id(authorization)
    if not ai_core.is_env_configured("GEMINI_API_KEY"):
        raise HTTPException(status_code=503, detail="Google Veo (GEMINI_API_KEY) is not configured on the AI server.")
    svc = get_service_supabase()

    res = svc.table("broadcasts").select("*").eq("id", broadcast_id).limit(1).execute()
    if not res.data:
        raise HTTPException(status_code=404, detail="Broadcast not found.")
    row = res.data[0]

    if row.get("creator_id") != user_id:
        raise HTTPException(status_code=403, detail="Only the broadcast creator can retry rendering.")
    if row.get("status") not in ("script_ready", "failed"):
        raise HTTPException(status_code=409, detail=f"Broadcast cannot be retried in status '{row.get('status')}'.")

    script_json = row.get("script_json") or {}
    if not isinstance(script_json, dict) or not script_json.get("scenes"):
        raise HTTPException(status_code=400, detail="No generated storyboard script found to retry.")

    visual_prompt, duration_sec, aspect_ratio = _extract_visual_prompt(
        script_json, row.get("genre") or "news", row.get("story_prompt") or ""
    )

    svc.table("broadcasts").update({"status": "rendering", "error_message": None}).eq("id", broadcast_id).execute()
    job = enqueue_video_job(
        broadcast_id=broadcast_id,
        user_id=user_id,
        visual_prompt=visual_prompt,
        duration_sec=duration_sec,
        aspect_ratio=aspect_ratio,
    )

    return {
        "id": broadcast_id,
        "status": "rendering",
        "attempts": job.get("attempts", 0),
    }


class GenerateQuipsRequest(BaseModel):
    ceremony_id: str = Field(..., min_length=1)


@app.post("/api/awards/generate-quips")
def generate_award_quips(
    payload: GenerateQuipsRequest,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    user_id = require_user_id(authorization)
    if not ai_core.is_env_configured("GROQ_API_KEY"):
        raise HTTPException(status_code=503, detail="Groq AI is not configured on the AI server.")

    svc = get_service_supabase()
    cer_res = (
        svc.table("award_ceremonies")
        .select("id, squad_id, title")
        .eq("id", payload.ceremony_id)
        .limit(1)
        .execute()
    )
    if not cer_res.data:
        raise HTTPException(status_code=404, detail="Award ceremony not found.")
    ceremony = cer_res.data[0]

    if not _is_squad_member_srv(svc, ceremony["squad_id"], user_id):
        raise HTTPException(status_code=403, detail="Only squad members can generate award quips.")

    cat_res = (
        svc.table("award_categories")
        .select("id, slug, title, quip, sort_order")
        .eq("ceremony_id", payload.ceremony_id)
        .order("sort_order")
        .execute()
    )
    categories = cat_res.data or []
    if not categories:
        raise HTTPException(status_code=404, detail="No award categories found for this ceremony.")

    cat_ids = [c["id"] for c in categories]
    nom_res = (
        svc.table("award_nominees")
        .select("category_id, display_name, reason")
        .in_("category_id", cat_ids)
        .execute()
    )
    nominees_by_cat: dict[str, list[str]] = {}
    for nom in nom_res.data or []:
        cid = nom.get("category_id")
        if cid:
            nominees_by_cat.setdefault(cid, []).append(
                f"{nom.get('display_name', 'Friend')} ({nom.get('reason', '')})"
            )

    cat_lines = [
        f"- id={c['id']} | title={c['title']} | nominees={', '.join(nominees_by_cat.get(c['id'], [])) or 'Squad'}"
        for c in categories
    ]
    llm = ai_core.get_groq_llm(temperature=0.6)
    prompt_body = (
        f"Ceremony: {ceremony.get('title', 'Squad Awards')}\n"
        "Categories:\n"
        + "\n".join(cat_lines)
        + '\nRespond ONLY with JSON: {"quips": [{"id": "<category_id>", "quip": "<short quoted host roast <= 110 chars>"}]}'
    )
    try:
        resp = llm.invoke(
            [
                SystemMessage(
                    content="You are the DEAD CHANNEL retro late-night awards host. Write one punchy, affectionate, PG-13 roast quip in quotes per category."
                ),
                HumanMessage(content=prompt_body),
            ]
        )
        raw = resp.content if isinstance(resp.content, str) else str(resp.content)
        parsed = ai_core.parse_json_response(raw)
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"Failed to generate award quips: {exc}") from exc

    quip_map: dict[str, str] = {}
    for item in parsed.get("quips") or []:
        if isinstance(item, dict) and item.get("id") and item.get("quip"):
            q = str(item["quip"]).strip()[:120]
            if q:
                quip_map[str(item["id"])] = q

    updated: list[dict[str, Any]] = []
    for cat in categories:
        new_quip = quip_map.get(cat["id"])
        if new_quip:
            svc.table("award_categories").update({"quip": new_quip}).eq("id", cat["id"]).eq(
                "ceremony_id", payload.ceremony_id
            ).execute()
            cat["quip"] = new_quip
        updated.append({"id": cat["id"], "title": cat["title"], "quip": cat["quip"]})

    return {"ceremony_id": payload.ceremony_id, "categories": updated}
