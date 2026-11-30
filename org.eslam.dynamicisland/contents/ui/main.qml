/*
 * Dynamic Island for KDE Plasma 5.
 * This file gathers everything the island can show (music, notifications, volume,
 * brightness, battery, microphone, Bluetooth, network, timer) and decides which
 * "mode" wins. Island.qml draws it.
 */
import QtQuick 2.15
import QtQuick.Layouts 1.15
import org.kde.plasma.plasmoid 2.0
import org.kde.plasma.core 2.0 as PlasmaCore
import org.kde.notificationmanager 1.0 as NotificationManager
import org.kde.plasma.private.volume 0.1 as Vol
import org.kde.bluezqt 1.0 as BluezQt
import org.kde.plasma.networkmanagement 0.2 as PlasmaNM
import "prayer.js" as Prayer

Item {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.preferredRepresentation: Plasmoid.compactRepresentation
    Plasmoid.compactRepresentation: Item {
        Layout.preferredWidth: 1
        Layout.preferredHeight: 1
    }

    // ---------------------------------------------------------------- settings
    readonly property bool hideWhenIdle: Plasmoid.configuration.hideWhenIdle
    readonly property int topMargin: Plasmoid.configuration.topMargin
    readonly property rect screenGeometry: Plasmoid.screenGeometry

    // Ignore the burst of "changes" every source reports while it starts up.
    property bool ready: false
    Timer { interval: 3000; running: true; onTriggered: root.ready = true }

    // ---------------------------------------------------------------- mode
    property bool expanded: false
    property bool hovering: false

    readonly property string mode: osdActive ? "osd"
        : currentToast ? "toast"
        : expanded ? "expanded"
        : timerRunning ? "timer"
        : musicActive ? "music"
        : "idle"

    Timer {
        id: collapseTimer
        interval: 900
        running: root.expanded && !root.hovering
        onTriggered: root.expanded = false
    }

    // A clock other parts can bind to; ticks only while something needs it.
    property double now: Date.now()
    Timer {
        interval: 500
        repeat: true
        running: root.mode === "idle" || root.expanded || root.timerRunning || root.isPlaying
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    // ---------------------------------------------------------------- on-screen display
    property bool osdActive: false
    property string osdIcon: ""
    property int osdValue: 0

    Timer { id: osdTimer; interval: 1600; onTriggered: root.osdActive = false }

    function showOsd(icon, value) {
        if (!ready) {
            return;
        }
        osdIcon = icon;
        osdValue = Math.max(0, Math.min(100, value));
        osdActive = true;
        osdTimer.restart();
    }

    // ---------------------------------------------------------------- toasts
    // A toast is { icon, image, title, body, caption, accent, notification }
    property var toastQueue: []
    property var currentToast: null

    Timer {
        id: toastTimer
        interval: 5000
        onTriggered: root.finishToast()
    }

    // Hovering a toast keeps it on screen; leaving gives a little time to read the end.
    onHoveringChanged: {
        if (!currentToast) {
            return;
        }
        if (hovering) {
            toastTimer.stop();
        } else {
            toastTimer.interval = 2500;
            toastTimer.restart();
        }
    }

    function pushToast(toast) {
        if (!ready) {
            return;
        }
        toastQueue.push(toast);
        if (!currentToast) {
            nextToast();
        }
    }

    function nextToast() {
        currentToast = toastQueue.length ? toastQueue.shift() : null;
        if (currentToast) {
            toastTimer.interval = currentToast.duration || 5000;
            toastTimer.restart();
        }
    }

    function finishToast() {
        const toast = currentToast;
        if (toast && toast.notification) {
            expireNotification(toast.notification);
        }
        nextToast();
    }

    function activateToast() {
        const toast = currentToast;
        if (toast && toast.notification) {
            invokeNotification(toast.notification);
            toast.notification = null;
        }
        nextToast();
    }

    function dismissToast() {
        finishToast();
    }

    // ---------------------------------------------------------------- music (MPRIS)
    PlasmaCore.DataSource {
        id: mpris
        engine: "mpris2"
        connectedSources: sources
        readonly property var current: data["@multiplex"]

        onNewData: {
            if (sourceName === "@multiplex" && data.Position !== undefined) {
                root.positionBase = data.Position;
                root.positionStamp = Date.now();
            }
        }
    }

    readonly property var player: mpris.current
    readonly property var metadata: player ? player.Metadata : undefined
    readonly property bool hasPlayer: mpris.sources.length > 1 && !!player && !!metadata
    readonly property bool isPlaying: hasPlayer && player.PlaybackStatus === "Playing"
    readonly property string trackTitle: metadata ? (metadata["xesam:title"] || "") : ""
    readonly property string trackArtist: metadata && metadata["xesam:artist"]
        ? [].concat(metadata["xesam:artist"]).join(", ") : ""
    readonly property string artUrl: metadata ? (metadata["mpris:artUrl"] || "") : ""
    readonly property double trackLength: metadata ? (metadata["mpris:length"] || 0) : 0
    readonly property string playerIcon: hasPlayer
        ? (player["Desktop Icon Name"] || player.DesktopEntry || "media-playback-start") : ""
    readonly property bool canSeek: hasPlayer && !!player.CanSeek

    // Keep the music live activity on screen for a while after pausing.
    property bool recentlyPlaying: false
    Timer { id: pauseLinger; interval: 8000; onTriggered: root.recentlyPlaying = false }
    onIsPlayingChanged: {
        if (isPlaying) {
            recentlyPlaying = true;
            pauseLinger.stop();
            requestPosition();
        } else {
            pauseLinger.restart();
        }
    }
    readonly property bool musicActive: hasPlayer && (isPlaying || recentlyPlaying)

    property double positionBase: 0
    property double positionStamp: Date.now()
    readonly property double position: {
        const rate = (player && player.Rate) || 1;
        const extra = isPlaying ? (now - positionStamp) * 1000 * rate : 0;
        return Math.max(0, Math.min(trackLength || Infinity, positionBase + extra));
    }

    onTrackTitleChanged: requestPosition()
    onExpandedChanged: if (expanded) requestPosition()

    function mprisCall(operation, args) {
        if (!hasPlayer) {
            return;
        }
        const service = mpris.serviceForSource("@multiplex");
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
    function seekTo(fraction) {
        if (canSeek && trackLength > 0) {
            mprisCall("SetPosition", { microseconds: Math.round(trackLength * fraction) });
        }
    }

    // ---------------------------------------------------------------- notifications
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
            Component.onCompleted: root.onNotificationAdded(this, model)
        }
    }

    function onNotificationAdded(entry, model) {
        const id = entry.notificationId;
        if (seenNotifications[id]) {
            return;
        }
        seenNotifications[id] = true;
        if (!ready || model.type !== NotificationManager.Notifications.NotificationType) {
            return;
        }
        pushToast({
            image: model.image || null,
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

    // Plasma has no switch for "no popups", so the island uses Do Not Disturb:
    // Plasma then hides its own popups while the island still receives everything.
    readonly property date farFuture: new Date(2100, 0, 1)
    function applyKdePopupSetting() {
        const until = notificationSettings.notificationsInhibitedUntil;
        const ours = until && !isNaN(until.getTime()) && until.getFullYear() >= 2100;
        if (Plasmoid.configuration.hideKdePopups && !ours) {
            notificationSettings.notificationsInhibitedUntil = farFuture;
            notificationSettings.save();
        } else if (!Plasmoid.configuration.hideKdePopups && ours) {
            notificationSettings.notificationsInhibitedUntil = undefined;
            notificationSettings.save();
        }
    }
    Connections {
        target: Plasmoid.configuration
        function onHideKdePopupsChanged() { root.applyKdePopupSetting(); }
        // The start-menu launcher writes this key; opening the dialog is all it means.
        function onOpenSettingsRequestChanged() { Plasmoid.action("configure").trigger(); }
    }

    // ---------------------------------------------------------------- volume
    Vol.SinkModel { id: sinkModel }
    readonly property var sink: sinkModel.preferredSink
    readonly property int volumePercent: sink ? Math.round(sink.volume / Vol.PulseAudio.NormalVolume * 100) : 0

    Connections {
        target: root.sink
        ignoreUnknownSignals: true
        function onVolumeChanged() { root.showVolumeOsd(); }
        function onMutedChanged() { root.showVolumeOsd(); }
    }

    function volumeIcon(percent, muted) {
        if (muted || percent <= 0) {
            return "audio-volume-muted";
        }
        return percent < 34 ? "audio-volume-low" : percent < 67 ? "audio-volume-medium" : "audio-volume-high";
    }

    function showVolumeOsd() {
        if (sink) {
            showOsd(volumeIcon(volumePercent, sink.muted), sink.muted ? 0 : volumePercent);
        }
    }

    function changeVolume(steps) {
        if (!sink) {
            return;
        }
        const percent = Math.max(0, Math.min(100, volumePercent + steps * 5));
        sink.muted = false;
        sink.volume = Math.round(Vol.PulseAudio.NormalVolume * percent / 100);
    }

    // ---------------------------------------------------------------- microphone in use
    Vol.SourceOutputModel { id: sourceOutputs }
    property bool micActive: false

    Instantiator {
        id: micStreams
        model: sourceOutputs
        delegate: QtObject {
            readonly property string client: model.Client ? (model.Client.name || "") : ""
            readonly property bool recording: !model.VirtualStream && !model.Corked
                && client !== "plasmashell" && client.indexOf("pavucontrol") === -1
            onRecordingChanged: root.updateMic()
        }
        onObjectAdded: root.updateMic()
        onObjectRemoved: Qt.callLater(root.updateMic)
    }

    function updateMic() {
        let active = false;
        for (let i = 0; i < micStreams.count; ++i) {
            const stream = micStreams.objectAt(i);
            if (stream && stream.recording) {
                active = true;
            }
        }
        micActive = active;
    }

    // ---------------------------------------------------------------- battery & brightness
    property int brightness: -1
    property var pluggedIn: undefined
    property int batteryPercent: -1
    property string batteryState: ""
    property int lowBatteryWarned: 101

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
        onNewData: root.onPowerData(sourceName, data)
    }

    function onPowerData(source, data) {
        if (source === "PowerDevil" && data["Screen Brightness Available"]) {
            const max = data["Maximum Screen Brightness"] || 0;
            const value = data["Screen Brightness"];
            if (max > 0 && value !== undefined && value !== brightness) {
                const firstReading = brightness < 0;
                brightness = value;
                if (!firstReading) {
                    showOsd("video-display-brightness", Math.round(value / max * 100));
                }
            }
        } else if (source === "Battery") {
            batteryPercent = data.Percent !== undefined ? data.Percent : -1;
            batteryState = data.State || "";
            checkLowBattery();
        } else if (source === "AC Adapter") {
            const plugged = !!data["Plugged in"];
            const changed = pluggedIn !== undefined && plugged !== pluggedIn;
            pluggedIn = plugged;
            if (changed && batteryPercent >= 0) {
                lowBatteryWarned = 101;
                pushToast({
                    icon: plugged ? "battery-charging" : "battery-full",
                    caption: plugged ? i18n("Charging") : i18n("On battery"),
                    title: i18n("%1%", batteryPercent),
                    body: "",
                    accent: plugged ? "#30d158" : "",
                });
            }
        }
    }

    function checkLowBattery() {
        if (pluggedIn || batteryPercent < 0 || batteryState === "Charging") {
            return;
        }
        for (const level of [5, 10, 20]) {
            if (batteryPercent <= level && lowBatteryWarned > level) {
                lowBatteryWarned = level;
                pushToast({
                    icon: "battery-caution",
                    caption: i18n("Low battery"),
                    title: i18n("%1% left", batteryPercent),
                    body: i18n("Plug in your charger"),
                    accent: "#ff453a",
                });
                return;
            }
        }
    }

    readonly property string batteryIcon: {
        if (batteryPercent < 0) {
            return "battery-missing";
        }
        const level = Math.round(batteryPercent / 10) * 10;
        const pad = level < 100 ? ("00" + level).slice(-3) : "100";
        return "battery-" + pad + (pluggedIn ? "-charging" : "");
    }

    // ---------------------------------------------------------------- Bluetooth
    property var bluetoothState: ({})

    Connections {
        target: BluezQt.Manager
        function onDeviceChanged(device) { root.onBluetoothDevice(device); }
        function onDeviceAdded(device) { root.onBluetoothDevice(device); }
    }

    function onBluetoothDevice(device) {
        if (!device) {
            return;
        }
        const was = bluetoothState[device.ubi];
        bluetoothState[device.ubi] = device.connected;
        if (was === undefined || was === device.connected) {
            return;
        }
        const battery = device.battery ? i18n("%1% battery", device.battery.percentage) : "";
        pushToast({
            icon: device.icon || "preferences-system-bluetooth",
            caption: device.connected ? i18n("Connected") : i18n("Disconnected"),
            title: device.name,
            body: device.connected ? battery : "",
            accent: device.connected ? "#0a84ff" : "",
        });
    }

    // ---------------------------------------------------------------- network
    PlasmaNM.NetworkStatus {
        id: networkStatus
        onNetworkStatusChanged: networkSettle.restart()
        onActiveConnectionsChanged: networkSettle.restart()
    }
    // What the island last said about the network, e.g. "online:Home Wi-Fi" or "offline".
    property string announcedNetwork: ""
    Timer {
        id: networkSettle
        interval: 2000
        onTriggered: root.onNetworkSettled()
    }

    function currentNetwork() {
        const name = (networkStatus.activeConnections || "").split("\n")[0].trim();
        const disconnected = !name || networkStatus.networkStatus === "Disconnected";
        return disconnected ? "offline" : "online:" + name;
    }

    function onNetworkSettled() {
        if ((networkStatus.networkStatus || "").indexOf("Connecting") !== -1) {
            return;
        }
        const state = currentNetwork();
        const previous = announcedNetwork;
        announcedNetwork = state;
        if (!previous || previous === state) {
            return;
        }
        const online = state !== "offline";
        pushToast({
            icon: online ? "network-wireless-connected-100" : "network-wireless-disconnected",
            caption: online ? i18n("Connected") : i18n("Offline"),
            title: online ? state.slice("online:".length) : i18n("No network connection"),
            body: "",
            accent: online ? "#30d158" : "#ff9f0a",
        });
    }
    Component.onCompleted: {
        applyKdePopupSetting();
        announcedNetwork = currentNetwork();
        const devices = BluezQt.Manager.devices;
        for (let i = 0; i < devices.length; ++i) {
            bluetoothState[devices[i].ubi] = devices[i].connected;
        }
    }

    // ---------------------------------------------------------------- timer
    property double timerEnd: 0
    property int timerTotal: 0
    readonly property bool timerRunning: timerEnd > 0
    readonly property int timerRemaining: timerRunning ? Math.max(0, Math.ceil((timerEnd - now) / 1000)) : 0

    onTimerRemainingChanged: {
        if (timerRunning && timerRemaining === 0) {
            timerEnd = 0;
            playSound("/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga");
            pushToast({
                icon: "chronometer",
                caption: i18n("Timer"),
                title: i18n("Time's up"),
                body: i18np("%1 minute timer finished", "%1 minute timer finished", Math.round(timerTotal / 60)),
                accent: "#ff9f0a",
            });
        }
    }

    function startTimer(minutes) {
        timerTotal = minutes * 60;
        timerEnd = Date.now() + timerTotal * 1000;
        now = Date.now();
        expanded = false;
    }

    function cancelTimer() {
        timerEnd = 0;
    }

    function formatSeconds(total) {
        const s = Math.max(0, Math.floor(total));
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const sec = ("0" + (s % 60)).slice(-2);
        return h > 0 ? h + ":" + ("0" + m).slice(-2) + ":" + sec : m + ":" + sec;
    }

    PlasmaCore.DataSource {
        id: shell
        engine: "executable"
        onNewData: disconnectSource(sourceName)
    }

    function playSound(file) {
        shell.connectSource("pw-play '" + file + "'");
    }

    // ---------------------------------------------------------------- health reminders
    readonly property bool remindersOn: Plasmoid.configuration.remindersEnabled
    readonly property var reminders: [
        {
            key: "water", minutes: Plasmoid.configuration.waterMinutes, emoji: "💧",
            caption: i18n("Hydrate"), accent: "#64d2ff",
            titles: [i18n("Time for a glass of water"), i18n("Take a few sips of water"), i18n("Refill your water glass")],
            body: i18n("Staying hydrated keeps you focused"),
        },
        {
            key: "stand", minutes: Plasmoid.configuration.standMinutes, emoji: "🧍",
            caption: i18n("Move"), accent: "#30d158",
            titles: [i18n("Stand up and stretch"), i18n("Take a short walk"), i18n("Get up and move for 2 minutes")],
            body: i18n("Your back will thank you"),
        },
        {
            key: "eyes", minutes: Plasmoid.configuration.eyesMinutes, emoji: "👀",
            caption: i18n("Rest your eyes"), accent: "#bf5af2",
            titles: [i18n("Look at something far away for 20 seconds")],
            body: i18n("Blink a few times and relax your focus"),
        },
        {
            key: "posture", minutes: Plasmoid.configuration.postureMinutes, emoji: "🪑",
            caption: i18n("Posture"), accent: "#ff9f0a",
            titles: [i18n("Check your posture")],
            body: i18n("Back straight, shoulders relaxed, screen at eye level"),
        },
    ]
    // When each reminder is next due (ms since epoch), and since when you've been away.
    property var reminderDue: ({})
    property double awaySince: 0
    readonly property int awayAfterMs: 5 * 60 * 1000

    onRemindersChanged: reminderDue = {}

    // Asks KDE every 30 s how long the keyboard/mouse have been idle and whether the screen is locked.
    PlasmaCore.DataSource {
        engine: "executable"
        interval: 30000
        connectedSources: root.remindersOn
            ? ["qdbus org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver.GetSessionIdleTime;"
               + " qdbus org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver.GetActive"]
            : []
        onNewData: root.checkReminders(data.stdout)
    }

    function checkReminders(output) {
        const lines = (output || "").trim().split("\n");
        const idleMs = parseInt(lines[0], 10) || 0;
        const locked = lines[1] === "true";
        const nowMs = Date.now();

        // No reminders while you're away; a break of 5+ minutes counts as having moved and rested.
        if (locked || idleMs >= awayAfterMs) {
            if (!awaySince) {
                awaySince = nowMs - idleMs;
            }
            return;
        }
        if (awaySince) {
            awaySince = 0;
            const due = reminderDue;
            for (const r of reminders) {
                if (r.key !== "water") {
                    delete due[r.key];
                } else if (due.water) {
                    due.water = Math.max(due.water, nowMs + 2 * 60 * 1000);
                }
            }
        }

        // Probably in a call: try again on the next check.
        if (micActive) {
            return;
        }

        for (const r of reminders) {
            if (!(r.minutes > 0)) {
                delete reminderDue[r.key];
                continue;
            }
            if (!reminderDue[r.key]) {
                reminderDue[r.key] = nowMs + r.minutes * 60 * 1000;
                continue;
            }
            if (nowMs >= reminderDue[r.key]) {
                reminderDue[r.key] = nowMs + r.minutes * 60 * 1000;
                showReminder(r);
                return; // one at a time; the next one waits for the next check
            }
        }
    }

    function showReminder(r) {
        pushToast({
            emoji: r.emoji,
            caption: r.caption,
            title: r.titles[Math.floor(Math.random() * r.titles.length)],
            body: r.body,
            accent: r.accent,
            duration: 10000,
        });
    }

    // ---------------------------------------------------------------- prayer times
    readonly property bool prayerOn: Plasmoid.configuration.prayerEnabled
    readonly property int prayerIdleMinutes: Plasmoid.configuration.prayerIdleMinutes
    readonly property string locationCity: Plasmoid.configuration.locationCity
    readonly property string locationCountry: Plasmoid.configuration.locationCountry
    readonly property bool hasLocation: Plasmoid.configuration.locationUpdated !== ""
    readonly property string prayerMethod: Prayer.methodForCountry(locationCountry)
    property var nextPrayer: null          // { key, name, time }
    property var prayerAnnounced: ({})     // "<time>-adhan" / "<time>-soon" already shown

    // The location comes from the internet connection's public IP (ipinfo.io), at most
    // twice a day, and is saved so prayer times keep working offline.
    function lookupLocation() {
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) {
                return;
            }
            try {
                const info = JSON.parse(xhr.responseText);
                const loc = (info.loc || "").split(",");
                if (loc.length === 2 && !isNaN(parseFloat(loc[0])) && !isNaN(parseFloat(loc[1]))) {
                    Plasmoid.configuration.latitude = parseFloat(loc[0]);
                    Plasmoid.configuration.longitude = parseFloat(loc[1]);
                    Plasmoid.configuration.locationCity = info.city || "";
                    Plasmoid.configuration.locationCountry = info.country || "";
                    Plasmoid.configuration.locationUpdated = new Date().toISOString();
                    root.checkPrayer();
                }
            } catch (e) {
                // Leave the saved location as it is.
            }
        };
        xhr.open("GET", "https://ipinfo.io/json");
        xhr.send();
    }

    // Every 10 minutes: look the location up again if it is missing or older than 12 hours.
    Timer {
        interval: 10 * 60 * 1000
        repeat: true
        running: root.prayerOn
        triggeredOnStart: true
        onTriggered: {
            const updated = Date.parse(Plasmoid.configuration.locationUpdated);
            if (!root.hasLocation || isNaN(updated) || Date.now() - updated > 12 * 3600 * 1000) {
                root.lookupLocation();
            }
        }
    }

    Timer {
        interval: 15000
        repeat: true
        running: root.prayerOn && root.hasLocation
        triggeredOnStart: true
        onTriggered: root.checkPrayer()
    }
    onPrayerOnChanged: if (!prayerOn) nextPrayer = null

    function formatClock(date) {
        return Qt.formatTime(date, Qt.locale().timeFormat(Locale.ShortFormat));
    }

    function checkPrayer() {
        if (!prayerOn || !hasLocation) {
            return;
        }
        const previous = nextPrayer;
        const nowDate = new Date();
        nextPrayer = Prayer.next(nowDate, Plasmoid.configuration.latitude, Plasmoid.configuration.longitude,
                                 prayerMethod, !!Prayer.HANAFI[locationCountry]);
        const nowMs = nowDate.getTime();
        const place = locationCity || locationCountry;

        // Adhan: the prayer we were waiting for has just started (skip if the laptop slept through it).
        if (previous && ready) {
            const startedAgo = nowMs - previous.time.getTime();
            const tag = previous.time.getTime() + "-adhan";
            if (startedAgo >= 0 && startedAgo < 5 * 60 * 1000 && !prayerAnnounced[tag]) {
                prayerAnnounced[tag] = true;
                if (Plasmoid.configuration.prayerChime) {
                    playSound("/usr/share/sounds/freedesktop/stereo/complete.oga");
                }
                pushToast({
                    emoji: "🕌",
                    caption: i18n("Prayer time"),
                    title: i18n("It's time for %1", previous.name),
                    body: place ? i18n("%1 · %2", formatClock(previous.time), place) : formatClock(previous.time),
                    accent: "#34c759",
                    duration: 60000,
                });
            }
        }

        // Heads-up a few minutes before.
        const headsUp = Plasmoid.configuration.prayerHeadsUpMinutes;
        const left = nextPrayer.time.getTime() - nowMs;
        const soonTag = nextPrayer.time.getTime() + "-soon";
        if (ready && headsUp > 0 && left > 60 * 1000 && left <= headsUp * 60 * 1000 && !prayerAnnounced[soonTag]) {
            prayerAnnounced[soonTag] = true;
            const minutes = Math.ceil(left / 60000);
            pushToast({
                emoji: "🕌",
                caption: i18n("Prayer"),
                title: i18np("%2 in %1 minute", "%2 in %1 minutes", minutes, nextPrayer.name),
                body: i18n("At %1", formatClock(nextPrayer.time)),
                accent: "#34c759",
                duration: 10000,
            });
        }
    }

    // ---------------------------------------------------------------- the window
    Island {
        island: root
    }
}
