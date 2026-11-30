# Dynamic Island for KDE Plasma — Design (approved 2026-11-30)

## Intent
An iPhone-style "Dynamic Island" for a KDE laptop (Ubuntu 24.04, KDE Plasma 5.27, X11, 1920×1080,
battery + intel_backlight). A black pill floats at the top centre of the screen and morphs to show
live activity, then shrinks back. The user asked for "everything possible".

## Goals
Phase 1 (core)
- Idle: small black pill; hidden-ish (minimal) when nothing is active.
- Music (MPRIS): album art + animated equaliser while playing; hover/click expands to title,
  artist, progress bar, prev / play-pause / next.
- Notifications: pill grows briefly with app icon, summary, body; click opens/activates it.
- Volume + brightness: slim level bar replaces KDE's OSD.

Phase 2 (extras)
- Charger plugged/unplugged, low battery warning.
- Green dot when a microphone is recording.
- Bluetooth device connected (with battery % if reported); Wi-Fi connected/disconnected.
- Timer started from the expanded island.

## Non-goals
- Wayland support, multi-monitor placement, phone-call UI, porting Apple artwork/branding.

## Anti-goals
- Must not steal focus, block clicks to windows under it beyond its own shape, or spam the CPU.
- Must not break Plasma: everything can be removed by removing the widget.

## Approaches considered
1. **Plasma widget (plasmoid) that owns a frameless top-centre window** — PICKED. Gets Plasma's
   notification model, MPRIS, volume, battery, brightness, Bluetooth and network modules for free;
   same toolchain as the user's start-menu project.
2. Widget living inside a top panel — rejected: panel height is fixed, the island can't grow.
3. Standalone Python/PyQt app — rejected: would re-implement what KDE already exposes.

## Decided how
- Package id `org.eslam.dynamicisland`, Plasma 5 QML (Qt 5.15), installed with `kpackagetool5`.
- The widget is placed on the desktop (or any panel); its representation is tiny/invisible and it
  creates a `PlasmaCore.Dialog`-style frameless always-on-top window at top centre that animates
  width/height/radius.
- Event priority (highest wins): volume/brightness OSD > notification > battery/bluetooth/network
  toasts > timer > music > idle. Toasts time out and fall back to the persistent activity.
- KDE's own popups: user agreed to turn them off (notification popups via DND-style setting or
  popup suppression; volume OSD via the audio applet's "show visual feedback" option). Reversible.

## Left to the builder
Exact sizes, colours, animation curves, timeouts, and how each KDE module is queried.
