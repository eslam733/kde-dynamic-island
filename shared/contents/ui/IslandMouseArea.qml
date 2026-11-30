// Fills the small window that sits over the pill: hover, clicks and scrolling go to the
// shared IslandView (`view`), which finds the button under the pointer.
import QtQuick 2.15

MouseArea {
    id: area
    property var view

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: view.hotItem ? Qt.PointingHandCursor : Qt.ArrowCursor
    property int wheelAccumulator: 0

    onContainsMouseChanged: {
        view.island.hovering = containsMouse;
        if (!containsMouse) {
            view.setHot(null);
        }
    }
    // Handlers name their argument so they work the same on Qt 5.15 and Qt 6.
    onPositionChanged: function (mouse) { view.setHot(view.tappableAt(mouse.x, mouse.y)); }
    onPressed: if (view.hotItem && view.hotItem.pressed !== undefined) view.hotItem.pressed = true
    onReleased: if (view.hotItem && view.hotItem.pressed !== undefined) view.hotItem.pressed = false
    onClicked: function (mouse) { view.handleClick(mouse.button, mouse.x, mouse.y); }
    onWheel: function (wheel) {
        wheelAccumulator += wheel.angleDelta.y;
        while (Math.abs(wheelAccumulator) >= 120) {
            view.island.changeVolume(wheelAccumulator > 0 ? 1 : -1);
            wheelAccumulator -= wheelAccumulator > 0 ? 120 : -120;
        }
    }
}
