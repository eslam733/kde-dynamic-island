// A small iPhone-style battery: green while charging, red when low.
import QtQuick 2.15
import "islandStyle.js" as IslandStyle

Item {
    id: bat
    property int percent: 0
    property bool charging: false
    property real pillScale: 1

    implicitWidth: IslandStyle.scalePx(23, pillScale)
    implicitHeight: IslandStyle.scalePx(11, pillScale)

    Rectangle {
        id: body
        width: IslandStyle.scalePx(21, bat.pillScale)
        height: parent.height
        radius: Math.max(2, Math.round(3 * bat.pillScale))
        color: "transparent"
        border.width: 1
        border.color: "#8e8e93"

        Rectangle {
            x: Math.max(1, Math.round(2 * bat.pillScale))
            y: Math.max(1, Math.round(2 * bat.pillScale))
            width: Math.max(1, (parent.width - 2 * x) * Math.min(100, bat.percent) / 100)
            height: Math.max(1, parent.height - 2 * y)
            radius: Math.max(1, 1.5 * bat.pillScale)
            color: bat.charging ? "#30d158" : bat.percent <= 20 ? "#ff453a" : "#ffffff"
        }
    }
    Rectangle {
        anchors.left: body.right
        anchors.leftMargin: Math.max(1, Math.round(1 * bat.pillScale))
        anchors.verticalCenter: body.verticalCenter
        width: Math.max(1, 1.5 * bat.pillScale)
        height: Math.max(2, IslandStyle.scalePx(4, bat.pillScale))
        radius: 1
        color: "#8e8e93"
    }
}
