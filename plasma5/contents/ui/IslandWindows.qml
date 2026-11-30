// One island on one screen (Plasma 5 / X11). The island is drawn in a fixed-size window that
// ignores the mouse, so it never moves or resizes (that showed half-updated frames on X11);
// a small window over the pill takes clicks. main.qml makes one of these per screen.
import QtQuick 2.15
import QtQuick.Window 2.15

QtObject {
    id: islandWindows
    property var island
    property rect screenRect

    property Window drawWindow: Window {
        flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
            | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
        color: "transparent"
        width: view.width
        height: view.height
        x: islandWindows.screenRect.x + Math.round((islandWindows.screenRect.width - width) / 2)
        y: islandWindows.screenRect.y + islandWindows.island.topMargin
        // Qt only shows a window declared inside a widget once it is told to after loading.
        transientParent: null
        property bool armed: false
        Timer { interval: 400; running: true; onTriggered: islandWindows.drawWindow.armed = true }
        visible: armed

        IslandView {
            id: view
            island: islandWindows.island
        }
    }

    property Window clickWindow: Window {
        flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        color: "transparent"
        transientParent: null
        x: islandWindows.drawWindow.x + Math.round((islandWindows.drawWindow.width - view.target.width) / 2)
        y: islandWindows.drawWindow.y
        width: Math.max(1, view.target.width)
        height: Math.max(1, view.target.height)
        visible: islandWindows.drawWindow.armed && !view.hiddenWhenIdle

        IslandMouseArea {
            anchors.fill: parent
            view: view
        }
    }
}
