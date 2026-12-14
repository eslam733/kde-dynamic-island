// A spin box for "every N minutes", where 0 means off.
import QtQuick 2.15
import QtQuick.Controls 2.15 as QQC2
import "lang.js" as Lang

QQC2.SpinBox {
    property string lang: "en"
    from: 0
    to: 240
    stepSize: 5
    textFromValue: {
        var currentLang = lang;
        return function (value) {
            return value === 0 ? Lang.tr(currentLang, "Off") : Lang.trp(currentLang, "%1 minute", "%1 minutes", value);
        };
    }
    valueFromText: function (text) { return parseInt(text, 10) || 0; }
}
