// Little dancing equaliser bars shown while music plays.
import QtQuick 2.15

Row {
    id: bars
    property bool active: false
    property color barColor: "white"

    spacing: 2
    height: 16

    Repeater {
        model: [ [9, 14, 5, 12], [14, 6, 12, 8], [6, 12, 15, 7], [12, 7, 10, 15] ]
        Rectangle {
            readonly property var steps: modelData
            width: 3
            height: 3
            radius: 1.5
            anchors.verticalCenter: parent.verticalCenter
            color: bars.barColor

            Connections {
                target: bars
                function onActiveChanged() { if (!bars.active) height = 3; }
            }

            SequentialAnimation on height {
                running: bars.active
                loops: Animation.Infinite
                NumberAnimation { to: steps[0]; duration: 190 + index * 23; easing.type: Easing.InOutSine }
                NumberAnimation { to: steps[1]; duration: 210 + index * 17; easing.type: Easing.InOutSine }
                NumberAnimation { to: steps[2]; duration: 170 + index * 29; easing.type: Easing.InOutSine }
                NumberAnimation { to: steps[3]; duration: 230 + index * 11; easing.type: Easing.InOutSine }
            }
        }
    }
}
