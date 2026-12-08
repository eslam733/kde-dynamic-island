# Store listings

Texts for the KDE Store (store.kde.org) and GNOME Extensions (extensions.gnome.org).
Packages come from `tools/build-packages.sh` (in `dist/`).

Published (1 December 2026): KDE Store [Plasma 6](https://store.kde.org/p/2383205/) and
[Plasma 5](https://store.kde.org/p/2383207/) (account eslam-sprints); GNOME
[extension 12102](https://extensions.gnome.org/extension/12102/dynamic-island/) (account eslam73333, in review).
To release an update: bump "Version" in plasma5/6 metadata.json and "version-name" in the GNOME
metadata.json, run the build script, then upload the new file on each listing's Edit → Files page.

## KDE Store

- **Title:** Dynamic Island
- **Category:** Plasma 6 Extensions → Plasma 6 Applets (file: `dynamic-island-plasma6-<version>.plasmoid`);
  a second entry in Plasma 5 Extensions → Plasma 5 Applets (file: `dynamic-island-plasma5-<version>.plasmoid`)
- **Licence:** GPL-2.0-or-later
- **Links:** homepage https://kde-dynamic-island.vercel.app, source https://github.com/eslam733/kde-dynamic-island
- **Tags:** dynamic island, notifications, music, media, osd, prayer times, claude, productivity
- **Screenshots:** screenshots/idle.png, notification.png, call.png, claude-approval.png, quick-toggles.png, prayer.png

**Summary (one line):**
An iPhone-style Dynamic Island for Plasma: music, calls, meetings, notifications, timers, prayer times and Claude Code in a black pill at the top of the screen.

**Description:**

A black pill at the top centre of the screen that shows what is happening right now, then gets out of the way. It changes shape with a springy animation.

- Music from any player: album art, scrolling title, live sound bars, synced lyrics, controls.
- Calls: a green pill with a timer and a mute button. Meetings: a heads-up before each one from your calendar's private link, with a Join button.
- Notifications in the island instead of KDE's pop-ups, with the app's buttons. Volume and brightness bar, downloads and download speed, screen recording, keyboard layout and Caps Lock.
- Focus timer, timers, health reminders (water, stand up, eyes), a water counter and an end-of-day summary.
- Prayer times for your location with a soft chime or your own adhan, Hijri date, prayer tracker and Ramadan countdowns. Optional adhkar and Quran verses, the morning and evening adhkar, and a tasbeeh counter.
- Claude Code (optional, off by default): see what Claude is doing, answer its permission questions with Allow / Deny, ask it something with Meta+C, and see your usage.
- Arabic interface (right to left), one island per screen, quick toggles, phone battery via KDE Connect.

After adding it: right-click the desktop → Add Widgets → Dynamic Island, and drop it anywhere (it draws itself at the top of the screen). On first start it adds "Dynamic Island Settings" to the start menu and offers to replace KDE's own volume pop-up.

Before removing it: if you turned on Claude Code, turn it off in the settings first, so its hooks are taken out of ~/.claude/settings.json. To turn KDE's volume pop-up back on: `kwriteconfig6 --file plasmarc --group OSD --key Enabled --delete` (Plasma 5: kwriteconfig5).

Tested on Plasma 5.27 (X11) and Plasma 6.8 (Wayland). Source, issues and a GNOME version: https://github.com/eslam733/kde-dynamic-island

## GNOME Extensions

- **File:** `dynamic-island@eslam733.github.io.shell-extension.zip` (GNOME 46–51)
- **Description (from metadata.json, shown on the site):** An iPhone-style Dynamic Island: a black pill at the top centre of the screen that shows the time and battery, music, notifications, volume and brightness, a timer, health reminders and prayer times.
- **Notes for the reviewer:**
  - The extension also runs in the `unlock-dialog` session mode so a running timer and the reminder/prayer schedules survive locking the screen; the island hides itself while the screen is locked.
  - It injects into `MessageTray._showNotification` and `osdWindowManager.show` (InjectionManager) to show notifications and the volume/brightness level in the island; `disable()` undoes everything.
  - Network use: ipinfo.io (rough location for prayer times), AlAdhan (Hijri date), LRCLIB (lyrics), and the user's own calendar link; each can be turned off.
