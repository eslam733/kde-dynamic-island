// Battery for Plasma 6.8+, where the battery widget's model moved to its own module.
// main.qml tries Battery6.qml first, then this, then BatteryLegacy.qml.
import QtQuick
import org.kde.plasma.private.battery

Item {
    readonly property int percent: control.hasBatteries ? control.percent : -1
    readonly property var pluggedIn: control.pluggedIn
    // Solid's charge states; the enum names are used when the module exports them.
    readonly property string state: {
        const charging = BatteryControlModel.Charging !== undefined ? BatteryControlModel.Charging : 1;
        const discharging = BatteryControlModel.Discharging !== undefined ? BatteryControlModel.Discharging : 2;
        const full = BatteryControlModel.FullyCharged !== undefined ? BatteryControlModel.FullyCharged : 3;
        switch (control.state) {
        case charging: return "Charging";
        case discharging: return "Discharging";
        case full: return "FullyCharged";
        default: return "NoCharge";
        }
    }

    BatteryControlModel { id: control }
}
