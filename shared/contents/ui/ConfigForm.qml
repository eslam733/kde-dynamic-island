import QtQuick 2.15
import QtQuick.Controls 2.15 as QQC2
import org.kde.kirigami 2.5 as Kirigami
import "prayer.js" as Prayer

// The settings form, shared by both builds (Plasma 6 wraps it in a KCM page).
Kirigami.FormLayout {
    property alias cfg_hideKdePopups: hideKdePopups.checked
    property alias cfg_hideWhenIdle: hideWhenIdle.checked
    property alias cfg_topMargin: topMargin.value
    property alias cfg_remindersEnabled: remindersEnabled.checked
    property alias cfg_waterMinutes: waterMinutes.value
    property alias cfg_standMinutes: standMinutes.value
    property alias cfg_eyesMinutes: eyesMinutes.value
    property alias cfg_postureMinutes: postureMinutes.value
    property alias cfg_prayerEnabled: prayerEnabled.checked
    property alias cfg_prayerIdleMinutes: prayerIdleMinutes.value
    property alias cfg_prayerHeadsUpMinutes: prayerHeadsUp.value
    property alias cfg_prayerChime: prayerChime.checked
    property alias cfg_lyricsEnabled: lyricsEnabled.checked
    // Filled in by Plasma from the saved settings; only shown here, never edited.
    property string cfg_locationCity
    property string cfg_locationCountry
    property string cfg_locationUpdated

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

    QQC2.CheckBox {
        id: lyricsEnabled
        Kirigami.FormData.label: i18n("Music:")
        text: i18n("Show synced lyrics (looks songs up on lrclib.net)")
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

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("Prayer times")
    }
    QQC2.CheckBox {
        id: prayerEnabled
        text: i18n("Show Islamic prayer times")
    }
    QQC2.Label {
        Kirigami.FormData.label: i18n("Location:")
        enabled: prayerEnabled.checked
        text: cfg_locationUpdated
            ? i18n("%1, %2 (detected automatically)", cfg_locationCity, cfg_locationCountry)
            : i18n("Detecting… (needs an internet connection once)")
    }
    QQC2.Label {
        Kirigami.FormData.label: i18n("Calculation:")
        enabled: prayerEnabled.checked
        text: Prayer.METHODS[Prayer.methodForCountry(cfg_locationCountry)].name
            + (Prayer.HANAFI[cfg_locationCountry] ? i18n(", Hanafi Asr") : "")
    }
    MinutesBox {
        id: prayerIdleMinutes
        Kirigami.FormData.label: i18n("Show next prayer in island:")
        enabled: prayerEnabled.checked
        textFromValue: function (value) {
            return value === 0 ? i18n("Never") : i18np("%1 minute before", "%1 minutes before", value);
        }
    }
    MinutesBox {
        id: prayerHeadsUp
        Kirigami.FormData.label: i18n("Heads-up before prayer:")
        enabled: prayerEnabled.checked
        to: 60
    }
    QQC2.CheckBox {
        id: prayerChime
        enabled: prayerEnabled.checked
        text: i18n("Soft chime at prayer time")
    }
}
