// A borderless icon button that grows slightly on hover and shrinks when pressed.
// The island's click window drives `hovered`, `pressed` and `tap()`.
import QtQuick 2.15
import org.kde.plasma.core 2.0 as PlasmaCore

Item {
    id: button
    property string icon: ""
    property int size: 24
    property bool hovered: false
    property bool pressed: false
    readonly property bool tappable: true
    signal clicked()

    function tap(x, y) { clicked(); }

    implicitWidth: size + 8
    implicitHeight: size + 8

    PlasmaCore.IconItem {
        anchors.centerIn: parent
        width: button.size
        height: button.size
        source: button.icon
        scale: button.pressed ? 0.85 : button.hovered ? 1.1 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
    }
}
