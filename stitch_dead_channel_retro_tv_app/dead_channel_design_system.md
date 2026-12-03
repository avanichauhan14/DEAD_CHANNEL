---
name: "DEAD CHANNEL Design System"
description: "1980s retro CRT television meets modern dark-mode streaming UI with warm amber, burnt orange, vintage gold, and subtle neon green accents."
---

## Overview

DEAD CHANNEL is a mobile-first social entertainment experience that reinvents the tactile magic of 1980s CRT television for AI-generated personalized broadcasts, group watch parties, and hilarious squad award ceremonies. The visual identity balances warm analog nostalgia—curved CRT wood-and-chrome bezels, subtle scanlines, phosphor glow, and mechanical channel-switching—with crisp, high-contrast modern streaming cards and touch-friendly controls.

Target audience: Gen-Z and millennial friend groups who want to laugh at personalized AI shows about their own lives, share clips in squad chats, and vote in chaotic retro award ceremonies.

## Colors

The palette is anchored in deep charcoal and warm obsidian surfaces (never pure `#000000` for UI surfaces, preventing text halation) illuminated by a signature **Burnt Amber** primary, **Vintage Gold** secondary highlights, and **Phosphor Neon Green** accents reserved for live online presence and Group TV indicators.

- **Primary (Warm Amber / Burnt Orange):** Drives the signature `Next Channel` button, active bottom navigation glow, and primary calls to action.
- **Secondary (Vintage Gold):** Highlights awards, trophies, Movie Trailers, and nostalgic broadcast metadata.
- **Tertiary (Phosphor Neon Green):** Signals active online friends, Group TV cards, and live signal status.
- **Live Red:** Reserved strictly for `LIVE` broadcast badges and `BREAKING NEWS` tickers.

```yaml
colors:
  amber-glow: "#F58216"
  vintage-gold: "#D9A441"
  neon-green: "#45DFA4"
  live-red: "#BA1A1A"
  on-live-red: "#FFFFFF"
  light:
    primary: "#944A00"
    on-primary: "#FFFFFF"
    primary-container: "#F58216"
    on-primary-container: "#301400"
    secondary: "#7D5700"
    on-secondary: "#FFFFFF"
    secondary-container: "#FFC55F"
    on-secondary-container: "#271900"
    tertiary: "#006C4B"
    on-tertiary: "#FFFFFF"
    tertiary-container: "#00B781"
    on-tertiary-container: "#002114"
    error: "#BA1A1A"
    on-error: "#FFFFFF"
    error-container: "#FFDAD6"
    on-error-container: "#410002"
    background: "#FFF8F5"
    on-background: "#1E1B19"
    surface: "#FFF8F5"
    surface-dim: "#E0D8D5"
    surface-bright: "#FFF8F5"
    surface-container-lowest: "#FFFFFF"
    surface-container-low: "#FAF2EE"
    surface-container: "#F4ECE8"
    surface-container-high: "#EFE7E3"
    surface-container-highest: "#E9E1DD"
    on-surface: "#1E1B19"
    surface-variant: "#FADDCB"
    on-surface-variant: "#564336"
    outline: "#8A7263"
    outline-variant: "#DDC1B0"
    inverse-surface: "#33302D"
    inverse-on-surface: "#F7EFEB"
    inverse-primary: "#FFB784"
  dark:
    primary: "#F58216"
    on-primary: "#2B1100"
    primary-container: "#944A00"
    on-primary-container: "#FFDCC6"
    secondary: "#F5BD58"
    on-secondary: "#271900"
    secondary-container: "#5F4100"
    on-secondary-container: "#FFDEAA"
    tertiary: "#45DFA4"
    on-tertiary: "#002114"
    tertiary-container: "#005137"
    on-tertiary-container: "#BEFFDC"
    error: "#FFB4AB"
    on-error: "#690005"
    error-container: "#93000A"
    on-error-container: "#FFDAD6"
    background: "#12100E"
    on-background: "#E9E1DD"
    surface: "#161311"
    surface-dim: "#100E0C"
    surface-bright: "#383432"
    surface-container-lowest: "#100E0C"
    surface-container-low: "#1E1B19"
    surface-container: "#221F1D"
    surface-container-high: "#2D2927"
    surface-container-highest: "#383432"
    on-surface: "#F5EFEA"
    surface-variant: "#564336"
    on-surface-variant: "#DDC1B0"
    outline: "#A58C7C"
    outline-variant: "#3E2D21"
    inverse-surface: "#E9E1DD"
    inverse-on-surface: "#1E1B19"
    inverse-primary: "#944A00"
```

## Typography

DEAD CHANNEL pairs **Space Grotesk** for bold, retro-futuristic broadcast headlines with **Ubuntu** for warm, legible mobile body copy and **Space Mono** for channel numbers (`CH 01`), timestamps, `LIVE` badges, and broadcast tickers.

```yaml
typography:
  display-lg:
    fontFamily: "Space Grotesk"
    fontSize: 40px
    fontWeight: 700
    lineHeight: 44px
    letterSpacing: -0.5px
  display-lg-mobile:
    fontFamily: "Space Grotesk"
    fontSize: 28px
    fontWeight: 700
    lineHeight: 32px
    letterSpacing: -0.25px
  headline-lg:
    fontFamily: "Space Grotesk"
    fontSize: 34px
    fontWeight: 700
    lineHeight: 40px
    letterSpacing: -0.25px
  headline-lg-mobile:
    fontFamily: "Space Grotesk"
    fontSize: 22px
    fontWeight: 700
    lineHeight: 28px
    letterSpacing: -0.15px
  headline-md:
    fontFamily: "Space Grotesk"
    fontSize: 20px
    fontWeight: 700
    lineHeight: 26px
    letterSpacing: 0px
  title-md:
    fontFamily: "Space Grotesk"
    fontSize: 16px
    fontWeight: 600
    lineHeight: 22px
    letterSpacing: 0px
  body-md:
    fontFamily: "Ubuntu"
    fontSize: 14px
    fontWeight: 400
    lineHeight: 20px
    letterSpacing: 0px
  body-sm:
    fontFamily: "Ubuntu"
    fontSize: 12px
    fontWeight: 400
    lineHeight: 16px
    letterSpacing: 0.1px
  label-lg:
    fontFamily: "Space Grotesk"
    fontSize: 15px
    fontWeight: 700
    lineHeight: 20px
    letterSpacing: 0.1px
  label-md:
    fontFamily: "Space Mono"
    fontSize: 12px
    fontWeight: 700
    lineHeight: 16px
    letterSpacing: 0.5px
  label-sm:
    fontFamily: "Space Mono"
    fontSize: 12px
    fontWeight: 400
    lineHeight: 16px
    letterSpacing: 0.4px
```

## Layout & Spacing

Designed for portrait mobile viewports (`390px` base width) with a single-column vertical flow, a sticky top brand header, and a persistent 5-tab bottom navigation bar (`TV`, `Squad`, `Awards`, `Saved`, `Profile`). Spacing follows a strict `4px` / `8px` grid so the CRT television centerpiece has generous breathing room without feeling cramped.

```yaml
spacing:
  gutter-xs: 4px
  gutter-sm: 8px
  gutter-md: 12px
  gutter-lg: 16px
  gutter-xl: 24px
  section: 24px
  page-margin: 16px
```

## Elevation & Depth

Depth is achieved through **tonal surface layering** (`surface` → `surface-container-low` → `surface-container` → `surface-container-high`), **subtle glowing hairline borders** (warm amber for primary controls and Movie Trailers, phosphor neon green for Group TV), and **tactile CRT bevels** around the television frame. Avoid heavy drop shadows on dark surfaces; use tight amber or green edge glows (`0 0 18px rgba(245, 130, 22, 0.35)`) sparingly on the active tab and primary `Next Channel` button.

## Shapes

Cards and tactile remote buttons use crisp, slightly rounded hardware corners (`12px`–`16px`), while channel badges and pill controls use `9999px` or `8px` depending on whether they represent status tags or physical remote keys.

```yaml
rounded:
  sm: 6px
  DEFAULT: 10px
  md: 12px
  lg: 16px
  xl: 20px
  full: 9999px
```

## Motion & Micro-interaction

Interactions feel mechanical and immediate, like pressing physical buttons on an 80s television remote. Switching channels triggers a brief `180ms` analog static/scanline flash inside the CRT screen without shifting layout geometry.

```yaml
motion:
  state-change:
    duration: 120ms
    delay: 0ms
    timingFunction: ease-out
  channel-glitch:
    duration: 180ms
    delay: 0ms
    timingFunction: steps(4, end)
  surface-enter:
    duration: 240ms
    delay: 0ms
    timingFunction: cubic-bezier(0.2, 0, 0, 1)
  surface-exit:
    duration: 160ms
    delay: 0ms
    timingFunction: cubic-bezier(0.3, 0, 1, 1)
```

## Voice & Content Strategy

- **Tone of voice:** Playful, deadpan broadcast journalism mixed with affectionate friend-group banter. Example: *"Breaking news: Aryan just ordered his third iced chai before noon."*
- **Capitalisation:** Title Case for channel names and feature cards (`News 24`, `Group TV`, `Movie Trailers`); ALL CAPS monospace for broadcast tags (`LIVE`, `CH 01`, `BREAKING NEWS`); sentence case for descriptions and subtitles.
- **Terminology:** Always use `Squad` (for the friend/group hub), `Broadcast` (for AI shows), `Channel` (for themed AI streams).
- **Button labels:** Action-oriented and tactile (`Next Channel`, `Previous Channel`, `Start Group TV`, `Share Results`).

## Components

Component implementations live as individual HTML sticker sheet files in
`components/`. Each file contains the canonical, styled HTML components with
`<!-- COMPONENT: name -->` comment markers. Read each file before use.

- **Avatar** → `@components/avatar.html` — `avatar-image`, `avatar-editable`
- **Badge** → `@components/badge.html` — `badge-numeric`, `badge-dot`
- **Button** → `@components/button.html` — `button-primary`, `button-icon`, `button-with-icon`
- **Card** → `@components/card.html` — `card-elevated`, `card-action`, `card-interactive`, `card-interactive-2`
- **Tabs** → `@components/tabs.html` — `tabs-horizontal`, `tabs-with-icon`
