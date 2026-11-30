// Battery for Plasma 6.1+ (the battery widget's own model). Loaded by main.qml; if this
// module is missing, main.qml falls back to BatteryLegacy.qml.
import QtQuick
import org.kde.plasma.private.batterymonitor

Item {
    readonly property int percent: control.hasBatteries ? control.percent : -1
    readonly property var pluggedIn: control.pluggedIn
    readonly property string state: {
        switch (control.state) {
        case BatteryControlModel.Charging: return "Charging";
        case BatteryControlModel.Discharging: return "Discharging";
        case BatteryControlModel.FullyCharged: return "FullyCharged";
        default: return "NoCharge";
        }
    }

    BatteryControlModel { id: control }
}
