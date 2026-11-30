// Screen brightness for Plasma 6.2+ (one entry per display). Emits touched(percent) when the
// first display's brightness changes. If this module is missing, main.qml uses BrightnessLegacy.qml.
import QtQuick
import org.kde.kitemmodels as KItemModels
import org.kde.plasma.private.brightnesscontrolplugin

Item {
    id: brightness
    signal touched(int percent)
    property int last: -1

    ScreenBrightnessControl { id: control }

    function read() {
        const model = control.displays;
        if (!model || model.rowCount() === 0) {
            return;
        }
        const roles = model.KItemModels.KRoleNames;
        const index = model.index(0, 0);
        const value = model.data(index, roles.role("brightness"));
        const max = model.data(index, roles.role("maxBrightness"));
        if (!max) {
            return;
        }
        const percent = Math.round(100 * value / max);
        if (percent !== last) {
            const first = last < 0;
            last = percent;
            if (!first) {
                touched(percent);
            }
        }
    }

    Connections {
        target: control.displays
        function onDataChanged() { brightness.read(); }
        function onModelReset() { brightness.read(); }
        function onRowsInserted() { brightness.read(); }
    }
    Component.onCompleted: read()
}
