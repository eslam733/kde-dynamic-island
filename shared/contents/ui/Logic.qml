/*
 * Everything the island knows and decides, shared by the Plasma 5 and Plasma 6 builds.
 *
 * It reads system data from `src` (the version-specific Sources object in main.qml) and the
 * widget settings from `cfg` (Plasmoid.configuration). IslandView draws what this decides.
 */
import QtQuick 2.15
import "prayer.js" as Prayer
import "calendar.js" as Calendar

Item {
    id: root

    property var src
    property var cfg
    property rect screenGeometry

    // ---------------------------------------------------------------- settings
    readonly property bool hideWhenIdle: cfg.hideWhenIdle
    readonly property int topMargin: cfg.topMargin

    // Ignore the burst of "changes" every source reports while it starts up.
    property bool ready: false
    Timer { interval: 3000; running: true; onTriggered: root.ready = true }

    // ---------------------------------------------------------------- mode
    property bool expanded: false
    property bool hovering: false

    readonly property string mode: osdActive ? "osd"
        : currentToast ? "toast"
        : expanded ? "expanded"
        : jobActive ? "job"
        : recording ? "rec"
        : timerRunning ? "timer"
        : musicActive ? "music"
        : "idle"

    Timer {
        interval: 900
        running: root.expanded && !root.hovering
        onTriggered: root.expanded = false
    }

    // A clock other parts can bind to; ticks only while something needs it.
    property double now: Date.now()
    Timer {
        interval: 500
        repeat: true
        running: root.mode === "idle" || root.expanded || root.timerRunning || root.isPlaying || root.recording
            || root.prayerOn
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    // ---------------------------------------------------------------- on-screen display
    property bool osdActive: false
    property string osdIcon: ""
    property int osdValue: 0
    property string osdText: ""   // set for a text chip (keyboard layout, Caps Lock) instead of a level bar

    Timer { id: osdTimer; interval: 1600; onTriggered: root.osdActive = false }

    function showOsd(icon, value) {
        if (!ready) {
            return;
        }
        osdIcon = icon;
        osdText = "";
        osdValue = Math.max(0, Math.min(100, value));
        osdActive = true;
        osdTimer.restart();
    }

    // A short text chip in place of the level bar, e.g. "English (US)" when the layout changes.
    function showChip(icon, text) {
        if (!ready) {
            return;
        }
        osdIcon = icon;
        osdText = text;
        osdActive = true;
        osdTimer.restart();
    }

    // ---------------------------------------------------------------- toasts
    // A toast is { icon, image, emoji, title, body, caption, accent, duration, notification }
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
            src.expireNotification(toast.notification);
        }
        nextToast();
    }

    function activateToast() {
        const toast = currentToast;
        if (toast && toast.url) {
            Qt.openUrlExternally(toast.url);
        }
        if (toast && toast.command) {
            src.run(toast.command, null);
        }
        if (toast && toast.notification) {
            src.invokeNotification(toast.notification);
            toast.notification = null;
        }
        nextToast();
    }

    function dismissToast() {
        finishToast();
    }

    Connections {
        target: root.src
        function onNotificationArrived(toast) { root.pushToast(toast); }
    }

    // Plasma has no switch for "no popups", so the island uses Do Not Disturb:
    // Plasma then hides its own popups while the island still receives everything.
    Connections {
        target: root.cfg
        function onHideKdePopupsChanged() { root.src.setKdePopupsHidden(root.cfg.hideKdePopups); }
        // The start-menu launcher writes this key; opening the dialog is all it means.
        function onOpenSettingsRequestChanged() { root.src.openSettings(); }
    }

    // ---------------------------------------------------------------- music
    readonly property bool hasPlayer: src.hasPlayer
    readonly property bool isPlaying: src.isPlaying
    readonly property string trackTitle: src.trackTitle
    readonly property string trackArtist: src.trackArtist
    readonly property string artUrl: src.artUrl
    readonly property double trackLength: src.trackLength
    readonly property string playerIcon: src.playerIcon
    readonly property bool canSeek: src.canSeek

    // Keep the music live activity on screen for a while after pausing.
    property bool recentlyPlaying: false
    Timer { id: pauseLinger; interval: 8000; onTriggered: root.recentlyPlaying = false }
    onIsPlayingChanged: {
        if (isPlaying) {
            recentlyPlaying = true;
            pauseLinger.stop();
            src.requestPosition();
        } else {
            pauseLinger.restart();
        }
    }
    readonly property bool musicActive: hasPlayer && (isPlaying || recentlyPlaying)

    // Players only report the position now and then; count forward from the last report.
    readonly property double position: {
        const extra = isPlaying ? (now - src.positionStamp) * 1000 * (src.rate || 1) : 0;
        return Math.max(0, Math.min(trackLength || Infinity, src.positionBase + extra));
    }

    onTrackTitleChanged: {
        src.requestPosition();
        lyricsDelay.restart();
    }
    onExpandedChanged: if (expanded) src.requestPosition()

    // Live sound level 0..1 for the bars, or -1 when not measured (the bars then just dance).
    readonly property real audioLevel: src.audioLevel !== undefined ? src.audioLevel : -1

    // ---------------------------------------------------------------- synced lyrics (lrclib.net)
    // Looked up once per song when lyrics are on; only the title, artist and length are sent.
    readonly property bool lyricsOn: cfg.lyricsEnabled
    property var lyrics: []            // [{ time: microseconds, text }]
    property string lyricsKey: ""
    readonly property string currentLyric: {
        if (!lyrics.length || !hasPlayer) {
            return "";
        }
        let line = "";
        for (let i = 0; i < lyrics.length && lyrics[i].time <= position + 300000; ++i) {
            line = lyrics[i].text;
        }
        return line;
    }
    Timer {
        id: lyricsDelay
        interval: 800 // wait until the title and artist have both settled
        onTriggered: root.fetchLyrics()
    }
    onTrackArtistChanged: lyricsDelay.restart()
    onLyricsOnChanged: lyricsDelay.restart()

    function parseLrc(text) {
        const out = [];
        for (const raw of (text || "").split("\n")) {
            const m = /^\[(\d+):(\d+(?:\.\d+)?)\](.*)$/.exec(raw.trim());
            if (m) {
                out.push({ time: (parseInt(m[1], 10) * 60 + parseFloat(m[2])) * 1e6, text: m[3].trim() });
            }
        }
        return out;
    }

    function fetchLyrics() {
        const key = trackArtist + "\u0001" + trackTitle;
        if (!lyricsOn || !trackTitle) {
            lyrics = [];
            lyricsKey = "";
            return;
        }
        if (key === lyricsKey) {
            return;
        }
        lyricsKey = key;
        lyrics = [];
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200 || root.lyricsKey !== key) {
                return;
            }
            try {
                const results = JSON.parse(xhr.responseText);
                const seconds = root.trackLength / 1e6;
                // Prefer a synced match whose length is within 5 s of the playing song.
                let best = null;
                for (const r of results) {
                    if (!r.syncedLyrics) {
                        continue;
                    }
                    if (!best || (seconds > 0 && Math.abs(r.duration - seconds) < Math.abs(best.duration - seconds))) {
                        best = r;
                    }
                }
                if (best && (seconds <= 0 || Math.abs(best.duration - seconds) <= 5)) {
                    root.lyrics = root.parseLrc(best.syncedLyrics);
                }
            } catch (e) {
                // No lyrics then.
            }
        };
        let url = "https://lrclib.net/api/search?track_name=" + encodeURIComponent(trackTitle);
        if (trackArtist) {
            url += "&artist_name=" + encodeURIComponent(trackArtist);
        }
        xhr.open("GET", url);
        xhr.setRequestHeader("Lrclib-Client", "kde-dynamic-island (https://github.com/eslam733/kde-dynamic-island)");
        xhr.send();
    }

    function playPause() { src.playPause(); }
    function previousTrack() { src.previousTrack(); }
    function nextTrack() { src.nextTrack(); }
    function raisePlayer() { src.raisePlayer(); }
    function seekTo(fraction) {
        if (canSeek && trackLength > 0) {
            src.seekTo(Math.round(trackLength * fraction));
        }
    }

    // ---------------------------------------------------------------- volume
    function volumeIcon(percent, muted) {
        if (muted || percent <= 0) {
            return "audio-volume-muted";
        }
        return percent < 34 ? "audio-volume-low" : percent < 67 ? "audio-volume-medium" : "audio-volume-high";
    }

    Connections {
        target: root.src
        function onVolumeTouched() {
            root.showOsd(root.volumeIcon(root.src.volumePercent, root.src.muted),
                         root.src.muted ? 0 : root.src.volumePercent);
        }
    }

    function changeVolume(steps) {
        src.setVolumePercent(Math.max(0, Math.min(100, src.volumePercent + steps * 5)));
    }

    // ---------------------------------------------------------------- downloads & file copies
    readonly property bool jobActive: !!src.jobActive
    readonly property int jobPercent: src.jobPercent || 0
    readonly property string jobTitle: src.jobTitle || ""
    readonly property string jobIcon: src.jobIcon || "folder-download"

    Connections {
        target: root.src
        ignoreUnknownSignals: true
        function onJobFinished(title, icon, failed) {
            root.pushToast({
                icon: icon,
                caption: failed ? i18n("Failed") : i18n("Done"),
                title: title,
                body: "",
                accent: failed ? "#ff453a" : "#30d158",
            });
        }
    }

    // ---------------------------------------------------------------- microphone in use
    readonly property bool micActive: src.micActive

    // ---------------------------------------------------------------- battery & brightness
    readonly property int batteryPercent: src.batteryPercent
    readonly property var pluggedIn: src.pluggedIn
    readonly property string batteryState: src.batteryState
    property int lowBatteryWarned: 101

    Connections {
        target: root.src
        function onBrightnessTouched(percent) { root.showOsd("video-display-brightness", percent); }
    }

    property var lastPluggedIn: undefined
    onPluggedInChanged: {
        const changed = lastPluggedIn !== undefined && pluggedIn !== undefined && pluggedIn !== lastPluggedIn;
        lastPluggedIn = pluggedIn;
        if (changed && batteryPercent >= 0) {
            lowBatteryWarned = 101;
            pushToast({
                icon: pluggedIn ? "battery-charging" : "battery-full",
                caption: pluggedIn ? i18n("Charging") : i18n("On battery"),
                title: i18n("%1%", batteryPercent),
                body: "",
                accent: pluggedIn ? "#30d158" : "",
            });
        }
    }
    onBatteryPercentChanged: {
        checkLowBattery();
        checkFullBattery();
    }
    onBatteryStateChanged: checkFullBattery()

    // "Fully charged" once per charge (reset when unplugged).
    property bool fullAnnounced: true
    function checkFullBattery() {
        if (!pluggedIn) {
            fullAnnounced = false;
            return;
        }
        if (!fullAnnounced && batteryPercent >= 0 && (batteryState === "FullyCharged" || batteryPercent >= 100)) {
            fullAnnounced = true;
            pushToast({
                icon: "battery-full-charging",
                caption: i18n("Fully charged"),
                title: i18n("%1%", batteryPercent),
                body: i18n("You can unplug your charger"),
                accent: "#30d158",
            });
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

    // ---------------------------------------------------------------- Bluetooth
    Connections {
        target: root.src
        function onBluetoothChanged(name, icon, connected, batteryPercent) {
            root.pushToast({
                icon: icon || "preferences-system-bluetooth",
                caption: connected ? i18n("Connected") : i18n("Disconnected"),
                title: name,
                body: connected && batteryPercent >= 0 ? i18n("%1% battery", batteryPercent) : "",
                accent: connected ? "#0a84ff" : "",
            });
        }
    }

    // ---------------------------------------------------------------- network
    // What the island last said about the network, e.g. "online:Home Wi-Fi" or "offline".
    property string announcedNetwork: ""
    Connections {
        target: root.src
        function onNetworkTouched() { networkSettle.restart(); }
    }
    Timer {
        id: networkSettle
        interval: 2000
        onTriggered: root.onNetworkSettled()
    }

    function currentNetwork() {
        const name = (src.activeConnections || "").split("\n")[0].trim();
        const disconnected = !name || src.networkStatus === "Disconnected";
        return disconnected ? "offline" : "online:" + name;
    }

    // VPNs: NetworkManager's list of active connections, read with nmcli when the network changes.
    property var vpnNames: null   // null until the first reading
    function checkVpn() {
        src.run("nmcli -t -f TYPE,NAME connection show --active", function (output) {
            const now = [];
            for (const line of (output || "").split("\n")) {
                const sep = line.indexOf(":");
                const type = line.slice(0, sep);
                if (sep > 0 && (type === "vpn" || type === "wireguard")) {
                    now.push(line.slice(sep + 1).replace(/\\:/g, ":"));
                }
            }
            const before = root.vpnNames;
            root.vpnNames = now;
            if (before === null) {
                return;
            }
            for (const name of now) {
                if (before.indexOf(name) === -1) {
                    root.pushToast({ icon: "network-vpn", caption: i18n("VPN connected"), title: name, body: "", accent: "#0a84ff" });
                }
            }
            for (const name of before) {
                if (now.indexOf(name) === -1) {
                    root.pushToast({ icon: "network-vpn", caption: i18n("VPN disconnected"), title: name, body: "", accent: "#ff9f0a" });
                }
            }
        });
    }

    function onNetworkSettled() {
        checkVpn();
        if ((src.networkStatus || "").indexOf("Connecting") !== -1) {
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
        src.setKdePopupsHidden(cfg.hideKdePopups);
        announcedNetwork = currentNetwork();
        checkVpn();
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

    function playSound(file) {
        src.run("pw-play '" + file + "' || paplay '" + file + "'", null);
    }

    // ---------------------------------------------------------------- health reminders
    readonly property bool remindersOn: cfg.remindersEnabled
    readonly property var reminders: [
        {
            key: "water", minutes: cfg.waterMinutes, emoji: "💧",
            caption: i18n("Hydrate"), accent: "#64d2ff",
            titles: [i18n("Time for a glass of water"), i18n("Take a few sips of water"), i18n("Refill your water glass")],
            body: i18n("Staying hydrated keeps you focused"),
        },
        {
            key: "stand", minutes: cfg.standMinutes, emoji: "🧍",
            caption: i18n("Move"), accent: "#30d158",
            titles: [i18n("Stand up and stretch"), i18n("Take a short walk"), i18n("Get up and move for 2 minutes")],
            body: i18n("Your back will thank you"),
        },
        {
            key: "eyes", minutes: cfg.eyesMinutes, emoji: "👀",
            caption: i18n("Rest your eyes"), accent: "#bf5af2",
            titles: [i18n("Look at something far away for 20 seconds")],
            body: i18n("Blink a few times and relax your focus"),
        },
        {
            key: "posture", minutes: cfg.postureMinutes, emoji: "🪑",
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

    // Every 30 s: ask KDE how long the keyboard/mouse have been idle and whether the screen is locked.
    // dbus-send ships with every desktop, unlike qdbus (qdbus / qdbus6 / qdbus-qt6 by distro).
    Timer {
        interval: 30000
        repeat: true
        running: root.remindersOn
        onTriggered: root.src.run(
            "dbus-send --session --print-reply --dest=org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver.GetSessionIdleTime;"
            + " dbus-send --session --print-reply --dest=org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver.GetActive",
            root.checkReminders)
    }

    // `output` looks like "method return ...\n   uint32 12345\nmethod return ...\n   boolean false".
    function checkReminders(output) {
        const idleMatch = /uint32\s+(\d+)/.exec(output || "");
        const idleMs = idleMatch ? parseInt(idleMatch[1], 10) : 0;
        const locked = /boolean\s+true/.test(output || "");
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
    readonly property bool prayerOn: cfg.prayerEnabled
    readonly property int prayerIdleMinutes: cfg.prayerIdleMinutes
    readonly property string locationCity: cfg.locationCity
    readonly property string locationCountry: cfg.locationCountry
    readonly property bool hasLocation: cfg.locationUpdated !== ""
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
                    root.cfg.latitude = parseFloat(loc[0]);
                    root.cfg.longitude = parseFloat(loc[1]);
                    root.cfg.locationCity = info.city || "";
                    root.cfg.locationCountry = info.country || "";
                    root.cfg.locationUpdated = new Date().toISOString();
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
            const updated = Date.parse(root.cfg.locationUpdated);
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
        nextPrayer = Prayer.next(nowDate, cfg.latitude, cfg.longitude, prayerMethod, !!Prayer.HANAFI[locationCountry]);
        const nowMs = nowDate.getTime();
        const place = locationCity || locationCountry;

        // Adhan: the prayer we were waiting for has just started (skip if the laptop slept through it).
        if (previous && ready) {
            const startedAgo = nowMs - previous.time.getTime();
            const tag = previous.time.getTime() + "-adhan";
            if (startedAgo >= 0 && startedAgo < 5 * 60 * 1000 && !prayerAnnounced[tag]) {
                prayerAnnounced[tag] = true;
                if (cfg.prayerChime) {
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
        const headsUp = cfg.prayerHeadsUpMinutes;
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

    // ---------------------------------------------------------------- meetings (calendar link)
    // The calendar is read from a private iCal link (e.g. Google Calendar's "Secret address in
    // iCal format"), every 10 minutes; it's parsed once per download into the next day's meetings.
    readonly property string calendarUrl: (cfg.calendarUrl || "").trim()
    readonly property int meetingMinutes: cfg.meetingMinutes
    property var upcomingMeetings: []      // [{ uid, title, start, end, link }] for the next 24 h
    property var meetingAnnounced: ({})    // "<uid>|<start>|soon" / "|now" already shown
    property string calendarError: ""

    function fetchCalendar() {
        if (!calendarUrl) {
            upcomingMeetings = [];
            return;
        }
        // Google shows the link as https; webcal:// links are the same thing.
        const url = calendarUrl.replace(/^webcals?:\/\//i, "https://");
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            if (xhr.status !== 200 || xhr.responseText.indexOf("BEGIN:VCALENDAR") === -1) {
                root.calendarError = xhr.status ? i18n("The calendar link returned an error (%1)", xhr.status)
                                                : i18n("Couldn't reach the calendar link");
                return; // keep the meetings we already know about
            }
            root.calendarError = "";
            const now = Date.now();
            try {
                root.upcomingMeetings = Calendar.meetings(xhr.responseText, new Date(now - 5 * 60000),
                                                          new Date(now + 24 * 3600000), root.calendarUrl);
            } catch (e) {
                root.calendarError = i18n("Couldn't read the calendar");
            }
            root.checkMeetings();
        };
        xhr.open("GET", url);
        xhr.send();
    }
    onCalendarUrlChanged: fetchCalendar()

    Timer {
        interval: 10 * 60 * 1000
        repeat: true
        running: root.calendarUrl !== ""
        triggeredOnStart: true
        onTriggered: root.fetchCalendar()
    }
    Timer {
        interval: 15000
        repeat: true
        running: root.upcomingMeetings.length > 0
        onTriggered: root.checkMeetings()
    }

    // The first meeting starting within the heads-up window (for the idle island's countdown).
    readonly property var nextMeeting: {
        const t = now; // re-evaluate as the clock ticks
        if (meetingMinutes <= 0) {
            return null;
        }
        for (const m of upcomingMeetings) {
            const left = m.start.getTime() - t;
            if (left > 0 && left <= meetingMinutes * 60000) {
                return m;
            }
        }
        return null;
    }

    function checkMeetings() {
        // Messages are dropped until the island is ready, so don't mark anything as shown before then.
        if (!ready) {
            return;
        }
        const nowMs = Date.now();
        for (const m of upcomingMeetings) {
            const left = m.start.getTime() - nowMs;
            const key = m.uid + "|" + m.start.getTime();
            const time = formatClock(m.start);
            if (meetingMinutes > 0 && left > 60000 && left <= meetingMinutes * 60000 && !meetingAnnounced[key + "|soon"]) {
                meetingAnnounced[key + "|soon"] = true;
                const minutes = Math.ceil(left / 60000);
                pushToast({
                    emoji: "📅",
                    caption: i18np("Meeting in %1 minute", "Meeting in %1 minutes", minutes),
                    title: m.title,
                    body: m.link ? i18n("%1 · Click to join", time) : time,
                    accent: "#5ac8fa",
                    duration: 60000,
                    url: m.link,
                });
            } else if (left <= 0 && left > -3 * 60000 && !meetingAnnounced[key + "|now"]) {
                meetingAnnounced[key + "|now"] = true;
                if (cfg.prayerChime) {
                    playSound("/usr/share/sounds/freedesktop/stereo/message.oga");
                }
                pushToast({
                    emoji: "📅",
                    caption: i18n("Starting now"),
                    title: m.title,
                    body: m.link ? i18n("Click to join") : time,
                    accent: "#5ac8fa",
                    duration: 60000,
                    url: m.link,
                });
            }
        }
    }

    // ---------------------------------------------------------------- keyboard layout & Caps Lock
    readonly property bool keyboardChips: cfg.keyboardChips
    readonly property string keyboardLayout: src.keyboardLayout || ""
    readonly property bool capsLock: !!src.capsLock
    onKeyboardLayoutChanged: {
        if (keyboardChips && keyboardLayout && (src.keyboardLayoutCount || 0) > 1) {
            showChip("input-keyboard", keyboardLayout);
        }
    }
    onCapsLockChanged: {
        if (keyboardChips) {
            showChip(capsLock ? "input-caps-on" : "input-keyboard", capsLock ? i18n("Caps Lock on") : i18n("Caps Lock off"));
        }
    }

    // ---------------------------------------------------------------- camera & screen recording
    // Every 5 s: is a webcam open (fuser on /dev/video*), and is a known screen recorder running?
    readonly property bool privacyDots: cfg.privacyIndicators
    property bool cameraActive: false
    property bool recording: false
    property double recordingSince: 0
    Timer {
        interval: 5000
        repeat: true
        running: root.privacyDots
        triggeredOnStart: true
        onTriggered: root.src.run(
            "fuser /dev/video* 2>/dev/null | tr -d ' \\n'; echo '|';"
            + " ps -eo comm=,args= | grep -E '^(simplescreenrec|kazam|vokoscreenNG|peek|wf-recorder|gpu-screen-reco|kooha|recordmydesktop)[[:space:]]|^ffmpeg .*(x11grab|kmsgrab)' | grep -v grep | head -n 1",
            root.onPrivacyPoll)
    }
    onPrivacyDotsChanged: if (!privacyDots) { cameraActive = false; recording = false; }
    function onPrivacyPoll(output) {
        const parts = (output || "").split("|");
        cameraActive = parts[0].trim().length > 0;
        const rec = (parts[1] || "").trim().length > 0;
        if (rec && !recording) {
            recordingSince = Date.now();
        }
        recording = rec;
    }

    // ---------------------------------------------------------------- overheating
    // Every 30 s: the CPU temperature; warn after a minute at 90 °C or more, at most every 30 min.
    property int hotReadings: 0
    property double lastHeatWarning: 0
    Timer {
        interval: 30000
        repeat: true
        running: root.cfg.heatWarnings
        onTriggered: root.src.run(
            "for z in /sys/class/thermal/thermal_zone*; do echo \"$(cat $z/type) $(cat $z/temp)\"; done 2>/dev/null",
            root.onTemperatures)
    }
    function onTemperatures(output) {
        let cpu = -1, any = -1;
        for (const line of (output || "").split("\n")) {
            const m = /^(\S+)\s+(\d+)$/.exec(line.trim());
            if (!m) continue;
            const c = parseInt(m[2], 10) / 1000;
            any = Math.max(any, c);
            if (/pkg|cpu|core|k10temp|zenpower/i.test(m[1])) cpu = Math.max(cpu, c);
        }
        const temp = cpu >= 0 ? cpu : any;
        hotReadings = temp >= 90 ? hotReadings + 1 : 0;
        if (hotReadings >= 2 && Date.now() - lastHeatWarning > 30 * 60000) {
            lastHeatWarning = Date.now();
            pushToast({
                emoji: "🔥",
                caption: i18n("Running hot"),
                title: i18n("CPU at %1 °C", Math.round(temp)),
                body: i18n("Close heavy apps or give the laptop some air"),
                accent: "#ff453a",
                duration: 10000,
            });
        }
    }

    // ---------------------------------------------------------------- software updates
    // A few minutes after start and then every 6 hours, ask PackageKit how many updates are waiting.
    property int announcedUpdates: 0
    property double lastUpdateAlert: 0
    Timer {
        interval: 6 * 3600 * 1000
        repeat: true
        running: root.cfg.updateAlerts
        onTriggered: root.checkUpdates()
    }
    Timer { interval: 3 * 60 * 1000; running: root.cfg.updateAlerts; onTriggered: root.checkUpdates() }
    function checkUpdates() {
        src.run("command -v pkcon >/dev/null && pkcon get-updates --plain 2>/dev/null"
                + " | grep -cE '^(Normal|Security|Important|Bug fix|Enhancement|Low|Blocked)[[:space:]]'",
                function (output) {
            const count = parseInt((output || "").trim(), 10) || 0;
            // Remind again only when more updates arrive, or once a day.
            if (count > 0 && (count > root.announcedUpdates || Date.now() - root.lastUpdateAlert > 24 * 3600 * 1000)) {
                root.announcedUpdates = count;
                root.lastUpdateAlert = Date.now();
                root.pushToast({
                    icon: "system-software-update",
                    caption: i18n("Updates"),
                    title: i18np("%1 update available", "%1 updates available", count),
                    body: i18n("Click to open Discover"),
                    accent: "#0a84ff",
                    duration: 10000,
                    command: "plasma-discover --mode update",
                });
            }
        });
    }
}
