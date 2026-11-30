# Dynamic Island for KDE Plasma

An iPhone-style Dynamic Island for KDE Plasma 5 on X11. It's a black pill at the top centre of the screen that changes shape to show what's going on: the time and battery, music, notifications, volume and brightness, timers, and health reminders.

<p align="center">
  <img src="screenshots/idle.png" alt="Idle: clock and battery" height="28">
  &nbsp;
  <img src="screenshots/timer.png" alt="Timer running" height="30">
  &nbsp;
  <img src="screenshots/volume.png" alt="Volume" height="36">
</p>
<p align="center"><img src="screenshots/notification.png" alt="Notification" width="398"></p>
<p align="center"><img src="screenshots/reminder.png" alt="Health reminder" width="398"></p>
<p align="center"><img src="screenshots/expanded.png" alt="Expanded panel" width="438"></p>

## What it shows

| When… | The island shows |
|---|---|
| Nothing is happening | The time and battery level |
| Music is playing (any MPRIS player: Spotify, browsers, VLC…) | Album art and dancing bars. Click it for title, artist, a progress bar (click to seek) and previous / play-pause / next |
| A notification arrives | App icon, title and text. Click to open it, right-click to dismiss, hover to keep it on screen |
| You change volume or brightness | A slim level bar |
| A microphone is recording | A green dot |
| The charger is plugged in or out, or the battery drops to 20% / 10% / 5% | A short message |
| A Bluetooth device connects or disconnects | A short message (with its battery level if it reports one) |
| The network connects or drops | A short message |
| It's time to drink water, stand up, rest your eyes or check your posture | A health reminder |

You can also:
- **Click the island** to open the clock, battery and 1 / 5 / 15 / 25-minute timer buttons. A running timer shows a countdown ring.
- **Scroll** over it to change the volume.
- **Middle-click** it to play or pause.

### Health reminders

| Reminder | Default |
|---|---|
| 💧 Drink water | every 60 minutes |
| 🧍 Stand up and move | every 45 minutes |
| 👀 Rest your eyes | every 30 minutes |
| 🪑 Check your posture | off |

Reminders pause while you're away (5 minutes without keyboard or mouse input, or the screen is locked). They also wait while your microphone is in use, which usually means you're on a call. A break of 5 minutes or more counts as standing up and resting your eyes, so those timers start over when you come back.

## Requirements

- KDE Plasma 5.27 on X11 (tested on Ubuntu 24.04 / Kubuntu)
- `kpackagetool5`, `kwriteconfig5`, `qdbus` (they come with Plasma)
- `pw-play` for the timer sound (part of PipeWire)

## Install / update / remove

```bash
git clone https://github.com/eslam733/kde-dynamic-island.git
cd kde-dynamic-island
./install.sh     # installs or updates the widget, adds it to the desktop and the start menu, restarts the Plasma shell
./uninstall.sh   # removes it and gives KDE its own pop-ups back
```

## Settings

Open the start menu and search for **Dynamic Island Settings** (it's in the Settings category).

- Hide KDE's own notification pop-ups
- Hide the island when nothing is happening
- Distance from the top of the screen
- Turn the health reminders on or off and set each interval (0 = off)

## What it changes in KDE

- **KDE's own volume and brightness pop-up is turned off** (`plasmarc` → `[OSD] Enabled=false`) so you don't see both. `uninstall.sh` turns it back on.
- **Do Not Disturb is switched on "until 2100".** Plasma has no setting that hides only its notification pop-ups, so this is how they're hidden while the island shows each notification. Notifications still go to the bell's history. Untick "Hide KDE's own popups" in Dynamic Island Settings to get KDE's pop-ups back.

## How it works

It's a Plasma widget (`org.eslam.dynamicisland`) that opens two small always-on-top windows:

- **A drawing window.** It has a fixed size and lets clicks pass through it, so the pill can change shape smoothly without the window ever moving or resizing.
- **A click window.** It's invisible and sits exactly over the pill to catch clicks, hover and scrolling.

The island gets its data from KDE's own modules: the MPRIS data engine (music), `org.kde.notificationmanager` (notifications), `org.kde.plasma.private.volume` (volume and microphone), the `powermanagement` data engine (battery and brightness), BluezQt (Bluetooth) and plasma-nm (network).

## License

GPL-2.0-or-later
