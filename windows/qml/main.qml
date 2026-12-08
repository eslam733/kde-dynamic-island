/*
 * Dynamic Island — Windows build.
 * `sys` turns the Windows backends (C++, module DynamicIsland.Windows) into the plain
 * properties, signals and functions the shared Logic.qml expects, like plasma6's main.qml.
 * One IslandWindows per screen hosts the shared IslandView.
 */
import QtQuick
import DynamicIsland.Windows
import "../ui"
import "commands.js" as Commands

Item {
    id: root

    Logic {
        id: logic
        src: sys
        cfg: settings
        screenGeometry: root.islandScreens.length ? root.islandScreens[0] : Qt.rect(0, 0, 1920, 1080)
    }

    // The global shortcut opens Ask Claude, or the island (Win+C belongs to Windows).
    HotKey {
        sequence: "Win+Alt+C"
        onActivated: logic.shortcutPressed()
    }

    Autostart { id: autostart }

    Connections {
        target: tray
        function onSettingsRequested() { sys.openSettings(); }
        function onToggleRequested() { logic.expanded = !logic.expanded; }
        function onHideRequested() { root.hiddenUntil = Date.now() + 3600 * 1000; }
    }
    property double hiddenUntil: 0
    property double now: Date.now()
    Timer { interval: 30000; repeat: true; running: root.hiddenUntil > 0; onTriggered: root.now = Date.now() }
    readonly property bool hiddenByUser: hiddenUntil > now

    SettingsWindow {
        id: settingsDialog
        island: logic
        autostart: autostart
    }

    Item {
        id: sys

        // ---------------------------------------------------------- music
        Media { id: media }
        readonly property bool hasPlayer: media.hasPlayer
        readonly property bool isPlaying: media.isPlaying
        readonly property string trackTitle: media.trackTitle
        readonly property string trackArtist: media.trackArtist
        readonly property string artUrl: media.artUrl
        readonly property double trackLength: media.trackLength
        readonly property string playerIcon: media.playerIcon
        readonly property string playerName: media.playerName
        readonly property bool canSeek: media.canSeek
        readonly property real rate: media.rate
        readonly property double positionBase: media.positionBase
        readonly property double positionStamp: media.positionStamp
        readonly property var players: media.players
        readonly property string currentPlayerId: media.currentPlayerId
        readonly property var shuffle: media.shuffle
        readonly property var loopStatus: media.loopStatus
        function requestPosition() { media.requestPosition(); }
        function playPause() { media.playPause(); }
        function previousTrack() { media.previousTrack(); }
        function nextTrack() { media.nextTrack(); }
        function raisePlayer() { media.raisePlayer(); }
        function seekTo(microseconds) { media.seekTo(microseconds); }
        function selectPlayer(id) { media.selectPlayer(id); }
        function toggleShuffle() { media.toggleShuffle(); }
        function cycleLoop() { media.cycleLoop(); }

        // ---------------------------------------------------------- notifications (phase 2: MSIX)
        signal notificationArrived(var toast)
        function expireNotification(entry) {}
        function invokeNotification(entry) {}
        function invokeNotificationAction(entry, actionName) {}
        function setKdePopupsHidden(hidden) {}
        function openSettings() { settingsDialog.open(); }

        // ---------------------------------------------------------- volume & microphone
        Audio {
            id: audio
            metering: logic.isPlaying && (logic.mode === "music" || logic.mode === "expanded")
            onVolumeTouched: sys.volumeTouched()
        }
        signal volumeTouched()
        readonly property int volumePercent: audio.volumePercent
        readonly property bool muted: audio.muted
        function setVolumePercent(percent) { audio.setVolumePercent(percent); }
        readonly property bool micActive: audio.micActive
        readonly property string micClient: audio.micClient
        readonly property real audioLevel: audio.audioLevel
        readonly property bool micAvailable: audio.micAvailable
        readonly property bool micMuted: audio.micMuted
        function toggleMicMute() { audio.toggleMicMute(); }

        // ---------------------------------------------------------- downloads (not on Windows yet)
        signal jobFinished(string title, string icon, bool failed)
        readonly property bool jobActive: false
        readonly property int jobPercent: 0
        readonly property string jobTitle: ""
        readonly property string jobIcon: ""

        // ---------------------------------------------------------- battery & brightness
        Power { id: power }
        signal brightnessTouched(int percent)
        readonly property int batteryPercent: power.batteryPercent
        readonly property var pluggedIn: power.pluggedIn
        readonly property string batteryState: power.batteryState

        // ---------------------------------------------------------- Bluetooth
        Bluetooth {
            id: bluetooth
            onBluetoothChanged: (name, icon, connected, batteryPercent) =>
                sys.bluetoothChanged(name, icon, connected, batteryPercent)
        }
        signal bluetoothChanged(string name, string icon, bool connected, int batteryPercent)
        readonly property bool bluetoothAvailable: bluetooth.bluetoothAvailable
        readonly property bool bluetoothOn: bluetooth.bluetoothOn
        function setBluetooth(on) { bluetooth.setBluetooth(on); }

        // ---------------------------------------------------------- network
        Network {
            id: network
            onNetworkTouched: sys.networkTouched()
        }
        signal networkTouched()
        readonly property string networkStatus: network.networkStatus
        readonly property string activeConnections: network.activeConnections
        readonly property bool wifiAvailable: network.wifiAvailable
        readonly property bool wifiOn: network.wifiOn
        function setWifi(on) { network.setWifi(on); }

        // ---------------------------------------------------------- keyboard, clipboard, night light
        SystemInfo { id: system }
        readonly property int keyboardLayoutCount: system.keyboardLayoutCount
        readonly property string keyboardLayout: system.keyboardLayout
        readonly property bool capsLock: system.capsLock
        signal copied(string text, bool isImage)
        function setClipboard(text) {}
        readonly property bool nightLightAvailable: false
        readonly property bool nightLightOn: false
        function toggleNightLight() {}

        // ---------------------------------------------------------- commands
        // Logic asks for Linux commands; commands.js says which ones mean something here.
        Shell { id: shell }
        function run(command, callback) {
            const action = Commands.route(String(command || ""), { python: pythonPath });
            const done = callback || function () {};
            switch (action.kind) {
            case "process":
                if (action.args.indexOf("focus") !== -1) {
                    system.allowForeground();   // the helper may bring the terminal forward
                }
                shell.start(action.program, action.args, done);
                return;
            case "sound":
                shell.playSound(action.file);
                Qt.callLater(done, "");
                return;
            case "idle":
                // Answered like the D-Bus calls Logic was written for.
                Qt.callLater(done, "method return\n   uint32 " + Math.round(system.idleMs())
                             + "\nmethod return\n   boolean " + (system.locked() ? "true" : "false") + "\n");
                return;
            default:
                Qt.callLater(done, "");
            }
        }
    }

    // ------------------------------------------------------------------ windows
    // One island on the main screen, or one per screen when "show on every screen" is on.
    readonly property var islandScreens: {
        const screens = Qt.application.screens;
        const rects = [];
        const count = settings.allScreens ? screens.length : Math.min(1, screens.length);
        for (let i = 0; i < count; ++i) {
            rects.push(Qt.rect(screens[i].virtualX, screens[i].virtualY, screens[i].width, screens[i].height));
        }
        return rects;
    }
    Instantiator {
        model: root.islandScreens
        delegate: IslandWindows {
            required property var modelData
            required property int index
            island: logic
            screenRect: modelData
            primary: index === 0
            hiddenByUser: root.hiddenByUser
        }
    }

    // ------------------------------------------------------------------ self-test
    // Shows every face once, so a missing shim or icon shows up as a warning (and fails the test).
    Loader {
        active: selfTest
        sourceComponent: SelfTest { island: logic; settingsWindow: settingsDialog; camera: shell; battery: power; player: media
                                     onFinished: selfTestControl.done() }
    }
}
