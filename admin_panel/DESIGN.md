---
version: alpha
name: GitHub-Features-design-system
description: "GitHub's features surface is a dark-mode-first developer platform — near-black canvas (#0d1117) with white text, a single cobalt-blue primary action, and a deep purple-to-black atmospheric gradient that dominates the hero. The brand is deliberately spare: one accent colour, one variable-weight geometric sans (Mona Sans) at two weights, and card surfaces that hover barely above the page background. Decoration is almost entirely chromatic depth — purple atmospheric glows, dark card shells on dark backgrounds, and a measured cobalt CTA that earns its place by being the only saturated element on screen."
colors:
  primary: "#1f6feb"
  on-primary: "#ffffff"
  ink: "#f0f6fc"
  body: "#d2d9d4"
  mute: "#a4aea6"
  hairline: "#30363d"
  hairline-strong: "#6e7681"
  canvas: "#0d1117"
  canvas-soft: "#161b22"
  canvas-raised: "#21262d"
  canvas-card: "#0f1511"
  canvas-overlay: "#1e2327"
  link: "#58a6ff"
  link-hover: "#79c0ff"
  success: "#3fb950"
  success-muted: "#08872b"
  error: "#f85149"
  warning: "#d29922"
  purple-glow-start: "#2d1b69"
  purple-glow-end: "#0d1117"
  purple-accent: "#6e40c9"
  purple-icon-bg: "#3d1f8a"
  cobalt-btn-bg: "#0a50db"
  btn-secondary-bg: rgba(255, 255, 255, 0.12)
  theme-chrome: "#1e2327"
  black-deep: "#010409"
typography:
  display-xl:
    fontSize: 40px
    fontWeight: 600
    lineHeight: 48px
  display-lg:
    fontSize: 32px
    fontWeight: 600
    lineHeight: 40px
  display-md:
    fontSize: 24px
    fontWeight: 600
    lineHeight: 36px
  display-sm:
    fontSize: 20px
    fontWeight: 600
    lineHeight: 28px
  body-lg:
    fontSize: 18px
    fontWeight: 400
    lineHeight: 28px
  body-md:
    fontSize: 16px
    fontWeight: 400
    lineHeight: 24px
  body-md-medium:
    fontSize: 16px
    fontWeight: 550
    lineHeight: 24px
  body-sm:
    fontSize: 14px
    fontWeight: 400
    lineHeight: 20px
    letterSpacing: 0.21px
  body-sm-medium:
    fontSize: 14px
    fontWeight: 550
    lineHeight: 20px
    letterSpacing: 0.21px
  caption:
    fontSize: 12px
    fontWeight: 400
    lineHeight: 20px
  caption-label:
    fontSize: 12px
    fontWeight: 600
    lineHeight: 19.5px
  code:
    fontSize: 13px
    fontWeight: 400
    lineHeight: 20px
  button-md:
    fontSize: 14px
    fontWeight: 400
    lineHeight: 20px
rounded:
  none: 0px
  xs: 4px
  sm: 6px
  button: 6px
  card: 8px
  md: 8px
  lg: 12px
  xl: 16px
  full: 9999px
spacing:
  xxs: 4px
  xs: 8px
  sm: 12px
  md: 16px
  lg: 24px
  xl: 32px
  2xl: 48px
  3xl: 64px
  4xl: 80px
---

# StudentHub Admin Panel — Design System (`GitHub-Features-design-system`)

This document is the source of truth for the Flutter Web Admin Panel (`admin_panel/`).

## Flutter Mapping Cheat Sheet

| Token | Value | Dart Reference |
|---|---|---|
| `canvas` | `#0d1117` | `AdminTheme.canvas` (`bgDark`) |
| `canvas-soft` | `#161b22` | `AdminTheme.canvasSoft` (`surfaceDark`) |
| `canvas-raised` | `#21262d` | `AdminTheme.canvasRaised` (`surfaceCard`) |
| `canvas-card` | `#0f1511` | `AdminTheme.canvasCard` |
| `canvas-overlay` | `#1e2327` | `AdminTheme.canvasOverlay` |
| `black-deep` | `#010409` | `AdminTheme.blackDeep` |
| `hairline` | `#30363d` | `AdminTheme.hairline` (`borderDark`) |
| `hairline-strong` | `#6e7681` | `AdminTheme.hairlineStrong` |
| `primary` | `#1f6feb` | `AdminTheme.primary` |
| `cobalt-btn-bg` | `#0a50db` | `AdminTheme.primaryActive` |
| `ink` | `#f0f6fc` | `AdminTheme.ink` |
| `body` | `#d2d9d4` | `AdminTheme.body` |
| `mute` | `#a4aea6` | `AdminTheme.mute` (`textMuted`) |
| `link` | `#58a6ff` | `AdminTheme.link` (`primaryLight`) |
| `link-hover` | `#79c0ff` | `AdminTheme.linkHover` |
| `success` | `#3fb950` | `AdminTheme.statusOnline` |
| `success-muted` | `#08872b` | `AdminTheme.successMuted` |
| `error` | `#f85149` | `AdminTheme.statusDanger` |
| `warning` | `#d29922` | `AdminTheme.statusPending` |
| `purple-glow-start` | `#2d1b69` | `AdminTheme.purpleGlowStart` |
| `purple-accent` | `#6e40c9` | `AdminTheme.purpleAccent` |
| `purple-icon-bg` | `#3d1f8a` | `AdminTheme.purpleIconBg` |
| `btn-secondary-bg` | `rgba(255,255,255,0.12)` | `AdminTheme.secondaryBtnBg` |

## Typography
- Primary typeface: **Plus Jakarta Sans** (via `google_fonts`, recommended open-source substitute for Mona Sans VF).
- Monospace: `JetBrains Mono` / system monospace for IDs, versions, and codes.
- Display weights: `w600` (sentence-case, no trailing periods).
- Links & medium labels: `w500`.
- Body & **buttons**: `w400` (the cobalt fill carries CTA emphasis).

## Elevation & Geometry
- **Zero drop shadows** on cards, buttons, and panels. Depth comes from chroma shift + `1px` `#30363d` hairline borders.
- Buttons / inputs / pills: `6px` border radius (`AdminTheme.radiusButton`).
- Cards / modals / icon badges: `8px` border radius (`AdminTheme.radiusCard`).
- Avatars / status count badges: `9999px` (`full`).
- **Purple radial glow** (`#2d1b69` → `#0d1117`) is reserved strictly for hero-scale surfaces (Login screen & Dashboard hero band).
