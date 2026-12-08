// One island on one screen (Windows). Like Plasma 6's: the island is drawn in a fixed-size window
// that clicks pass through (Qt.WindowTransparentForInput), and a small window over the pill takes
// the mouse. Neither takes the keyboard focus or shows in the taskbar. The Ask Claude box does
// take the keyboard. main.qml makes one of these per screen.
import QtQuick
import QtQuick.Window
import DynamicIsland.Windows
import "../ui"

QtObject {
    id: islandWindows
    property var island
    property rect screenRect
    property bool primary: true
    property bool hiddenByUser: false

    property IslandMover mover: IslandMover {
        island: islandWindows.island
        screenRect: islandWindows.screenRect
        maxWidth: view.width - 2 * 28
        maxHeight: view.height - 44
    }
    property bool armed: false
    property Timer armTimer: Timer { interval: 400; running: true; onTriggered: islandWindows.armed = true }

    // Hides the island on this screen while a film or game is full screen; calls and urgent
    // alerts still show.
    property FullScreen fullScreen: FullScreen {
        screenRect: islandWindows.screenRect
        window: islandWindows.drawWindow
        onActiveChanged: islandWindows.island.setFullScreen(islandWindows.screenKey, active)
        Component.onDestruction: islandWindows.island.setFullScreen(islandWindows.screenKey, false)
    }
    readonly property string screenKey: screenRect.x + "," + screenRect.y + "," + screenRect.width + "," + screenRect.height
    readonly property bool hiddenForFullScreen: fullScreen.active && island.hideInFullScreen && !island.urgentShowing
    readonly property bool shown: armed && !hiddenForFullScreen && !hiddenByUser

    property Window drawWindow: Window {
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
            | Qt.WindowTransparentForInput | Qt.NoDropShadowWindowHint
        color: "transparent"
        x: islandWindows.mover.windowX(view.width)
        y: Math.round(islandWindows.mover.top)
        width: view.width
        height: view.height
        visible: islandWindows.shown
        title: "Dynamic Island"

        IslandView {
            id: view
            island: islandWindows.island
        }
    }

    property Window clickWindow: Window {
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
            | Qt.NoDropShadowWindowHint
        // Fully transparent windows don't get the mouse on Windows; nearly transparent ones do.
        color: Qt.rgba(0, 0, 0, 0.004)
        x: Math.round(islandWindows.mover.restCentreX - view.target.width / 2)
        y: Math.round(islandWindows.mover.restTop)
        width: Math.max(1, view.target.width)
        height: Math.max(1, view.target.height)
        visible: islandWindows.shown && !view.hiddenWhenIdle
        title: "Dynamic Island (mouse)"

        IslandMouseArea {
            anchors.fill: parent
            view: view
            mover: islandWindows.mover
        }
    }

    // The Ask Claude box, under the island; it takes the keyboard and closes when you click elsewhere.
    property Window askWindow: Window {
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.NoDropShadowWindowHint
        color: "transparent"
        x: islandWindows.drawWindow.x + Math.round((view.width - askBox.width) / 2)
        y: islandWindows.drawWindow.y + view.target.height + 10
        width: askBox.width
        height: askBox.height
        visible: islandWindows.armed && islandWindows.primary && islandWindows.island.claudeAskOpen
        title: "Ask Claude"
        property double shownAt: 0
        onVisibleChanged: {
            if (visible) {
                shownAt = Date.now();
                askBox.reset();
                requestActivate();
            }
        }
        onActiveChanged: {
            if (active || !visible) {
                return;
            }
            if (Date.now() - shownAt < 800) {
                requestActivate();
            } else {
                islandWindows.island.claudeAskOpen = false;
            }
        }

        AskBox {
            id: askBox
            island: islandWindows.island
        }
    }
}
