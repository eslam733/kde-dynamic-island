// A small rounded pill button (timer shortcuts, clipboard items, …).
// `maxWidth` caps its width; longer text is shortened with "…" so a row never grows past the island.
// The island's click window drives `hovered`, `pressed` and `tap()`.
import QtQuick 2.15
import QtQuick.Layouts 1.15
import org.kde.plasma.components 3.0 as PC3

Rectangle {
    id: chip
    property alias text: label.text
    property color textColor: "white"
    property int maxWidth: 160
    property bool hovered: false
    property bool pressed: false
    readonly property bool tappable: true
    signal clicked()

    function tap(x, y) { clicked(); }

    implicitWidth: Math.min(label.implicitWidth + 20, maxWidth)
    implicitHeight: 26
    Layout.maximumWidth: maxWidth
    radius: height / 2
    color: pressed ? "#48484a" : hovered ? "#3a3a3c" : "#2c2c2e"

    PC3.Label {
        id: label
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        color: chip.textColor
        font.pixelSize: 11
        font.weight: Font.Medium
    }
}
