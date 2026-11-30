// Album art with rounded corners, falling back to an icon while there is no picture.
import QtQuick 2.15
import QtGraphicalEffects 1.15
import org.kde.plasma.core 2.0 as PlasmaCore

Item {
    id: holder
    property alias source: image.source
    property string fallbackIcon: ""
    property real radius: 6

    Image {
        id: image
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: holder.width * 2
        sourceSize.height: holder.height * 2
        asynchronous: true
        cache: true
        visible: false
    }
    Rectangle {
        id: mask
        anchors.fill: parent
        radius: holder.radius
        visible: false
    }
    OpacityMask {
        anchors.fill: parent
        source: image
        maskSource: mask
        visible: image.status === Image.Ready
    }
    PlasmaCore.IconItem {
        anchors.fill: parent
        source: holder.fallbackIcon || "media-album-cover"
        visible: image.status !== Image.Ready
    }
}
