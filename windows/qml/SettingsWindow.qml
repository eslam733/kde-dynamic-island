// The settings window: the shared settings form (ConfigForm.qml), plus "Start with Windows".
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../ui"

Window {
    id: window
    property var island
    property var autostart

    title: island && island.isArabic ? "إعدادات الجزيرة" : "Dynamic Island settings"
    width: 720
    height: 760
    minimumWidth: 520
    minimumHeight: 400
    color: palette.window
    flags: Qt.Window
    LayoutMirroring.enabled: island ? island.isArabic : false
    LayoutMirroring.childrenInherit: true

    function open() {
        load();
        show();
        raise();
        requestActivate();
    }

    // ConfigForm keeps each setting in a cfg_<name> property, as Plasma's settings pages do.
    function cfgKeys() {
        return Object.keys(form).filter(k => k.indexOf("cfg_") === 0 && k.slice(-7) !== "Changed"
                                             && k.slice(-7) !== "Default");
    }
    function load() {
        for (const key of cfgKeys()) {
            const value = settings[key.slice(4)];
            if (value !== undefined) {
                form[key] = value;
            }
        }
        startAtLogin.checked = autostart.enabled;
    }
    function save() {
        for (const key of cfgKeys()) {
            const name = key.slice(4);
            if (settings[name] !== undefined && settings[name] !== form[key]) {
                settings[name] = form[key];
            }
        }
        autostart.enabled = startAtLogin.checked;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true

            ColumnLayout {
                width: scroll.availableWidth
                spacing: 12

                CheckBox {
                    id: startAtLogin
                    text: island && island.isArabic ? "تشغيل مع ويندوز" : "Start with Windows"
                }
                ConfigForm {
                    id: form
                    Layout.fillWidth: true
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Label {
                text: "Dynamic Island " + appVersion
                opacity: 0.6
                Layout.fillWidth: true
            }
            Button {
                text: island && island.isArabic ? "إلغاء" : "Cancel"
                onClicked: window.close()
            }
            Button {
                text: island && island.isArabic ? "تطبيق" : "Apply"
                onClicked: window.save()
            }
            Button {
                text: island && island.isArabic ? "حسنًا" : "OK"
                highlighted: true
                onClicked: {
                    window.save();
                    window.close();
                }
            }
        }
    }
}
