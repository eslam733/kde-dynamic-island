// Screen brightness for Plasma 6.0–6.1 (the old "powermanagement" data engine).
import QtQuick
import org.kde.plasma.plasma5support as P5Support

Item {
    id: brightness
    signal touched(int percent)
    property int last: -1

    P5Support.DataSource {
        engine: "powermanagement"
        connectedSources: ["PowerDevil"]
        onNewData: (sourceName, data) => {
            const max = data["Maximum Screen Brightness"] || 0;
            const value = data["Screen Brightness"];
            if (!data["Screen Brightness Available"] || max <= 0 || value === undefined || value === brightness.last) {
                return;
            }
            const first = brightness.last < 0;
            brightness.last = value;
            if (!first) {
                brightness.touched(Math.round(value / max * 100));
            }
        }
    }
}
