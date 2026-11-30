// A round quick-toggle (Wi-Fi, Bluetooth, …): blue when on, grey when off.
// The island's click window drives `hovered`, `pressed` and `tap()`.
import QtQuick 2.15
import org.kde.kirigami 2.20 as Kirigami

Item {
    id: toggle
    property string icon: ""
    property bool checked: false
    property color onColor: "#0a84ff"
    property bool hovered: false
    property bool pressed: false
    readonly property bool tappable: true
    signal clicked()

    function tap(x, y) { clicked(); }

    implicitWidth: 34
    implicitHeight: 34

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: toggle.checked ? toggle.onColor : (toggle.hovered ? "#3a3a3c" : "#2c2c2e")
        scale: toggle.pressed ? 0.9 : 1
        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on scale { NumberAnimation { duration: 100 } }
    }
    Kirigami.Icon {
        anchors.centerIn: parent
        width: 18
        height: 18
        source: toggle.icon
        isMask: true
        color: "#ffffff"
    }
}
