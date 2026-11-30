// One of the island's faces. It keeps its own size and fades/scales in when shown,
// so the content doesn't squash while the pill changes shape.
import QtQuick 2.15

Item {
    property bool shown: false

    anchors.top: parent.top
    anchors.horizontalCenter: parent.horizontalCenter
    opacity: shown ? 1 : 0
    scale: shown ? 1 : 0.9
    visible: opacity > 0
    enabled: shown

    Behavior on opacity { NumberAnimation { duration: shown ? 260 : 140; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
}
