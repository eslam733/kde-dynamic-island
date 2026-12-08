// Kirigami.ShadowedTexture, as the shared QML uses it: `source` (a hidden Image or
// ShaderEffectSource) drawn with rounded corners.
import QtQuick
import QtQuick.Effects

Item {
    id: texture
    property var source: null
    property real radius: 0
    property color color: "transparent"

    Rectangle {
        anchors.fill: parent
        radius: texture.radius
        color: texture.color
    }
    Rectangle {
        id: mask
        anchors.fill: parent
        radius: texture.radius
        visible: false
        layer.enabled: true
        layer.smooth: true
    }
    MultiEffect {
        anchors.fill: parent
        source: texture.source
        visible: !!texture.source
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
}
