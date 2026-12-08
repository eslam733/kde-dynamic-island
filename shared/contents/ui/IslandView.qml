/*
 * The black pill that morphs between modes, shared by the Plasma 5 and Plasma 6 builds.
 * All data and decisions come from `island` (Logic.qml). Each build's main.qml puts this
 * view in a click-through window and adds a small window over the pill for the mouse,
 * calling setHot() / tappableAt() / handleClick() from here.
 * (Imports use version numbers that exist in both Qt 5 and Qt 6.)
 */
import QtQuick 2.15
import QtQuick.Layouts 1.15
import org.kde.plasma.components 3.0 as PC3
import org.kde.kirigami 2.20 as Kirigami
import org.kde.kquickcontrolsaddons 2.0 as KQCA
import "adhkarRules.js" as AdhkarRules

Item {
    id: win

    property var island

    readonly property string mode: island.mode
    readonly property bool compactMode: mode === "idle" || mode === "music" || mode === "timer" || mode === "job"
        || mode === "call" || mode === "net"
        || mode === "rec" || mode === "focus" || mode === "claude"
    // Privacy dots, like the iPhone: orange while a microphone records, green while the camera is on.
    readonly property bool showMicDot: island.micActive && compactMode
    readonly property bool showCameraDot: island.cameraActive && compactMode
    readonly property int dotsWidth: (showMicDot ? 14 : 0) + (showCameraDot ? 14 : 0) + (showMicDot || showCameraDot ? 4 : 0)
    readonly property bool hiddenWhenIdle: mode === "idle" && island.hideWhenIdle && !island.micActive

    readonly property color textColor: "#ffffff"
    readonly property color subtleColor: "#a1a1a6"
    readonly property color orange: "#ff9f0a"
    readonly property color green: "#30d158"
    readonly property int duration: 420

    readonly property size target: {
        const mic = dotsWidth;
        switch (mode) {
        case "music": return Qt.size(320 + mic, 32);
        case "timer": return Qt.size(196 + mic, 32);
        case "job": return Qt.size(300 + mic, 32);
        case "rec": return Qt.size(150 + mic, 32);
        case "call": return Qt.size(250 + mic, 34);
        case "net": return Qt.size((island.netApp ? 250 : 170) + mic, 32);
        case "claude": return Qt.size(300 + mic, 32);
        case "focus": return Qt.size(210 + mic, 32);
        case "osd": return island.osdText ? Qt.size(Math.min(320, chipMetrics.width + 70), 34) : Qt.size(300, 38);
        case "toast": return Qt.size(400, toastHeight);
        case "expanded": return island.adhkarPanel ? Qt.size(440, adhkarPanelHeight)
            : island.claudePanel ? Qt.size(440, claudePanelHeight) : Qt.size(440, expandedHeight);
        default: return hiddenWhenIdle ? Qt.size(60, 8) : Qt.size(idleWidth + mic, 30);
        }
    }
    // Idle shows the clock and battery, plus the next prayer when that's turned on.
    // The next prayer appears as a countdown during the last `prayerIdleMinutes` before it.
    readonly property int prayerMinutesLeft: island.nextPrayer
        ? Math.max(0, Math.ceil((island.nextPrayer.time.getTime() - island.now) / 60000)) : -1
    // In Ramadan, Fajr is the end of suhoor and Maghrib is iftar; their countdowns start an hour ahead.
    readonly property bool ramadanMeal: island.isRamadan && !!island.nextPrayer
        && (island.nextPrayer.key === "maghrib" || island.nextPrayer.key === "fajr")
    readonly property string prayerLabel: !island.nextPrayer ? ""
        : ramadanMeal ? (island.nextPrayer.key === "maghrib" ? island.tr("Iftar") : island.tr("Suhoor ends"))
        : island.tr(island.nextPrayer.name)
    readonly property bool showPrayerInIdle: island.prayerOn && prayerMinutesLeft >= 0
        && prayerMinutesLeft <= (ramadanMeal ? Math.max(60, island.prayerIdleMinutes) : island.prayerIdleMinutes)
    // A meeting coming up soon takes the idle countdown slot before the next prayer.
    readonly property var idleMeeting: island.nextMeeting
    readonly property bool showUpcoming: !!idleMeeting || showPrayerInIdle
    readonly property string upcomingEmoji: idleMeeting ? "📅" : ramadanMeal ? "🌙" : "🕌"
    readonly property color upcomingColor: idleMeeting ? "#7fd3ff" : "#8ee6a3"
    // Shown as "<name> <when>": the name may be shortened, the "in 4m" part never is.
    readonly property string upcomingName: idleMeeting ? idleMeeting.title : (showPrayerInIdle ? prayerLabel : "")
    readonly property string upcomingWhen: {
        const target = idleMeeting ? idleMeeting.start : (showPrayerInIdle ? island.nextPrayer.time : null);
        if (!target) {
            return "";
        }
        const m = Math.max(0, Math.ceil((target.getTime() - island.now) / 60000));
        return m >= 60 ? island.tr("in %1h %2m", Math.floor(m / 60), m % 60) : island.tr("in %1m", m);
    }
    readonly property int idleWidth: showUpcoming ? 270 : 150
    readonly property string prayerIdleText: {
        if (!showPrayerInIdle) {
            return "";
        }
        const m = prayerMinutesLeft;
        const left = m >= 60 ? island.tr("%1h %2m", Math.floor(m / 60), m % 60) : island.tr("%1m", m);
        return island.tr("%1 in %2", island.tr(island.nextPrayer.name), left);
    }

    // The music panel grows a line when the song has synced lyrics.
    // Without music it shows the clock and, below it, the rest of today's meetings (30 px each).
    // Music adds a volume row (34) and, with several players, a row to switch (32); both modes end
    // with the quick-toggles row (46).
    readonly property int expandedHeight: (island.hasPlayer
        ? (island.lyrics.length ? 256 : 232) + 34 + (island.players.length > 1 ? 32 : 0)
        : 134 + island.agenda.length * 36 + 42 + (island.clipHistory.length ? 38 : 0)) + 46
        + (island.claudeOn ? 38 : 0)
    // The Claude page: header, question, answer, a row of buttons, and Allow / Deny when asked.
    readonly property int claudePanelHeight: 320 + (island.claudeAskApprovals.length ? 78 : 0)

    // The Claude pill: what the busiest session is doing, or that one waits for you.
    readonly property var claudeSession: island.claude.waitingSession
        || (island.claude.activeSessions.length ? island.claude.activeSessions[0] : null)
    readonly property bool claudeNeedsYou: island.claude.approvals.length > 0 || !!island.claude.waitingSession
    readonly property string claudePillText: island.claude.approvals.length ? island.tr("Needs your OK")
        : island.claude.waitingSession ? island.tr("%1 needs your OK", island.claude.waitingSession.project || "Claude")
        : island.claude.askBusy ? (island.claude.ask.step || island.tr("Thinking"))
        : claudeSession ? (claudeSession.step || island.tr("Thinking")) : ""
    readonly property real claudeStarted: island.claude.askBusy ? (island.claude.ask.started || 0)
        : claudeSession ? (claudeSession.started || 0) : 0
    readonly property int claudeCount: island.claude.activeSessions.length + (island.claude.askBusy ? 1 : 0)

    function scrollClaude(pixels) {
        claudePage.scrollBy(pixels);
    }

    function scrollAdhkar(pixels) {
        adhkarPage.scrollBy(pixels);
    }

    // Music colours follow the album art, kept bright enough on black. Not Kirigami.ImageColors:
    // it reads the picture on worker threads and crashed Plasma when the art changed mid-way.
    ArtColor {
        id: artColors
        source: win.island.artUrl
    }
    readonly property color musicAccent: win.island.artUrl && artColors.valid ? artColors.color : "#7fd1ff"

    // Sideways swipe on a notification slides it out before it is dismissed.
    property real toastShift: 0
    function swipeAway(direction) {
        swipeOut.to = direction * 140;
        swipeOut.restart();
    }
    SequentialAnimation {
        id: swipeOut
        property alias to: slide.to
        NumberAnimation { id: slide; target: win; property: "toastShift"; duration: 180; easing.type: Easing.InCubic }
        ScriptAction { script: { win.island.dismissToast(); win.toastShift = 0; } }
    }

    readonly property bool toastHasActions: !!island.currentToast && !!island.currentToast.actions
        && island.currentToast.actions.length > 0
    // A dhikr or verse: Arabic text that wraps over up to four lines, so the message grows to fit.
    readonly property bool toastArabic: !!shownToast.arabic
    readonly property int toastHeight: (toastArabic
            ? Math.max(78, 50 + toastTitle.implicitHeight + (shownToast.body ? 16 : 0)) : 78)
        + (toastHasActions ? 30 : 0)
    // The adhkar counter page.
    readonly property int adhkarPanelHeight: 300

    readonly property real targetRadius: mode === "expanded" ? 32 : mode === "toast" ? 28 : target.height / 2

    // Toast content stays readable while the toast fades out.
    property var shownToast: ({})
    Connections {
        target: win.island
        function onCurrentToastChanged() {
            if (win.island.currentToast) {
                win.shownToast = win.island.currentToast;
            }
        }
    }

    // Fixed size: the window holding this view never moves or resizes (resizing an X11
    // window shows a half-updated frame, which made the island jump during animations).
    // Room around the largest shape (440 × 256) for the springy overshoot.
    width: 440 + 2 * 28
    height: 404 + 44

    // ------------------------------------------------------------ jelly motion
    // Besides springing to its new size, the pill squashes and stretches for a moment, like the
    // iPhone's island: wider-and-flatter when it grows, narrower-and-taller when it shrinks.
    property real squash: 0
    property int squashDirection: 1
    property size previousTarget: target
    onTargetChanged: {
        const grew = target.width * target.height >= previousTarget.width * previousTarget.height;
        previousTarget = target;
        squashDirection = grew ? 1 : -1;
        jelly.restart();
    }
    SequentialAnimation {
        id: jelly
        NumberAnimation { target: win; property: "squash"; to: 1; duration: 130; easing.type: Easing.OutQuad }
        NumberAnimation { target: win; property: "squash"; to: 0; duration: 420; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.45 }
    }

    // ------------------------------------------------------------ mouse handling
    // Interactive items declare `tappable: true` and `function tap(x, y)`, and may have
    // `hovered` / `pressed` properties for feedback.
    property Item hotItem: null
    onModeChanged: setHot(null)

    function toPill(mx, my) {
        return Qt.point(mx + (width - target.width) / 2 - pill.x, my - pill.y);
    }

    function findTappable(item, px, py) {
        const kids = item.children;
        for (let i = kids.length - 1; i >= 0; --i) {
            const child = kids[i];
            if (!child.visible || !child.enabled || child.opacity <= 0.01) {
                continue;
            }
            const p = child.mapFromItem(pill, px, py);
            if (p.x < 0 || p.y < 0 || p.x > child.width || p.y > child.height) {
                continue;
            }
            const deeper = findTappable(child, px, py);
            if (deeper) {
                return deeper;
            }
            if (child.tappable === true) {
                return child;
            }
        }
        return null;
    }

    function tappableAt(mx, my) {
        const p = toPill(mx, my);
        return findTappable(pill, p.x, p.y);
    }

    function setHot(item) {
        if (hotItem === item) {
            return;
        }
        if (hotItem) {
            if (hotItem.hovered !== undefined) hotItem.hovered = false;
            if (hotItem.pressed !== undefined) hotItem.pressed = false;
        }
        hotItem = item;
        if (item && item.hovered !== undefined) {
            item.hovered = true;
        }
    }

    function handleClick(button, mx, my) {
        const hit = tappableAt(mx, my);
        if (button === Qt.LeftButton && hit) {
            const p = toPill(mx, my);
            const local = hit.mapFromItem(pill, p.x, p.y);
            hit.tap(local.x, local.y);
        } else if (button === Qt.MiddleButton) {
            island.playPause();
        } else if (button === Qt.RightButton) {
            if (mode === "toast") {
                island.dismissToast();
            } else {
                island.expanded = false;
            }
        } else if (mode === "toast") {
            island.activateToast();
        } else {
            openIsland();
        }
    }

    // Any small pill opens the panel: idle, music, call, timers, downloads, recording, chips.
    // A message keeps its own click (open the app), and an open panel stays open.
    function openIsland() {
        if (mode === "toast" || mode === "expanded") {
            return;
        }
        // From the Claude pill, a question asked here opens on its answer.
        island.claudePanel = mode === "claude" && !!island.claude.ask
            && (island.claude.askBusy || island.claudeAskApprovals.length > 0);
        island.osdActive = false;
        island.expanded = true;
    }

    Rectangle {
        id: pill

        LayoutMirroring.enabled: win.island.isArabic
        LayoutMirroring.childrenInherit: true

        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        width: win.target.width
        height: win.target.height
        radius: Math.min(height / 2, win.targetRadius)
        color: "#000000"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.07)
        clip: true
        opacity: win.hiddenWhenIdle ? 0 : 1

        // Light-on-dark colours for icons and text, like KDE's on-screen displays.
        Kirigami.Theme.colorSet: Kirigami.Theme.Complementary
        Kirigami.Theme.inherit: false

        Behavior on width { NumberAnimation { duration: win.duration; easing.type: Easing.OutBack; easing.overshoot: 1.35 } }
        Behavior on height { NumberAnimation { duration: win.duration + 40; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

        transform: Scale {
            origin.x: pill.width / 2
            origin.y: 0
            xScale: 1 + 0.035 * win.squash * win.squashDirection
            yScale: 1 - 0.06 * win.squash * win.squashDirection
        }
        Behavior on radius { NumberAnimation { duration: win.duration; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 250 } }

        // ------------------------------------------------------------ idle: clock + battery
        Layer {
            shown: win.mode === "idle" && !win.hiddenWhenIdle
            width: win.idleWidth
            height: 30
            anchors.horizontalCenterOffset: -win.dotsWidth / 2

            // Clock | upcoming meeting or prayer (shortened if long) | battery
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                PC3.Label {
                    text: Qt.formatTime(new Date(win.island.now), Qt.locale().timeFormat(Locale.ShortFormat))
                    color: win.textColor
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    visible: win.showUpcoming

                    Item { Layout.fillWidth: true }
                    Text {
                        text: win.upcomingEmoji
                        font.family: "Noto Color Emoji"
                        font.pixelSize: 11
                    }
                    PC3.Label {
                        Layout.maximumWidth: implicitWidth
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: win.upcomingName
                        color: win.upcomingColor
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    PC3.Label {
                        text: win.upcomingWhen
                        color: win.upcomingColor
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    Item { Layout.fillWidth: true }
                }
                Item { Layout.fillWidth: true; visible: !win.showUpcoming }
                RowLayout {
                    spacing: 5
                    visible: win.island.batteryPercent >= 0

                    PC3.Label {
                        text: win.island.batteryPercent + "%"
                        color: win.island.pluggedIn ? win.green : win.subtleColor
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    MiniBattery {
                        percent: win.island.batteryPercent
                        charging: !!win.island.pluggedIn
                    }
                }
            }
        }

        // ------------------------------------------------------------ music (compact)
        Layer {
            shown: win.mode === "music"
            width: 320
            height: 32

            RoundedImage {
                anchors.left: parent.left
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 22
                height: 22
                radius: 6
                source: win.island.artUrl
                fallbackIcon: win.island.playerIcon
            }
            // Song title (and artist), sliding slowly when it doesn't fit.
            Marquee {
                anchors.left: parent.left
                anchors.leftMargin: 38
                anchors.right: compactBars.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                height: 18
                running: parent.visible
                text: win.island.trackTitle
                secondaryText: win.island.trackArtist
            }
            EqBars {
                id: compactBars
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                active: win.island.isPlaying && parent.visible
                level: win.island.audioLevel
                barColor: win.musicAccent
            }
        }

        // ------------------------------------------------------------ download / copy (compact)
        Layer {
            shown: win.mode === "job"
            width: 300
            height: 32

            Kirigami.Icon {
                id: jobIcon
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                source: win.island.jobIcon
            }
            Marquee {
                anchors.left: jobIcon.right
                anchors.leftMargin: 8
                anchors.right: jobPercent.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                height: 18
                running: parent.visible
                text: win.island.jobTitle
            }
            Text {
                id: jobPercent
                anchors.right: jobRing.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.jobPercent + "%"
                color: "#64d2ff"
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            ProgressRing {
                id: jobRing
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                color: "#64d2ff"
                value: win.island.jobPercent / 100
            }
        }

        // ------------------------------------------------------------ focus timer (compact)
        Layer {
            shown: win.mode === "focus"
            width: 210
            height: 32
            anchors.horizontalCenterOffset: -win.dotsWidth / 2
            readonly property color tint: win.island.focusPhase === "work" ? "#ff6b5f" : "#30d158"

            ProgressRing {
                id: focusRing
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                color: parent.tint
                value: win.island.focusTotal > 0 ? win.island.focusRemaining / win.island.focusTotal : 0
            }
            PC3.Label {
                anchors.left: focusRing.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.focusPhase === "work" ? win.island.tr("Focus") : win.island.tr("Break")
                color: parent.tint
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            PC3.Label {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.formatSeconds(win.island.focusRemaining)
                color: parent.tint
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
        }

        // ------------------------------------------------------------ timer (compact)
        Layer {
            shown: win.mode === "timer"
            width: 196
            height: 32

            ProgressRing {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                color: win.orange
                value: win.island.timerTotal > 0 ? win.island.timerRemaining / win.island.timerTotal : 0
            }
            PC3.Label {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.formatSeconds(win.island.timerRemaining)
                color: win.orange
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
        }

        // Privacy dots at the right end of the small island.
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Rectangle {
                width: 8; height: 8; radius: 4
                color: "#ff9f0a"
                visible: win.showMicDot
            }
            Rectangle {
                width: 8; height: 8; radius: 4
                color: win.green
                visible: win.showCameraDot
            }
        }

        // ------------------------------------------------------------ call (compact)
        // Green like the iPhone's call pill: app, time in the call, and a mute button.
        Layer {
            shown: win.mode === "call"
            width: 250
            height: 34
            anchors.horizontalCenterOffset: -win.dotsWidth / 2

            Kirigami.Icon {
                id: callIcon
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                source: "call-start"
                isMask: true
                color: win.green
            }
            PC3.Label {
                anchors.left: callIcon.right
                anchors.leftMargin: 8
                anchors.right: callTime.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.callApp
                color: win.green
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            PC3.Label {
                id: callTime
                anchors.right: callMute.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.formatSeconds((win.island.now - win.island.callSince) / 1000)
                color: win.textColor
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            ToggleButton {
                id: callMute
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 26
                implicitHeight: 26
                icon: win.island.micMuted ? "microphone-sensitivity-muted" : "audio-input-microphone"
                checked: win.island.micMuted
                onColor: "#ff453a"
                onClicked: win.island.toggleMicMute()
            }
        }

        // ------------------------------------------------------------ Claude (compact)
        Layer {
            shown: win.mode === "claude"
            width: 300
            height: 32
            anchors.horizontalCenterOffset: -win.dotsWidth / 2

            Kirigami.Icon {
                id: claudePillIcon
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                source: win.island.claudeIcon
                // Spins slowly while Claude works.
                RotationAnimation on rotation {
                    running: win.mode === "claude" && !win.claudeNeedsYou
                    from: 0
                    to: 360
                    duration: 2400
                    loops: Animation.Infinite
                }
            }
            PC3.Label {
                anchors.left: claudePillIcon.right
                anchors.leftMargin: 8
                anchors.right: claudeTime.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: win.claudePillText
                color: win.claudeNeedsYou ? win.orange : win.textColor
                font.pixelSize: 13
                font.weight: win.claudeNeedsYou ? Font.DemiBold : Font.Medium
                elide: Text.ElideRight
            }
            PC3.Label {
                id: claudeTime
                anchors.right: claudeCountBadge.visible ? claudeCountBadge.left : parent.right
                anchors.rightMargin: claudeCountBadge.visible ? 6 : 14
                anchors.verticalCenter: parent.verticalCenter
                visible: win.claudeStarted > 0
                text: win.island.formatSeconds(Math.max(0, win.island.now / 1000 - win.claudeStarted))
                color: win.subtleColor
                font.pixelSize: 12
            }
            // How many sessions are busy, when more than one.
            Rectangle {
                id: claudeCountBadge
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: win.claudeCount > 1
                width: 20
                height: 20
                radius: 10
                color: win.island.claudeColor
                Text {
                    anchors.centerIn: parent
                    text: win.claudeCount
                    color: "black"
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }
            }
        }

        // ------------------------------------------------------------ download speed (compact)
        Layer {
            shown: win.mode === "net"
            width: win.island.netApp ? 250 : 170
            height: 32
            anchors.horizontalCenterOffset: -win.dotsWidth / 2

            Kirigami.Icon {
                id: netIcon
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                source: "download"
                isMask: true
                color: "#64d2ff"
            }
            // The program downloading the most, when it can be told.
            PC3.Label {
                anchors.left: netIcon.right
                anchors.leftMargin: 8
                anchors.right: netSpeedLabel.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.netApp
                color: "white"
                font.pixelSize: 13
                elide: Text.ElideRight
            }
            PC3.Label {
                id: netSpeedLabel
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.netSpeedText
                color: "#64d2ff"
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
        }

        // ------------------------------------------------------------ screen recording (compact)
        Layer {
            shown: win.mode === "rec"
            width: 150
            height: 32
            anchors.horizontalCenterOffset: -win.dotsWidth / 2

            Rectangle {
                id: recDot
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 10; height: 10; radius: 5
                color: "#ff453a"
                SequentialAnimation on opacity {
                    running: parent.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 700 }
                    NumberAnimation { to: 1; duration: 700 }
                }
            }
            PC3.Label {
                anchors.left: recDot.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.tr("REC")
                color: "#ff453a"
                font.pixelSize: 12
                font.weight: Font.Bold
            }
            PC3.Label {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: win.island.formatSeconds((win.island.now - win.island.recordingSince) / 1000)
                color: win.textColor
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
        }

        // ------------------------------------------------------------ volume / brightness
        Layer {
            shown: win.mode === "osd"
            width: win.island.osdText ? Math.min(320, chipMetrics.width + 70) : 300
            height: win.island.osdText ? 34 : 38

            TextMetrics {
                id: chipMetrics
                text: win.island.osdText
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            // Text chip (keyboard layout, Caps Lock)
            PC3.Label {
                anchors.left: osdIcon.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                visible: !!win.island.osdText
                text: win.island.osdText
                color: win.textColor
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Kirigami.Icon {
                id: osdIcon
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                source: win.island.osdIcon
                // These are all one-colour system icons; draw them white on the black pill.
                isMask: true
                color: win.textColor
            }
            Rectangle {
                anchors.left: osdIcon.right
                anchors.leftMargin: 12
                anchors.right: osdValue.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: !win.island.osdText
                height: 6
                radius: 3
                color: "#3a3a3c"

                Rectangle {
                    width: parent.width * win.island.osdValue / 100
                    height: parent.height
                    radius: 3
                    color: win.textColor
                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
            }
            PC3.Label {
                id: osdValue
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                visible: !win.island.osdText
                horizontalAlignment: Text.AlignRight
                text: win.island.osdValue
                color: win.textColor
                font.pixelSize: 13
            }
        }

        // ------------------------------------------------------------ toast
        Layer {
            shown: win.mode === "toast"
            anchors.horizontalCenterOffset: win.toastShift
            opacity: shown ? 1 - Math.min(1, Math.abs(win.toastShift) / 140) : 0
            width: 400
            height: win.toastArabic ? win.toastHeight : shownActions.length ? 108 : 78
            readonly property var shownActions: win.shownToast.actions || []

            Item {
                id: toastIcon
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.top: parent.top
                anchors.topMargin: 16
                width: win.shownToast.thumbnail ? 72 : 46
                height: 46

                // A screenshot's own picture.
                RoundedImage {
                    anchors.fill: parent
                    radius: 8
                    visible: !!win.shownToast.thumbnail
                    source: win.shownToast.thumbnail || ""
                    fallbackIcon: "spectacle"
                }

                // Notifications may carry a picture (e.g. a chat avatar) instead of an icon.
                Loader {
                    id: toastImage
                    anchors.fill: parent
                    active: !!win.shownToast.image
                    visible: active
                    sourceComponent: Item {
                        KQCA.QImageItem {
                            id: toastQImage
                            anchors.fill: parent
                            image: win.shownToast.image
                            fillMode: KQCA.QImageItem.PreserveAspectCrop
                            visible: false
                        }
                        ShaderEffectSource {
                            id: toastImageTexture
                            sourceItem: toastQImage
                            hideSource: true
                            visible: false
                        }
                        Kirigami.ShadowedTexture {
                            anchors.fill: parent
                            source: toastImageTexture
                            radius: 12
                            color: "transparent"
                        }
                    }
                }
                Kirigami.Icon {
                    anchors.fill: parent
                    anchors.margins: 3
                    source: win.shownToast.icon || ""
                    visible: !toastImage.active && !win.shownToast.emoji && !win.shownToast.thumbnail
                }
                // Health reminders use an emoji on a tinted circle instead of an icon.
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Qt.rgba(1, 1, 1, 0.1)
                    visible: !!win.shownToast.emoji
                    Text {
                        anchors.centerIn: parent
                        text: win.shownToast.emoji || ""
                        color: "white"
                        font.family: "Noto Color Emoji"
                        font.pixelSize: 24
                    }
                }
            }

            // The app's own buttons (e.g. "Mute", "Reply"), under the text.
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
                spacing: 8
                visible: parent.shownActions.length > 0
                Repeater {
                    model: parent.parent.shownActions
                    Chip {
                        text: modelData.label
                        onClicked: win.island.invokeToastAction(modelData.name)
                    }
                }
            }

            ColumnLayout {
                anchors.left: toastIcon.right
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 22
                anchors.top: toastIcon.top
                anchors.topMargin: parent.shownActions.length || win.toastArabic ? -2 : (46 - height) / 2
                spacing: 1

                RowLayout {
                    spacing: 6
                    Layout.fillWidth: true
                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: win.shownToast.accent || win.subtleColor
                        visible: !!win.shownToast.accent
                    }
                    PC3.Label {
                        Layout.fillWidth: true
                        text: win.shownToast.caption || ""
                        color: win.shownToast.accent || win.subtleColor
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        visible: text.length > 0
                    }
                }
                PC3.Label {
                    id: toastTitle
                    Layout.fillWidth: true
                    text: win.shownToast.title || ""
                    color: win.textColor
                    font.pixelSize: win.toastArabic ? AdhkarRules.fontSizeFor(text.length, 16) : 14
                    font.weight: Font.DemiBold
                    // Arabic wraps instead of being cut: Qt shortens right-to-left lines in the wrong order.
                    elide: win.toastArabic ? Text.ElideNone : Text.ElideRight
                    wrapMode: win.toastArabic ? Text.WordWrap : Text.NoWrap
                    maximumLineCount: win.toastArabic ? 4 : 1
                    // A dhikr or verse sits on the right in both interfaces (not mirrored away in the
                    // Arabic one); other messages keep the alignment that follows their text.
                    horizontalAlignment: win.toastArabic ? Text.AlignRight : undefined
                    LayoutMirroring.enabled: win.toastArabic ? false : win.island.isArabic
                    textFormat: Text.PlainText
                }
                PC3.Label {
                    Layout.fillWidth: true
                    text: win.shownToast.body || ""
                    color: win.subtleColor
                    font.pixelSize: 12
                    // A dhikr or verse sits on the right in both interfaces (not mirrored away in the
                    // Arabic one); other messages keep the alignment that follows their text.
                    horizontalAlignment: win.toastArabic ? Text.AlignRight : undefined
                    LayoutMirroring.enabled: win.toastArabic ? false : win.island.isArabic
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    textFormat: Text.StyledText
                    visible: text.length > 0
                }
            }
        }

        // ------------------------------------------------------------ Claude page (open island)
        ClaudePanel {
            id: claudePage
            win: win
            shown: win.mode === "expanded" && win.island.claudePanel && !win.island.adhkarPanel
            width: 440
            height: win.claudePanelHeight
        }

        // ------------------------------------------------------------ adhkar counter (open island)
        AdhkarPanel {
            id: adhkarPage
            win: win
            shown: win.mode === "expanded" && win.island.adhkarPanel
            width: 440
            height: win.adhkarPanelHeight
        }

        // ------------------------------------------------------------ expanded
        Layer {
            id: expandedLayer
            shown: win.mode === "expanded" && !win.island.claudePanel && !win.island.adhkarPanel
            width: 440
            height: win.expandedHeight

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                anchors.topMargin: 18
                anchors.bottomMargin: 16
                spacing: 12

                // Music
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    visible: win.island.hasPlayer

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        RoundedImage {
                            width: 64
                            height: 64
                            radius: 14
                            source: win.island.artUrl
                            fallbackIcon: win.island.playerIcon
                            readonly property bool tappable: true
                            function tap(x, y) { win.island.raisePlayer(); }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            PC3.Label {
                                Layout.fillWidth: true
                                text: win.island.trackTitle
                                color: win.textColor
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            PC3.Label {
                                Layout.fillWidth: true
                                text: win.island.trackArtist
                                color: win.subtleColor
                                font.pixelSize: 13
                                elide: Text.ElideRight
                            }
                        }
                        EqBars {
                            Layout.alignment: Qt.AlignTop
                            active: win.island.isPlaying && expandedLayer.visible
                            level: win.island.audioLevel
                            barColor: win.musicAccent
                        }
                    }

                    // Current line of the synced lyrics.
                    Text {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        visible: win.island.lyrics.length > 0
                        text: win.island.currentLyric || "♪"
                        color: win.musicAccent
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                        onTextChanged: { opacity = 0.2; opacity = 1; }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        spacing: 10
                        PC3.Label {
                            text: win.island.formatSeconds(win.island.position / 1e6)
                            color: win.subtleColor
                            font.pixelSize: 11
                        }
                        Item {
                            Layout.fillWidth: true
                            height: 14
                            readonly property bool tappable: win.island.canSeek
                            function tap(x, y) { win.island.seekTo(x / width); }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 5
                                radius: 2.5
                                color: "#3a3a3c"
                                Rectangle {
                                    width: win.island.trackLength > 0
                                        ? parent.width * Math.min(1, win.island.position / win.island.trackLength) : 0
                                    height: parent.height
                                    radius: 2.5
                                    color: win.musicAccent
                                    Behavior on color { ColorAnimation { duration: 400 } }
                                }
                            }
                        }
                        PC3.Label {
                            text: win.island.trackLength > 0
                                ? "-" + win.island.formatSeconds((win.island.trackLength - win.island.position) / 1e6) : ""
                            color: win.subtleColor
                            font.pixelSize: 11
                        }
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 22
                        IconButton { icon: "media-skip-backward"; size: 22; onClicked: win.island.previousTrack() }
                        IconButton {
                            icon: win.island.isPlaying ? "media-playback-pause" : "media-playback-start"
                            size: 26
                            prominent: true
                            onClicked: win.island.playPause()
                        }
                        IconButton { icon: "media-skip-forward"; size: 22; onClicked: win.island.nextTrack() }
                    }

                    // Volume, shuffle and repeat
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 10
                        Kirigami.Icon {
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            source: win.island.volumeIcon(win.island.volumePercent, false)
                            isMask: true
                            color: win.subtleColor
                        }
                        Item {
                            Layout.fillWidth: true
                            height: 16
                            readonly property bool tappable: true
                            function tap(x, y) { win.island.setVolume(100 * x / width); }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 5
                                radius: 2.5
                                color: "#3a3a3c"
                                Rectangle {
                                    width: parent.width * Math.min(100, win.island.volumePercent) / 100
                                    height: parent.height
                                    radius: 2.5
                                    color: win.textColor
                                }
                            }
                        }
                        ToggleButton {
                            implicitWidth: 28
                            implicitHeight: 28
                            visible: win.island.shuffle !== undefined
                            icon: "media-playlist-shuffle"
                            checked: win.island.shuffle === true
                            onColor: win.musicAccent
                            onClicked: win.island.toggleShuffle()
                        }
                        ToggleButton {
                            implicitWidth: 28
                            implicitHeight: 28
                            visible: win.island.loopStatus !== undefined
                            icon: win.island.loopStatus === "Track" ? "media-repeat-single" : "media-repeat-all"
                            checked: win.island.loopStatus === "Playlist" || win.island.loopStatus === "Track"
                            onColor: win.musicAccent
                            onClicked: win.island.cycleLoop()
                        }
                    }

                    // Switch between players when more than one is open
                    RowLayout {
                        visible: win.island.players.length > 1
                        spacing: 6
                        Repeater {
                            model: win.island.players
                            Chip {
                                text: modelData.name
                                textColor: modelData.id === win.island.currentPlayerId ? win.musicAccent : "#ffffff"
                                onClicked: win.island.selectPlayer(modelData.id)
                            }
                        }
                    }
                }

                // Clock (only when there is no music)
                RowLayout {
                    Layout.fillWidth: true
                    visible: !win.island.hasPlayer
                    spacing: 12
                    PC3.Label {
                        text: Qt.formatTime(new Date(win.island.now), Qt.locale().timeFormat(Locale.ShortFormat))
                        color: win.textColor
                        font.pixelSize: 34
                        font.weight: Font.Light
                    }
                    PC3.Label {
                        Layout.fillWidth: true
                        text: (win.island.isArabic
                            ? new Date(win.island.now).toLocaleDateString(Qt.locale("ar_EG"), "dddd، d MMMM")
                            : Qt.formatDate(new Date(win.island.now), "dddd, d MMMM"))
                            + "\n" + win.island.hijriText
                            + (win.island.isRamadan ? "  🌙" : "")
                        color: win.subtleColor
                        font.pixelSize: 12
                        lineHeight: 1.15
                    }
                    // Weather
                    RowLayout {
                        visible: win.island.weatherText !== ""
                        spacing: 6
                        Text {
                            text: win.island.weatherEmoji
                            font.family: "Noto Color Emoji"
                            font.pixelSize: 22
                        }
                        PC3.Label {
                            text: win.island.weatherText
                            color: win.textColor
                            font.pixelSize: 22
                            font.weight: Font.Light
                        }
                    }
                }

                // The rest of today's meetings, with Join buttons
                Repeater {
                    model: win.island.hasPlayer ? [] : win.island.agenda
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        spacing: 10
                        PC3.Label {
                            text: win.island.formatClock(modelData.start)
                            color: "#7fd3ff"
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            Layout.preferredWidth: 64
                        }
                        PC3.Label {
                            Layout.fillWidth: true
                            text: modelData.title
                            color: win.textColor
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                        Chip {
                            visible: !!modelData.link
                            text: modelData.start.getTime() <= win.island.now ? win.island.tr("Join now") : win.island.tr("Join")
                            textColor: "#7fd3ff"
                            onClicked: win.island.joinMeeting(modelData)
                        }
                    }
                }

                // Today: prayers ticked, water and active time
                RowLayout {
                    Layout.fillWidth: true
                    visible: !win.island.hasPlayer
                    spacing: 6
                    Repeater {
                        model: ["fajr", "dhuhr", "asr", "maghrib", "isha"]
                        Rectangle {
                            readonly property bool done: !!win.island.log.prayed[modelData]
                            readonly property string fullName: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                            property bool hovered: false
                            property bool pressed: false
                            readonly property bool tappable: true
                            function tap(x, y) { win.island.log.togglePrayed(modelData); }
                            implicitWidth: 26
                            implicitHeight: 26
                            radius: 13
                            color: done ? "#34c759" : (hovered ? "#3a3a3c" : "#2c2c2e")
                            Text {
                                anchors.centerIn: parent
                                text: win.island.tr(parent.fullName).charAt(0)
                                color: parent.done ? "#000000" : "#a1a1a6"
                                font.pixelSize: 11
                                font.weight: Font.Bold
                            }
                        }
                    }
                    Chip {
                        Layout.leftMargin: 6
                        text: "💧 " + win.island.log.water + "/" + win.island.log.waterGoal
                        textColor: "#64d2ff"
                        onClicked: win.island.handleLocalAction("water")
                    }
                    PC3.Label {
                        text: win.island.tr("%1 today", win.island.log.formatDuration(win.island.log.activeMs))
                        color: win.subtleColor
                        font.pixelSize: 11
                    }
                    Item { Layout.fillWidth: true }
                }

                // Recently copied texts: tap one to copy it again
                RowLayout {
                    Layout.fillWidth: true
                    visible: !win.island.hasPlayer && win.island.clipHistory.length > 0
                    spacing: 6
                    Kirigami.Icon {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: "edit-paste"
                        isMask: true
                        color: win.subtleColor
                    }
                    Repeater {
                        model: win.island.clipHistory.slice(0, 3)
                        Chip {
                            text: modelData.replace(/\s+/g, " ").trim()
                            maxWidth: 112
                            onClicked: win.island.recopy(modelData)
                        }
                    }
                    Item { Layout.fillWidth: true }
                }

                // Claude Code: a session waiting for your OK, what a session is doing (tap to go to its
                // window) or your usage, and buttons to ask Claude.
                RowLayout {
                    Layout.fillWidth: true
                    visible: win.island.claudeOn
                    spacing: 8
                    readonly property var approval: win.island.claudeSessionApprovals.length
                        ? win.island.claudeSessionApprovals[0] : null
                    Kirigami.Icon {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        source: win.island.claudeIcon
                    }
                    PC3.Label {
                        id: claudeRowLabel
                        Layout.fillWidth: true
                        readonly property bool tappable: !parent.approval && !!win.claudeSession
                        property bool hovered: false
                        function tap(x, y) { win.island.claude.focus(win.claudeSession.id); }
                        text: parent.approval
                            ? win.island.tr("%1 wants to: %2", parent.approval.project || "Claude", parent.approval.what)
                            : win.claudeSession
                            ? (win.claudeSession.project || "Claude") + " · " + (win.claudeSession.state === "waiting"
                                ? win.island.tr("needs your OK") : (win.claudeSession.step || win.island.tr("Thinking")))
                            : win.island.claudeUsageText || "Claude"
                        color: parent.approval || (win.claudeSession && win.claudeSession.state === "waiting")
                            ? win.orange : (hovered ? "white" : win.subtleColor)
                        font.pixelSize: 12
                        font.underline: hovered && tappable
                        elide: Text.ElideRight
                    }
                    // Another session's permission question.
                    Chip {
                        visible: !!parent.approval
                        text: win.island.tr("Deny")
                        textColor: "#ff6961"
                        onClicked: win.island.claude.answer(parent.approval.id, false)
                    }
                    Chip {
                        visible: !!parent.approval
                        text: win.island.tr("Allow")
                        textColor: "#30d158"
                        onClicked: win.island.claude.answer(parent.approval.id, true)
                    }
                    Chip {
                        visible: !parent.approval && !!win.island.claude.ask && !!win.island.claude.ask.prompt
                        text: win.island.claude.askBusy ? win.island.tr("Working…") : win.island.tr("Last answer")
                        onClicked: win.island.claudePanel = true
                    }
                    Chip {
                        visible: !parent.approval
                        text: win.island.tr("Ask Claude")
                        textColor: win.island.claudeColor
                        onClicked: win.island.claudeOpenAsk(false)
                    }
                }

                // Quick toggles, and your phone (KDE Connect)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ToggleButton {
                        visible: win.island.wifiAvailable
                        icon: win.island.wifiOn ? "network-wireless-on" : "network-wireless-off"
                        checked: win.island.wifiOn
                        onClicked: win.island.toggleWifi()
                    }
                    ToggleButton {
                        visible: win.island.bluetoothAvailable
                        icon: win.island.bluetoothOn ? "network-bluetooth-activated" : "network-bluetooth"
                        checked: win.island.bluetoothOn
                        onClicked: win.island.toggleBluetooth()
                    }
                    ToggleButton {
                        visible: win.island.nightLightAvailable
                        icon: "redshift-status-on"
                        checked: win.island.nightLightOn
                        onColor: "#ff9f0a"
                        onClicked: win.island.toggleNightLight()
                    }
                    ToggleButton {
                        visible: win.island.micAvailable
                        icon: win.island.micMuted ? "microphone-sensitivity-muted" : "audio-input-microphone"
                        checked: win.island.micMuted
                        onColor: "#ff453a"
                        onClicked: win.island.toggleMicMute()
                    }
                    ToggleButton {
                        icon: win.island.quietMode ? "notifications-disabled" : "notifications"
                        checked: win.island.quietMode
                        onColor: "#5e5ce6"
                        onClicked: win.island.toggleQuiet()
                    }
                    Item { Layout.fillWidth: true }
                    PC3.Label {
                        visible: !!win.island.phone
                        text: win.island.phone ? (win.island.phone.charge >= 0
                            ? win.island.tr("%1 %2%", win.island.phone.name, win.island.phone.charge) : win.island.phone.name) : ""
                        color: win.island.phone && win.island.phone.charging ? win.green : win.subtleColor
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        Layout.maximumWidth: 120
                    }
                    Chip {
                        visible: !!win.island.phone
                        text: win.island.tr("Ring")
                        onClicked: win.island.ringPhone()
                    }
                }

                // Battery + timer shortcuts
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    MiniBattery {
                        percent: win.island.batteryPercent
                        charging: !!win.island.pluggedIn
                        visible: win.island.batteryPercent >= 0
                    }
                    PC3.Label {
                        text: win.island.batteryPercent >= 0 ? win.island.batteryPercent + "%" : ""
                        color: win.island.pluggedIn ? win.green : win.textColor
                        font.pixelSize: 12
                    }
                    Item { Layout.fillWidth: true }

                    // The adhkar: this window's set, or a tasbeeh counter the rest of the day.
                    Chip {
                        visible: win.island.adhkarOn
                        text: win.island.adhkarWindow === "morning" ? "أذكار الصباح"
                            : win.island.adhkarWindow === "evening" ? "أذكار المساء" : "تسبيح"
                        textColor: "#30d158"
                        onClicked: win.island.openAdhkar(win.island.adhkarWindow || "tasbeeh")
                    }
                    Chip {
                        text: win.island.focusPhase ? win.island.tr("Stop focus") : win.island.tr("Focus")
                        textColor: win.island.focusPhase ? "#ff453a" : "#ff9f8a"
                        onClicked: win.island.focusPhase ? win.island.stopFocus() : win.island.startFocus()
                    }
                    Repeater {
                        model: win.island.timerRunning ? [] : [5, 15, 25]
                        Chip {
                            text: win.island.tr("%1 min", modelData)
                            onClicked: win.island.startTimer(modelData)
                        }
                    }
                    Chip {
                        visible: win.island.timerRunning
                        text: win.island.tr("Cancel timer · %1", win.island.formatSeconds(win.island.timerRemaining))
                        textColor: win.orange
                        onClicked: win.island.cancelTimer()
                    }
                }
            }
        }
    }
}
