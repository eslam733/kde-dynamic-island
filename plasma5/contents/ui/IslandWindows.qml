// One island on one screen (Plasma 5 / X11). The island is drawn in a fixed-size window that
// ignores the mouse, so it never moves or resizes (that showed half-updated frames on X11);
// a small window over the pill takes clicks. main.qml makes one of these per screen.
import QtQuick 2.15
import QtQuick.Window 2.15
import org.kde.plasma.core 2.0 as PlasmaCore

QtObject {
    id: islandWindows
    property var island
    property rect screenRect
    property bool primary: true   // the Ask Claude box opens on the first screen only

    // Where the island sits, and moving it (hold, then drag; double-click puts it back).
    property IslandMover mover: IslandMover {
        island: islandWindows.island
        screenRect: islandWindows.screenRect
        maxWidth: view.width - 2 * 28
        maxHeight: view.height - 44
    }

    property Window drawWindow: Window {
        flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
            | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
        color: "transparent"
        width: view.width
        height: view.height
        x: islandWindows.mover.windowX(width)
        y: Math.round(islandWindows.mover.top)
        // Qt only shows a window declared inside a widget once it is told to after loading.
        transientParent: null
        property bool armed: false
        Timer { interval: 400; running: true; onTriggered: islandWindows.drawWindow.armed = true }
        visible: armed

        IslandView {
            id: view
            island: islandWindows.island
            // Lifts a little while it's being moved.
            transformOrigin: Item.Top
            scale: islandWindows.mover.moving ? 1.06 : 1
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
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
            mover: islandWindows.mover
        }
    }

    // The Ask Claude box, under the island; unlike the island it takes the keyboard.
    // A Plasma dialog, because KWin lets Plasma's own dialogs take focus (a plain window's
    // requestActivate() is refused by focus-stealing prevention). Clicking elsewhere hides it.
    property PlasmaCore.Dialog askWindow: PlasmaCore.Dialog {
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Dialog.NoBackground
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
        // Closes when you click elsewhere. Not hideOnWindowDeactivate: right after a global
        // shortcut the focus moves around once, so a loss in the first moment takes it back.
        hideOnWindowDeactivate: false
        x: islandWindows.drawWindow.x + Math.round((islandWindows.drawWindow.width - askBox.width) / 2)
        y: islandWindows.drawWindow.y + view.target.height + 10
        visible: islandWindows.drawWindow.armed && islandWindows.primary && islandWindows.island.claudeAskOpen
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

        mainItem: AskBox {
            id: askBox
            island: islandWindows.island
        }
    }
}
