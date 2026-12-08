/*
 * Dynamic Island — Plasma 6 build (X11 and Wayland).
 * `sys` turns Plasma 6's modules into the plain properties, signals and functions that the
 * shared Logic.qml expects; two Plasma dialogs host the shared IslandView. Dialogs of the
 * "notification" type can be placed anywhere on Wayland (plain windows can't).
 */
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.mpris as Mpris
import org.kde.notificationmanager as NotificationManager
import org.kde.plasma.private.volume as Vol
import org.kde.bluezqt as BluezQt
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.plasma.workspace.keyboardlayout as KbLayout

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    // The global shortcut opens Ask Claude (below), not the widget's own popup.
    activationTogglesExpanded: false
    preferredRepresentation: compactRepresentation
    compactRepresentation: Item {
        Layout.preferredWidth: 1
        Layout.preferredHeight: 1
    }

    Logic {
        id: logic
        src: sys
        cfg: Plasmoid.configuration
        screenGeometry: root.screenGeometry
        // KWin keeps the island's windows under a full-screen window, so nothing can show over a film.
        canShowOverFullScreen: false
    }

    // The widget's global shortcut (Settings → Keyboard Shortcuts) opens Ask Claude, or the island.
    // Meta+C is set once by default; Meta+Space is the usual keyboard-layout switch.
    Connections {
        target: Plasmoid
        function onActivated() { logic.shortcutPressed(); }
    }
    Timer {
        interval: 2000
        running: !Plasmoid.configuration.shortcutSet
        onTriggered: {
            Plasmoid.globalShortcut = "Meta+C";
            Plasmoid.configuration.shortcutSet = true;
        }
    }

    Item {
        id: sys

        // ---------------------------------------------------------- music
        Mpris.Mpris2Model { id: mpris2Model }
        readonly property var player: mpris2Model.currentPlayer
        // Browsers stay registered as "Stopped" players with no song after a tab played media;
        // only count a player that has something loaded.
        readonly property bool hasPlayer: !!player && (player.track || "") !== ""
            && player.playbackStatus !== Mpris.PlaybackStatus.Stopped && !finishedClip
        // A tab sound that played to its end stays "Paused" at the end; that's finished, not music.
        readonly property bool finishedClip: !!player && player.playbackStatus === Mpris.PlaybackStatus.Paused
            && player.length > 0 && player.position >= player.length - 1500000
        readonly property bool isPlaying: !!player && player.playbackStatus === Mpris.PlaybackStatus.Playing
        readonly property string trackTitle: player ? (player.track || "") : ""
        readonly property string trackArtist: player ? (player.artist || "") : ""
        readonly property string artUrl: player ? (player.artUrl || "") : ""
        readonly property double trackLength: player ? (player.length || 0) : 0
        readonly property string playerIcon: player ? (player.iconName || "media-playback-start") : ""
        readonly property string playerName: player ? (player.identity || "") : ""
        readonly property bool canSeek: !!player && player.canSeek
        readonly property real rate: player ? (player.rate || 1) : 1
        property double positionBase: 0
        property double positionStamp: Date.now()

        function takePosition() {
            positionBase = player ? player.position : 0;
            positionStamp = Date.now();
        }
        onPlayerChanged: takePosition()
        Connections {
            target: sys.player
            ignoreUnknownSignals: true
            function onPositionChanged() { sys.takePosition(); }
        }

        function requestPosition() { if (player) player.updatePosition(); }
        function playPause() { if (player) player.PlayPause(); }
        function previousTrack() { if (player) player.Previous(); }
        function nextTrack() { if (player) player.Next(); }
        function raisePlayer() { if (player) player.Raise(); }
        function seekTo(microseconds) { if (player) player.position = microseconds; }

        // All players, for switching which one the island follows. The model's first entry is
        // Plasma's "choose automatically" entry, a copy of the active player; it is left out.
        property var players: []
        Instantiator {
            id: playerEntries
            model: mpris2Model
            delegate: QtObject {
                readonly property int entryIndex: index
                readonly property string identity: model.identity || ""
                readonly property bool multiplexer: model.isMultiplexer === true
            }
            onObjectAdded: Qt.callLater(sys.updatePlayers)
            onObjectRemoved: Qt.callLater(sys.updatePlayers)
        }
        function updatePlayers() {
            const list = [];
            for (let i = 0; i < playerEntries.count; ++i) {
                const p = playerEntries.objectAt(i);
                if (p && !p.multiplexer) list.push({ id: String(p.entryIndex), name: p.identity });
            }
            players = list;
        }
        // While the automatic entry is current, the chip of the player it follows is highlighted.
        readonly property string currentPlayerId: {
            const list = players;   // read first, so this re-runs when the entries are ready
            const current = playerEntries.objectAt(mpris2Model.currentIndex);
            if (current && current.multiplexer) {
                const followed = list.find(p => p.name === current.identity);
                if (followed) return followed.id;
            }
            return String(mpris2Model.currentIndex);
        }
        function selectPlayer(id) { mpris2Model.currentIndex = parseInt(id, 10); }
        readonly property var shuffle: !player || player.shuffle === Mpris.ShuffleStatus.Unknown ? undefined
            : player.shuffle === Mpris.ShuffleStatus.On
        readonly property var loopStatus: !player || player.loopStatus === Mpris.LoopStatus.Unknown ? undefined
            : player.loopStatus === Mpris.LoopStatus.Track ? "Track"
            : player.loopStatus === Mpris.LoopStatus.Playlist ? "Playlist" : "None"
        function toggleShuffle() {
            if (player) player.shuffle = shuffle ? Mpris.ShuffleStatus.Off : Mpris.ShuffleStatus.On;
        }
        function cycleLoop() {
            if (!player) return;
            player.loopStatus = loopStatus === "None" ? Mpris.LoopStatus.Playlist
                : loopStatus === "Playlist" ? Mpris.LoopStatus.Track : Mpris.LoopStatus.None;
        }

        // ---------------------------------------------------------- notifications
        signal notificationArrived(var toast)

        NotificationManager.Settings { id: notificationSettings }
        NotificationManager.Notifications {
            id: notifications
            showExpired: false
            showDismissed: false
            showJobs: false
            sortMode: NotificationManager.Notifications.SortByDate
            groupMode: NotificationManager.Notifications.GroupDisabled
        }
        property var seenNotifications: ({})
        Instantiator {
            model: notifications
            delegate: QtObject {
                readonly property int row: index
                readonly property var notificationId: model.notificationId
                readonly property bool hasDefaultAction: model.hasDefaultAction || false
                readonly property var actionNames: model.actionNames || []
                Component.onCompleted: sys.onNotificationAdded(this, model)
            }
        }
        function onNotificationAdded(entry, model) {
            const id = entry.notificationId;
            if (seenNotifications[id]) {
                return;
            }
            seenNotifications[id] = true;
            if (!logic.ready || model.type !== NotificationManager.Notifications.NotificationType) {
                return;
            }
            // Up to two buttons from the app (e.g. "Mute", "Reply"), not counting the default action.
            const names = model.actionNames || [];
            const labels = model.actionLabels || [];
            const actions = [];
            for (let i = 0; i < names.length && actions.length < 2; ++i) {
                if (names[i] && names[i] !== "default" && labels[i]) {
                    actions.push({ name: names[i], label: labels[i] });
                }
            }
            const urls = (model.urls || []).map(function (u) { return u.toString(); });
            notificationArrived({
                image: model.image || null,
                desktopEntry: model.desktopEntry || "",
                urls: urls,
                actions: actions,
                icon: model.iconName || model.applicationIconName || "preferences-desktop-notification",
                caption: model.applicationName || "",
                title: model.summary || model.applicationName || "",
                body: model.body || "",
                accent: model.urgency === NotificationManager.Notifications.CriticalUrgency ? "#ff453a" : "",
                notification: entry,
            });
        }
        function notificationIndex(entry) {
            // The entry is destroyed when its row disappears; its row stays current otherwise.
            try {
                return entry && entry.row >= 0 ? notifications.index(entry.row, 0) : null;
            } catch (e) {
                return null;
            }
        }
        function expireNotification(entry) {
            const idx = notificationIndex(entry);
            if (idx) {
                notifications.expire(idx);
            }
        }
        function invokeNotification(entry) {
            const idx = notificationIndex(entry);
            if (!idx) {
                return;
            }
            if (entry.hasDefaultAction) {
                notifications.invokeDefaultAction(idx, NotificationManager.Notifications.Close);
            } else {
                notifications.expire(idx);
            }
        }
        function invokeNotificationAction(entry, actionName) {
            const idx = notificationIndex(entry);
            if (idx) {
                notifications.invokeAction(idx, actionName, NotificationManager.Notifications.Close);
            }
        }
        function setKdePopupsHidden(hidden) {
            const until = notificationSettings.notificationsInhibitedUntil;
            const ours = until && !isNaN(until.getTime()) && until.getFullYear() >= 2100;
            if (hidden && !ours) {
                notificationSettings.notificationsInhibitedUntil = new Date(2100, 0, 1);
                notificationSettings.save();
            } else if (!hidden && ours) {
                notificationSettings.notificationsInhibitedUntil = undefined;
                notificationSettings.save();
            }
        }
        function openSettings() { Plasmoid.internalAction("configure").trigger(); }

        // ---------------------------------------------------------- volume & microphone
        signal volumeTouched()
        Vol.SinkModel { id: sinkModel }
        // Plasma 6.0–6.3: SinkModel.preferredSink; later: the PreferredDevice singleton.
        readonly property var sink: sinkModel.preferredSink !== undefined
            ? sinkModel.preferredSink : Vol.PreferredDevice.sink
        readonly property int volumePercent: sink ? Math.round(sink.volume / Vol.PulseAudio.NormalVolume * 100) : 0
        readonly property bool muted: sink ? sink.muted : false
        Connections {
            target: sys.sink || null
            ignoreUnknownSignals: true
            // Later, so volumePercent has caught up (Plasma 6.8 signals before the binding updates).
            function onVolumeChanged() { Qt.callLater(sys.volumeTouched); }
            function onMutedChanged() { Qt.callLater(sys.volumeTouched); }
        }
        function setVolumePercent(percent) {
            if (sink) {
                sink.muted = false;
                sink.volume = Math.round(Vol.PulseAudio.NormalVolume * percent / 100);
            }
        }

        Vol.SourceOutputModel { id: sourceOutputs }
        property bool micActive: false
        property string micClient: ""   // the app holding the microphone, e.g. "Google Chrome"
        Instantiator {
            id: micStreams
            model: sourceOutputs
            delegate: QtObject {
                readonly property string client: model.Client ? (model.Client.name || "") : ""
                readonly property bool recording: !model.VirtualStream && !model.Corked
                    && client !== "plasmashell" && client.indexOf("pavucontrol") === -1
                onRecordingChanged: sys.updateMic()
            }
            onObjectAdded: sys.updateMic()
            onObjectRemoved: Qt.callLater(sys.updateMic)
        }
        function updateMic() {
            let active = false;
            let client = "";
            for (let i = 0; i < micStreams.count; ++i) {
                const stream = micStreams.objectAt(i);
                if (stream && stream.recording) {
                    active = true;
                    client = client || stream.client;
                }
            }
            micActive = active;
            micClient = client;
        }

        // ---------------------------------------------------------- live audio level (for the bars)
        // Only measured while the island shows the music, so nothing runs otherwise.
        Vol.VolumeMonitor {
            id: levelMeter
            target: logic.isPlaying && (logic.mode === "music" || logic.mode === "expanded") ? sys.sink : null
        }
        readonly property real audioLevel: levelMeter.target && levelMeter.available ? levelMeter.volume : -1

        // ---------------------------------------------------------- downloads & file copies (KDE "jobs")
        signal jobFinished(string title, string icon, bool failed)
        property bool jobActive: false
        property int jobPercent: 0
        property string jobTitle: ""
        property string jobIcon: ""
        NotificationManager.Notifications {
            id: jobs
            showNotifications: false
            showJobs: true
            showExpired: true
            showDismissed: true
            groupMode: NotificationManager.Notifications.GroupDisabled
        }
        Instantiator {
            id: jobEntries
            model: jobs
            delegate: QtObject {
                readonly property int state: model.jobState
                readonly property int percent: model.percentage || 0
                readonly property string title: model.summary || model.applicationName || ""
                readonly property string icon: model.applicationIconName || "folder-download"
                readonly property bool failed: !!model.jobError
                readonly property bool running: state !== NotificationManager.Notifications.JobStateStopped
                property bool wasRunning: running
                onRunningChanged: {
                    if (wasRunning && !running) {
                        sys.jobFinished(title, icon, failed);
                    }
                    wasRunning = running;
                    sys.updateJobs();
                }
                onPercentChanged: sys.updateJobs()
                onTitleChanged: sys.updateJobs()
            }
            onObjectAdded: sys.updateJobs()
            onObjectRemoved: Qt.callLater(sys.updateJobs)
        }
        function updateJobs() {
            for (let i = 0; i < jobEntries.count; ++i) {
                const job = jobEntries.objectAt(i);
                if (job && job.running) {
                    jobActive = true;
                    jobPercent = job.percent;
                    jobTitle = job.title;
                    jobIcon = job.icon;
                    return;
                }
            }
            jobActive = false;
        }

        // ---------------------------------------------------------- battery & brightness
        // Plasma 6.1+ and 6.2+ have new modules for these; 6.0 still has the old data engine.
        // Each Loader tries the new one and falls back if it can't be loaded.
        signal brightnessTouched(int percent)
        readonly property int batteryPercent: battery.item ? battery.item.percent : -1
        readonly property var pluggedIn: battery.item ? battery.item.pluggedIn : undefined
        readonly property string batteryState: battery.item ? battery.item.state : ""

        Loader {
            id: battery
            source: "Battery6.qml"
            // Plasma 6.1–6.7, then 6.8+ (the model moved), then the old data engine.
            onStatusChanged: if (status === Loader.Error)
                source = source.toString().indexOf("Battery6.qml") !== -1 ? "Battery68.qml" : "BatteryLegacy.qml"
        }
        Loader {
            id: brightness
            source: "Brightness6.qml"
            onStatusChanged: if (status === Loader.Error) source = "BrightnessLegacy.qml"
        }
        Connections {
            target: brightness.item
            function onTouched(percent) { sys.brightnessTouched(percent); }
        }

        // ---------------------------------------------------------- Bluetooth
        signal bluetoothChanged(string name, string icon, bool connected, int batteryPercent)
        property var bluetoothState: ({})
        Connections {
            target: BluezQt.Manager
            function onDeviceChanged(device) { sys.onBluetoothDevice(device); }
            function onDeviceAdded(device) { sys.onBluetoothDevice(device); }
        }
        function onBluetoothDevice(device) {
            if (!device) {
                return;
            }
            const was = bluetoothState[device.ubi];
            bluetoothState[device.ubi] = device.connected;
            if (was !== undefined && was !== device.connected) {
                bluetoothChanged(device.name, device.icon, device.connected,
                                 device.battery ? device.battery.percentage : -1);
            }
        }
        Component.onCompleted: {
            const devices = BluezQt.Manager.devices;
            for (let i = 0; i < devices.length; ++i) {
                bluetoothState[devices[i].ubi] = devices[i].connected;
            }
        }

        // ---------------------------------------------------------- network
        signal networkTouched()
        PlasmaNM.NetworkStatus { id: nmStatus }
        // Plasma 6.0–6.3 report `networkStatus`; later versions dropped it for `connectivity`.
        // Listening through Connections lets either version load.
        Connections {
            target: nmStatus
            ignoreUnknownSignals: true
            function onNetworkStatusChanged() { sys.networkTouched(); }
            function onConnectivityChanged() { sys.networkTouched(); }
            function onActiveConnectionsChanged() { sys.networkTouched(); }
        }
        readonly property string networkStatus: nmStatus.networkStatus !== undefined
            ? String(nmStatus.networkStatus) : (nmStatus.activeConnections ? "Connected" : "Disconnected")
        readonly property string activeConnections: nmStatus.activeConnections

        // ---------------------------------------------------------- keyboard layout & Caps Lock
        KbLayout.KeyboardLayout { id: kbLayout }
        readonly property int keyboardLayoutCount: kbLayout.layoutsList ? kbLayout.layoutsList.length : 0
        readonly property string keyboardLayout: {
            const list = kbLayout.layoutsList;
            const entry = list && list[kbLayout.layout];
            return entry ? (entry.longName || entry.shortName || "") : "";
        }
        // Caps Lock: Plasma 6's keyboard-indicator module, loaded so a missing module can't break the widget.
        Loader { id: capsLoader; source: "CapsLock6.qml" }
        readonly property bool capsLock: capsLoader.item ? capsLoader.item.locked : false

        // ---------------------------------------------------------- clipboard
        signal copied(string text, bool isImage)
        Loader { id: clipLoader; source: "Clipboard6.qml" }
        Connections {
            target: clipLoader.item
            function onCopied(text, isImage) { sys.copied(text, isImage); }
        }
        // Put text back on the clipboard (clipboard history); remembered so it doesn't echo as "Copied".
        function setClipboard(text) {
            if (clipLoader.item) {
                clipLoader.item.last = text;
                clipLoader.item.content = text;
            }
        }

        // ---------------------------------------------------------- quick toggles
        PlasmaNM.EnabledConnections { id: nmEnabled }
        PlasmaNM.AvailableDevices { id: nmDevices }
        PlasmaNM.Handler { id: nmHandler }
        readonly property bool wifiAvailable: nmDevices.wirelessDeviceAvailable
        readonly property bool wifiOn: nmEnabled.wirelessEnabled
        function setWifi(on) { nmHandler.enableWireless(on); }

        readonly property bool bluetoothAvailable: BluezQt.Manager.adapters.length > 0
        readonly property bool bluetoothOn: BluezQt.Manager.bluetoothOperational
        function setBluetooth(on) {
            BluezQt.Manager.bluetoothBlocked = !on;
            for (let i = 0; i < BluezQt.Manager.adapters.length; ++i) {
                BluezQt.Manager.adapters[i].powered = on;
            }
        }

        // Night light: Plasma 6.2+'s brightness module, loaded so a missing module only hides the toggle.
        Loader {
            id: nightLoader
            source: "NightLight6.qml"
            // Plasma 6.8+ only has the inhibitor.
            onStatusChanged: if (status === Loader.Error && source.toString().indexOf("NightLight68") === -1)
                source = "NightLight68.qml"
        }
        readonly property bool nightLightAvailable: !!nightLoader.item && nightLoader.item.enabled
        readonly property bool nightLightOn: nightLightAvailable && nightLoader.item.running && !nightLoader.item.inhibited
        function toggleNightLight() { if (nightLoader.item) nightLoader.item.toggleInhibition(); }

        Vol.SourceModel { id: sourceModel }
        // Plasma 6.0–6.3: SourceModel.defaultSource; later: the PreferredDevice singleton.
        readonly property var micSource: sourceModel.defaultSource !== undefined
            ? sourceModel.defaultSource : Vol.PreferredDevice.source
        readonly property bool micAvailable: !!micSource
        readonly property bool micMuted: micSource ? micSource.muted : false
        function toggleMicMute() {
            if (micSource) {
                micSource.muted = !micSource.muted;
            }
        }

        // ---------------------------------------------------------- shell commands
        P5Support.DataSource {
            id: shell
            engine: "executable"
            // A Map, not an object, as on Plasma 5: there, adding and deleting a key per command on a
            // plain object corrupted it in Qt 5's JavaScript engine after a few thousand commands.
            property var callbacks: new Map()
            onNewData: (sourceName, data) => {
                const callback = callbacks.get(sourceName);
                callbacks.delete(sourceName);
                disconnectSource(sourceName);
                if (callback) {
                    callback(data.stdout || "");
                }
            }
        }
        // Runs a shell command; `callback(stdout)` is optional.
        function run(command, callback) {
            if (shell.callbacks.has(command)) {
                return; // the same command is still running
            }
            shell.callbacks.set(command, callback || function () {});
            shell.connectSource(command);
        }
    }

    // ------------------------------------------------------------------ windows
    // One island on the desktop's screen, or one per screen when "show on every screen" is on.
    readonly property var islandScreens: {
        if (!Plasmoid.configuration.allScreens) {
            return [root.screenGeometry];
        }
        // Qt.application.screens is a list property, not a JS array, on Qt 5.
        const screens = Qt.application.screens;
        const rects = [];
        for (let i = 0; i < screens.length; ++i) {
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
        }
    }
}
