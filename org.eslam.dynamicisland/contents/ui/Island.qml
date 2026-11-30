/*
 * The floating window and the black pill that morphs between modes.
 * All data and decisions come from `island` (main.qml).
 */
import QtQuick 2.15
import QtQuick.Window 2.15
import QtQuick.Layouts 1.15
import org.kde.plasma.core 2.0 as PlasmaCore
import org.kde.plasma.components 3.0 as PC3
import org.kde.kquickcontrolsaddons 2.0 as KQCA
import QtGraphicalEffects 1.15

Window {
    id: win

    property var island

    readonly property string mode: island.mode
    readonly property bool compactMode: mode === "idle" || mode === "music" || mode === "timer"
    readonly property bool showMicDot: island.micActive && compactMode
    readonly property bool hiddenWhenIdle: mode === "idle" && island.hideWhenIdle && !island.micActive

    readonly property color textColor: "#ffffff"
    readonly property color subtleColor: "#a1a1a6"
    readonly property color orange: "#ff9f0a"
    readonly property color green: "#30d158"
    readonly property int duration: 420

    readonly property size target: {
        const mic = showMicDot ? 18 : 0;
        switch (mode) {
        case "music": return Qt.size(232 + mic, 32);
        case "timer": return Qt.size(196 + mic, 32);
        case "osd": return Qt.size(300, 38);
        case "toast": return Qt.size(400, 78);
        case "expanded": return Qt.size(440, island.hasPlayer ? 212 : 134);
        default: return hiddenWhenIdle ? Qt.size(60, 8) : Qt.size(idleWidth + mic, 30);
        }
    }
    // Idle shows the clock and battery, plus the next prayer when that's turned on.
    // The next prayer appears as a countdown during the last `prayerIdleMinutes` before it.
    readonly property int prayerMinutesLeft: island.nextPrayer
        ? Math.max(0, Math.ceil((island.nextPrayer.time.getTime() - island.now) / 60000)) : -1
    readonly property bool showPrayerInIdle: island.prayerOn && prayerMinutesLeft >= 0
        && prayerMinutesLeft <= island.prayerIdleMinutes
    readonly property int idleWidth: showPrayerInIdle ? 250 : 150
    readonly property string prayerIdleText: {
        if (!showPrayerInIdle) {
            return "";
        }
        const m = prayerMinutesLeft;
        const left = m >= 60 ? i18n("%1h %2m", Math.floor(m / 60), m % 60) : i18n("%1m", m);
        return i18n("%1 in %2", island.nextPrayer.name, left);
    }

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

    // This window draws the island. It never moves or resizes (resizing an X11 window
    // shows a half-updated frame, which made the island jump at the end of animations)
    // and it ignores the mouse: clicks go through it to whatever is underneath.
    // `clickWindow` below sits exactly over the pill and catches the mouse instead.
    flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
        | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    color: "transparent"
    width: 440 + 2 * 24
    height: 212 + 24
    x: island.screenGeometry.x + Math.round((island.screenGeometry.width - width) / 2)
    y: island.screenGeometry.y + island.topMargin
    // Qt only shows a window declared inside a widget once it is told to after loading.
    transientParent: null
    property bool armed: false
    Timer { interval: 400; running: true; onTriggered: win.armed = true }
    visible: armed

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
        } else if (compactMode) {
            island.expanded = true;
        }
    }

    Window {
        id: clickWindow
        flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        color: "transparent"
        transientParent: null
        x: win.x + Math.round((win.width - win.target.width) / 2)
        y: win.y
        width: Math.max(1, win.target.width)
        height: Math.max(1, win.target.height)
        visible: win.armed && !win.hiddenWhenIdle

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: win.hotItem ? Qt.PointingHandCursor : Qt.ArrowCursor
            property int wheelAccumulator: 0

            onContainsMouseChanged: {
                win.island.hovering = containsMouse;
                if (!containsMouse) {
                    win.setHot(null);
                }
            }
            onPositionChanged: win.setHot(win.tappableAt(mouse.x, mouse.y))
            onPressed: if (win.hotItem && win.hotItem.pressed !== undefined) win.hotItem.pressed = true
            onReleased: if (win.hotItem && win.hotItem.pressed !== undefined) win.hotItem.pressed = false
            onClicked: win.handleClick(mouse.button, mouse.x, mouse.y)
            onWheel: {
                wheelAccumulator += wheel.angleDelta.y;
                while (Math.abs(wheelAccumulator) >= 120) {
                    win.island.changeVolume(wheelAccumulator > 0 ? 1 : -1);
                    wheelAccumulator -= wheelAccumulator > 0 ? 120 : -120;
                }
            }
        }
    }

    Rectangle {
        id: pill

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

        PlasmaCore.ColorScope.colorGroup: PlasmaCore.Theme.ComplementaryColorGroup
        PlasmaCore.ColorScope.inherit: false

        Behavior on width { NumberAnimation { duration: win.duration; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
        Behavior on height { NumberAnimation { duration: win.duration; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
        Behavior on radius { NumberAnimation { duration: win.duration; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 250 } }

        // ------------------------------------------------------------ idle: clock + battery
        Layer {
            shown: win.mode === "idle" && !win.hiddenWhenIdle
            width: win.idleWidth
            height: 30
            anchors.horizontalCenterOffset: win.showMicDot ? -9 : 0

            PC3.Label {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatTime(new Date(win.island.now), Qt.locale().timeFormat(Locale.ShortFormat))
                color: win.textColor
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: -6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                visible: win.showPrayerInIdle

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "🕌"
                    font.family: "Noto Color Emoji"
                    font.pixelSize: 11
                }
                PC3.Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.prayerIdleText
                    color: "#8ee6a3"
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5
                visible: win.island.batteryPercent >= 0

                PC3.Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.island.batteryPercent + "%"
                    color: win.island.pluggedIn ? win.green : win.subtleColor
                    font.pixelSize: 11
                    font.weight: Font.Medium
                }
                MiniBattery {
                    anchors.verticalCenter: parent.verticalCenter
                    percent: win.island.batteryPercent
                    charging: !!win.island.pluggedIn
                }
            }
        }

        // ------------------------------------------------------------ music (compact)
        Layer {
            shown: win.mode === "music"
            width: 232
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
            EqBars {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                active: win.island.isPlaying && parent.visible
                barColor: "#7fd1ff"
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

        // Green dot while a microphone is recording (iPhone's privacy indicator).
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: 4
            color: win.green
            opacity: win.showMicDot ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }

        // ------------------------------------------------------------ volume / brightness
        Layer {
            shown: win.mode === "osd"
            width: 300
            height: 38

            PlasmaCore.IconItem {
                id: osdIcon
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                source: win.island.osdIcon
            }
            Rectangle {
                anchors.left: osdIcon.right
                anchors.leftMargin: 12
                anchors.right: osdValue.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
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
                horizontalAlignment: Text.AlignRight
                text: win.island.osdValue
                color: win.textColor
                font.pixelSize: 13
            }
        }

        // ------------------------------------------------------------ toast
        Layer {
            shown: win.mode === "toast"
            width: 400
            height: 78

            Item {
                id: toastIcon
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                width: 46
                height: 46

                // Notifications may carry a picture (e.g. a chat avatar) instead of an icon.
                Loader {
                    id: toastImage
                    anchors.fill: parent
                    active: !!win.shownToast.image
                    visible: active
                    layer.enabled: active
                    layer.effect: OpacityMask { maskSource: toastImageMask }
                    sourceComponent: KQCA.QImageItem {
                        image: win.shownToast.image
                        fillMode: KQCA.QImageItem.PreserveAspectCrop
                    }
                }
                Rectangle {
                    id: toastImageMask
                    anchors.fill: parent
                    radius: 12
                    visible: false
                }
                PlasmaCore.IconItem {
                    anchors.fill: parent
                    anchors.margins: 3
                    source: win.shownToast.icon || ""
                    visible: !toastImage.active && !win.shownToast.emoji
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

            ColumnLayout {
                anchors.left: toastIcon.right
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 22
                anchors.verticalCenter: parent.verticalCenter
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
                    Layout.fillWidth: true
                    text: win.shownToast.title || ""
                    color: win.textColor
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                PC3.Label {
                    Layout.fillWidth: true
                    text: win.shownToast.body || ""
                    color: win.subtleColor
                    font.pixelSize: 12
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    wrapMode: Text.NoWrap
                    textFormat: Text.StyledText
                    visible: text.length > 0
                }
            }
        }

        // ------------------------------------------------------------ expanded
        Layer {
            id: expandedLayer
            shown: win.mode === "expanded"
            width: 440
            height: win.island.hasPlayer ? 212 : 134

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
                            barColor: "#7fd1ff"
                        }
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
                                    color: win.textColor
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
                        spacing: 28
                        IconButton { icon: "media-skip-backward"; size: 24; onClicked: win.island.previousTrack() }
                        IconButton {
                            icon: win.island.isPlaying ? "media-playback-pause" : "media-playback-start"
                            size: 32
                            onClicked: win.island.playPause()
                        }
                        IconButton { icon: "media-skip-forward"; size: 24; onClicked: win.island.nextTrack() }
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
                        text: Qt.formatDate(new Date(win.island.now), "dddd\nd MMMM")
                        color: win.subtleColor
                        font.pixelSize: 12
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

                    Repeater {
                        model: win.island.timerRunning ? [] : [1, 5, 15, 25]
                        Chip {
                            text: i18n("%1 min", modelData)
                            onClicked: win.island.startTimer(modelData)
                        }
                    }
                    Chip {
                        visible: win.island.timerRunning
                        text: i18n("Cancel timer · %1", win.island.formatSeconds(win.island.timerRemaining))
                        textColor: win.orange
                        onClicked: win.island.cancelTimer()
                    }
                }
            }
        }
    }
}
