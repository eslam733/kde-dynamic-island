// A small iPhone-style battery: green while charging, red when low.
import QtQuick 2.15

Item {
    property int percent: 0
    property bool charging: false

    implicitWidth: 23
    implicitHeight: 11

    Rectangle {
        id: body
        width: 21
        height: parent.height
        radius: 3
        color: "transparent"
        border.width: 1
        border.color: "#8e8e93"

        Rectangle {
            x: 2
            y: 2
            width: Math.max(1, (parent.width - 4) * Math.min(100, percent) / 100)
            height: parent.height - 4
            radius: 1.5
            color: charging ? "#30d158" : percent <= 20 ? "#ff453a" : "#ffffff"
        }
    }
    Rectangle {
        anchors.left: body.right
        anchors.leftMargin: 1
        anchors.verticalCenter: body.verticalCenter
        width: 1.5
        height: 4
        radius: 1
        color: "#8e8e93"
    }
}
