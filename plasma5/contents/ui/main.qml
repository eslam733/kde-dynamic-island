/*
 * Dynamic Island — Plasma 5 build.
 * `sys` turns Plasma 5's data engines and modules into the plain properties, signals and
 * functions that the shared Logic.qml expects; the two windows host the shared IslandView.
 */
import QtQuick 2.15
import QtQuick.Window 2.15
import QtQuick.Layouts 1.15
import org.kde.plasma.plasmoid 2.0
import org.kde.plasma.core 2.0 as PlasmaCore
import org.kde.notificationmanager 1.0 as NotificationManager
import org.kde.plasma.private.volume 0.1 as Vol
import org.kde.bluezqt 1.0 as BluezQt
import org.kde.plasma.networkmanagement 0.2 as PlasmaNM
import org.kde.plasma.workspace.keyboardlayout 1.0 as KbLayout
import org.kde.kquickcontrolsaddons 2.0 as KQCA
import org.kde.plasma.private.nightcolorcontrol 1.0 as NightColor

Item {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    // The global shortcut opens Ask Claude (below), not the widget's own popup.
    Plasmoid.activationTogglesExpanded: false
    Plasmoid.preferredRepresentation: Plasmoid.compactRepresentation
    Plasmoid.compactRepresentation: Item {
        Layout.preferredWidth: 1
        Layout.preferredHeight: 1
    }

    Logic {
        id: logic
        src: sys
        cfg: Plasmoid.configuration
        screenGeometry: Plasmoid.screenGeometry
    }

    // The widget's global shortcut (Settings → Keyboard Shortcuts) opens Ask Claude, or the island.
    // Meta+C is set once by default; Meta+Space is the usual keyboard-layout switch.
    Connections {
        target: plasmoid
        function onActivated() { logic.shortcutPressed(); }
    }
    Timer {
        interval: 2000
        running: !Plasmoid.configuration.shortcutSet
        onTriggered: {
            plasmoid.globalShortcut = "Meta+C";
            Plasmoid.configuration.shortcutSet = true;
        }
    }

    Item {
        id: sys

        // ---------------------------------------------------------- music (mpris2 data engine)
        PlasmaCore.DataSource {
            id: mpris
            engine: "mpris2"
            connectedSources: sources
            readonly property var current: data[sys.currentSource] || data["@multiplex"]
            onSourceRemoved: if (source === sys.currentSource) sys.currentSource = "@multiplex"
            onNewData: {
                if (sourceName === sys.currentSource && data.Position !== undefined) {
                    sys.positionBase = data.Position;
                    sys.positionStamp = Date.now();
                }
            }
        }
        readonly property var player: mpris.current
        readonly property var metadata: player ? player.Metadata : undefined
        // Browsers stay registered as "Stopped" players with no song after a tab played media;
        // only count a player that has something loaded.
        readonly property bool hasPlayer: mpris.sources.length > 1 && !!player && !!metadata
            && player.PlaybackStatus !== "Stopped" && !!(metadata["xesam:title"] || metadata["xesam:url"])
            && !finishedClip
        // A tab sound that played to its end stays "Paused" at the end; that's finished, not music.
        readonly property bool finishedClip: !!player && !!metadata && player.PlaybackStatus === "Paused"
            && (metadata["mpris:length"] || 0) > 0 && (player.Position || 0) >= (metadata["mpris:length"] || 0) - 1500000
        readonly property bool isPlaying: hasPlayer && player.PlaybackStatus === "Playing"
        readonly property string trackTitle: metadata ? (metadata["xesam:title"] || "") : ""
        readonly property string trackArtist: metadata && metadata["xesam:artist"]
            ? [].concat(metadata["xesam:artist"]).join(", ") : ""
        readonly property string artUrl: metadata ? (metadata["mpris:artUrl"] || "") : ""
        readonly property double trackLength: metadata ? (metadata["mpris:length"] || 0) : 0
        readonly property string playerIcon: hasPlayer
            ? (player["Desktop Icon Name"] || player.DesktopEntry || "media-playback-start") : ""
        readonly property string playerName: player ? (player.Identity || "") : ""
        readonly property bool canSeek: hasPlayer && !!player.CanSeek
        readonly property real rate: (player && player.Rate) || 1
        property double positionBase: 0
        property double positionStamp: Date.now()

        function mprisCall(operation, args) {
            if (!hasPlayer) {
                return;
            }
            const service = mpris.serviceForSource(sys.currentSource);
            const op = service.operationDescription(operation);
            for (const key in (args || {})) {
                op[key] = args[key];
            }
            service.startOperationCall(op);
        }
        function requestPosition() { mprisCall("GetPosition"); }
        function playPause() { mprisCall("PlayPause"); }
        function previousTrack() { mprisCall("Previous"); }
        function nextTrack() { mprisCall("Next"); }
        function raisePlayer() { mprisCall("Raise"); }
        function seekTo(microseconds) { mprisCall("SetPosition", { microseconds: microseconds }); }

        // Which player the island follows: "@multiplex" (KDE picks the active one) or a chosen one.
        property string currentSource: "@multiplex"
        readonly property var players: {
            const list = [];
            for (const source of mpris.sources) {
                if (source !== "@multiplex" && mpris.data[source]) {
                    list.push({ id: source, name: mpris.data[source].Identity || source });
                }
            }
            return list;
        }
        readonly property string currentPlayerId: currentSource === "@multiplex"
            ? (mpris.data["@multiplex"] ? (mpris.data["@multiplex"]["Source Name"] || "") : "") : currentSource
        function selectPlayer(id) { currentSource = id; requestPosition(); }
        readonly property var shuffle: player && typeof player.Shuffle === "boolean" ? player.Shuffle : undefined
        readonly property var loopStatus: player && typeof player.LoopStatus === "string" ? player.LoopStatus : undefined
        function toggleShuffle() { mprisCall("SetShuffle", { on: !shuffle }); }
        function cycleLoop() {
            const next = { "None": "Playlist", "Playlist": "Track", "Track": "None" }[loopStatus] || "Playlist";
            mprisCall("SetLoopStatus", { status: next });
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
        function openSettings() { Plasmoid.action("configure").trigger(); }

        // ---------------------------------------------------------- volume & microphone
        signal volumeTouched()
        Vol.SinkModel { id: sinkModel }
        readonly property var sink: sinkModel.preferredSink
        readonly property int volumePercent: sink ? Math.round(sink.volume / Vol.PulseAudio.NormalVolume * 100) : 0
        readonly property bool muted: sink ? sink.muted : false
        Connections {
            target: sys.sink
            ignoreUnknownSignals: true
            function onVolumeChanged() { sys.volumeTouched(); }
            function onMutedChanged() { sys.volumeTouched(); }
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
        signal brightnessTouched(int percent)
        property int brightness: -1
        property var pluggedIn: undefined
        property int batteryPercent: -1
        property string batteryState: ""

        PlasmaCore.DataSource {
            id: power
            engine: "powermanagement"
            connectedSources: sources
            // Same dance as KDE's battery widget: sources added later need reconnecting.
            onSourceAdded: {
                disconnectSource(source);
                connectSource(source);
            }
            onSourceRemoved: disconnectSource(source)
            onNewData: sys.onPowerData(sourceName, data)
        }
        function onPowerData(source, data) {
            if (source === "PowerDevil" && data["Screen Brightness Available"]) {
                const max = data["Maximum Screen Brightness"] || 0;
                const value = data["Screen Brightness"];
                if (max > 0 && value !== undefined && value !== brightness) {
                    const firstReading = brightness < 0;
                    brightness = value;
                    if (!firstReading) {
                        brightnessTouched(Math.round(value / max * 100));
                    }
                }
            } else if (source === "Battery") {
                batteryPercent = data.Percent !== undefined ? data.Percent : -1;
                batteryState = data.State || "";
            } else if (source === "AC Adapter") {
                pluggedIn = !!data["Plugged in"];
            }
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
        PlasmaNM.NetworkStatus {
            id: nmStatus
            onNetworkStatusChanged: sys.networkTouched()
            onActiveConnectionsChanged: sys.networkTouched()
        }
        readonly property string networkStatus: nmStatus.networkStatus
        readonly property string activeConnections: nmStatus.activeConnections

        // ---------------------------------------------------------- keyboard layout & Caps Lock
        KbLayout.KeyboardLayout { id: kbLayout }
        readonly property int keyboardLayoutCount: kbLayout.layoutsList ? kbLayout.layoutsList.length : 0
        readonly property string keyboardLayout: {
            const list = kbLayout.layoutsList;
            const entry = list && list[kbLayout.layout];
            return entry ? (entry.longName || entry.shortName || "") : "";
        }
        PlasmaCore.DataSource { id: keystate; engine: "keystate"; connectedSources: ["Caps Lock"] }
        readonly property bool capsLock: !!(keystate.data["Caps Lock"] && keystate.data["Caps Lock"].Locked)

        // ---------------------------------------------------------- clipboard
        signal copied(string text, bool isImage)
        KQCA.Clipboard {
            id: clipboard
            property string last: ""
            onContentChanged: {
                const formats = clipboard.formats || [];
                // Password managers mark secrets; never show those.
                if (formats.indexOf("x-kde-passwordManagerHint") !== -1) {
                    return;
                }
                const isImage = formats.some(function (f) { return f.indexOf("image/") === 0; });
                const text = isImage ? "" : String(clipboard.contentFormat("text/plain") || "");
                const key = isImage ? "image:" + formats.join(",") : text;
                if (key === last) {
                    return;
                }
                last = key;
                sys.copied(text, isImage);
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
            // Same as KDE's Bluetooth widget: unblock, then power the adapters.
            BluezQt.Manager.bluetoothBlocked = !on;
            for (let i = 0; i < BluezQt.Manager.adapters.length; ++i) {
                BluezQt.Manager.adapters[i].powered = on;
            }
        }

        NightColor.Monitor { id: nightMonitor }
        NightColor.Inhibitor { id: nightInhibitor }
        readonly property bool nightLightAvailable: nightMonitor.available && nightMonitor.enabled
        readonly property bool nightLightOn: nightLightAvailable && nightInhibitor.state !== NightColor.Inhibitor.Inhibited
            && nightInhibitor.state !== NightColor.Inhibitor.Inhibiting
        function toggleNightLight() {
            if (nightInhibitor.state === NightColor.Inhibitor.Inhibited || nightInhibitor.state === NightColor.Inhibitor.Inhibiting) {
                nightInhibitor.uninhibit();
            } else {
                nightInhibitor.inhibit();
            }
        }

        Vol.SourceModel { id: sourceModel }
        readonly property bool micAvailable: !!sourceModel.defaultSource
        readonly property bool micMuted: sourceModel.defaultSource ? sourceModel.defaultSource.muted : false
        function toggleMicMute() {
            if (sourceModel.defaultSource) {
                sourceModel.defaultSource.muted = !sourceModel.defaultSource.muted;
            }
        }

        // Put text back on the clipboard (clipboard history); remembered so it doesn't echo as "Copied".
        function setClipboard(text) {
            clipboard.last = text;
            clipboard.content = text;
        }

        // ---------------------------------------------------------- shell commands
        PlasmaCore.DataSource {
            id: shell
            engine: "executable"
            // A Map, not an object: adding and deleting a key per command on a plain object
            // corrupts it in Qt 5's JavaScript engine after a few thousand commands and crashes Plasma.
            property var callbacks: new Map()
            onNewData: {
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
            return [Plasmoid.screenGeometry];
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
            island: logic
            screenRect: modelData
            primary: index === 0
        }
    }
}
