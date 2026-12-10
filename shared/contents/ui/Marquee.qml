// One line of text that slides slowly to show the rest when it doesn't fit, pausing at
// each end; the edges fade out so the text doesn't look cut off.
import QtQuick 2.15
import "islandStyle.js" as IslandStyle

Item {
    id: marquee
    property string text: ""
    property string secondaryText: ""
    property bool running: true
    property real fontScale: 1
    property color fadeColor: "#000000"

    clip: true

    readonly property bool overflowing: line.width > width
    readonly property real travel: Math.max(0, line.width - width)

    Row {
        id: line
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        x: 0

        Text {
            text: marquee.text
            color: "#ffffff"
            font.pixelSize: IslandStyle.scaleFont(13, marquee.fontScale)
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
        }
        Text {
            text: marquee.secondaryText ? "· " + marquee.secondaryText : ""
            color: "#a1a1a6"
            font.pixelSize: IslandStyle.scaleFont(12, marquee.fontScale)
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
        }

        SequentialAnimation on x {
            running: marquee.running && marquee.overflowing
            loops: Animation.Infinite
            alwaysRunToEnd: false
            PauseAnimation { duration: 1800 }
            NumberAnimation { to: -marquee.travel; duration: marquee.travel * 28; easing.type: Easing.InOutSine }
            PauseAnimation { duration: 1400 }
            NumberAnimation { to: 0; duration: marquee.travel * 28; easing.type: Easing.InOutSine }
        }
    }
    // Restart from the beginning whenever the song changes.
    onTextChanged: line.x = 0

    // Soft fade at the right edge (and the left one while scrolled), matching the pill background.
    Rectangle {
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
        width: 14
        visible: marquee.overflowing
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#00000000" }
            GradientStop { position: 1; color: marquee.fadeColor }
        }
    }
    Rectangle {
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
        width: 10
        visible: marquee.overflowing && line.x < -1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: marquee.fadeColor }
            GradientStop { position: 1; color: "#00000000" }
        }
    }
}
