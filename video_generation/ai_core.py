"""Shared AI helpers for DEAD CHANNEL directors (lazy clients, Groq JSON, Veo 3.1)."""

from __future__ import annotations

import json
import os
import re
import time
import uuid
from pathlib import Path
from typing import Any

from dotenv import load_dotenv
from google import genai
from langchain_core.messages import HumanMessage, SystemMessage
from langchain_groq import ChatGroq

BASE_DIR = Path(__file__).resolve().parent
OUTPUT_DIR = BASE_DIR / "generated_videos"
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

ENV_PATH = BASE_DIR / ".env"
if ENV_PATH.is_file():
    load_dotenv(dotenv_path=ENV_PATH, override=True)


DEFAULT_GROQ_MODEL = "openai/gpt-oss-20b"
DEFAULT_VEO_MODEL = "veo-3.1-lite-generate-001"

_PLACEHOLDER_PREFIXES = ("your-", "replace-", "changeme")


def _is_placeholder(value: str) -> bool:
    """Return True when an env value is blank or still holds a template placeholder."""
    cleaned = value.strip()
    if not cleaned:
        return True
    lower = cleaned.lower()
    if any(lower.startswith(prefix) for prefix in _PLACEHOLDER_PREFIXES):
        return True
    if "your-project-ref" in lower or "your-supabase-" in lower:
        return True
    return cleaned.startswith("<") and cleaned.endswith(">")


def get_configured_env(name: str) -> str | None:
    """Return a non-placeholder environment variable value, or None if unconfigured."""
    raw = os.getenv(name, "")
    return None if _is_placeholder(raw) else raw.strip()


def is_env_configured(name: str) -> bool:
    """Return True when an environment variable is set to a non-placeholder value."""
    return get_configured_env(name) is not None


def get_groq_model() -> str:
    """Return the configured Groq model ID or the default."""
    return get_configured_env("GROQ_MODEL") or DEFAULT_GROQ_MODEL


def get_veo_model() -> str:
    """Return the configured Google Veo model ID or the default."""
    return get_configured_env("VEO_MODEL") or DEFAULT_VEO_MODEL


def get_groq_llm(temperature: float = 0.0) -> ChatGroq:
    """Lazily construct the Groq chat model so imports never fail when .env is absent."""
    api_key = get_configured_env("GROQ_API_KEY")
    if not api_key:
        raise RuntimeError("GROQ_API_KEY is not configured in video_generation/.env")
    return ChatGroq(
        model=get_groq_model(),
        temperature=temperature,
        api_key=api_key,
    )


def get_veo_client() -> genai.Client:
    """Lazily construct the Google GenAI client for Veo 3.1 video generation."""
    api_key = get_configured_env("GEMINI_API_KEY")
    if not api_key:
        raise RuntimeError("GEMINI_API_KEY is not configured in video_generation/.env")
    return genai.Client(api_key=api_key)


def generate_veo_clip(
    video_prompt: str,
    job_id: str | None = None,
    duration_seconds: int = 4,
    aspect_ratio: str = "16:9",
    poll_interval_sec: float = 5.0,
    timeout_sec: float = 300.0,
) -> Path:
    """Generate a single MP4 clip via Veo 3.1, polling until completion, into a job-scoped folder."""
    client = get_veo_client()
    safe_job = re.sub(r"[^a-zA-Z0-9_-]", "", job_id or uuid.uuid4().hex[:12]) or uuid.uuid4().hex[:12]
    job_dir = OUTPUT_DIR / safe_job
    job_dir.mkdir(parents=True, exist_ok=True)

    existing = list(job_dir.glob("scene_*.mp4"))
    scene_num = len(existing) + 1
    output_path = job_dir / f"scene_{scene_num}.mp4"

    safe_aspect = aspect_ratio if aspect_ratio in ("16:9", "9:16") else "16:9"
    safe_duration = max(4, min(8, int(duration_seconds or 4)))

    operation = client.models.generate_videos(
        model=get_veo_model(),
        prompt=video_prompt,
        config=genai.types.GenerateVideosConfig(
            duration_seconds=safe_duration,
            number_of_videos=1,
            aspect_ratio=safe_aspect,
            resolution="720p",
        ),
    )

    deadline = time.monotonic() + timeout_sec
    while not operation.done:
        if time.monotonic() >= deadline:
            raise TimeoutError("Veo video generation timed out.")
        time.sleep(poll_interval_sec)
        operation = client.operations.get(operation)

    if getattr(operation, "error", None):
        raise RuntimeError(f"Veo operation failed: {operation.error}")

    response = getattr(operation, "response", None)
    videos = getattr(response, "generated_videos", None) if response else None
    if not videos:
        raise RuntimeError("Veo completed without returning generated_videos.")

    video_ref = videos[0].video
    video_bytes = client.files.download(file=video_ref)
    if not video_bytes:
        raise RuntimeError("Downloaded video payload from Veo was empty.")

    with open(output_path, "wb") as f:
        f.write(video_bytes)

    return output_path


def parse_json_response(raw_text: str) -> dict[str, Any]:
    """Extract a JSON object from an LLM response, stripping optional markdown fences."""
    text = (raw_text or "").strip()
    fence_match = re.search(r"```(?:json)?\s*([\s\S]*?)```", text)
    if fence_match:
        text = fence_match.group(1).strip()

    try:
        parsed = json.loads(text)
        if isinstance(parsed, dict):
            return parsed
    except json.JSONDecodeError:
        pass

    brace_match = re.search(r"\{[\s\S]*\}", text)
    if brace_match:
        parsed = json.loads(brace_match.group(0))
        if isinstance(parsed, dict):
            return parsed

    raise ValueError("Director LLM response did not contain valid JSON.")


def generate_storyboard(
    system_prompt: str,
    story: str,
    vibe: str = "Funny",
    extra_details: str | None = None,
) -> dict[str, Any]:
    """Run a director persona via Groq to produce a structured JSON storyboard."""
    llm = get_groq_llm(temperature=0.2)
    user_parts = [
        f"Story: {story.strip()}",
        f"Requested Vibe/Tone: {vibe.strip() or 'Funny'}",
    ]
    if extra_details and extra_details.strip():
        user_parts.append(f"Extra Details / Characters: {extra_details.strip()}")
    user_parts.append("Respond ONLY with the valid JSON storyboard object. Do not call any tools.")

    response = llm.invoke(
        [
            SystemMessage(content=system_prompt),
            HumanMessage(content="\n".join(user_parts)),
        ]
    )
    content = response.content if isinstance(response.content, str) else str(response.content)
    return parse_json_response(content)
