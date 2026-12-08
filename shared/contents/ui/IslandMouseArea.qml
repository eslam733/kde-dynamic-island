// Fills the small window that sits over the pill: hover, clicks, scrolling and gestures go to
// the shared IslandView (`view`), which finds the button under the pointer.
//
// Gestures:
//   - sideways scroll/swipe on a notification   → slides it away (dismiss)
//   - vertical scroll                            → volume
//   - drag down on the small pill                → open it
//   - drag up on a notification or the open panel → dismiss / close
//   - press and hold, then drag                  → move the island (`mover`, IslandMover.qml)
//   - double-click                               → put it back where it started
// Handlers name their argument so they work the same on Qt 5.15 and Qt 6.
import QtQuick 2.15

MouseArea {
    id: area
    property var view
    property var mover

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: mover && mover.moving ? Qt.ClosedHandCursor : view.hotItem ? Qt.PointingHandCursor : Qt.ArrowCursor

    property real verticalScroll: 0
    property real sidewaysScroll: 0
    property point pressPoint: Qt.point(0, 0)
    property bool dragged: false
    readonly property int dragDistance: 24
    readonly property int holdSlop: 4          // pixels the mouse may wander while holding
    property double openedByClickAt: 0         // a double-click undoes the open its first click made

    Timer {
        id: hold
        interval: 500
        onTriggered: {
            area.dragged = true; // no click, tap or open/close gesture from this press
            if (area.view.hotItem && area.view.hotItem.pressed !== undefined) area.view.hotItem.pressed = false;
            area.mover.lift(area.mapToGlobal(area.pressPoint.x, area.pressPoint.y));
        }
    }

    onContainsMouseChanged: {
        view.island.hovering = containsMouse;
        if (!containsMouse) {
            view.setHot(null);
        }
    }
    onPositionChanged: function (mouse) {
        if (mover.moving) {
            mover.dragTo(mapToGlobal(mouse.x, mouse.y));
            return;
        }
        if (hold.running && Math.hypot(mouse.x - pressPoint.x, mouse.y - pressPoint.y) > holdSlop) {
            hold.stop();
        }
        if (pressed && !dragged) {
            const dy = mouse.y - pressPoint.y;
            if (Math.abs(dy) >= dragDistance) {
                dragged = true;
                gesture(dy > 0 ? "down" : "up");
            }
        }
        view.setHot(view.tappableAt(mouse.x, mouse.y));
    }
    onPressed: function (mouse) {
        pressPoint = Qt.point(mouse.x, mouse.y);
        dragged = false;
        if (view.hotItem && view.hotItem.pressed !== undefined) view.hotItem.pressed = true;
        if (mouse.button === Qt.LeftButton) {
            hold.restart();
        }
    }
    onReleased: {
        hold.stop();
        if (mover.moving) {
            mover.drop();
        }
        if (view.hotItem && view.hotItem.pressed !== undefined) view.hotItem.pressed = false;
    }
    onClicked: function (mouse) {
        if (!dragged) {
            const wasExpanded = view.mode === "expanded";
            view.handleClick(mouse.button, mouse.x, mouse.y);
            openedByClickAt = mouse.button === Qt.LeftButton && !wasExpanded && view.mode === "expanded" ? Date.now() : 0;
        }
    }
    onDoubleClicked: function (mouse) {
        hold.stop();
        if (mouse.button !== Qt.LeftButton) {
            return;
        }
        const openedByFirstClick = Date.now() - openedByClickAt < 600;
        // Double-clicking a button in the open island isn't a request to move it back.
        if (view.mode === "expanded" && view.hotItem && !openedByFirstClick) {
            return;
        }
        if (openedByFirstClick) {
            view.island.expanded = false;
        }
        mover.reset();
    }
    onWheel: function (wheel) {
        // Touchpads send both directions at once; follow the stronger one.
        if (Math.abs(wheel.angleDelta.x) > Math.abs(wheel.angleDelta.y)) {
            sidewaysScroll += wheel.angleDelta.x;
            if (Math.abs(sidewaysScroll) >= 120 && view.mode === "toast") {
                view.swipeAway(sidewaysScroll > 0 ? -1 : 1);
                sidewaysScroll = 0;
            }
            return;
        }
        sidewaysScroll = 0;
        // On the Claude page the wheel scrolls the answer instead of changing the volume.
        if (view.mode === "expanded" && view.island.claudePanel) {
            view.scrollClaude(-wheel.angleDelta.y / 2);
            return;
        }
        if (view.mode === "expanded" && view.island.adhkarPanel) {
            view.scrollAdhkar(-wheel.angleDelta.y / 2);
            return;
        }
        verticalScroll += wheel.angleDelta.y;
        while (Math.abs(verticalScroll) >= 120) {
            view.island.changeVolume(verticalScroll > 0 ? 1 : -1);
            verticalScroll -= verticalScroll > 0 ? 120 : -120;
        }
    }

    function gesture(direction) {
        if (direction === "down") {
            view.openIsland();
        } else if (direction === "up" && view.mode === "toast") {
            view.island.dismissToast();
        } else if (direction === "up" && view.mode === "expanded") {
            view.island.expanded = false;
        }
    }
}
