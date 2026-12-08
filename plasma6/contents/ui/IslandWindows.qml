// One island on one screen (Plasma 6, X11 and Wayland). The island is drawn in a fixed-size
// dialog that ignores the mouse, so it never moves or resizes; a small dialog over the pill takes
// clicks. Notification-type dialogs can be placed at an exact spot on Wayland.
// main.qml makes one of these per screen.
import QtQuick
import org.kde.plasma.core as PlasmaCore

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
    property bool armed: false

    // Hides the island on this screen while a film or game is full screen in front of it.
    // Calls and urgent alerts still show.
    property FullScreenWatch fullScreen: FullScreenWatch {
        screenRect: islandWindows.screenRect
        onActiveChanged: islandWindows.island.setFullScreen(islandWindows.screenKey, active)
        Component.onDestruction: islandWindows.island.setFullScreen(islandWindows.screenKey, false)
    }
    readonly property string screenKey: screenRect.x + "," + screenRect.y + "," + screenRect.width + "," + screenRect.height
    readonly property bool hiddenForFullScreen: fullScreen.active && island.hideInFullScreen && !island.urgentShowing

    property Timer armTimer: Timer { interval: 400; running: true; onTriggered: islandWindows.armed = true }

    property PlasmaCore.Dialog drawWindow: PlasmaCore.Dialog {
        type: PlasmaCore.Dialog.Notification
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Dialog.NoBackground
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
            | Qt.WindowTransparentForInput
        hideOnWindowDeactivate: false
        x: islandWindows.mover.windowX(view.width)
        y: Math.round(islandWindows.mover.top)
        visible: islandWindows.armed && !islandWindows.hiddenForFullScreen

        mainItem: IslandView {
            id: view
            island: islandWindows.island
        }
    }

    property PlasmaCore.Dialog clickWindow: PlasmaCore.Dialog {
        type: PlasmaCore.Dialog.Notification
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Dialog.NoBackground
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        hideOnWindowDeactivate: false
        x: Math.round(islandWindows.mover.restCentreX - view.target.width / 2)
        y: Math.round(islandWindows.mover.restTop)
        visible: islandWindows.armed && !view.hiddenWhenIdle && !reshowing && !islandWindows.hiddenForFullScreen

        // On Wayland a shown window stays put when only its x/y change, so after the island is
        // moved the window is shown again, at the new spot.
        property bool reshowing: false
        property Timer reshow: Timer { interval: 50; onTriggered: islandWindows.clickWindow.reshowing = false }
        property Connections moved: Connections {
            target: islandWindows.mover
            function onSavedOffsetChanged() {
                islandWindows.clickWindow.reshowing = true;
                islandWindows.clickWindow.reshow.restart();
            }
        }

        mainItem: IslandMouseArea {
            width: Math.max(1, view.target.width)
            height: Math.max(1, view.target.height)
            view: view
            mover: islandWindows.mover
        }
    }

    // The Ask Claude box, under the island; unlike the island it takes the keyboard.
    // Clicking somewhere else hides it (hideOnWindowDeactivate), which closes it.
    property PlasmaCore.Dialog askWindow: PlasmaCore.Dialog {
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Dialog.NoBackground
        flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
        // Closes when you click elsewhere. Not hideOnWindowDeactivate: right after a global
        // shortcut the focus moves around once, so a loss in the first moment takes it back.
        hideOnWindowDeactivate: false
        x: islandWindows.drawWindow.x + Math.round((view.width - askBox.width) / 2)
        y: islandWindows.drawWindow.y + view.target.height + 10
        visible: islandWindows.armed && islandWindows.primary && islandWindows.island.claudeAskOpen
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
