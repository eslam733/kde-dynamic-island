// PlasmaComponents3.TextField.
import QtQuick
import QtQuick.Controls as QQC2

QQC2.TextField {
    color: "#ffffff"
    placeholderTextColor: "#8e8e93"
    selectByMouse: true
    background: Rectangle {
        radius: 8
        color: "#2c2c2e"
        border.color: parent.activeFocus ? "#0a84ff" : "#3a3a3c"
    }
}
