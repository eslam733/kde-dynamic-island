// Album art with rounded corners, falling back to the player's icon while there is no picture.
import QtQuick 2.15
import org.kde.kirigami 2.20 as Kirigami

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
    Kirigami.ShadowedTexture {
        anchors.fill: parent
        source: image
        radius: holder.radius
        color: "transparent"
        visible: image.status === Image.Ready
    }
    Kirigami.Icon {
        anchors.fill: parent
        source: holder.fallbackIcon || "media-album-cover"
        visible: image.status !== Image.Ready
    }
}
