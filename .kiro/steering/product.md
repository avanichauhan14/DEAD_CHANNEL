# Product: DEAD CHANNEL

## What it is

DEAD CHANNEL is a social AI-TV app for friend groups. Users supply a story prompt, pick a genre and vibe, and the app generates a short AI broadcast — styled as a 1980s retro CRT newscast, entertainment report, movie trailer, or sports highlight — starring their own lives and their squad. The aesthetic is deliberately warm, analog, and playful: curved CRT bezels, scanlines, phosphor glow, channel-switching static.

## Target audience

Gen-Z and millennial friend groups who want to watch personalized AI shows about themselves, share clips in a squad chat, and vote in chaotic retro award ceremonies.

## Core features

- **AI Broadcasts** — user enters a story prompt; the backend generates a multi-scene storyboard via Groq, renders it as a short MP4 via Google Veo 3.1, and streams status back to the UI.
- **Four genres** — News, Entertainment, Movie (trailer format), Sports. A "Surprise" option picks randomly.
- **Channels** — four themed AI channels (CH 01–04), each mapped to a genre and displayed on the TV screen.
- **Group TV** — a squad starts a shared broadcast session; all members watch the same channel live together via Supabase Realtime.
- **Squads** — private friend groups (up to 28-char name) with invite codes, role-based membership (owner / admin / member), and a squad chat.
- **Squad Chat** — real-time messaging inside a squad, with the ability to share broadcast clips inline.
- **Awards** — per-squad award ceremonies with AI-generated host quips, secret-ballot voting per category, and a vote tally reveal.
- **Saved Tapes** — bookmarked broadcasts organized by category (news / comedy / trailers / group).
- **Friends** — bilateral friend requests (pending → accepted / declined), required before adding someone to a squad.
- **5-screen bottom navigation** — TV · Squad · Awards · Saved · Profile.
- **Onboarding flow** — 5 screens: welcome → profile setup → interests → add friends → start watching.

## Terminology (use consistently)

| Term | Meaning |
|---|---|
| **Broadcast** | A single AI-generated video show |
| **Channel** | A themed AI stream (News 24, etc.) |
| **Squad** | A friend group |
| **Group TV** | Synchronized co-watch session inside a squad |
| **Tape** | A saved broadcast |
| **Vibe** | The tone/mood of a broadcast (e.g. "Funny", "Dramatic") |

## Tone of voice

Playful, deadpan broadcast journalism mixed with affectionate friend-group banter. Example: *"Breaking news: Aryan just ordered his third iced chai before noon."*

- Title Case for channel/feature names (`News 24`, `Group TV`)
- ALL CAPS monospace for broadcast tags (`LIVE`, `CH 01`, `BREAKING NEWS`)
- Sentence case for descriptions and subtitles
- Button labels: action-oriented and tactile (`Next Channel`, `Start Group TV`)
