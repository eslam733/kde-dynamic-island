/*
 * Everything the island knows and decides, shared by the Plasma 5 and Plasma 6 builds.
 *
 * It reads system data from `src` (the version-specific Sources object in main.qml) and the
 * widget settings from `cfg` (Plasmoid.configuration). IslandView draws what this decides.
 */
import QtQuick 2.15
import "prayer.js" as Prayer
import "calendar.js" as Calendar
import "hijri.js" as Hijri
import "lang.js" as Lang
import "adhkar.js" as Adhkar
import "adhkarRules.js" as AdhkarRules
import "islandStyle.js" as IslandStyle

Item {
    id: root

    property var src
    property var cfg
    property rect screenGeometry

    readonly property string language: Lang.resolveLanguage(cfg.language, Qt.locale().name)
    readonly property bool isArabic: language === "ar"
    function tr(text) { return Lang.tr(language, text, Array.prototype.slice.call(arguments, 1)); }
    function trp(singular, plural, n) {
        return Lang.trp(language, singular, plural, n, Array.prototype.slice.call(arguments, 3));
    }

    // ---------------------------------------------------------------- settings
    readonly property bool hideWhenIdle: cfg.hideWhenIdle
    readonly property int topMargin: cfg.topMargin
    readonly property int fontSize: IslandStyle.clampFontSize(cfg.fontSize || IslandStyle.DEFAULT_FONT_SIZE)
    readonly property int islandSize: IslandStyle.clampIslandSize(cfg.islandSize || IslandStyle.DEFAULT_ISLAND_SIZE)
    readonly property int islandTransparency: IslandStyle.clampTransparency(
        cfg.islandTransparency !== undefined ? cfg.islandTransparency : IslandStyle.DEFAULT_TRANSPARENCY)
    readonly property real fontScale: IslandStyle.fontScale(fontSize)
    readonly property real pillScale: IslandStyle.pillScale(islandSize)
    readonly property real pillAlpha: IslandStyle.pillAlpha(islandTransparency)

    // Ignore the burst of "changes" every source reports while it starts up.
    property bool ready: false
    Timer { interval: 3000; running: true; onTriggered: root.ready = true }

    // ---------------------------------------------------------------- mode
    property bool expanded: false
    property bool hovering: false

    readonly property string mode: osdActive ? "osd"
        : currentToast ? "toast"
        : expanded ? "expanded"
        : showCall ? "call"
        : claudeBusy ? "claude"
        : jobActive ? "job"
        : netDownloading ? "net"
        : recording ? "rec"
        : focusPhase ? "focus"
        : timerRunning ? "timer"
        : musicActive ? "music"
        : "idle"

    Timer {
        interval: 900
        running: root.expanded && !root.hovering && !root.claudeAskOpen && !root.adhkarPanel
        onTriggered: root.expanded = false
    }

    // A clock other parts can bind to; ticks only while something needs it.
    property double now: Date.now()
    Timer {
        interval: 500
        repeat: true
        running: root.mode === "idle" || root.expanded || root.timerRunning || root.isPlaying || root.recording
            || root.focusPhase !== "" || root.callActive || root.claudeBusy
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
        // While a film or game is full screen the island is hidden: everyday messages wait
        // (all of them where the island can't show over a full-screen window).
        if (fullScreenQuiet && !(canShowOverFullScreen && urgentToast(toast))) {
            heldNotifications.push(toast);
            heldInFullScreen = true;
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
        if (toast && toast.local) {
            handleLocalAction(toast.local);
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

    // One of the app's own buttons on a notification (e.g. "Mute", "Reply").
    function invokeToastAction(name) {
        const toast = currentToast;
        // The island's own buttons (e.g. "Drank one", "Prayed") start with "local:".
        if (name.indexOf("local:") === 0) {
            handleLocalAction(name.slice(6));
            nextToast();
            return;
        }
        if (toast && toast.notification) {
            src.invokeNotificationAction(toast.notification, name);
            toast.notification = null;
        }
        nextToast();
    }

    // "Copied" chip (password managers' secrets are skipped by the sources).
    Connections {
        target: root.src
        ignoreUnknownSignals: true
        function onCopied(text, isImage) {
            const line = (text || "").replace(/\s+/g, " ").trim();
            if (!isImage && !line) {
                return;
            }
            // Clipboard history: the last 5 copied texts (images and password-manager entries are skipped).
            if (!isImage && root.cfg.clipboardHistory) {
                root.clipHistory = [text].concat(root.clipHistory.filter(function (t) { return t !== text; })).slice(0, 5);
            }
            if (!isImage) {
                root.lastCopied = text;
            }
            // A copied error message: offer to ask Claude about it instead of the plain chip.
            if (!isImage && root.claudeOn && root.looksLikeError(text)) {
                root.pushToast({
                    icon: root.claudeIcon,
                    caption: root.tr("You copied an error"),
                    title: root.claudeFirstLine(text),
                    body: "",
                    accent: root.claudeColor,
                    duration: 8000,
                    actions: [{ name: "local:claude-explain", label: root.tr("Ask Claude why") }],
                });
                return;
            }
            if (!root.cfg.clipboardChips) {
                return;
            }
            root.showChip("edit-paste", isImage ? tr("Image copied")
                          : tr("Copied: %1", line.length > 40 ? line.slice(0, 40) + "…" : line));
        }
    }

    Connections {
        target: root.src
        function onNotificationArrived(toast) {
            // Spectacle's "screenshot saved" gets a thumbnail of the picture.
            const file = (toast.urls || [])[0] || "";
            if (/spectacle/i.test(toast.desktopEntry || "") && /\.(png|jpe?g|webp)$/i.test(file)) {
                toast.thumbnail = file;
                toast.caption = tr("Screenshot");
            }
            // Phone calls and texts from KDE Connect.
            if (/kdeconnect/i.test(toast.desktopEntry || "")) {
                const isCall = (toast.actions || []).some(function (a) { return /mute/i.test(a.label); })
                    || /call/i.test((toast.title || "") + " " + (toast.body || ""));
                toast.caption = isCall ? tr("Incoming call") : tr("Phone");
                if (isCall) {
                    toast.emoji = "📞";
                    toast.accent = "#30d158";
                    toast.duration = 30000;
                }
            }
            // While focusing or in quiet mode, everyday notifications wait (urgent ones and calls still show).
            if ((root.focusPhase === "work" || root.quietMode || root.autoQuiet) && !root.urgentToast(toast)) {
                root.heldNotifications.push(toast);
                return;
            }
            root.pushToast(toast);
        }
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
    // Browser tabs (chat voice notes, videos) show only while playing and shortly after;
    // music apps stay in the open island while paused.
    readonly property bool browserPlayer: /chrom|firefox|brave|edge|opera|vivaldi|browser|epiphany|falkon|konqueror/i
        .test(src.playerName + " " + src.playerIcon)
    readonly property bool hasPlayer: src.hasPlayer && (!browserPlayer || isPlaying || recentlyPlaying)
    // A tab can stay "Playing" after its clip ended (Cliq voice notes); at its end that is stopped.
    readonly property bool playedToEnd: browserPlayer && src.isPlaying && trackLength > 0
        && position >= trackLength - 500000
    readonly property bool isPlaying: src.isPlaying && !playedToEnd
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
    // Short clips (chat sounds, voice notes under 20 s) don't turn the small island into the music pill.
    readonly property bool musicActive: hasPlayer && (isPlaying || recentlyPlaying)
        && !(trackLength > 0 && trackLength < 20e6)

    // Players only report the position now and then; count forward from the last report.
    readonly property double position: {
        const extra = src.isPlaying ? (now - src.positionStamp) * 1000 * (src.rate || 1) : 0;
        return Math.max(0, Math.min(trackLength || Infinity, src.positionBase + extra));
    }

    // Ask again now and then, so playing the next clip in the same tab shows again.
    Timer { interval: 2000; repeat: true; running: root.playedToEnd; onTriggered: src.requestPosition() }
    onTrackLengthChanged: src.requestPosition()

    onTrackTitleChanged: {
        src.requestPosition();
        lyricsDelay.restart();
    }
    onExpandedChanged: {
        if (expanded) {
            src.requestPosition();
        } else {
            adhkarPanel = false;   // closing the island closes the counter page (its place is kept)
        }
    }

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
                caption: failed ? tr("Failed") : tr("Done"),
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
    property int lastBrightness: -1

    Connections {
        target: root.src
        function onBrightnessTouched(percent) {
            // Brightness keys move in small steps; KDE dimming an idle screen (and waking it) jumps
            // a long way at once. Show the bar only for the small steps.
            const last = root.lastBrightness;
            root.lastBrightness = percent;
            if (last < 0 || Math.abs(percent - last) <= 15) {
                root.showOsd("video-display-brightness", percent);
            }
        }
    }

    property var lastPluggedIn: undefined
    onPluggedInChanged: {
        const changed = lastPluggedIn !== undefined && pluggedIn !== undefined && pluggedIn !== lastPluggedIn;
        lastPluggedIn = pluggedIn;
        if (changed && batteryPercent >= 0) {
            lowBatteryWarned = 101;
            pushToast({
                icon: pluggedIn ? "battery-charging" : "battery-full",
                caption: pluggedIn ? tr("Charging") : tr("On battery"),
                title: tr("%1%", batteryPercent),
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
                caption: tr("Fully charged"),
                title: tr("%1%", batteryPercent),
                body: tr("You can unplug your charger"),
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
                    caption: tr("Low battery"),
                    title: tr("%1% left", batteryPercent),
                    body: tr("Plug in your charger"),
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
                caption: connected ? tr("Connected") : tr("Disconnected"),
                title: name,
                body: connected && batteryPercent >= 0 ? tr("%1% battery", batteryPercent) : "",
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
                    root.pushToast({ icon: "network-vpn", caption: tr("VPN connected"), title: name, body: "", accent: "#0a84ff" });
                }
            }
            for (const name of before) {
                if (now.indexOf(name) === -1) {
                    root.pushToast({ icon: "network-vpn", caption: tr("VPN disconnected"), title: name, body: "", accent: "#ff9f0a" });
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
            caption: online ? tr("Connected") : tr("Offline"),
            title: online ? state.slice("online:".length) : tr("No network connection"),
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
                caption: tr("Timer"),
                title: tr("Time's up"),
                body: trp("%1 minute timer finished", "%1 minute timer finished", Math.round(timerTotal / 60)),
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
            caption: tr("Hydrate"), accent: "#64d2ff",
            titles: [tr("Time for a glass of water"), tr("Take a few sips of water"), tr("Refill your water glass")],
            body: tr("Staying hydrated keeps you focused"),
        },
        {
            key: "stand", minutes: cfg.standMinutes, emoji: "🧍",
            caption: tr("Move"), accent: "#30d158",
            titles: [tr("Stand up and stretch"), tr("Take a short walk"), tr("Get up and move for 2 minutes")],
            body: tr("Your back will thank you"),
        },
        {
            key: "eyes", minutes: cfg.eyesMinutes, emoji: "👀",
            caption: tr("Rest your eyes"), accent: "#bf5af2",
            titles: [tr("Look at something far away for 20 seconds")],
            body: tr("Blink a few times and relax your focus"),
        },
        {
            key: "posture", minutes: cfg.postureMinutes, emoji: "🪑",
            caption: tr("Posture"), accent: "#ff9f0a",
            titles: [tr("Check your posture")],
            body: tr("Back straight, shoulders relaxed, screen at eye level"),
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
        running: true   // also feeds the daily log's active time, so it runs even with reminders off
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

        dailyLog.recordActivity(idleMs, locked || idleMs >= awayAfterMs);
        checkAdhkar(locked || idleMs >= awayAfterMs);
        if (!remindersOn) {
            return;
        }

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

        // Probably in a call, or focusing: try again on the next check.
        if (micActive || focusPhase === "work") {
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
            actions: r.key === "water" ? [{ name: "local:water", label: tr("Drank one") }] : [],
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
                    // A full adhan from the user's own audio file, or the soft chime.
                    const adhan = (cfg.adhanFile || "").trim().replace(/^file:\/\//, "");
                    playSound(adhan || "/usr/share/sounds/freedesktop/stereo/complete.oga");
                }
                const iftar = isRamadan && previous.key === "maghrib";
                pushToast({
                    emoji: iftar ? "🌙" : "🕌",
                    caption: iftar ? tr("Iftar") : tr("Prayer time"),
                    title: tr("It's time for %1", tr(previous.name)),
                    body: place ? tr("%1 · %2", formatClock(previous.time), place) : formatClock(previous.time),
                    accent: "#34c759",
                    duration: 60000,
                    actions: [{ name: "local:prayed:" + previous.key, label: tr("Prayed") }],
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
                caption: tr("Prayer"),
                title: trp("%2 in %1 minute", "%2 in %1 minutes", minutes, tr(nextPrayer.name)),
                body: tr("At %1", formatClock(nextPrayer.time)),
                accent: "#34c759",
                duration: 10000,
            });
        }
    }

    // ---------------------------------------------------------------- adhkar and verses
    // A short dhikr or a verse every N minutes, the morning and evening adhkar offered once in
    // their windows (Fajr–Dhuhr, Asr–Maghrib), and a counter page in the open island. The texts
    // are in adhkar.js (built from tools/adhkar/sources), the rules in adhkarRules.js. Off by default.
    readonly property bool adhkarOn: !!cfg.adhkarEnabled
    // Today's prayer times for the windows, or null without prayer times or a location.
    // Recomputed once a day (and when settings change). Built from the date's parts: Qt's
    // JavaScript can't parse Date.toDateString() back, which gave invalid times.
    readonly property string todayKey: {
        const d = new Date(now);
        return d.getFullYear() + "-" + d.getMonth() + "-" + d.getDate();
    }
    readonly property var todayTimes: {
        const parts = todayKey.split("-");
        return prayerOn && hasLocation
            ? Prayer.compute(new Date(+parts[0], +parts[1], +parts[2], 12), cfg.latitude, cfg.longitude,
                             prayerMethod, !!Prayer.HANAFI[locationCountry])
            : null;
    }
    readonly property string adhkarWindow: AdhkarRules.windowAt(new Date(now), todayTimes)
    property bool adhkarPanel: false
    property var adhkarState: null           // { kind, set, index, count } while a set is in progress
    property var adhkarSaved: null           // the set put aside while a single dhikr is open
    property double adhkarAdvancedAt: 0      // when the counter last moved to the next dhikr
    property string adhkarDone: ""           // "تقبل الله" for a moment after the last dhikr
    property double adhkarDue: 0             // when the next hourly dhikr/verse is due (ms)
    property var adhkarHourly: null          // nextHourly's state
    property double adhkarLastOffer: 0
    // "Later" per window: { key, until, count } for "morning" and "evening".
    property var adhkarLaterState: ({ morning: null, evening: null })

    // A new interval applies at once (not after the old one runs out).
    readonly property int adhkarMinutesSetting: cfg.adhkarMinutes
    onAdhkarMinutesSettingChanged: adhkarDue = 0

    onAdhkarOnChanged: {
        if (!adhkarOn) {
            closeAdhkar();
            adhkarState = null;
            adhkarSaved = null;
            adhkarDue = 0;
            toastQueue = toastQueue.filter(function (t) { return !t.adhkar; });
            if (currentToast && currentToast.adhkar) {
                nextToast();
            }
        }
    }

    function meetingNow(nowMs) {
        return upcomingMeetings.some(function (m) { return m.start <= nowMs && nowMs < m.end; });
    }

    // Called by the 30 s reminder check with whether you're away.
    function checkAdhkar(away) {
        if (!adhkarOn) {
            return;
        }
        const nowDate = new Date();
        const nowMs = nowDate.getTime();
        // A set in progress belongs to its window; it ends with it (unless the page is open).
        if (adhkarState && !adhkarPanel && (adhkarState.kind === "morning" || adhkarState.kind === "evening")
                && AdhkarRules.windowAt(nowDate, todayTimes) !== adhkarState.kind) {
            adhkarState = null;
        }
        if (away || micActive || focusPhase === "work" || meetingNow(nowMs)) {
            return;
        }
        if (cfg.adhkarMorningEvening && todayTimes && offerAdhkar(nowDate)) {
            return;
        }
        const minutes = cfg.adhkarMinutes;
        if (!(minutes > 0)) {
            adhkarDue = 0;
            return;
        }
        if (!adhkarDue) {
            adhkarDue = nowMs + minutes * 60000;
            return;
        }
        if (nowMs < adhkarDue) {
            return;
        }
        // Keep clear of a prayer heads-up / adhan and of the morning/evening offer.
        const prayerNear = nextPrayer && Math.abs(nextPrayer.time.getTime() - nowMs) < 10 * 60000;
        if (prayerNear || nowMs - adhkarLastOffer < 10 * 60000 || adhkarPanel) {
            return;
        }
        adhkarDue = nowMs + minutes * 60000;
        showHourlyAdhkar();
    }

    function showHourlyAdhkar() {
        const next = AdhkarRules.nextHourly(Adhkar, adhkarHourly, !!cfg.adhkarVerses, Math.random);
        adhkarHourly = next.state;
        const item = next.item;
        const verse = next.kind === "verse";
        const ayahs = verse ? arabicNumber(item.ayah) + (item.ayahEnd !== item.ayah ? "–" + arabicNumber(item.ayahEnd) : "") : "";
        pushToast({
            adhkar: true,
            arabic: true,
            emoji: verse ? "📖" : "📿",
            caption: verse ? tr("Verse") : tr("Dhikr"),
            title: item.text,
            body: verse ? item.surah + " · " + ayahs : item.countLabel,
            accent: verse ? "#64d2ff" : "#30d158",
            duration: 8000 + Math.min(7000, 20 * item.text.length),
            local: verse ? "" : "adhkar-one:" + Adhkar.SHORT.indexOf(item),
        });
    }

    function arabicNumber(n) {
        return String(n).replace(/[0-9]/g, function (d) { return "٠١٢٣٤٥٦٧٨٩"[d]; });
    }

    // Offers the morning or evening adhkar when due; returns whether it did.
    function offerAdhkar(nowDate) {
        const kind = AdhkarRules.windowAt(nowDate, todayTimes);
        if (!kind) {
            return false;
        }
        const key = AdhkarRules.windowKey(nowDate, kind);
        let later = adhkarLaterState[kind];
        if (!later || later.key !== key) {
            later = { key: key, until: 0, count: 0 };
        }
        const offered = kind === "morning" ? cfg.adhkarOfferedMorning : cfg.adhkarOfferedEvening;
        if (!AdhkarRules.shouldOffer(nowDate, todayTimes, kind, offered, later.until, later.count)) {
            return false;
        }
        if (adhkarPanel || (adhkarState && adhkarState.kind === kind)) {
            return false;   // already saying them
        }
        if (kind === "morning") {
            cfg.adhkarOfferedMorning = key;
        } else {
            cfg.adhkarOfferedEvening = key;
        }
        adhkarLastOffer = nowDate.getTime();
        const set = AdhkarRules.setFor(Adhkar, kind);
        const friday = kind === "morning" && nowDate.getDay() === 5;
        pushToast({
            adhkar: true,
            emoji: kind === "morning" ? "☀️" : "🌙",
            caption: kind === "morning" ? tr("Morning adhkar") : tr("Evening adhkar"),
            title: kind === "morning" ? "أذكار الصباح" : "أذكار المساء",
            body: tr("%1 adhkar · about %2 minutes", set.length, 10) + (friday ? " · " + tr("Also: Surat al-Kahf today") : ""),
            accent: kind === "morning" ? "#ffd60a" : "#bf5af2",
            duration: 60000,
            local: "adhkar-start:" + kind,
            actions: [{ name: "local:adhkar-start:" + kind, label: tr("Start") },
                      { name: "local:adhkar-later:" + kind, label: tr("Later") }],
        });
        return true;
    }

    // "Later": ask again in 30 minutes, at most twice more in this window.
    function adhkarLater(kind) {
        const nowDate = new Date();
        const key = AdhkarRules.windowKey(nowDate, kind);
        const old = adhkarLaterState[kind];
        const count = old && old.key === key ? old.count + 1 : 1;
        const next = { morning: adhkarLaterState.morning, evening: adhkarLaterState.evening };
        next[kind] = { key: key, until: nowDate.getTime() + 30 * 60000, count: count };
        adhkarLaterState = next;
        if (kind === "morning") {
            cfg.adhkarOfferedMorning = "";
        } else {
            cfg.adhkarOfferedEvening = "";
        }
    }

    // Opens the counter with a set ("morning", "evening", "tasbeeh"), continuing one in progress.
    function openAdhkar(kind) {
        putBackSet();
        if (!adhkarState || adhkarState.kind !== kind) {
            adhkarState = { kind: kind, set: AdhkarRules.setFor(Adhkar, kind), index: 0, count: 0 };
        }
        showAdhkarPage();
    }

    // Opens the counter with one dhikr from the hourly message.
    function openSingleDhikr(index) {
        const item = Adhkar.SHORT[index];
        if (!item) {
            return;
        }
        // A set in progress is put aside, not lost, and comes back when this dhikr is done or closed.
        if (adhkarState && adhkarState.kind !== "one") {
            adhkarSaved = adhkarState;
        }
        adhkarState = { kind: "one", set: [item], index: 0, count: 0 };
        showAdhkarPage();
    }

    // Brings back the set put aside for a single dhikr.
    function putBackSet() {
        if (adhkarState && adhkarState.kind === "one") {
            adhkarState = adhkarSaved;
            adhkarSaved = null;
        }
    }

    function showAdhkarPage() {
        adhkarDone = "";
        adhkarAdvancedAt = 0;
        claudePanel = false;
        claudeAskOpen = false;
        adhkarPanel = true;
        expanded = true;
        adhkarIdle.restart();
    }

    function adhkarTap() {
        if (!adhkarState || adhkarDone) {
            return;
        }
        if (AdhkarRules.tapPaused(adhkarAdvancedAt, Date.now())) {
            return;   // just moved on: let the next dhikr be read first
        }
        adhkarIdle.restart();
        const r = AdhkarRules.tap(adhkarState);
        adhkarState = { kind: adhkarState.kind, set: r.state.set, index: r.state.index, count: r.state.count };
        if (r.advanced) {
            adhkarAdvancedAt = Date.now();
        }
        if (r.finished) {
            finishAdhkar();
        }
    }

    function adhkarSkip() {
        if (!adhkarState || adhkarDone) {
            return;
        }
        adhkarIdle.restart();
        const r = AdhkarRules.skip(adhkarState);
        adhkarState = { kind: adhkarState.kind, set: r.state.set, index: r.state.index, count: r.state.count };
        if (r.finished) {
            finishAdhkar();
        }
    }

    function finishAdhkar() {
        adhkarDone = "تقبل الله";
        const single = adhkarState && adhkarState.kind === "one";
        adhkarState = single ? adhkarSaved : null;
        adhkarSaved = null;
        adhkarDoneTimer.restart();
    }

    // Closes the page; a set in progress keeps its place.
    function closeAdhkar() {
        putBackSet();
        adhkarIdle.stop();
        adhkarDoneTimer.stop();
        adhkarDone = "";
        if (adhkarPanel) {
            adhkarPanel = false;
            expanded = false;
        }
    }

    // The counter never holds the island open: it closes after 5 minutes without a tap.
    Timer { id: adhkarIdle; interval: 5 * 60000; onTriggered: root.closeAdhkar() }
    Timer { id: adhkarDoneTimer; interval: 3000; onTriggered: root.closeAdhkar() }

    // ---------------------------------------------------------------- meetings (calendar link)
    // The calendar is read from a private iCal link (e.g. Google Calendar's "Secret address in
    // iCal format"), every 10 minutes; it's parsed once per download into the next day's meetings.
    readonly property string calendarUrl: (cfg.calendarUrl || "").trim()
    readonly property int meetingMinutes: cfg.meetingMinutes
    property var upcomingMeetings: []      // [{ uid, title, start, end, link }] for the next 24 h
    property var meetingAnnounced: ({})    // "<uid>|<start>|soon" / "|now" already shown
    property string calendarWarnedFor: ""  // the link the "isn't working" message was shown for

    // Shown once per link when the calendar answers with an error or with something that isn't a
    // calendar (e.g. the public address of a private Google calendar gives 404). Not when the
    // network is down: that fixes itself.
    function warnCalendarLink() {
        if (calendarWarnedFor === calendarUrl) {
            return;
        }
        if (!ready) {   // messages are dropped for the first seconds; try again after them
            calendarWarnLater.restart();
            return;
        }
        calendarWarnedFor = calendarUrl;
        pushToast({
            emoji: "📅",
            caption: tr("Calendar"),
            title: tr("Your calendar link isn't working"),
            body: tr("Use the calendar's secret iCal address"),
            accent: "#ff9f0a",
            duration: 15000,
        });
    }

    Timer { id: calendarWarnLater; interval: 3000; onTriggered: root.warnCalendarLink() }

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
                if (xhr.status) {
                    root.warnCalendarLink();
                }
                return; // keep the meetings we already know about
            }
            root.calendarWarnedFor = "";
            const now = Date.now();
            try {
                root.upcomingMeetings = Calendar.meetings(xhr.responseText, new Date(now - 5 * 60000),
                                                          new Date(now + 24 * 3600000), root.calendarUrl);
            } catch (e) {
                console.warn("Dynamic Island: couldn't read the calendar: " + e);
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
                    caption: trp("Meeting in %1 minute", "Meeting in %1 minutes", minutes),
                    title: m.title,
                    body: m.link ? tr("%1 · Click to join", time) : time,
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
                    caption: tr("Starting now"),
                    title: m.title,
                    body: m.link ? tr("Click to join") : time,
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
            showChip(capsLock ? "input-caps-on" : "input-keyboard", capsLock ? tr("Caps Lock on") : tr("Caps Lock off"));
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
        running: root.privacyDots || !!root.cfg.autoQuiet
        triggeredOnStart: true
        onTriggered: root.src.run(
            "fuser /dev/video* 2>/dev/null | tr -d ' \\n'; echo '|';"
            + " ps -eo comm=,args= | grep -E '^(simplescreenrec|kazam|vokoscreenNG|peek|wf-recorder|gpu-screen-reco|kooha|recordmydesktop)[[:space:]]|^ffmpeg .*(x11grab|kmsgrab)' | grep -v grep | head -n 1;"
            // Screen sharing: the small "… is sharing your screen" bars browsers open (X11), or a
            // screencast stream in PipeWire (Wayland, through the desktop portal).
            + " echo '|'; { xwininfo -root -tree 2>/dev/null | grep -ciE 'is sharing (your screen|a window|this tab|a tab)|sharing indicator';"
            + " pw-cli ls Node 2>/dev/null | grep -ciE 'screencast|screen-cast'; } | paste -sd+ | bc",
            root.onPrivacyPoll)
    }
    onPrivacyDotsChanged: if (!privacyDots) { cameraActive = false; recording = false; }
    property bool sharingScreen: false
    function onPrivacyPoll(output) {
        const parts = (output || "").split("|");
        sharingScreen = (parseInt((parts[2] || "").trim(), 10) || 0) > 0;
        if (!privacyDots) {
            return;
        }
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
                caption: tr("Running hot"),
                title: tr("CPU at %1 °C", Math.round(temp)),
                body: tr("Close heavy apps or give the laptop some air"),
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
                    caption: tr("Updates"),
                    title: trp("%1 update available", "%1 updates available", count),
                    body: tr("Click to open Discover"),
                    accent: "#0a84ff",
                    duration: 10000,
                    command: "plasma-discover --mode update",
                });
            }
        });
    }

    // ---------------------------------------------------------------- focus timer (Pomodoro)
    // 25 minutes of focus, then a 5-minute break, repeating until stopped. During focus the
    // health reminders pause and everyday notifications wait for the break.
    property string focusPhase: ""          // "", "work" or "break"
    property double focusEnd: 0
    property int focusRounds: 0
    property var heldNotifications: []
    readonly property int focusWorkMinutes: cfg.focusMinutes > 0 ? cfg.focusMinutes : 25
    readonly property int focusBreakMinutes: cfg.focusBreakMinutes > 0 ? cfg.focusBreakMinutes : 5
    readonly property int focusRemaining: focusPhase ? Math.max(0, Math.ceil((focusEnd - now) / 1000)) : 0
    readonly property int focusTotal: (focusPhase === "work" ? focusWorkMinutes : focusBreakMinutes) * 60

    function startFocus() {
        focusRounds = 0;
        enterFocusPhase("work");
        expanded = false;
    }
    function stopFocus() {
        focusPhase = "";
        releaseHeldNotifications();
    }
    function enterFocusPhase(phase) {
        focusPhase = phase;
        focusEnd = Date.now() + (phase === "work" ? focusWorkMinutes : focusBreakMinutes) * 60000;
        now = Date.now();
    }
    function releaseHeldNotifications() {
        if (fullScreenQuiet) {
            return;
        }
        const held = heldNotifications;
        const caption = heldInFullScreen ? tr("While in full screen") : tr("While you focused");
        heldNotifications = [];
        heldInFullScreen = false;
        if (held.length === 1) {
            pushToast(held[0]);
        } else if (held.length > 1) {
            pushToast({
                icon: "preferences-desktop-notification",
                caption: caption,
                title: trp("%1 notification", "%1 notifications", held.length),
                body: held.slice(0, 3).map(function (t) { return t.caption || t.title; }).join(", "),
                accent: "#0a84ff",
                duration: 8000,
            });
        }
    }
    onFocusRemainingChanged: {
        if (!focusPhase || focusRemaining > 0) {
            return;
        }
        playSound("/usr/share/sounds/freedesktop/stereo/complete.oga");
        if (focusPhase === "work") {
            focusRounds++;
            enterFocusPhase("break");
            pushToast({ emoji: "☕", caption: tr("Break"), title: tr("Time for a %1-minute break", focusBreakMinutes),
                        body: trp("%1 focus round done", "%1 focus rounds done", focusRounds), accent: "#30d158", duration: 8000 });
            releaseHeldNotifications();
        } else {
            enterFocusPhase("work");
            pushToast({ emoji: "🎯", caption: tr("Focus"), title: tr("Back to focus for %1 minutes", focusWorkMinutes),
                        body: "", accent: "#ff453a", duration: 6000 });
        }
    }

    // ---------------------------------------------------------------- today's agenda
    // The rest of today's meetings (from the calendar link) for the open panel.
    readonly property var agenda: {
        const t = now;
        const end = new Date(t);
        end.setHours(23, 59, 59, 999);
        return upcomingMeetings.filter(function (m) {
            return m.end.getTime() > t && m.start.getTime() <= end.getTime();
        }).slice(0, 3);
    }
    function joinMeeting(meeting) {
        if (meeting && meeting.link) {
            Qt.openUrlExternally(meeting.link);
        }
    }

    // ---------------------------------------------------------------- weather (Open-Meteo)
    // Current temperature for the prayer-times location, every 30 minutes. Open-Meteo is free and
    // needs no account; only the rough coordinates are sent.
    property string weatherText: ""
    property string weatherEmoji: ""
    readonly property bool weatherOn: cfg.weatherEnabled && hasLocation
    function weatherIcon(code, isDay) {
        if (code === 0) return isDay ? "☀️" : "🌙";
        if (code <= 2) return isDay ? "🌤️" : "☁️";
        if (code === 3) return "☁️";
        if (code === 45 || code === 48) return "🌫️";
        if (code >= 51 && code <= 57) return "🌦️";
        if (code >= 61 && code <= 67) return "🌧️";
        if (code >= 71 && code <= 77) return "❄️";
        if (code >= 80 && code <= 82) return "🌦️";
        if (code >= 85 && code <= 86) return "🌨️";
        if (code >= 95) return "⛈️";
        return "🌡️";
    }
    function fetchWeather() {
        if (!weatherOn) {
            weatherText = "";
            return;
        }
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) {
                return;
            }
            try {
                const c = JSON.parse(xhr.responseText).current;
                root.weatherEmoji = root.weatherIcon(c.weather_code, c.is_day === 1);
                root.weatherText = Math.round(c.temperature_2m) + "°";
            } catch (e) {
                // keep the last reading
            }
        };
        xhr.open("GET", "https://api.open-meteo.com/v1/forecast?latitude=" + cfg.latitude.toFixed(2)
                 + "&longitude=" + cfg.longitude.toFixed(2) + "&current=temperature_2m,weather_code,is_day");
        xhr.send();
    }
    onWeatherOnChanged: fetchWeather()
    Timer {
        interval: 30 * 60 * 1000
        repeat: true
        running: root.weatherOn
        triggeredOnStart: true
        onTriggered: root.fetchWeather()
    }

    // ---------------------------------------------------------------- Hijri date & Ramadan
    // Today's Hijri date from AlAdhan (only the date is sent), refreshed daily; the offline
    // calculation is used until then. `hijriOffset` shifts it for local moon sighting.
    property var hijriOnline: null      // { key: "dd-mm-yyyy", day, month, year }
    // The offset shifts which Gregorian day we ask about, e.g. -1 when the month started a day later locally.
    function hijriKey() {
        const d = new Date(now);
        d.setDate(d.getDate() + (cfg.hijriOffset || 0));
        return Qt.formatDate(d, "dd-MM-yyyy");
    }
    readonly property var hijriToday: {
        const d = new Date(now);
        d.setDate(d.getDate() + (cfg.hijriOffset || 0));
        const key = Qt.formatDate(d, "dd-MM-yyyy");
        return hijriOnline && hijriOnline.key === key ? hijriOnline : Hijri.fromDate(d, 0);
    }
    readonly property string hijriText: Hijri.format(hijriToday, isArabic)
    readonly property bool isRamadan: hijriToday.month === 9
    function fetchHijri() {
        const key = hijriKey();
        if (hijriOnline && hijriOnline.key === key) {
            return;
        }
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200) {
                return;
            }
            try {
                const h = JSON.parse(xhr.responseText).data.hijri;
                root.hijriOnline = { key: key, day: parseInt(h.day, 10), month: h.month.number, year: parseInt(h.year, 10) };
            } catch (e) {
                // keep the calculation
            }
        };
        xhr.open("GET", "https://api.aladhan.com/v1/gToH/" + key);
        xhr.send();
    }
    Timer {
        interval: 60 * 60 * 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.fetchHijri()
    }

    // ---------------------------------------------------------------- quick toggles
    readonly property bool wifiAvailable: !!src.wifiAvailable
    readonly property bool wifiOn: !!src.wifiOn
    readonly property bool bluetoothAvailable: !!src.bluetoothAvailable
    readonly property bool bluetoothOn: !!src.bluetoothOn
    readonly property bool nightLightAvailable: !!src.nightLightAvailable
    readonly property bool nightLightOn: !!src.nightLightOn
    readonly property bool micAvailable: !!src.micAvailable
    readonly property bool micMuted: !!src.micMuted
    function toggleWifi() { src.setWifi(!wifiOn); }
    function toggleBluetooth() { src.setBluetooth(!bluetoothOn); }
    function toggleNightLight() { src.toggleNightLight(); }
    function toggleMicMute() { src.toggleMicMute(); }

    // Quiet mode: the island holds everyday notifications until it's turned off (KDE keeps them too).
    property bool quietMode: false
    function toggleQuiet() {
        quietMode = !quietMode;
        if (!quietMode) {
            releaseHeldNotifications();
        }
    }

    // ---------------------------------------------------------------- music extras
    readonly property var players: src.players || []
    readonly property string currentPlayerId: src.currentPlayerId || ""
    readonly property var shuffle: src.shuffle
    readonly property var loopStatus: src.loopStatus
    readonly property int volumePercent: src.volumePercent || 0
    function selectPlayer(id) { src.selectPlayer(id); }
    function toggleShuffle() { src.toggleShuffle(); }
    function cycleLoop() { src.cycleLoop(); }
    function setVolume(percent) { src.setVolumePercent(Math.max(0, Math.min(100, Math.round(percent)))); }

    // ---------------------------------------------------------------- phone (KDE Connect)
    // Once a minute, if KDE Connect is installed: the first paired, reachable phone and its battery.
    // Calls and texts arrive as ordinary notifications (styled above).
    property var phone: null   // { id, name, charge, charging }
    property bool phoneLowWarned: false
    Timer {
        interval: 60000
        repeat: true
        running: root.cfg.phoneEnabled
        triggeredOnStart: true
        onTriggered: root.src.run(
            "command -v kdeconnect-cli >/dev/null || exit 0;"
            + " kdeconnect-cli -a --id-name-only 2>/dev/null | head -n 1 | { read id name; [ -n \"$id\" ] || exit 0;"
            + " p=/modules/kdeconnect/devices/$id;"
            + " get() { dbus-send --session --print-reply --dest=org.kde.kdeconnect $p/battery org.freedesktop.DBus.Properties.Get string:org.kde.kdeconnect.device.battery string:$1 2>/dev/null; };"
            + " old() { dbus-send --session --print-reply --dest=org.kde.kdeconnect $p org.kde.kdeconnect.device.battery.$1 2>/dev/null; };"
            + " c=$( (get charge || old charge) | grep -oE 'int32 -?[0-9]+' | grep -oE -- '-?[0-9]+$');"
            + " ch=$( (get isCharging || old isCharging) | grep -oE 'boolean (true|false)');"
            + " echo \"$id|$name|$c|$ch\"; }",
            root.onPhonePoll)
    }
    function onPhonePoll(output) {
        const parts = (output || "").trim().split("|");
        if (parts.length < 4 || !parts[0]) {
            phone = null;
            return;
        }
        const charge = parts[2] === "" ? -1 : parseInt(parts[2], 10);
        const charging = /true/.test(parts[3]);
        phone = { id: parts[0], name: parts[1], charge: isNaN(charge) ? -1 : charge, charging: charging };
        if (charge >= 0 && charge <= 15 && !charging && !phoneLowWarned) {
            phoneLowWarned = true;
            pushToast({ emoji: "📱", caption: tr("Phone battery low"), title: tr("%1 at %2%", parts[1], charge),
                        body: tr("Plug in your phone"), accent: "#ff453a", duration: 8000 });
        } else if (charge > 20 || charging) {
            phoneLowWarned = false;
        }
    }
    function ringPhone() {
        if (phone) {
            src.run("kdeconnect-cli -d '" + phone.id.replace(/[^A-Za-z0-9_-]/g, "") + "' --ring", null);
        }
    }

    // ---------------------------------------------------------------- live call activity
    // A microphone held for more than 8 s is treated as a call (shorter: a voice note or dictation).
    // Short mic drops (an app reopening the stream) don't end it.
    readonly property string micClient: src.micClient || ""
    property bool callActive: false
    property double callSince: 0
    readonly property bool showCall: callActive && cfg.callActivity
    Timer {
        id: callConfirm
        interval: 8000
        onTriggered: if (root.micActive) { root.callActive = true; root.callSince = Date.now() - 8000; }
    }
    Timer {
        id: callEnd
        interval: 4000
        onTriggered: if (!root.micActive) root.callActive = false
    }
    onMicActiveChanged: {
        if (micActive) {
            callEnd.stop();
            if (!callActive) callConfirm.restart();
        } else {
            callConfirm.stop();
            callEnd.restart();
        }
    }
    readonly property string callApp: {
        const c = micClient.toLowerCase();
        if (/chrom|brave|edge|vivaldi|opera/.test(c)) return tr("Browser call");
        if (/firefox/.test(c)) return tr("Browser call");
        if (/zoom/.test(c)) return "Zoom";
        if (/teams/.test(c)) return "Teams";
        if (/slack/.test(c)) return "Slack";
        if (/discord/.test(c)) return "Discord";
        return micClient || tr("Call");
    }

    // ---------------------------------------------------------------- full screen
    // Each island reports whether the window in front of it is full screen; the island hides
    // there, and only calls and urgent alerts get through until the film or game ends.
    property var fullScreenOn: ({})
    property bool heldInFullScreen: false
    property bool canShowOverFullScreen: true   // false on Plasma 6: KWin stacks the island under it
    readonly property bool hideInFullScreen: cfg.hideInFullScreen !== false
    readonly property bool fullScreenQuiet: hideInFullScreen && Object.keys(fullScreenOn).length > 0
    function setFullScreen(key, on) {
        const next = Object.assign({}, fullScreenOn);
        if (on) {
            next[key] = true;
        } else {
            delete next[key];
        }
        fullScreenOn = next;
    }
    function urgentToast(toast) {
        return !!toast && (toast.accent === "#ff453a" || toast.emoji === "📞");
    }
    readonly property bool urgentShowing: urgentToast(currentToast)
    onFullScreenQuietChanged: {
        if (fullScreenQuiet) {
            expanded = false;
        } else if (!autoQuiet && !quietMode && focusPhase !== "work") {
            releaseHeldNotifications();
        }
    }

    // ---------------------------------------------------------------- auto quiet mode
    // Hold everyday notifications while in a call or sharing the screen.
    readonly property bool screenSharing: sharingScreen
    readonly property bool autoQuiet: !!cfg.autoQuiet && (callActive || screenSharing)
    onAutoQuietChanged: {
        if (!autoQuiet && !quietMode && focusPhase !== "work") {
            releaseHeldNotifications();
        }
    }

    // ---------------------------------------------------------------- clipboard history
    property var clipHistory: []
    function recopy(text) {
        src.setClipboard(text);
        showChip("edit-paste", tr("Copied again"));
    }

    // ---------------------------------------------------------------- daily log: water, prayers, active time
    DailyLog {
        id: dailyLog
        cfg: root.cfg
        now: root.now
        waterGoal: root.cfg.waterGoal > 0 ? root.cfg.waterGoal : 8
        breakAfterMinutes: root.cfg.breakMinutes
        onBreakSuggested: function (minutes) {
            root.pushToast({
                emoji: "🧘",
                caption: root.tr("Take a break"),
                title: root.tr("You've been working for %1", dailyLog.formatDuration(minutes * 60000)),
                body: root.tr("Stand up, stretch and rest your eyes for a few minutes"),
                accent: "#30d158",
                duration: 10000,
            });
        }
    }
    readonly property var log: dailyLog
    function handleLocalAction(name) {
        if (name === "water") {
            dailyLog.addWater();
            showChip("edit-paste", tr("Water: %1 of %2", dailyLog.water, dailyLog.waterGoal));
        } else if (name.indexOf("prayed:") === 0) {
            dailyLog.setPrayed(name.slice(7), true);
        } else if (/^claude-(allow|deny|app|all):/.test(name)) {
            const colon = name.indexOf(":");
            claudeBridge.answer(name.slice(colon + 1), name.slice(7, colon));
        } else if (name.indexOf("claude-focus:") === 0) {
            claudeBridge.focus(name.slice(13));
        } else if (name === "use-island-osd") {
            // Plasma reads this at once; no restart needed.
            src.run("kwriteconfig6 --file plasmarc --group OSD --key Enabled false 2>/dev/null"
                + " || kwriteconfig5 --file plasmarc --group OSD --key Enabled false", null);
        } else if (name === "claude-explain") {
            claudeQuickPrompt("explain", cfg.claudeFolder || "~");
        } else if (name.indexOf("adhkar-start:") === 0) {
            openAdhkar(name.slice(13));
        } else if (name.indexOf("adhkar-later:") === 0) {
            adhkarLater(name.slice(13));
        } else if (name.indexOf("adhkar-one:") === 0) {
            openSingleDhikr(parseInt(name.slice(11), 10));
        } else if (name === "claude-open") {
            claudePanel = true;
            expanded = true;
        }
    }

    // End-of-day summary, once a day after the chosen hour (0 = off).
    Timer {
        interval: 60000
        repeat: true
        running: root.cfg.summaryHour > 0
        onTriggered: {
            const d = new Date();
            const today = Qt.formatDate(d, "yyyy-MM-dd");
            if (d.getHours() < root.cfg.summaryHour || root.cfg.summaryShownDate === today || !root.ready) {
                return;
            }
            root.cfg.summaryShownDate = today;
            root.pushToast({
                emoji: "📊",
                caption: root.tr("Your day"),
                title: root.tr("%1 active · %2 focus rounds", dailyLog.formatDuration(dailyLog.activeMs), root.focusRounds),
                body: root.tr("Water %1 of %2 · Prayers %3 of 5", dailyLog.water, dailyLog.waterGoal, dailyLog.prayedCount),
                accent: "#0a84ff",
                duration: 12000,
            });
        }
    }

    // ---------------------------------------------------------------- GitHub checks
    GitHubChecks {
        id: ghChecks
        run: root.src.run
        enabled: !!root.cfg.githubChecks
        // Only a message; clicking it opens the pull request.
        onCheckFinished: function (repo, number, title, url, passed) {
            root.pushToast({
                icon: passed ? "emblem-success" : "emblem-error",
                caption: passed ? root.tr("Checks passed") : root.tr("Checks failed"),
                title: title,
                body: repo + " #" + number,
                accent: passed ? "#30d158" : "#ff453a",
                duration: 10000,
                url: url,
            });
        }
    }

    // ---------------------------------------------------------------- first start
    // A KDE Store install never runs install.sh: add the start-menu entry, and offer (never force)
    // to turn off KDE's own volume/brightness pop-up, which the island replaces.
    Timer {
        interval: 8000
        running: root.ready && !root.cfg.firstRunDone
        onTriggered: {
            root.cfg.firstRunDone = true;
            const bin = decodeURIComponent(Qt.resolvedUrl("../bin/").toString().replace(/^file:\/\//, ""));
            root.src.run("sh '" + bin.replace(/'/g, "'\\''") + "first-run.sh'", null);
            root.src.run("kreadconfig6 --file plasmarc --group OSD --key Enabled 2>/dev/null"
                + " || kreadconfig5 --file plasmarc --group OSD --key Enabled", function (out) {
                if (String(out || "").trim() === "false") {
                    return;
                }
                root.pushToast({
                    icon: "audio-volume-high",
                    caption: root.tr("Dynamic Island"),
                    title: root.tr("Show volume and brightness in the island?"),
                    body: root.tr("KDE's own pop-up then turns off."),
                    accent: "#0a84ff",
                    duration: 20000,
                    actions: [{ name: "local:use-island-osd", label: root.tr("Use the island") }],
                });
            });
        }
    }

    // ---------------------------------------------------------------- Claude Code
    // What Claude Code is doing (its hooks), the plan usage (its status line), and questions asked
    // from the island, whose file edits and commands wait for Allow / Deny here.
    readonly property string claudeScript: decodeURIComponent(
        Qt.resolvedUrl("../claude/island-claude.py").toString().replace(/^file:\/\//, ""))
    readonly property string claudeIcon: Qt.resolvedUrl("../claude/sparkle.svg").toString()
    readonly property color claudeColor: "#e0896a"
    readonly property bool claudeOn: !!cfg.claudeEnabled
    readonly property var claude: claudeBridge
    // A Claude session or a question from the island is busy, or waits for an answer.
    readonly property bool claudeBusy: claudeOn
        && (claudeBridge.activeSessions.length > 0 || claudeBridge.askBusy || claudeBridge.approvals.length > 0)
    property bool claudePanel: false      // the open island shows the island's own Claude conversation
    property bool claudeAskOpen: false    // the Ask box is open
    property bool claudeFollowUp: false   // the Ask box continues the last conversation
    property real claudeWarnedReset: 0    // the 5-hour window already warned about…
    property int claudeWarned: 0          // …and at which level (80 or 95 %)

    // Adds the hooks and the status line to ~/.claude/settings.json when turned on (and at each
    // start, in case the widget moved); removes them when turned off.
    onClaudeOnChanged: if (!claudeOn) claudeBridge.uninstall()
    readonly property string claudeInstallKey: claudeOn + "/" + !!cfg.claudeApprovals + "/" + cfg.claudeApprovalWait
    onClaudeInstallKeyChanged: if (claudeOn) claudeInstallTimer.restart()
    Timer {
        id: claudeInstallTimer
        interval: 4000
        running: root.claudeOn
        onTriggered: claudeBridge.install(!!root.cfg.claudeApprovals, root.cfg.claudeApprovalWait || 25)
    }

    // Approvals from the island's own questions (shown on the Claude page) and from other
    // Claude Code sessions (shown as messages and in the Claude row).
    readonly property var claudeAskApprovals: claudeBridge.approvals.filter(function (a) { return a.source !== "session"; })
    readonly property var claudeSessionApprovals: claudeBridge.approvals.filter(function (a) { return a.source === "session"; })
    property string lastCopied: ""

    ClaudeBridge {
        id: claudeBridge
        run: root.src.run
        scriptPath: root.claudeScript
        enabled: root.claudeOn
        onSessionNeedsApproval: function (session) {
            root.pushToast({
                icon: root.claudeIcon,
                caption: root.tr("Claude needs your OK"),
                title: session.project || "Claude",
                body: session.message || session.step || "",
                accent: "#ff9f0a",
                duration: 12000,
                local: "claude-focus:" + session.id,
            });
        }
        onSessionFinished: function (session) {
            // Quick replies don't need a message; longer tasks do, since you may have looked away.
            if ((session.finished || 0) - (session.started || 0) < 30) {
                return;
            }
            root.pushToast({
                icon: root.claudeIcon,
                caption: root.tr("Claude is done"),
                title: session.project || "Claude",
                body: session.message || "",
                accent: root.claudeColor,
                duration: 8000,
                local: "claude-focus:" + session.id,
            });
        }
        onSessionFailed: function (session) {
            root.pushToast({
                icon: root.claudeIcon,
                caption: root.tr("Claude stopped with an error"),
                title: session.project || "Claude",
                body: session.message || "",
                accent: "#ff453a",
                duration: 8000,
                local: "claude-focus:" + session.id,
            });
        }
        onApprovalRequested: function (approval) {
            const fromSession = approval.source === "session";
            if (!fromSession && root.expanded && root.claudePanel) {
                return;   // the open island already shows Allow / Deny
            }
            const actions = [
                { name: "local:claude-allow:" + approval.id, label: root.tr("Allow") },
                { name: "local:claude-deny:" + approval.id, label: root.tr("Deny") },
            ];
            if (fromSession) {
                // Hands the question back to Claude Code's own dialog at once.
                actions.push({ name: "local:claude-app:" + approval.id, label: root.tr("In app") });
            } else {
                // The island's own task: allow this and everything else it asks for.
                actions.splice(1, 0, { name: "local:claude-all:" + approval.id, label: root.tr("Allow all") });
            }
            root.pushToast({
                icon: root.claudeIcon,
                caption: fromSession ? root.tr("Claude in %1 wants to", approval.project || "Claude")
                    : root.tr("Claude wants to"),
                title: approval.what,
                body: approval.detail || "",
                accent: "#ff9f0a",
                // A session's question goes back to Claude Code after the wait, so the message goes too.
                duration: fromSession ? (root.cfg.claudeApprovalWait || 25) * 1000 : 60000,
                actions: actions,
                approvalId: approval.id,
            });
        }
        onAskFinished: function (ask) {
            if (root.expanded && root.claudePanel) {
                return;
            }
            const done = ask.state === "done";
            root.pushToast({
                icon: root.claudeIcon,
                caption: done ? root.tr("Claude answered") : ask.state === "stopped"
                    ? root.tr("Claude stopped") : root.tr("Claude ran into a problem"),
                title: ask.prompt || "",
                body: done ? root.claudeFirstLine(ask.text) : (ask.message || ""),
                accent: done ? root.claudeColor : "#ff453a",
                duration: 10000,
                local: "claude-open",
            });
        }
    }

    // A question answered elsewhere (the island's panel, Claude's own dialog) or given up on:
    // its message goes, so a click can't answer a question that no longer exists.
    Connections {
        target: claudeBridge
        function onApprovalsChanged() {
            const open = {};
            claudeBridge.approvals.forEach(function (a) { open[a.id] = true; });
            const stale = function (t) { return !!t && !!t.approvalId && !open[t.approvalId]; };
            root.toastQueue = root.toastQueue.filter(function (t) { return !stale(t); });
            if (stale(root.currentToast)) {
                root.nextToast();
            }
        }
    }

    // A message when the 5-hour limit passes 80 % and 95 %, once per window.
    Connections {
        target: claudeBridge
        function onUsageChanged() {
            const window = claudeBridge.usage && claudeBridge.usage.five_hour;
            if (!window || typeof window.used !== "number") {
                return;
            }
            if (window.resets !== root.claudeWarnedReset) {
                root.claudeWarnedReset = window.resets || 0;
                root.claudeWarned = 0;
            }
            const level = window.used >= 95 ? 95 : window.used >= 80 ? 80 : 0;
            if (level > root.claudeWarned) {
                root.claudeWarned = level;
                root.pushToast({
                    icon: root.claudeIcon,
                    caption: root.tr("Claude usage"),
                    title: root.tr("%1% of your 5-hour limit used", Math.round(window.used)),
                    body: window.resets ? root.tr("Resets %1", root.claudeResetText(window.resets)) : "",
                    accent: level >= 95 ? "#ff453a" : "#ff9f0a",
                    duration: 10000,
                });
            }
        }
    }

    // Error messages and stack traces (Laravel/PHP, Python, JavaScript, shells, SQL).
    function looksLikeError(text) {
        text = String(text || "");
        if (text.length < 15 || text.length > 20000) {
            return false;
        }
        return /(Exception\b|Traceback \(most recent call last\)|\bError:|\bERROR\b|Fatal error|SQLSTATE\[|Stack trace:|panicked at|Segmentation fault|Uncaught |npm ERR!|failed with exit code|command not found)/.test(text)
            || /^\s+at .+[:(]\d+/m.test(text) || /\.php(:| on line )\d+/.test(text) || /File ".+", line \d+/.test(text);
    }

    function claudeFirstLine(text) {
        const lines = String(text || "").split("\n");
        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].replace(/^[#>*\-\s]+/, "").trim();
            if (line) {
                return line;
            }
        }
        return "";
    }

    // "in 2h 10m" until a reset time given in Unix seconds.
    function claudeResetText(resetsAt) {
        const m = Math.max(0, Math.round((resetsAt * 1000 - Date.now()) / 60000));
        return m >= 60 ? tr("in %1h %2m", Math.floor(m / 60), m % 60) : tr("in %1m", m);
    }

    // "5h 42% · week 18%", or "" before Claude Code has reported any usage.
    readonly property string claudeUsageText: {
        const u = claudeBridge.usage;
        if (!u) {
            return "";
        }
        const parts = [];
        if (u.five_hour && typeof u.five_hour.used === "number") {
            parts.push(tr("5h %1%", Math.round(u.five_hour.used)));
        }
        if (u.seven_day && typeof u.seven_day.used === "number") {
            parts.push(tr("week %1%", Math.round(u.seven_day.used)));
        }
        // At the current pace, when the 5-hour limit runs out.
        if (u.forecast) {
            parts.push(tr("limit ~%1", Qt.formatTime(new Date(u.forecast * 1000), Qt.locale().timeFormat(Locale.ShortFormat))));
        }
        return parts.join(" · ");
    }

    function claudeOpenAsk(followUp) {
        const ask = claudeBridge.ask;
        claudeFollowUp = !!followUp && !!ask && !!ask.session;
        claudePanel = claudeFollowUp;
        claudeAskOpen = true;
        expanded = true;
    }

    function claudeSend(prompt, folder) {
        prompt = String(prompt || "").trim();
        if (!prompt) {
            return;
        }
        folder = String(folder || "").trim() || "~";
        cfg.claudeFolder = folder;
        claudeBridge.askClaude(folder, prompt, claudeFollowUp);   // the helper expands "~"
        claudeAskOpen = false;
        claudePanel = true;
        expanded = true;
    }

    // The global shortcut: Ask Claude when Claude is on (pressing it again closes the box),
    // otherwise open or close the island.
    function shortcutPressed() {
        if (claudeOn) {
            if (claudeAskOpen) {
                claudeAskOpen = false;
            } else {
                claudeOpenAsk(false);
            }
        } else {
            expanded = !expanded;
        }
    }

    // One-click requests from the Ask box, and "Ask Claude why" on a copied error.
    function claudeQuickPrompt(kind, folder) {
        const prompts = {
            review: "Review the uncommitted changes and the commits on this branch that are not on the default branch. "
                + "List real problems first (bugs, security, missing cases), then smaller notes. Do not edit files.",
            pr: "Write a pull request title and description for the changes on this branch compared with the default "
                + "branch: what changed and why, and how to test it. Do not edit files or change git state.",
            explain: "Explain this. If it is an error, give the likely cause and how to fix it:\n\n" + lastCopied,
            standup: "From git log in this folder (and in git repositories one level below it), list what I did "
                + "yesterday and today as a short standup: Yesterday, Today, Blockers. Do not change anything.",
        };
        if (!prompts[kind] || (kind === "explain" && !lastCopied)) {
            return;
        }
        claudeFollowUp = false;
        claudeSend(prompts[kind], folder);
    }

    // Continues the island's conversation in a terminal, where everything Claude did is visible.
    function claudeOpenTerminal() {
        const ask = claudeBridge.ask;
        if (!ask || !ask.session) {
            return;
        }
        const inner = "claude --resume " + claudeBridge.quote(ask.session);
        src.run("cd " + claudeBridge.quote(ask.folder) + " && (konsole -e \"${SHELL:-bash}\" -lic "
            + claudeBridge.quote(inner) + " || x-terminal-emulator -e \"${SHELL:-bash}\" -lic "
            + claudeBridge.quote(inner) + ") >/dev/null 2>&1 &", null);
        expanded = false;
    }

    // ---------------------------------------------------------------- download speed
    NetSpeed {
        id: netSpeed
        run: root.src.run
        enabled: !!root.cfg.downloadSpeed
    }
    readonly property bool netDownloading: netSpeed.downloading
    readonly property string netSpeedText: netSpeed.speedText
    readonly property string netApp: netSpeed.topApp   // the program downloading, or ""
}
