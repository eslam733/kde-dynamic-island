// Night light on Plasma 6.8+, which only offers the inhibitor singleton (pause / resume).
// main.qml tries NightLight6.qml first, then this.
import QtQuick
import org.kde.plasma.private.brightnesscontrolplugin

Item {
    readonly property bool enabled: true
    readonly property bool running: true
    readonly property bool inhibited: NightLightInhibitor.inhibited
    function toggleInhibition() { NightLightInhibitor.toggleInhibition(); }
}
