# Dynamic Island for KDE Plasma

**Website and live demo: [kde-dynamic-island.vercel.app](https://kde-dynamic-island.vercel.app)**

An iPhone-style Dynamic Island for KDE Plasma 5 and Plasma 6 (X11 and Wayland). It's a black pill at the top centre of the screen that changes shape to show what's going on: the time and battery, music, notifications, volume and brightness, timers, and health reminders.

There is also a version for GNOME (Ubuntu's default desktop): see [GNOME](#gnome-ubuntus-default-desktop).

<p align="center">
  <img src="screenshots/idle.png" alt="Idle: clock and battery" height="28">
  &nbsp;
  <img src="screenshots/timer.png" alt="Timer running" height="30">
  &nbsp;
  <img src="screenshots/volume.png" alt="Volume" height="36">
</p>
<p align="center"><img src="screenshots/idle-prayer.png" alt="Idle with next prayer" height="28"></p>
<p align="center"><img src="screenshots/prayer.png" alt="Prayer heads-up" width="398"></p>
<p align="center"><img src="screenshots/notification.png" alt="Notification" width="398"></p>
<p align="center"><img src="screenshots/reminder.png" alt="Health reminder" width="398"></p>
<p align="center"><img src="screenshots/expanded.png" alt="Expanded panel" width="438"></p>

## What it shows

| When… | The island shows |
|---|---|
| Nothing is happening | The time and battery level |
| Music is playing (any MPRIS player: Spotify, browsers, VLC…) | Album art, the song title and artist (sliding when they're long) and bars that follow the real sound level, tinted with the album art's colour. Click it for synced lyrics, a progress bar (click to seek) and previous / play-pause / next |
| A download or file copy is running (Dolphin, browsers with Plasma Browser Integration, …) | The app icon, the file name, the percentage and a progress ring, then "Done" |
| A notification arrives | App icon, title and text. Click to open it, right-click to dismiss, hover to keep it on screen |
| You change volume or brightness | A slim level bar |
| A microphone is recording | A green dot |
| The charger is plugged in or out, the battery is fully charged, or it drops to 20% / 10% / 5% | A short message |
| A Bluetooth device connects or disconnects | A short message (with its battery level if it reports one) |
| The network or a VPN connects or drops | A short message |
| It's time to drink water, stand up, rest your eyes or check your posture | A health reminder |
| A meeting is coming up (Google Calendar or any calendar with an iCal link) | 📅 A heads-up 10 minutes before and "Starting now" when it begins. Click either to join the Google Meet, Zoom or Teams call. The idle island counts down ("Standup in 4m") |
| A prayer is coming up or its time has come | 🕌 A heads-up 10 minutes before, then "It's time for Asr" with a soft chime |

You can also:
- **Click the island** to open the clock, battery and 1 / 5 / 15 / 25-minute timer buttons. A running timer shows a countdown ring.
- **Scroll** over it to change the volume.
- **Middle-click** it to play or pause.
- **Swipe sideways** on a notification (touchpad or sideways scroll) to slide it away.
- **Drag down** on the small island to open it; **drag up** to close it or dismiss a notification.

### Meetings

1. In Google Calendar on the web, open **Settings**, choose your calendar on the left, scroll to **Integrate calendar**, and copy **Secret address in iCal format**.
2. Open **Dynamic Island Settings** and paste it into **Calendar link** under **Meetings**.

The island downloads the calendar every 10 minutes. It handles recurring meetings, time zones, cancelled meetings and meetings you've declined. The link stays on your computer, but anyone who has it can read your calendar, so don't share it. Other calendars that offer an iCal (.ics) link work too.

### Synced lyrics

When a song is playing, the island looks it up on [LRCLIB](https://lrclib.net), a free lyrics database, and shows the current line in the open music panel. Only the song's title and artist are sent. You can turn this off in the settings.

### Health reminders

| Reminder | Default |
|---|---|
| 💧 Drink water | every 60 minutes |
| 🧍 Stand up and move | every 45 minutes |
| 👀 Rest your eyes | every 30 minutes |
| 🪑 Check your posture | off |

Reminders pause while you're away (5 minutes without keyboard or mouse input, or the screen is locked). They also wait while your microphone is in use, which usually means you're on a call. A break of 5 minutes or more counts as standing up and resting your eyes, so those timers start over when you come back.

### Prayer times

During the 30 minutes before each prayer, the idle island shows a countdown such as "Maghrib in 25m" (you can change the 30 minutes in the settings). A heads-up appears 10 minutes before each prayer, and at prayer time the island shows "It's time for …" for a minute with a soft chime.

- **Location** is detected automatically from your internet connection (an [ipinfo.io](https://ipinfo.io) lookup, which sees your public IP address). It's checked at most twice a day and saved, so prayer times keep working offline.
- **Times are calculated on the laptop.** They match [AlAdhan](https://aladhan.com) to the minute for Cairo, Makkah, New York and Karachi. London's Asr in late November came out 2 minutes early.
- **The calculation method follows your country:** Egyptian General Authority (Egypt and nearby), Umm al-Qura (Saudi Arabia), Dubai, Kuwait, Qatar, Diyanet (Turkey), Karachi with Hanafi Asr (Pakistan, India, Bangladesh, Afghanistan), ISNA (US and Canada), JAKIM/Kemenag/MUIS (Southeast Asia), and Muslim World League everywhere else.

## Requirements

- **KDE Plasma 5.27** on X11. Tested on Ubuntu 24.04.
- **KDE Plasma 6.0 or newer**, on X11 or Wayland. This build was written against KDE's Plasma 6.0–6.3 source code but hasn't been run on a real Plasma 6 machine yet. If something doesn't show up, please [open an issue](https://github.com/eslam733/kde-dynamic-island/issues) with the output of `journalctl --user -u plasma-plasmashell | grep dynamicisland`.
- `pw-play` (PipeWire) or `paplay` (PulseAudio) for the timer and prayer sounds, and `nmcli` (NetworkManager) for VPN alerts.

`install.sh` detects your Plasma version and installs the matching build.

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
- Meetings: your calendar link and how many minutes before a meeting the heads-up appears
- Synced lyrics on or off
- Turn the health reminders on or off and set each interval (0 = off)
- Prayer times on or off, how long before a prayer the countdown appears, heads-up minutes, chime (and the detected location and calculation method)

## What it changes in KDE

- **KDE's own volume and brightness pop-up is turned off** (`plasmarc` → `[OSD] Enabled=false`) so you don't see both. `uninstall.sh` turns it back on.
- **Do Not Disturb is switched on "until 2100".** Plasma has no setting that hides only its notification pop-ups, so this is how they're hidden while the island shows each notification. Notifications still go to the bell's history. Untick "Hide KDE's own popups" in Dynamic Island Settings to get KDE's pop-ups back.

## How it works

It's a Plasma widget (`org.eslam.dynamicisland`). The code is split into three folders:

- `shared/`: the island itself, plus the reminders, prayer times and settings form (works on Qt 5 and Qt 6).
- `plasma5/` and `plasma6/`: a small `main.qml` for each Plasma version that connects that version's music, notification, battery and brightness APIs to the shared code. `install.sh` merges `shared/` with the matching folder.

The widget opens two small always-on-top windows:

- **A drawing window.** It has a fixed size and lets clicks pass through it, so the pill can change shape smoothly without the window ever moving or resizing. On Plasma 6 both windows are notification-type Plasma dialogs, because that type can be placed at an exact spot on Wayland.
- **A click window.** It's invisible and sits exactly over the pill to catch clicks, hover and scrolling.

The island gets its data from KDE's own modules: MPRIS (music), `org.kde.notificationmanager` (notifications), `org.kde.plasma.private.volume` (volume and microphone), PowerDevil (battery and brightness), BluezQt (Bluetooth) and plasma-nm (network).

## GNOME (Ubuntu's default desktop)

The `gnome/` folder is a GNOME Shell extension version of the island, for **GNOME Shell 46 to 48** (Ubuntu 24.04 to 25.04). It looks and behaves like the KDE widget and sits just under GNOME's top bar.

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
- **Meetings:** in Google Calendar on the web, open **Settings**, choose your calendar on the left, scroll to **Integrate calendar**, and copy **Secret address in iCal format**. Paste it into **Calendar link** under **Meetings** in the extension's settings. As on KDE, the link stays on your computer (see [Meetings](#meetings)).
- **Remove:** `gnome-extensions uninstall dynamic-island@eslam733.github.io`

### What's the same

Everything in [What it shows](#what-it-shows) works the same way, except download progress and the live sound level (see below): the clock and battery, the meeting and prayer countdowns, meeting reminders with click-to-join, notifications (click to open, right-click or swipe to dismiss, hover to keep), volume and brightness, music with album colours, sliding titles, the open panel with synced lyrics, progress and seeking, the timer, health reminders, prayer times, charger and battery alerts, Bluetooth, network and VPN messages, the microphone dot, scrolling for volume, middle-click and dragging.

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

### How the GNOME version works

It's an ES-module GNOME Shell extension (`dynamic-island@eslam733.github.io`) drawn with St and Clutter. It gets its data from MPRIS (music), UPower (battery), GNOME Shell's own sound connection (volume and microphone), GnomeBluetooth, NetworkManager, ipinfo.io and lrclib.net (location and lyrics, as on KDE), and your calendar's iCal link (meetings). While it is on, it hooks into GNOME's notification banners and volume/brightness pop-up, and it undoes both when it's turned off.

The prayer-time math and the calendar reader are shared with the KDE version: `install.sh` builds the extension's `prayer.js` and `calendar.js` from the files of the same name in `shared/contents/ui/`.

It was tested in a nested GNOME Shell 46 (Ubuntu session) on Ubuntu 24.04, but not yet on a real GNOME login.

## Thanks

Several features (download progress, synced lyrics via LRCLIB, album-colour tints, live audio bars, swipe gestures, the springy motion) were inspired by [DynamicNotch](https://github.com/jackson-storm/DynamicNotch) for macOS. No code was copied. This project is written in QML for KDE.

## License

GPL-2.0-or-later
