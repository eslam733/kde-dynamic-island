// PlasmaComponents3.ToolButton; `icon.name` comes from the bundled Breeze icons.
import QtQuick
import QtQuick.Controls as QQC2

QQC2.ToolButton {
    id: button
    icon.source: icon.name ? "image://icon/" + encodeURIComponent(icon.name) + "?color=%23ffffff" : ""
    icon.color: "transparent"
    palette.buttonText: "#ffffff"
}
