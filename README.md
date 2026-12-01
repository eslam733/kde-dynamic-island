<h1 align="center">Dynamic Island for KDE Plasma</h1>
<p align="center">An iPhone-style Dynamic Island for KDE Plasma and GNOME.</p>
<p align="center">
  <img src="https://img.shields.io/badge/KDE_Plasma-5.27_|_6-blue?logo=kde" alt="KDE Plasma 5.27 | 6">
  <img src="https://img.shields.io/badge/Display-X11_|_Wayland-blue" alt="X11 | Wayland">
  <img src="https://img.shields.io/badge/GNOME-46–51-blue?logo=gnome" alt="GNOME 46–51">
  <img src="https://img.shields.io/badge/License-GPL--2.0-green" alt="License GPL-2.0">
  <a href="https://kde-dynamic-island.vercel.app"><img src="https://img.shields.io/badge/Website-Live_demo-blue" alt="Website link"></a>
</p>
<p align="center">
  <a href="https://kde-dynamic-island.vercel.app">Website & live demo</a> ·
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#privacy--what-it-sends">Privacy</a>
</p>

<p align="center">
  <img src="screenshots/today-panel.png" alt="Today panel" width="438">
</p>
<p align="center">
  <img src="screenshots/idle-prayer.png" alt="Idle prayer">
  <img src="screenshots/focus.png" alt="Focus timer">
  <img src="screenshots/download.png" alt="Download">
  <img src="screenshots/recording.png" alt="Recording">
  <img src="screenshots/call.png" alt="Call">
</p>

## Table of contents

- [Highlights](#highlights)
- [Features](#features)
  - [Live activities 🏃](#live-activities-)
  - [Messages 💬](#messages-)
  - [The open island 🏝️](#the-open-island-️)
  - [Meetings 📅](#meetings-)
  - [Prayer times & Ramadan 🕌](#prayer-times--ramadan-)
  - [Health & daily log 💧](#health--daily-log-)
  - [Work & development 💻](#work--development-)
  - [Claude Code](#claude-code)
  - [System alerts ⚠️](#system-alerts-️)
  - [Phone (KDE Connect) 📱](#phone-kde-connect-)
  - [Arabic & multiple screens 🌍](#arabic--multiple-screens-)
- [Gestures & shortcuts](#gestures--shortcuts)
- [Privacy — what it sends](#privacy--what-it-sends)
- [Install](#install)
- [Settings](#settings)
- [GNOME](#gnome)
- [How it works](#how-it-works)
- [Credits](#credits)
- [License](#license)

## Highlights

- Springy, jelly-like animation when changing shape.
- Synced lyrics, album art colors, and live audio bars for music.
- Heads-up countdowns for meetings and prayer times.
- Focus timer, health reminders, and an end-of-day summary.
- GitHub PR checks and clipboard history.
- Claude Code activity, usage, and Ask Claude.
- Arabic right-to-left interface and Hijri dates.
- Privacy dots for microphone and webcam use.

## Features

### Live activities 🏃

Small pills that stay on screen for ongoing tasks.

- **Music:** Album art, scrolling title and artist, live sound bars tinted with the album color. Short clips are ignored.
- **Call:** Appears when a microphone is held for more than 8 seconds. Shows the app, call timer, and a mute button.
- **Download / file copy:** Icon, file name, percentage, progress ring, and "Done" when finished.
- **Download speed:** Live "⬇ 3.2 MB/s" pill when the network downloads ≥ 1 MiB/s.
- **Screen recording:** Red "REC" pill with elapsed time for known recorders and ffmpeg.
- **Focus timer:** Red ring and countdown for Pomodoro (25/5 default); green during breaks.
- **Timer:** 1–25 minute presets with an orange ring and a sound at the end.

<p align="center">
  <img src="screenshots/download-speed.png" alt="Download speed">
  <img src="screenshots/timer.png" alt="Timer">
</p>

### Messages 💬

Toasts that replace KDE's pop-ups.

- **Notifications:** App icon, title, text, and up to two buttons. Click to open, right-click to dismiss, hover to keep on screen.
- **Spectacle screenshots:** Thumbnail preview of the picture.
- **Volume and brightness:** Slim level bar replacing KDE's OSD.

<p align="center">
  <img src="screenshots/notification.png" alt="Notification" width="398">
  <img src="screenshots/call-buttons.png" alt="Notification with Mute and Reply buttons" width="398">
</p>
<p align="center">
  <img src="screenshots/screenshot-preview.png" alt="Spectacle screenshot preview" width="398">
  <img src="screenshots/volume.png" alt="Volume bar">
</p>

### The open island 🏝️

Click the island to open it.

- **Without music:** Big clock, date, Hijri date, weather, today's meetings, daily tracker row (prayers, water, active time, failing PRs), clipboard history, quick toggles, phone battery, and focus chips.
- **With music:** Big album art, synced lyrics, seekable progress bar, playback controls, volume bar, and quick toggles.
- **Quiet mode:** Holds everyday notifications and shows them later as a summary. Calls and urgent alerts still show.

<p align="center">
  <img src="screenshots/today-panel.png" alt="Open island without music" width="438">
  <img src="screenshots/quick-toggles.png" alt="Quick toggles" width="438">
</p>

### Meetings 📅

Heads-up for your upcoming calls.

- **Heads-up:** Appears 10 minutes before (configurable) and "Starting now".
- **Click to join:** Opens Google Meet, Zoom, or Teams.
- **Idle countdown:** Shows "📅 Standup in 4m" before the meeting.
- Handles recurring meetings, time zones, cancelled, moved, declined, and all-day events using a private iCal link.

<p align="center">
  <img src="screenshots/meeting.png" alt="Meeting heads-up" width="398">
  <img src="screenshots/meeting-now.png" alt="Meeting starting now" width="398">
</p>

### Prayer times & Ramadan 🕌

Accurate times and countdowns.

- **Heads-up:** Appears 10 minutes before, then "It's time for …" with a soft chime or your own adhan audio file.
- **Idle countdown:** Shows "Maghrib in 25m" in the 30 minutes before a prayer.
- **Location:** Auto-detected via ipinfo.io. Method follows the country. Times match AlAdhan to the minute.
- **Ramadan mode:** "Iftar" and "Suhoor ends" countdowns start an hour ahead.
- **Tracker:** Tap the dots in the open island to tick off prayed times.

<p align="center">
  <img src="screenshots/prayer.png" alt="Prayer heads-up" width="398">
</p>

### Health & daily log 💧

Stay healthy while working.

- **Reminders:** Water (with a "Drank one" button), stand up, rest eyes, and posture. Paused while away or in a call/focus.
- **Break suggestion:** Appears after 2 hours of continuous work.
- **End-of-day summary:** Shows at 18:00 with active time, focus rounds, water, and prayers.

<p align="center">
  <img src="screenshots/reminder.png" alt="Health reminder" width="398">
</p>

### Work & development 💻

Tools for developers.

- **GitHub checks:** "Checks passed / failed" when CI on your open pull requests finishes. Click opens the PR.
- **Call pill:** Green pill with the app, call timer, and mute button during calls.
- **Auto quiet:** Holds notifications during calls and screen sharing.
- **Clipboard history:** Last copied texts in the open island; tap to copy again.
- **Download speed:** Live pill when downloading fast.

<p align="center">
  <img src="screenshots/call.png" alt="Call pill with timer and mute button">
  <img src="screenshots/download-speed.png" alt="Download speed">
  <img src="screenshots/copied.png" alt="Copied chip">
</p>

### Claude Code

Claude Code activity in the island (KDE Plasma only; off by default).

- **Requirements:** Claude Code must be installed and signed in. It uses your Claude login; no API key is needed.
- **Live activity:** An orange pill shows what the busiest Claude Code session is doing and how long it has been working. A number badge appears when several sessions work at once; it turns orange "Needs your OK" when a session waits for permission. Works with Claude Code in the terminal and the Claude desktop app.
- **Messages:** "Claude needs your OK", "Claude is done" for tasks that took 30 seconds or more (with the first line of the answer), and "Claude stopped with an error". Click one, or click the session text in the open island, to bring that session's terminal or Claude desktop window to the front.
- **Usage:** The open island shows the 5-hour and weekly plan limits, such as "5h 62% · week 18% · limit ~12:10 AM", with messages at 80% and 95% of the 5-hour limit. The forecast needs a few minutes of status-line data from `claude` in a terminal; an existing status line keeps showing. The desktop app does not run the status line.
- **Ask Claude:** Type a question, choose the folder (the default comes from Settings and is `~` unless changed), and press Enter. Claude Code runs in the background and streams its answer into the island. One-click requests are **Review changes**, **PR description**, **Explain copied**, and **Standup** (Yesterday / Today / Blockers from git log in the folder). Before a file edit or command, the island shows what Claude wants to do, with the path and **Allow**, **Allow all** (this and every later request in the same task) or **Deny** buttons. Read-only commands (`gh pr checks`, `gh pr view`, `gh pr diff`, `gh run view`, `gh run list`, `git status`, `git diff`, `git log`, `git show`) run without asking. Nothing happens until you answer; requests are denied automatically after 10 minutes. You can Stop, Follow up, open the conversation in a Terminal with `claude --resume`, Close, or scroll the answer. "Last answer" in the Claude row reopens it.
- **Session approvals:** When a terminal or desktop Claude Code session asks for permission, the island shows what it wants with **Allow**, **Deny**, and **In app**. **In app** hands the question back to Claude Code's own dialog. If you do not answer within **Settings → Claude Code → Then ask in Claude after (seconds)** (25 by default), Claude Code asks in its own window. The open island's Claude row shows the question too. **Answer every session's permission questions in the island** is on by default when Claude Code is on.
- **Fix with Claude:** A failed pull-request check gets a **Fix with Claude** button, and the open island shows **Fix #N**. Claude finds the repository under `~/github`, `~/code`, `~/projects`, `~/src`, `~/dev`, `~/work`, `~/repos`, `~/git`, or `~`, reads the failing log with `gh`, and fixes the cause on the PR's branch. It checks out the branch only when the working tree is clean. Every edit and command waits for Allow (or Allow all); it never commits or pushes. **Ignore** stops Claude and hides that PR's failing checks until a new commit is pushed to it. To turn the pull-request checks off completely, untick **Settings → Calls and work → GitHub pull-request checks**; the failing ones leave the island at once.
- **Copied errors:** Copying a Laravel/PHP, Python, JavaScript, SQL, or shell error or stack trace shows "You copied an error" with **Ask Claude why** instead of the plain "Copied" chip.
- **Keyboard shortcut:** Press **Meta+C** anywhere to open Ask Claude; press it again or Esc to close. Change it in **Settings → Keyboard Shortcuts**. With Claude off, it opens or closes the island. The shortcut and session approvals are not yet tested on Plasma 6 (tested on Plasma 5.27).
- Turn it on in **Settings → Claude Code → Show what Claude Code is doing, your usage, and Ask Claude**. It adds hooks and a status line to `~/.claude/settings.json`; with session approvals enabled, it also adds a `PermissionRequest` hook. A backup is kept at `~/.claude/settings.json.before-dynamic-island`. Turning it off removes them.

<p align="center">
  <img src="screenshots/claude-pill.png" alt="Claude Code activity pill" width="300">
</p>
<p align="center">
  <img src="screenshots/claude-ask.png" alt="Ask Claude box" width="439">
  <img src="screenshots/claude-approval.png" alt="Claude Code approval" width="440">
</p>
<p align="center">
  <img src="screenshots/claude-answer.png" alt="Claude Code answer" width="440">
</p>

### System alerts ⚠️

Important system events.

<details>
<summary>View system alerts</summary>

- **Battery:** Charger in/out, battery low (20/10/5 %), and full.
- **Connections:** Bluetooth device connected (with battery %), Wi-Fi/network, and VPN changes.
- **Hardware:** CPU too hot (≥ 90 °C).
- **Software:** Updates available (opens Discover).
- **Input:** Keyboard layout and Caps Lock chips. Copied text preview (never password-manager entries).

</details>

<p align="center">
  <img src="screenshots/keyboard-layout.png" alt="Keyboard layout">
  <img src="screenshots/caps-lock.png" alt="Caps Lock">
</p>

### Phone (KDE Connect) 📱

Integrates with your phone.

- **Calls and texts:** Incoming call with Mute, texts with Reply.
- **Battery:** Phone battery low warning.
- **Open island:** Shows phone battery and a Ring button.

### Arabic & multiple screens 🌍

Localization and multi-monitor support.

- **Arabic interface:** Right-to-left layout, Arabic dates, and Hijri month names.
- **Multiple screens:** Show on every screen (one island per monitor) or just the desktop's screen.

<p align="center">
  <img src="screenshots/arabic.png" alt="Arabic interface" width="438">
</p>

## Gestures & shortcuts

| Action | Result |
|---|---|
| Click | Open the island |
| Drag down | Open the island |
| Drag up | Close the island or dismiss a notification |
| Scroll | Change volume |
| Middle-click | Play or pause music |
| Right-click | Dismiss a notification or close the island |
| Sideways swipe | Slide a message away |

## Privacy — what it sends

Everything else stays local. It turns off KDE's volume/brightness OSD and turns on Do Not Disturb to hide KDE's own pop-ups; `uninstall.sh` restores both.

| Service | What is sent | How often | How to turn it off |
|---|---|---|---|
| ipinfo.io | Rough location for prayer times | At most twice a day | Turn off prayer times |
| AlAdhan | Today's Hijri date (only the date) | Once a day | Turn off prayer times |
| Open-Meteo | Weather for rough coordinates | Every 30 min | Turn off weather |
| LRCLIB | Song title and artist | When a song plays | Turn off synced lyrics |
| Your calendar link | Downloads your calendar from the link you paste (the link stays on your computer) | Every 10 min | Remove the link |
| GitHub | Reads your open pull requests with your own `gh` login | Every 3 min | Turn off GitHub checks |
| Claude Code | Questions and approval answers go to Anthropic through your own Claude Code, like any Claude Code use, and count toward your plan's limits. The island itself sends nothing new. Session approval setup adds a `PermissionRequest` hook to `~/.claude/settings.json`. | When you ask Claude or approve a session request | Turn off Claude Code |

## Install

**From the KDE Store:** right-click the desktop → Add Widgets → Get New Widgets → search for "Dynamic Island". Store pages: [Plasma 6](https://store.kde.org/p/2383205/), [Plasma 5](https://store.kde.org/p/2383207/).

**From source:**

Requirements: Plasma 5.27 (X11, tested on Ubuntu 24.04) or Plasma 6.0+ (X11 + Wayland; tested on Plasma 6.8.1 on KDE neon Wayland in a virtual machine; music, battery, and Bluetooth are still untested on real Plasma 6 hardware); `pw-play` or `paplay` for sounds; `nmcli` for VPN alerts; `pkcon` for update alerts; `gh` for GitHub checks; `kdeconnect` for phone features; Claude Code for the optional Claude Code feature.

```bash
git clone https://github.com/eslam733/kde-dynamic-island.git
cd kde-dynamic-island
./install.sh
```

This detects Plasma 5 or 6, restarts plasmashell, and adds a start-menu entry "Dynamic Island Settings".

To remove it and restore KDE's pop-ups:
```bash
./uninstall.sh
```

This also removes the Claude Code hooks and status line if they were enabled.

## Settings

Open the start menu and search for **Dynamic Island Settings**.

| Section | What you can change |
|---|---|
| General | Language (Automatic, English, العربية), hide KDE's own pop-ups, hide when idle, distance from the top, show on every screen |
| Music and weather | Synced lyrics, weather |
| Meetings | Your calendar link, minutes before the heads-up |
| Focus timer | Focus and break lengths |
| Calls and work | Call pill, auto quiet, GitHub checks, download speed, clipboard history |
| Claude Code | Activity, usage forecast, Ask Claude, session approvals, keyboard shortcut, copied-error actions, and Fix with Claude |
| Daily | Water goal, break suggestion interval, end-of-day summary time |
| Alerts | Keyboard and Caps Lock chips, privacy dots, heat warnings, update alerts, Copied preview, phone (KDE Connect) |
| Health reminders | On or off, and each reminder's interval |
| Prayer times | On or off, countdown window, heads-up minutes, Hijri date adjustment, adhan audio file, chime |

## GNOME

On extensions.gnome.org: [Dynamic Island](https://extensions.gnome.org/extension/12102/dynamic-island/) (waiting for review). The `gnome/` folder is a GNOME Shell extension version of the island, for GNOME Shell 46 to 51 (Ubuntu 24.04 and newer, Fedora 40 to 45; tested on GNOME 49, 50 and 51 in Fedora 43, 44 and 45). It looks and behaves like the KDE widget and sits just under GNOME's top bar. It lacks the newest KDE-only features (weather, quick toggles, KDE Connect, etc.).

<p align="center">
  <img src="screenshots/gnome/idle.png" alt="GNOME: idle" width="400">
  <img src="screenshots/gnome/idle-prayer.png" alt="GNOME: idle with next prayer" width="400">
</p>
<p align="center">
  <img src="screenshots/gnome/idle-meeting.png" alt="GNOME: idle with a meeting countdown" width="400">
</p>
<p align="center">
  <img src="screenshots/gnome/meeting.png" alt="GNOME: meeting heads-up" width="400">
  <img src="screenshots/gnome/meeting-now.png" alt="GNOME: meeting starting now" width="400">
</p>
<p align="center">
  <img src="screenshots/gnome/notification.png" alt="GNOME: notification" width="400">
  <img src="screenshots/gnome/music.png" alt="GNOME: music" width="400">
</p>
<p align="center"><img src="screenshots/gnome/music-panel.png" alt="GNOME: music panel with synced lyrics" width="400"></p>
<p align="center"><img src="screenshots/gnome/prefs.png" alt="GNOME: settings window" width="400"></p>

### Install / update / remove

```bash
git clone https://github.com/eslam733/kde-dynamic-island.git
cd kde-dynamic-island
./gnome/install.sh
```

Then log out and back in: GNOME only loads new or updated extensions at login. `install.sh` turns the extension on.

- **Settings:** open the **Extensions** app and click the gear next to Dynamic Island, or run `gnome-extensions prefs dynamic-island@eslam733.github.io`. They are the same settings as on KDE.
- **Meetings:** in Google Calendar on the web, open **Settings**, choose your calendar on the left, scroll to **Integrate calendar**, and copy **Secret address in iCal format**. Paste it into **Calendar link** under **Meetings** in the extension's settings. As on KDE, the link stays on your computer.
- **Remove:** `gnome-extensions uninstall dynamic-island@eslam733.github.io`

### What's the same

Everything works the same way, except download progress and the live sound level: the clock and battery, the meeting and prayer countdowns, meeting reminders with click-to-join, notifications (click to open, right-click or swipe to dismiss, hover to keep), volume and brightness, music with album colours, sliding titles, the open panel with synced lyrics, progress and seeking, the timer, health reminders, prayer times, charger and battery alerts, Bluetooth, network and VPN messages, the microphone dot, scrolling for volume, middle-click and dragging.

### What's different on GNOME

- **It sits under the top bar**, because GNOME's own clock is in the middle of it. Like on KDE it floats over windows, so it covers the middle of a maximised window's title bar. Turn on "Hide when nothing is happening" if that's in the way.
- **It hides** in the Activities overview, on the lock screen and while a full-screen app is in front.
- **Notifications:** the island takes each notification at the moment GNOME would show its banner, so Do Not Disturb, per-app notification settings and low-priority notifications behave as usual, and every notification stays in GNOME's notification list. No GNOME setting is changed: turning the extension off brings GNOME's banners back.
- **Volume and brightness:** GNOME's pop-up is replaced while the extension is on. Pop-ups without a level (such as "Airplane mode") stay GNOME's.
- **The music bars** dance to a loop instead of following the real sound level.

### Not available on GNOME

- **Download and file-copy progress.** GNOME has no shared progress service like KDE's, so the island can't see downloads or copies.
- **Live sound level** for the music bars.
- **GNOME 45.** GNOME 46 rewrote its notification system, and the island hooks into the new one.
- **The "Dynamic Island Settings" start-menu entry.** On GNOME the Extensions app opens the settings.
- **Claude Code.** It is available on KDE Plasma only.

## How it works

The code is split into four folders: `shared/`, `plasma5/`, `plasma6/` and `gnome/`. The `shared/` folder contains the island itself, reminders, prayer times, and the settings form. `plasma5/` and `plasma6/` contain a small `main.qml` that connects that version's APIs to the shared code. `install.sh` merges `shared/` with the matching folder.

The KDE widget opens two small always-on-top windows:

- A drawing window with a fixed size that lets clicks pass through it, so the pill can change shape smoothly without the window moving or resizing. On Plasma 6, both windows are notification-type Plasma dialogs because they can be placed at an exact spot on Wayland.
- An invisible click window that sits exactly over the pill to catch clicks, hover, and scrolling.

## Credits

Author: Eslam Mohamed.

## License

GPL-2.0-or-later
