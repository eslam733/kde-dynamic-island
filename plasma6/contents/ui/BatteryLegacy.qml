// Battery for Plasma 6.0 (the old "powermanagement" data engine).
import QtQuick
import org.kde.plasma.plasma5support as P5Support

Item {
    id: battery
    property int percent: -1
    property var pluggedIn: undefined
    property string state: ""

    P5Support.DataSource {
        engine: "powermanagement"
        connectedSources: ["Battery", "AC Adapter"]
        onNewData: (sourceName, data) => {
            if (sourceName === "Battery") {
                battery.percent = data.Percent !== undefined ? data.Percent : -1;
                battery.state = data.State || "";
            } else if (sourceName === "AC Adapter") {
                battery.pluggedIn = !!data["Plugged in"];
            }
        }
    }
}
