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

    // Hides the island on this screen while a film or game is full screen in front of it.
    // Calls and urgent alerts still show.
    property FullScreenWatch fullScreen: FullScreenWatch {
        screenRect: islandWindows.screenRect
        onActiveChanged: islandWindows.island.setFullScreen(islandWindows.screenKey, active)
        Component.onDestruction: islandWindows.island.setFullScreen(islandWindows.screenKey, false)
    }
    readonly property string screenKey: screenRect.x + "," + screenRect.y + "," + screenRect.width + "," + screenRect.height
    readonly property bool hiddenForFullScreen: fullScreen.active && island.hideInFullScreen && !island.urgentShowing

    property Window drawWindow: Window {
        flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
            | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
        color: "transparent"
        width: view.width
        height: view.height
        // While the island is being moved, this window stays put and hides (see dragWindow).
        x: Math.round((islandWindows.mover.moving ? islandWindows.mover.restCentreX : islandWindows.mover.centreX) - width / 2)
        y: Math.round(islandWindows.mover.moving ? islandWindows.mover.restTop : islandWindows.mover.top)
        // Qt only shows a window declared inside a widget once it is told to after loading.
        transientParent: null
        property bool armed: false
        Timer { interval: 400; running: true; onTriggered: islandWindows.drawWindow.armed = true }
        visible: armed && !islandWindows.ghostOnScreen && !islandWindows.hiddenForFullScreen
        // After a drop, the picture stays until the island has drawn itself at the new spot.
        onFrameSwapped: if (islandWindows.landing && !islandWindows.landSettle.running) islandWindows.landSettle.start()

        IslandView {
            id: view
            island: islandWindows.island
        }
    }

    // While the island is being moved, a picture of it follows the mouse inside this still,
    // screen-sized window. Moving the island's own window stutters on X11: Qt barely redraws a
    // window while it moves, so it showed up in jumps. The island goes to the drop spot at the end.
    property Window dragWindow: Window {
        flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
            | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
        color: "transparent"
        transientParent: null
        x: islandWindows.screenRect.x
        y: islandWindows.screenRect.y
        width: islandWindows.screenRect.width
        height: islandWindows.screenRect.height
        visible: (islandWindows.mover.moving || islandWindows.landing) && ghost.status === Image.Ready
        // The island hides only once its picture has been drawn, so it never blinks out.
        onFrameSwapped: if (islandWindows.mover.moving && !islandWindows.ghostOnScreen
            && !islandWindows.ghostSettle.running) islandWindows.ghostSettle.start()

        Image {
            id: ghost
            x: islandWindows.mover.windowX(view.width) - islandWindows.screenRect.x
            y: Math.round(islandWindows.mover.top) - islandWindows.screenRect.y
            // Lifts a little while it's being moved (cheap here: it's only a picture).
            transformOrigin: Item.Top
            scale: islandWindows.mover.moving && islandWindows.ghostOnScreen ? 1.06 : 1
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
        }
    }
    property bool ghostOnScreen: false   // the picture has been drawn, so the island can hide
    property bool landing: false         // dropped: the island is reappearing at the new spot
    // A frame is drawn shortly before KWin shows it, hence the short waits.
    property Timer ghostSettle: Timer { interval: 50; onTriggered: islandWindows.ghostOnScreen = true }
    property Timer landSettle: Timer { interval: 50; onTriggered: islandWindows.endLanding() }
    property Timer landFallback: Timer { interval: 400; onTriggered: islandWindows.endLanding() }
    function endLanding() {
        landSettle.stop();
        landFallback.stop();
        landing = false;
        ghost.source = "";
    }
    property Connections dragWatch: Connections {
        target: islandWindows.mover
        function onMovingChanged() {
            if (islandWindows.mover.moving) {
                islandWindows.endLanding();
                view.grabToImage(function (result) {
                    if (islandWindows.mover.moving) {
                        ghost.source = result.url;
                    }
                });
            } else {
                islandWindows.ghostSettle.stop();
                islandWindows.landing = true;
                islandWindows.ghostOnScreen = false;
                islandWindows.landFallback.restart();
            }
        }
    }

    property Window clickWindow: Window {
        flags: Qt.ToolTip | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
        color: "transparent"
        transientParent: null
        x: Math.round(islandWindows.mover.restCentreX - view.target.width / 2)
        y: Math.round(islandWindows.mover.restTop)
        width: Math.max(1, view.target.width)
        height: Math.max(1, view.target.height)
        visible: islandWindows.drawWindow.armed && !view.hiddenWhenIdle && !islandWindows.hiddenForFullScreen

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
