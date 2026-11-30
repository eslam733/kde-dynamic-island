import QtQuick 2.15
import QtQuick.Controls 2.15 as QQC2
import QtQuick.Layouts 1.15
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
    property alias cfg_calendarUrl: calendarUrl.text
    property alias cfg_meetingMinutes: meetingMinutes.value
    property alias cfg_keyboardChips: keyboardChips.checked
    property alias cfg_privacyIndicators: privacyIndicators.checked
    property alias cfg_heatWarnings: heatWarnings.checked
    property alias cfg_updateAlerts: updateAlerts.checked
    property alias cfg_clipboardChips: clipboardChips.checked
    property alias cfg_phoneEnabled: phoneEnabled.checked
    property alias cfg_weatherEnabled: weatherEnabled.checked
    property alias cfg_focusMinutes: focusMinutes.value
    property alias cfg_focusBreakMinutes: focusBreakMinutes.value
    property alias cfg_hijriOffset: hijriOffset.value
    property alias cfg_adhanFile: adhanFile.text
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

    QQC2.CheckBox {
        id: weatherEnabled
        Kirigami.FormData.label: i18n("Weather:")
        text: i18n("Show the weather in the open island (Open-Meteo)")
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("Focus timer")
    }
    MinutesBox {
        id: focusMinutes
        Kirigami.FormData.label: i18n("Focus for:")
        from: 5
        to: 120
    }
    MinutesBox {
        id: focusBreakMinutes
        Kirigami.FormData.label: i18n("Then a break of:")
        from: 1
        to: 60
        stepSize: 1
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("Alerts")
    }
    QQC2.CheckBox { id: keyboardChips; text: i18n("Keyboard layout and Caps Lock changes") }
    QQC2.CheckBox { id: privacyIndicators; text: i18n("Dots while the camera is on or the screen is recorded") }
    QQC2.CheckBox { id: heatWarnings; text: i18n("Warn when the CPU runs too hot") }
    QQC2.CheckBox { id: updateAlerts; text: i18n("Software updates available") }
    QQC2.CheckBox { id: clipboardChips; text: i18n("A short preview of what you copy (never passwords)") }
    QQC2.CheckBox { id: phoneEnabled; text: i18n("My phone via KDE Connect: battery, calls, texts, Ring") }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: i18n("Meetings")
    }
    QQC2.TextField {
        id: calendarUrl
        Kirigami.FormData.label: i18n("Calendar link:")
        Layout.fillWidth: true
        Layout.minimumWidth: 320
        placeholderText: i18n("Paste your calendar's secret iCal address")
        // It's a private link: show dots unless you're editing it.
        echoMode: activeFocus ? TextInput.Normal : TextInput.Password
    }
    QQC2.Label {
        Layout.fillWidth: true
        Layout.maximumWidth: 420
        wrapMode: Text.WordWrap
        font: Kirigami.Theme.smallFont
        opacity: 0.8
        text: i18n("Google Calendar: Settings → your calendar → Integrate calendar → copy \"Secret address in iCal format\". The link stays on this computer.")
    }
    MinutesBox {
        id: meetingMinutes
        Kirigami.FormData.label: i18n("Heads-up before meetings:")
        enabled: calendarUrl.text.length > 0
        to: 60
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
    QQC2.SpinBox {
        id: hijriOffset
        Kirigami.FormData.label: i18n("Hijri date adjustment:")
        enabled: prayerEnabled.checked
        from: -2
        to: 2
        textFromValue: function (value) {
            return value === 0 ? i18n("None") : (value > 0 ? "+" : "") + i18np("%1 day", "%1 days", value);
        }
        valueFromText: function (text) { return parseInt(text, 10) || 0; }
    }
    QQC2.TextField {
        id: adhanFile
        Kirigami.FormData.label: i18n("Adhan audio file:")
        Layout.minimumWidth: 320
        enabled: prayerEnabled.checked
        placeholderText: i18n("Optional: path to an .mp3, .ogg or .wav file")
    }
    QQC2.CheckBox {
        id: prayerChime
        enabled: prayerEnabled.checked
        text: i18n("Play a sound at prayer time (the adhan file above, or a soft chime)")
    }
}
