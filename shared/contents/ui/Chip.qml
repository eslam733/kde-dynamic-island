// A small rounded pill button (timer shortcuts).
// The island's click window drives `hovered`, `pressed` and `tap()`.
import QtQuick 2.15
import org.kde.plasma.components 3.0 as PC3

Rectangle {
    id: chip
    property alias text: label.text
    property color textColor: "white"
    property bool hovered: false
    property bool pressed: false
    readonly property bool tappable: true
    signal clicked()

    function tap(x, y) { clicked(); }

    implicitWidth: label.implicitWidth + 20
    implicitHeight: 26
    radius: height / 2
    color: pressed ? "#48484a" : hovered ? "#3a3a3c" : "#2c2c2e"

    PC3.Label {
        id: label
        anchors.centerIn: parent
        color: chip.textColor
        font.pixelSize: 11
        font.weight: Font.Medium
    }
}
