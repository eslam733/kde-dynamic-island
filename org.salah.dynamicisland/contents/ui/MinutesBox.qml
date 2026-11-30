// A spin box for "every N minutes", where 0 means off.
import QtQuick 2.15
import QtQuick.Controls 2.15 as QQC2

QQC2.SpinBox {
    from: 0
    to: 240
    stepSize: 5
    textFromValue: function (value) { return value === 0 ? i18n("Off") : i18np("%1 minute", "%1 minutes", value); }
    valueFromText: function (text) { return parseInt(text, 10) || 0; }
}
