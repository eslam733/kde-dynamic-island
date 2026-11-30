import QtQuick 2.15
import QtQuick.Controls 2.15 as QQC2
import org.kde.kirigami 2.5 as Kirigami

Kirigami.FormLayout {
    property alias cfg_hideKdePopups: hideKdePopups.checked
    property alias cfg_hideWhenIdle: hideWhenIdle.checked
    property alias cfg_topMargin: topMargin.value
    property alias cfg_remindersEnabled: remindersEnabled.checked
    property alias cfg_waterMinutes: waterMinutes.value
    property alias cfg_standMinutes: standMinutes.value
    property alias cfg_eyesMinutes: eyesMinutes.value
    property alias cfg_postureMinutes: postureMinutes.value

    QQC2.CheckBox {
        id: hideKdePopups
        Kirigami.FormData.label: i18n("Notifications:")
        text: i18n("Hide KDE's own popups (turns on Do Not Disturb)")
    }
    QQC2.CheckBox {
        id: hideWhenIdle
        Kirigami.FormData.label: i18n("Island:")
        text: i18n("Hide when nothing is happening")
    }
    QQC2.SpinBox {
        id: topMargin
        Kirigami.FormData.label: i18n("Distance from top (px):")
        from: 0
        to: 80
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("Health reminders")
    }
    QQC2.CheckBox {
        id: remindersEnabled
        text: i18n("Remind me (paused while I'm away or on a call)")
    }
    MinutesBox { id: waterMinutes; Kirigami.FormData.label: i18n("Drink water every:"); enabled: remindersEnabled.checked }
    MinutesBox { id: standMinutes; Kirigami.FormData.label: i18n("Stand up every:"); enabled: remindersEnabled.checked }
    MinutesBox { id: eyesMinutes; Kirigami.FormData.label: i18n("Rest eyes every:"); enabled: remindersEnabled.checked }
    MinutesBox { id: postureMinutes; Kirigami.FormData.label: i18n("Check posture every:"); enabled: remindersEnabled.checked }
}
