// A round icon button for the music controls: a soft circle appears on hover, and the
// `prominent` one (play/pause) always has a white circle with a dark icon, like iOS.
// The island's click window drives `hovered`, `pressed` and `tap()`.
import QtQuick 2.15
import org.kde.kirigami 2.20 as Kirigami

Item {
    id: button
    property string icon: ""
    property int size: 22
    property bool prominent: false
    property bool hovered: false
    property bool pressed: false
    readonly property bool tappable: true
    signal clicked()

    function tap(x, y) { clicked(); }

    implicitWidth: size * 2
    implicitHeight: size * 2

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: button.prominent ? "#ffffff" : Qt.rgba(1, 1, 1, button.hovered ? 0.16 : 0)
        scale: button.pressed ? 0.9 : button.hovered && button.prominent ? 1.06 : 1
        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 120 } }
    }
    Kirigami.Icon {
        anchors.centerIn: parent
        width: button.size
        height: button.size
        source: button.icon
        // Symbolic media icons take this colour: dark on the white circle, white otherwise.
        isMask: true
        color: button.prominent ? "#000000" : "#ffffff"
        scale: button.pressed ? 0.88 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
    }
}
