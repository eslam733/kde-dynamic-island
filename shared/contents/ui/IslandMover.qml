// Where the island sits on one screen, and moving it with the mouse: press and hold it for half
// a second, then drag (IslandMouseArea starts and ends the move). It stays where it's dropped,
// saved as an offset from its usual spot (offsetX / offsetY), and a double-click puts it back.
// The largest island always stays on screen, so the windows never move while it changes shape.
import QtQuick 2.15

QtObject {
    id: mover
    property var island           // Logic; its cfg keeps the saved offset
    property rect screenRect
    property int maxWidth: 440    // the largest island
    property int maxHeight: 404

    property bool moving: false
    property point liveOffset: Qt.point(0, 0)
    property point startOffset: Qt.point(0, 0)
    property point pressGlobal: Qt.point(0, 0)

    // The mouse can report a position every few milliseconds; the island follows the latest one
    // once per frame, so moves never queue up behind each other.
    property point pendingGlobal: Qt.point(0, 0)
    property bool pending: false
    property Timer frame: Timer {
        interval: 16
        repeat: true
        running: mover.moving
        onTriggered: mover.applyPending()
    }

    readonly property point savedOffset: Qt.point(island.cfg.offsetX || 0, island.cfg.offsetY || 0)
    readonly property point offset: moving ? liveOffset : savedOffset

    // The island's top centre on this screen (it follows the mouse while moving).
    readonly property real centreX: clampX(screenRect.x + screenRect.width / 2 + offset.x)
    readonly property real top: clampY(screenRect.y + island.topMargin + offset.y)

    // Where the window that takes the mouse stays during a move: still, so the mouse position
    // is measured from a fixed spot (a window moving under the mouse made the drag jitter).
    readonly property real restCentreX: clampX(screenRect.x + screenRect.width / 2 + savedOffset.x)
    readonly property real restTop: clampY(screenRect.y + island.topMargin + savedOffset.y)

    function clampX(x) {
        const half = maxWidth / 2;
        return Math.max(screenRect.x + half, Math.min(screenRect.x + screenRect.width - half, x));
    }
    function clampY(y) {
        return Math.max(screenRect.y, Math.min(screenRect.y + screenRect.height - maxHeight, y));
    }

    // The x of a window of `width` centred on the island.
    function windowX(width) {
        return Math.round(centreX - width / 2);
    }

    function lift(globalPoint) {
        pending = false;
        startOffset = offset;
        liveOffset = offset;
        pressGlobal = globalPoint;
        moving = true;
    }

    function dragTo(globalPoint) {
        pendingGlobal = globalPoint;
        pending = true;
    }

    function applyPending() {
        if (!pending) {
            return;
        }
        pending = false;
        const globalPoint = pendingGlobal;
        const homeX = screenRect.x + screenRect.width / 2;
        const homeY = screenRect.y + island.topMargin;
        const x = clampX(homeX + startOffset.x + globalPoint.x - pressGlobal.x);
        const y = clampY(homeY + startOffset.y + globalPoint.y - pressGlobal.y);
        liveOffset = Qt.point(Math.round(x - homeX), Math.round(y - homeY));
    }

    function drop() {
        applyPending();
        island.cfg.offsetX = liveOffset.x;
        island.cfg.offsetY = liveOffset.y;
        moving = false;
    }

    function reset() {
        island.cfg.offsetX = 0;
        island.cfg.offsetY = 0;
    }
}
