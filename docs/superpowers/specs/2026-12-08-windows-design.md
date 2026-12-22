# Dynamic Island for Windows — design

Date: 2026-12-08. Status: **draft, waiting for the owner's approval.**

## Intent

Bring the island to Windows 10/11 as a small standalone app that looks and behaves like the KDE
widget, by running the same shared QML (`shared/contents/ui/`) in a Qt 6 app with Windows
backends behind it. KDE and GNOME behaviour does not change.

## What can be reused (checked in the code)

| Piece | Runs unchanged on Windows? |
|---|---|
| `Logic.qml` (2,169 lines: modes, toasts, timers, focus, prayer, adhkar, meetings, weather, Claude) | **Yes.** It only imports QtQuick and the JS files. Network calls use `XMLHttpRequest` (ipinfo, Open-Meteo, lrclib, iCal), which Qt supports on Windows. |
| `prayer.js`, `calendar.js`, `hijri.js`, `adhkar.js`, `adhkarRules.js`, `lang.js` | **Yes**, plain JS. |
| `IslandView.qml` and the small faces (`Marquee`, `EqBars`, `ProgressRing`, `AdhkarPanel`, `ClaudePanel`, `AskBox`, `IslandMover`, `IslandMouseArea`, …) | **Yes, with shims.** They use a small slice of KDE: `Kirigami.Icon` (14×), `Kirigami.Theme/Units/Separator/ShadowedTexture`, `PC3.Label` (50×), `PC3.TextField`, `PC3.ToolButton`, `KQCA.QImageItem`. |
| `ConfigForm.qml` (settings) | **Yes, with shims**: also `Kirigami.FormLayout` and the `Kirigami.FormData` attached property. |
| `FullScreenWatch.qml` | No (uses KDE's task manager). The Windows app has its own. |
| `IslandWindows.qml` (Plasma 6) | No (PlasmaCore.Dialog), but its two-window design is copied with plain Qt windows. |
| `island-claude.py` | Mostly. Its Linux-only parts (`/proc` parent lookup, D-Bus focus, `killpg`) get Windows branches. |

**Shims instead of real KDE libraries.** `windows/` ships tiny QML modules named
`org.kde.kirigami`, `org.kde.plasma.components` and `org.kde.kquickcontrolsaddons` that implement
only the types above on top of Qt Quick Controls (about 300 lines, C++ for the attached
`FormData` property and the icon provider). Building real Kirigami for Windows (KDE Craft) would
be heavy, and Plasma Components don't build on Windows at all. Icons come from a bundled subset of
Breeze icons (LGPL, compatible with the repo's GPL-2), looked up by the same names the QML uses.

**Shell commands.** `Logic` asks `src.run(command, callback)` to run Linux shell commands for a
few optional features. On Windows, `src.run` recognises the ones that matter and answers natively;
the rest return empty output, so those features simply stay quiet:

| Linux command in Logic | Windows answer |
|---|---|
| `python3 '<island-claude.py>' …` (Claude bridge) | same script, run with the bundled Python |
| `pw-play/paplay '<sound>'` (timer end) | `QSoundEffect` |
| `dbus-send … GetSessionIdleTime / GetActive` (reminders, daily log) | `GetLastInputInfo` + lock state, printed in the same format |
| `nmcli`, `fuser`, `/sys/class/thermal`, `pkcon`, `kdeconnect-cli`, `kwriteconfig`, `konsole` | empty (feature off on Windows) |

## App shape

- `windows/` holds a Qt 6.8 LTS C++ app, `DynamicIsland.exe` (CMake, MSVC). It loads the shared
  QML from its own folder, the shims, and `windows/qml/main.qml`, which plays the role of
  `plasma6/contents/ui/main.qml`: it builds the `src` object for `Logic` from the C++ backends.
- Settings: `cfg` is a `QtCore.Settings` object with the defaults read from
  `shared/contents/config/main.xml` at build time (59 keys), stored under
  `HKCU\Software\eslam733\DynamicIsland`. The settings window hosts the shared `ConfigForm.qml`.
- Windows, per screen, like `IslandWindows.qml`:
  - a **draw window**: frameless, transparent, always on top, tool window (no taskbar button),
    `Qt.WindowTransparentForInput` (Qt maps it to `WS_EX_TRANSPARENT | WS_EX_LAYERED`), so clicks
    go through it;
  - a **click window** exactly over the pill, which takes clicks, hover and scroll but never focus
    (`WS_EX_NOACTIVATE`);
  - the **Ask Claude** box, which takes the keyboard while open.
  This gives "click-through everywhere except the pill" with no cursor polling.
- Tray icon: Settings, Pause/Hide, Quit. The global shortcut (Win+Alt+C by default, Win+C is
  taken by Windows) opens Ask Claude, through `RegisterHotKey`.
- Arabic: `Logic.language` already follows `cfg.language` or the Windows display language;
  the app sets right-to-left layout for Arabic as Plasma does. Fonts: Segoe UI and Segoe UI
  Emoji, which ship with Windows and cover Arabic.

## Windows backends (C++, one class each, exposed to QML)

| Backend | API | Feeds |
|---|---|---|
| Music | `GlobalSystemMediaTransportControlsSessionManager` (WinRT, C++/WinRT from the Windows SDK): sessions, title/artist, thumbnail (written to a temp PNG for `artUrl`), playback state, timeline (position/length), play/pause/next/previous/seek, shuffle/repeat, switching sessions | `hasPlayer`, `isPlaying`, `trackTitle`, `trackArtist`, `artUrl`, `trackLength`, `positionBase/Stamp`, `players`, `selectPlayer`, `shuffle`, `loopStatus`, … Spotify, browsers, Media Player and most apps publish here. |
| Volume | Core Audio: `IMMDeviceEnumerator` → default render device → `IAudioEndpointVolume` + `IAudioEndpointVolumeCallback`; `IAudioMeterInformation` for the live level bars; default-device changes via `IMMNotificationClient` | `volumePercent`, `muted`, `setVolumePercent`, `volumeTouched`, `audioLevel` |
| Microphone in use | `HKCU\…\CapabilityAccessManager\ConsentStore\microphone` (an entry with `LastUsedTimeStop = 0` is in use; the key name gives the app); the default capture device's mute through Core Audio | `micActive`, `micClient`, `micMuted`, `toggleMicMute`; the camera dot from `…\webcam` the same way |
| Battery | `GetSystemPowerStatus`, woken by `RegisterPowerSettingNotification` (power source, battery percentage) | `batteryPercent`, `pluggedIn`, `batteryState` → the charger and low-battery messages |
| Wi-Fi / network | `WlanRegisterNotification` (connected/disconnected + SSID), `INetworkListManager` for internet on/off; Wi-Fi on/off with `Windows.Devices.Radios` | `networkStatus`, `activeConnections`, `networkTouched`, `wifiAvailable/On`, `setWifi` |
| Bluetooth | `DeviceWatcher` on `BluetoothDevice.GetDeviceSelectorFromConnectionStatus(Connected)` and the BLE equivalent (name, connected); radio on/off with `Windows.Devices.Radios` | `bluetoothChanged`, `bluetoothAvailable/On`, `setBluetooth` |
| Full screen | per screen: `SHQueryUserNotificationState` (`QUNS_RUNNING_D3D_FULL_SCREEN`, `QUNS_PRESENTATION_MODE`, `QUNS_BUSY`), plus the foreground window covering its whole monitor (skipping the desktop, `Progman`/`WorkerW`, and the shell); checked on `EVENT_SYSTEM_FOREGROUND` and `EVENT_OBJECT_LOCATIONCHANGE` via `SetWinEventHook` | `island.setFullScreen(screenKey, on)` |
| Idle / lock | `GetLastInputInfo`, `WTSRegisterSessionNotification` | reminders and the daily log (through `src.run`) |
| Keyboard layout, Caps Lock | `GetKeyboardLayout` of the foreground thread, `GetKeyState(VK_CAPITAL)` | `keyboardLayout`, `capsLock` (cheap, included) |
| Clipboard | `QClipboard` | `copied`, `setClipboard` |
| Notifications | `UserNotificationListener` (WinRT) — **needs package identity (MSIX) and the user's permission** | **Phase 2.** Phase 1 returns no notifications; `setKdePopupsHidden` does nothing. |

Brightness (WMI `WmiMonitorBrightnessEvent`), night light, downloads ("jobs") and the
screen-recording dot are left for later; `src` reports them as unavailable.

## Claude Code

Same approach as Linux: `island-claude.py install` writes hooks and the status line into
`%USERPROFILE%\.claude\settings.json`, and the island polls `island-claude.py status`.

- Python: the installer bundles the official **Python embeddable package** (3.12, ~11 MB), so
  nothing extra is needed. Hooks are written as
  `"<install dir>\python\python.exe" "<install dir>\claude\island-claude.py" hook` (Claude Code
  on Windows runs hook commands through Git Bash or cmd; the command is quoted for both).
- `island-claude.py` gets `os.name == "nt"` branches for: the state folder
  (`%LOCALAPPDATA%\DynamicIsland\claude`), finding the Claude process's parents
  (`CreateToolhelp32Snapshot` via `ctypes` instead of `/proc`), focusing the terminal
  (`SetForegroundWindow` instead of D-Bus), and stopping an Ask run (`taskkill /T` instead of
  `killpg`). Linux code paths stay as they are.
- "Resume in a terminal" opens Windows Terminal (`wt`) or `cmd`.

## Packaging and start at login

- **Phase 1:** a per-user **Inno Setup installer** (`DynamicIsland-Setup.exe`, no admin rights)
  and a portable zip, both built by a GitHub Actions workflow on `windows-latest`
  (`windeployqt`, Qt via `jurplel/install-qt-action`). Start at login = a value under
  `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`, on by default, switchable in Settings.
  Unsigned, so SmartScreen warns once ("More info → Run anyway"); the README says so.
- **Phase 2:** an **MSIX** package (or a sparse package next to the installer) to get the package
  identity that `UserNotificationListener` needs; start at login then moves to the MSIX
  `StartupTask`. MSIX must be signed: the Microsoft Store, or a code-signing certificate.

## What stays out

- **KDE Connect** phone battery/ring (`cfg.phoneEnabled` is hidden on Windows).
- Plasma-only items: replacing the KDE OSD, KDE notification popups, `pkcon` update alerts,
  `/sys` temperatures, the Plasma global-shortcut settings.

## Phase 1 (this branch)

Music (with lyrics and album colours), timers and focus, prayer times and adhkar, meetings from
the iCal link, weather, volume and battery messages, Claude Code hooks, hide in full screen,
Arabic interface. Also cheap extras that come with the backends: Wi-Fi/Bluetooth messages, mic
dot, keyboard layout, Caps Lock.

## Testing

- Build: the GitHub Actions workflow (MSVC, Qt 6.8) produces the zip and the installer; nothing
  Windows-specific is built on the Linux laptop.
- Run: a **Windows 11 VM** (qemu + KVM, OVMF Secure Boot, `swtpm` for TPM 2.0, 4 GB RAM,
  40 GB qcow2 disk in `~/.cache/island-test/vm/`), installed unattended from the official
  Windows 11 ISO from microsoft.com (~7.5 GB, unactivated). The ISO is kept in `~/VM-images/`
  with the Fedora and neon images: read-only, listed in `~/VM-images/README.txt`, linked from
  `~/.cache/island-test/vm/`, and never downloaded twice. Driven over VNC with the existing
  `vncdotool` venv; the build is fetched from the host's `vmserver.py`.
- Each phase-1 feature gets a screenshot: music (a YouTube tab in Edge), a timer and focus, the
  prayer countdown and an adhkar card, a meeting from a test iCal file, weather, the volume and
  battery messages (the VM's battery can be faked with QEMU's ACPI battery), a Claude session
  (Claude Code installed in the VM, or a recorded hook payload), hidden behind a full-screen video,
  and the Arabic interface.
- KDE/GNOME: the shared QML is not touched except, if needed, tiny guards that are no-ops on
  Linux; `island-claude.py` Linux paths unchanged. The Plasma 5 widget is reinstalled and checked
  on the laptop before the PR.

## Risks

- Disk: the laptop has ~33 GB free. ISO 7.5 GB + VM disk ~20 GB fits, but only just.
- GSMTC gives no position for some apps (browsers update it rarely); the progress bar then
  estimates from the last update, as on Linux.
- Qt's `WindowTransparentForInput` on a translucent window must be verified on Windows 11 with
  DWM; fallback is toggling `WS_EX_TRANSPARENT` ourselves.
