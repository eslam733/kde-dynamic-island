<h1 align="center">Dynamic Island for KDE Plasma, GNOME and Windows</h1>
<p align="center">A black pill at the top of the screen that shows what is happening right now, like the iPhone's Dynamic Island.</p>
<p align="center">
  <img src="https://img.shields.io/badge/KDE_Plasma-5.27_|_6-blue?logo=kde" alt="KDE Plasma 5.27 | 6">
  <img src="https://img.shields.io/badge/GNOME-46–51-blue?logo=gnome" alt="GNOME 46–51">
  <img src="https://img.shields.io/badge/Display-X11_|_Wayland-blue" alt="X11 | Wayland">
  <img src="https://img.shields.io/badge/Windows-10_|_11_(preview)-blue?logo=windows" alt="Windows 10 | 11 (preview)">
  <img src="https://img.shields.io/badge/License-GPL--2.0-green" alt="License GPL-2.0">
</p>
<p align="center">
  <a href="https://kde-dynamic-island.vercel.app">Website & live demo</a> ·
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#privacy">Privacy</a>
</p>

<p align="center">
  <img src="screenshots/today-panel.png" alt="The open island" width="438">
</p>
<p align="center">
  <img src="screenshots/idle-prayer.png" alt="Idle with the next prayer">
  <img src="screenshots/focus.png" alt="Focus timer">
  <img src="screenshots/download.png" alt="Download">
  <img src="screenshots/recording.png" alt="Screen recording">
  <img src="screenshots/call.png" alt="Call">
</p>

## Install

**KDE Plasma:** right-click the desktop → Add Widgets → Get New Widgets → search for "Dynamic Island". Store pages: [Plasma 6](https://store.kde.org/p/2383205/), [Plasma 5](https://store.kde.org/p/2383207/).

**GNOME 46–51:** [extensions.gnome.org](https://extensions.gnome.org/extension/12102/dynamic-island/) (waiting for review), or from source below.

**Windows 10 and 11 (preview):** download `DynamicIsland-…-Setup.exe` from the [Windows build](https://github.com/eslam733/kde-dynamic-island/actions/workflows/windows.yml) and run it. No administrator rights are needed. See [On Windows](#on-windows-preview).

**From source:**

```bash
git clone https://github.com/eslam733/kde-dynamic-island.git
cd kde-dynamic-island
./install.sh          # KDE Plasma 5 or 6 (detected for you)
./gnome/install.sh    # GNOME, then log out and back in
```

On KDE, open the start menu and search for **Dynamic Island Settings**. On GNOME, the settings are in the **Extensions** app.

To remove it: `./uninstall.sh` on KDE (it also brings back KDE's own pop-ups and removes the Claude Code hooks), or `gnome-extensions uninstall dynamic-island@eslam733.github.io` on GNOME.

<details>
<summary>Requirements and tested versions</summary>

- KDE Plasma 5.27 (X11, tested on Ubuntu 24.04) or Plasma 6.0+ (X11 and Wayland; tested on Plasma 6.8.1 in a virtual machine, music, battery and Bluetooth not yet on real hardware).
- GNOME Shell 46 to 51 (tested on GNOME 49, 50 and 51 in Fedora 43, 44 and 45).
- Optional: `pw-play` or `paplay` for sounds, `nmcli` for VPN alerts, `pkcon` for update alerts, `gh` for GitHub checks, `kdeconnect` for phone features, Claude Code for the Claude Code feature.

</details>

## Features

### Live activities

Small pills for things that are going on.

- **Music:** album art, scrolling title, sound bars in the album's color. Short clips are ignored, and a browser tab (a voice note, a video) leaves a few seconds after it stops.
- **Calls:** a green pill with the app, a timer and a mute button.
- **Downloads and file copies:** progress ring and percentage. **Download speed:** "⬇ Chrome 3.2 MB/s" when you download fast.
- **Screen recording:** a red "REC" pill with the time.
- **Focus timer and timers:** a ring that counts down, with a sound at the end.

<p align="center">
  <img src="screenshots/download-speed.png" alt="Download speed">
  <img src="screenshots/timer.png" alt="Timer">
</p>

### Messages

They replace KDE's own pop-ups.

- **Notifications** with the app's buttons. Click to open, right-click to dismiss, hover to keep.
- **Volume and brightness** as a slim bar.
- **Screenshots** from Spectacle with a preview.

<p align="center">
  <img src="screenshots/notification.png" alt="Notification" width="398">
  <img src="screenshots/call-buttons.png" alt="Notification with Mute and Reply buttons" width="398">
</p>
<p align="center">
  <img src="screenshots/screenshot-preview.png" alt="Spectacle screenshot preview" width="398">
  <img src="screenshots/volume.png" alt="Volume bar">
</p>

### The open island

Click the island to open it.

- **Without music:** a big clock, dates, weather, today's meetings, prayer and water tracker, clipboard history, quick toggles and phone battery.
- **With music:** big album art, synced lyrics, a progress bar you can drag, and controls.
- **Quiet mode** holds everyday notifications and shows them later as a summary.
- **Full screen:** the island hides while a film or game is full screen. Calls and urgent alerts still show (on Plasma 6 they wait too: KWin keeps the island under a full-screen window); everything else waits and appears when you leave full screen.

<p align="center">
  <img src="screenshots/quick-toggles.png" alt="Quick toggles" width="438">
</p>

### Meetings

Paste your calendar's private iCal link in the settings.

- A heads-up 10 minutes before and "Starting now", with a **Join** button for Meet, Zoom or Teams.
- A countdown in the small pill: "📅 Standup in 4m".

<p align="center">
  <img src="screenshots/meeting.png" alt="Meeting heads-up" width="398">
  <img src="screenshots/meeting-now.png" alt="Meeting starting now" width="398">
</p>

### Prayer times

- A heads-up 10 minutes before, then a soft chime or your own adhan.
- "Maghrib in 25m" in the small pill, the Hijri date, a prayer tracker, and Iftar and Suhoor countdowns in Ramadan.
- Your location and calculation method are found for you. Times match AlAdhan to the minute.
- **Adhkar and verses** (off by default; turn on under Prayer times): a short dhikr or a Quran verse every hour, the morning adhkar after Fajr and the evening adhkar after Asr, and a counter in the open island (tap to count, or open it from the أذكار / تسبيح button). Arabic text, no sound, nothing sent over the network.

<p align="center">
  <img src="screenshots/prayer.png" alt="Prayer heads-up" width="398">
</p>

### Health and work

- Reminders to drink water, stand up and rest your eyes, paused during calls and focus.
- A break suggestion after 2 hours of work, and an end-of-day summary.
- **GitHub checks:** a message when the checks on your open pull requests finish; click it to open the pull request.
- **Clipboard history** in the open island.

<p align="center">
  <img src="screenshots/reminder.png" alt="Health reminder" width="398">
</p>

### Claude Code (KDE only, off by default)

- An orange pill shows what Claude Code is doing, in the terminal or the Claude desktop app. A session you stop leaves it.
- Answer Claude's permission questions in the island: **Allow**, **Allow all** or **Deny**.
- **Ask Claude** with **Meta+C**: type a question, pick a folder, and the answer appears in the island.
- Your 5-hour and weekly usage, with a warning near the limit.

<p align="center">
  <img src="screenshots/claude-pill.png" alt="Claude Code activity pill" width="300">
</p>
<p align="center">
  <img src="screenshots/claude-ask.png" alt="Ask Claude box" width="439">
  <img src="screenshots/claude-approval.png" alt="Claude Code approval" width="440">
</p>

<details>
<summary>More about Claude Code</summary>

- **Requirements:** Claude Code installed and signed in. It uses your Claude login; no API key.
- **Turn it on** in Settings → Claude Code. It adds hooks and a status line to `~/.claude/settings.json` (a backup is kept at `~/.claude/settings.json.before-dynamic-island`); turning it off removes them.
- **Messages:** "Claude needs your OK", "Claude is done" (for tasks of 30 seconds or more) and "Claude stopped with an error". Click one to bring that session's window to the front.
- **Session approvals:** **Allow**, **Deny** or **In app** (Claude Code's own dialog). Unanswered questions go back to Claude Code after 25 seconds (change it in Settings).
- **Ask Claude:** one-click **Review changes**, **PR description**, **Explain copied** and **Standup**. Before a file edit or command, the island asks first; **Allow all** allows the rest of that task. Read-only `gh` and `git` commands (`gh pr checks/view/diff`, `gh run view/list`, `git status/diff/log/show`) run without asking. Unanswered requests are denied after 10 minutes. Stop, Follow up, open it in a terminal with `claude --resume`, or reopen it with "Last answer".
- **Copied errors:** copying an error or stack trace offers **Ask Claude why**.
- **Usage forecast** needs a few minutes of `claude` in a terminal (the desktop app doesn't run the status line).
- The shortcut and session approvals are tested on Plasma 5.27, not yet on Plasma 6.

<p align="center">
  <img src="screenshots/claude-answer.png" alt="Claude Code answer" width="440">
</p>

</details>

### Everything else

- Battery, charger, Bluetooth (with battery %), Wi-Fi and VPN messages, CPU heat warning, and update alerts.
- Keyboard layout and Caps Lock chips, and dots when the microphone or camera is in use.
- Phone calls, texts and battery through KDE Connect.
- A Brazilian Portuguese and an Arabic (right-to-left) interface, and one island per screen if you like.

<p align="center">
  <img src="screenshots/keyboard-layout.png" alt="Keyboard layout">
  <img src="screenshots/caps-lock.png" alt="Caps Lock">
</p>
<p align="center">
  <img src="screenshots/arabic.png" alt="Arabic interface" width="438">
</p>

## Gestures

| Do this | To |
|---|---|
| Click or drag down | Open the island |
| Drag up or right-click | Close it, or dismiss a message |
| Swipe sideways | Slide a message away |
| Scroll | Change the volume |
| Middle-click | Play or pause music |

## Settings

Everything can be turned off or adjusted in **Dynamic Island Settings** (KDE) or the **Extensions** app (GNOME).

<details>
<summary>What you can change</summary>

| Section | What you can change |
|---|---|
| General | Language (Automatic, English, Português (Brasil), العربية), hide KDE's own pop-ups, hide when idle, hide in full screen, distance from the top, font size, island size, island transparency (up to 80%), show on every screen |
| Music and weather | Synced lyrics, weather |
| Meetings | Your calendar link, minutes before the heads-up |
| Focus timer | Focus and break lengths |
| Calls and work | Call pill, auto quiet, GitHub checks, download speed, clipboard history |
| Claude Code | Activity, usage, Ask Claude, session approvals, keyboard shortcut, copied-error actions |
| Daily | Water goal, break suggestion, end-of-day summary time |
| Alerts | Keyboard and Caps Lock chips, privacy dots, heat warnings, update alerts, Copied preview, phone (KDE Connect) |
| Health reminders | On or off, and each reminder's interval |
| Prayer times | On or off, countdown window, heads-up minutes, Hijri date adjustment, adhan file, chime, adhkar and verses (how often, verses, morning and evening adhkar) |

</details>

## Privacy

Everything stays on your computer except these, and each one can be turned off:

| Service | What it sends | When |
|---|---|---|
| ipinfo.io | Your rough location, for prayer times | Up to twice a day |
| AlAdhan | Today's date, for the Hijri date | Once a day |
| Open-Meteo | Rough coordinates, for the weather | Every 30 minutes |
| LRCLIB | Song title and artist, for lyrics | When a song plays |
| Your calendar link | Downloads your calendar (the link stays on your computer) | Every 10 minutes |
| GitHub | Reads your open pull requests with your own `gh` login | Every 3 minutes |
| Claude Code | Your questions go to Anthropic through your own Claude Code and count toward your plan | When you ask or approve |

On KDE it turns off KDE's volume pop-up and turns on Do Not Disturb so KDE's own pop-ups don't show twice; `uninstall.sh` restores both.

## On GNOME

It looks and works the same, sitting just under GNOME's top bar. Not on GNOME: download and file-copy progress, the live sound level for the music bars, KDE Connect and Claude Code.

<p align="center">
  <img src="screenshots/gnome/idle.png" alt="GNOME: idle" width="400">
  <img src="screenshots/gnome/music.png" alt="GNOME: music" width="400">
</p>
<p align="center">
  <img src="screenshots/gnome/open-panel.png" alt="GNOME: the open island with the weather, today's meetings, prayers, water, copied texts and quick toggles" width="400">
</p>

<details>
<summary>More about GNOME</summary>

- It hides in the Activities overview and on the lock screen. Turn on "Hide when nothing is happening" if it covers a maximised window's title bar.
- Notifications keep working with Do Not Disturb and per-app settings, and stay in GNOME's notification list. No GNOME setting is changed: turning the extension off brings GNOME's banners back.
- GNOME's volume and brightness pop-up is replaced while the extension is on.
- It follows the system language: English or Brazilian Portuguese (the Arabic interface is KDE only for now).
- GNOME 45 and older are not supported: GNOME 46 rewrote its notifications.

<p align="center">
  <img src="screenshots/gnome/idle-prayer.png" alt="GNOME: idle with next prayer" width="400">
  <img src="screenshots/gnome/idle-meeting.png" alt="GNOME: idle with a meeting countdown" width="400">
</p>
<p align="center">
  <img src="screenshots/gnome/meeting.png" alt="GNOME: meeting heads-up" width="400">
  <img src="screenshots/gnome/notification.png" alt="GNOME: notification" width="400">
</p>
<p align="center">
  <img src="screenshots/gnome/music-panel.png" alt="GNOME: music panel with synced lyrics" width="400">
  <img src="screenshots/gnome/prefs.png" alt="GNOME: settings window" width="400">
</p>

</details>

## On Windows (preview)

The same island as a small Windows app: the KDE widget's QML runs in Qt 6 with Windows backends behind it. It sits at the top centre of the screen, over everything, and clicks pass through except on the pill itself.

<p align="center">
  <img src="screenshots/windows/music-open.png" alt="Windows: the open island playing music" width="400">
  <img src="screenshots/windows/arabic.png" alt="Windows: the open island in Arabic with the weather, the Hijri date and prayer times" width="400">
</p>

- **Tested so far** on Windows Server 2025 (GitHub's build machine, the same core as Windows 11 24H2), where `--selftest` shows every face; Windows 11 testing is next.
- **Works:** music from any app in Windows' media controls (Spotify, Edge, Chrome, Firefox, Media Player) with lyrics and album colours, timers and focus, prayer times and adhkar, meetings from your calendar link, the weather, volume and battery messages, Wi-Fi and Bluetooth messages, the microphone dot, Caps Lock and keyboard layout, Claude Code, the Arabic interface. It hides while a film or game is full screen.
- **Not yet:** reading other apps' notifications (Windows only allows this to packaged apps, after you agree; it comes with an MSIX package), brightness, download progress, copied texts. KDE Connect is not available on Windows.
- **Installing:** the installer is not signed yet, so Windows SmartScreen says "Windows protected your PC" the first time: click **More info → Run anyway**. It installs for your user only, starts with Windows (turn it off in Settings), and adds a tray icon with Settings and Quit. Uninstall it from Settings → Apps.
- **Shortcut:** Win+Alt+C opens Ask Claude (or the island when Claude Code is off). Win+C belongs to Windows.
- **Claude Code:** turn it on in the island's settings. It adds hooks to `%USERPROFILE%\.claude\settings.json` that run a Python bundled with the app, so nothing else needs installing.

<details>
<summary>Building it yourself</summary>

You need Visual Studio 2022 (C++ desktop workload), Qt 6.8 for MSVC 2022 64-bit with Qt Multimedia, CMake and Python 3:

```bat
cmake -S windows -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build
build\bin\DynamicIsland.exe
```

`DynamicIsland.exe --selftest` shows every face of the island once and fails on any QML warning. The GitHub Actions workflow `windows.yml` builds, tests and packages it.

</details>

## How it works

`shared/` holds the island itself; `plasma5/` and `plasma6/` connect it to each Plasma version, and `install.sh` merges them. `gnome/` is the GNOME Shell extension. `windows/` is the Windows app: it loads `shared/` as it is, with small stand-ins for the few KDE parts it uses. On KDE the island is drawn in a fixed-size, click-through window so it can change shape smoothly, with a small invisible window over the pill for clicks and scrolling.

## Credits

Adhkar from [Seen-Arabic/Morning-And-Evening-Adhkar-DB](https://github.com/Seen-Arabic/Morning-And-Evening-Adhkar-DB) (MIT). Quran text from the [Tanzil Project](https://tanzil.net) (CC BY 3.0), unchanged. `tools/adhkar/build.py` builds the island's data from them.

## License

GPL-2.0-or-later · by Eslam Mohamed
