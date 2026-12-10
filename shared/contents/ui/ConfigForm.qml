import QtQuick 2.15
import QtQuick.Controls 2.15 as QQC2
import QtQuick.Layouts 1.15
import org.kde.kirigami 2.5 as Kirigami
import "prayer.js" as Prayer
import "lang.js" as Lang

// The settings form, shared by both builds (Plasma 6 wraps it in a KCM page).
Kirigami.FormLayout {
    id: form
    property string cfg_language: "auto"
    property alias cfg_hideKdePopups: hideKdePopups.checked
    property alias cfg_hideWhenIdle: hideWhenIdle.checked
    property alias cfg_topMargin: topMargin.value
    property alias cfg_fontSize: fontSize.value
    property alias cfg_islandSize: islandSize.value
    property alias cfg_islandTransparency: islandTransparency.value
    property alias cfg_remindersEnabled: remindersEnabled.checked
    property alias cfg_waterMinutes: waterMinutes.value
    property alias cfg_standMinutes: standMinutes.value
    property alias cfg_eyesMinutes: eyesMinutes.value
    property alias cfg_postureMinutes: postureMinutes.value
    property alias cfg_prayerEnabled: prayerEnabled.checked
    property alias cfg_prayerIdleMinutes: prayerIdleMinutes.value
    property alias cfg_prayerHeadsUpMinutes: prayerHeadsUp.value
    property alias cfg_prayerChime: prayerChime.checked
    property alias cfg_adhkarEnabled: adhkarEnabled.checked
    property alias cfg_adhkarMinutes: adhkarMinutes.value
    property alias cfg_adhkarVerses: adhkarVerses.checked
    property alias cfg_adhkarMorningEvening: adhkarMorningEvening.checked
    property alias cfg_lyricsEnabled: lyricsEnabled.checked
    property alias cfg_calendarUrl: calendarUrl.text
    property alias cfg_claudeEnabled: claudeEnabled.checked
    property alias cfg_claudeFolder: claudeFolder.text
    property alias cfg_claudeApprovals: claudeApprovals.checked
    property alias cfg_claudeApprovalWait: claudeApprovalWait.value
    property alias cfg_meetingMinutes: meetingMinutes.value
    property alias cfg_keyboardChips: keyboardChips.checked
    property alias cfg_privacyIndicators: privacyIndicators.checked
    property alias cfg_heatWarnings: heatWarnings.checked
    property alias cfg_updateAlerts: updateAlerts.checked
    property alias cfg_clipboardChips: clipboardChips.checked
    property alias cfg_phoneEnabled: phoneEnabled.checked
    property alias cfg_allScreens: allScreens.checked
    property alias cfg_hideInFullScreen: hideInFullScreen.checked
    property alias cfg_callActivity: callActivity.checked
    property alias cfg_autoQuiet: autoQuiet.checked
    property alias cfg_githubChecks: githubChecks.checked
    property alias cfg_downloadSpeed: downloadSpeed.checked
    property alias cfg_clipboardHistory: clipboardHistory.checked
    property alias cfg_waterGoal: waterGoal.value
    property alias cfg_breakMinutes: breakMinutes.value
    property alias cfg_summaryHour: summaryHour.value
    property alias cfg_weatherEnabled: weatherEnabled.checked
    property alias cfg_focusMinutes: focusMinutes.value
    property alias cfg_focusBreakMinutes: focusBreakMinutes.value
    property alias cfg_hijriOffset: hijriOffset.value
    property alias cfg_adhanFile: adhanFile.text
    // Filled in by Plasma from the saved settings; only shown here, never edited.
    property string cfg_locationCity
    property string cfg_locationCountry
    property string cfg_locationUpdated

    readonly property var languageCodes: ["auto", "en", "pt_BR", "ar"]
    function formLang() {
        return Lang.resolveLanguage(cfg_language, Qt.locale().name);
    }
    function t(text) { return Lang.tr(formLang(), text, Array.prototype.slice.call(arguments, 1)); }
    function tp(singular, plural, n) {
        return Lang.trp(formLang(), singular, plural, n, Array.prototype.slice.call(arguments, 3));
    }

    QQC2.ComboBox {
        id: language
        Kirigami.FormData.label: t("Language:")
        model: ["Automatic", "English", "Português (Brasil)", "العربية"]
        onActivated: cfg_language = form.languageCodes[currentIndex]
        // Follows the saved value, which Plasma may fill in after this page is created.
        currentIndex: Math.max(0, form.languageCodes.indexOf(cfg_language))
    }

    QQC2.CheckBox {
        id: hideKdePopups
        Kirigami.FormData.label: t("Notifications:")
        text: t("Hide KDE's own popups (turns on Do Not Disturb)")
    }
    QQC2.CheckBox {
        id: hideWhenIdle
        Kirigami.FormData.label: t("Island:")
        text: t("Hide when nothing is happening")
    }
    QQC2.CheckBox {
        id: hideInFullScreen
        text: t("Hide in full screen (films, games)")
    }
    QQC2.CheckBox {
        id: allScreens
        text: t("Show on every screen")
    }
    QQC2.SpinBox {
        id: topMargin
        Kirigami.FormData.label: t("Distance from top (px):")
        from: 0
        to: 80
    }
    QQC2.SpinBox {
        id: fontSize
        Kirigami.FormData.label: t("Font size (px):")
        from: 8
        to: 28
    }
    QQC2.SpinBox {
        id: islandSize
        Kirigami.FormData.label: t("Island size (%):")
        from: 70
        to: 200
        stepSize: 5
        textFromValue: function (value) { return value + "%"; }
        valueFromText: function (text) { return parseInt(text, 10) || 100; }
    }
    QQC2.SpinBox {
        id: islandTransparency
        Kirigami.FormData.label: t("Island transparency (%):")
        from: 0
        to: 100
        stepSize: 5
        textFromValue: function (value) { return value + "%"; }
        valueFromText: function (text) { return parseInt(text, 10) || 0; }
    }

    QQC2.CheckBox {
        id: lyricsEnabled
        Kirigami.FormData.label: t("Music:")
        text: t("Show synced lyrics (looks songs up on lrclib.net)")
    }

    QQC2.CheckBox {
        id: weatherEnabled
        Kirigami.FormData.label: t("Weather:")
        text: t("Show the weather in the open island (Open-Meteo)")
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: t("Focus timer")
    }
    MinutesBox {
        id: focusMinutes
        lang: form.formLang()
        Kirigami.FormData.label: t("Focus for:")
        from: 5
        to: 120
    }
    MinutesBox {
        id: focusBreakMinutes
        lang: form.formLang()
        Kirigami.FormData.label: t("Then a break of:")
        from: 1
        to: 60
        stepSize: 1
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: t("Calls and work")
    }
    QQC2.CheckBox { id: callActivity; text: t("Call pill with a mute button while you're in a call") }
    QQC2.CheckBox { id: autoQuiet; text: t("Hold notifications during calls and screen sharing") }
    QQC2.CheckBox { id: githubChecks; text: t("Tell me when checks on my GitHub pull requests finish (gh); click the message to open the pull request") }
    QQC2.CheckBox { id: downloadSpeed; text: t("Download speed during big downloads") }
    QQC2.CheckBox { id: clipboardHistory; text: t("Keep the last few copied texts in the open island") }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: "Claude Code"
    }
    QQC2.CheckBox {
        id: claudeEnabled
        text: t("Show what Claude Code is doing, your usage, and Ask Claude")
    }
    QQC2.Label {
        Layout.maximumWidth: Kirigami.Units.gridUnit * 24
        wrapMode: Text.Wrap
        font: Kirigami.Theme.smallFont
        opacity: 0.7
        text: t("Adds hooks and a status line to ~/.claude/settings.json (a backup is kept); turning this off removes them. Questions asked from the island use your Claude login, and Claude asks you in the island before it edits files or runs commands.")
    }
    QQC2.CheckBox {
        id: claudeApprovals
        enabled: claudeEnabled.checked
        text: t("Answer every session's permission questions in the island")
    }
    QQC2.SpinBox {
        id: claudeApprovalWait
        Kirigami.FormData.label: t("Then ask in Claude after (seconds):")
        enabled: claudeEnabled.checked && claudeApprovals.checked
        from: 5
        to: 120
    }
    QQC2.TextField {
        id: claudeFolder
        Kirigami.FormData.label: t("Ask in folder:")
        enabled: claudeEnabled.checked
        placeholderText: "~"
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: t("Daily")
    }
    QQC2.SpinBox {
        id: waterGoal
        Kirigami.FormData.label: t("Water goal (glasses):")
        from: 1
        to: 20
    }
    MinutesBox {
        id: breakMinutes
        lang: form.formLang()
        Kirigami.FormData.label: t("Suggest a break after:")
        to: 240
        stepSize: 15
    }
    QQC2.SpinBox {
        id: summaryHour
        Kirigami.FormData.label: t("End-of-day summary at:")
        from: 0
        to: 23
        textFromValue: {
            var _lang = form.formLang();
            return function (value) { return value === 0 ? Lang.tr(_lang, "Off") : value + ":00"; };
        }
        valueFromText: function (text) { return parseInt(text, 10) || 0; }
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: t("Alerts")
    }
    QQC2.CheckBox { id: keyboardChips; text: t("Keyboard layout and Caps Lock changes") }
    QQC2.CheckBox { id: privacyIndicators; text: t("Dots while the camera is on or the screen is recorded") }
    QQC2.CheckBox { id: heatWarnings; text: t("Warn when the CPU runs too hot") }
    QQC2.CheckBox { id: updateAlerts; text: t("Software updates available") }
    QQC2.CheckBox { id: clipboardChips; text: t("A short preview of what you copy (never passwords)") }
    QQC2.CheckBox { id: phoneEnabled; text: t("My phone via KDE Connect: battery, calls, texts, Ring") }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: t("Meetings")
    }
    QQC2.TextField {
        id: calendarUrl
        Kirigami.FormData.label: t("Calendar link:")
        Layout.fillWidth: true
        Layout.minimumWidth: 320
        placeholderText: t("Paste your calendar's secret iCal address")
        // It's a private link: show dots unless you're editing it.
        echoMode: activeFocus ? TextInput.Normal : TextInput.Password
    }
    QQC2.Label {
        Layout.fillWidth: true
        Layout.maximumWidth: 420
        wrapMode: Text.WordWrap
        font: Kirigami.Theme.smallFont
        opacity: 0.8
        text: t("Google Calendar: Settings → your calendar → Integrate calendar → copy \"Secret address in iCal format\". The link stays on this computer.")
    }
    MinutesBox {
        id: meetingMinutes
        lang: form.formLang()
        Kirigami.FormData.label: t("Heads-up before meetings:")
        enabled: calendarUrl.text.length > 0
        to: 60
    }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: t("Health reminders")
    }
    QQC2.CheckBox {
        id: remindersEnabled
        text: t("Remind me (paused while I'm away or on a call)")
    }
    MinutesBox { id: waterMinutes; lang: form.formLang(); Kirigami.FormData.label: t("Drink water every:"); enabled: remindersEnabled.checked }
    MinutesBox { id: standMinutes; lang: form.formLang(); Kirigami.FormData.label: t("Stand up every:"); enabled: remindersEnabled.checked }
    MinutesBox { id: eyesMinutes; lang: form.formLang(); Kirigami.FormData.label: t("Rest eyes every:"); enabled: remindersEnabled.checked }
    MinutesBox { id: postureMinutes; lang: form.formLang(); Kirigami.FormData.label: t("Check posture every:"); enabled: remindersEnabled.checked }

    Kirigami.Separator {
        Kirigami.FormData.isSection: true
        Kirigami.FormData.label: t("Prayer times")
    }
    QQC2.CheckBox {
        id: prayerEnabled
        text: t("Show Islamic prayer times")
    }
    QQC2.Label {
        Kirigami.FormData.label: t("Location:")
        enabled: prayerEnabled.checked
        text: cfg_locationUpdated
            ? t("%1, %2 (detected automatically)", cfg_locationCity, cfg_locationCountry)
            : t("Detecting… (needs an internet connection once)")
    }
    QQC2.Label {
        Kirigami.FormData.label: t("Calculation:")
        enabled: prayerEnabled.checked
        text: Prayer.METHODS[Prayer.methodForCountry(cfg_locationCountry)].name
            + (Prayer.HANAFI[cfg_locationCountry] ? t(", Hanafi Asr") : "")
    }
    MinutesBox {
        id: prayerIdleMinutes
        lang: form.formLang()
        Kirigami.FormData.label: t("Show next prayer in island:")
        enabled: prayerEnabled.checked
        textFromValue: {
            var _lang = form.formLang();
            return function (value) {
                return value === 0 ? Lang.tr(_lang, "Never") : Lang.trp(_lang, "%1 minute before", "%1 minutes before", value);
            };
        }
    }
    MinutesBox {
        id: prayerHeadsUp
        lang: form.formLang()
        Kirigami.FormData.label: t("Heads-up before prayer:")
        enabled: prayerEnabled.checked
        to: 60
    }
    QQC2.SpinBox {
        id: hijriOffset
        Kirigami.FormData.label: t("Hijri date adjustment:")
        enabled: prayerEnabled.checked
        from: -2
        to: 2
        textFromValue: {
            var _lang = form.formLang();
            return function (value) {
                return value === 0 ? Lang.tr(_lang, "None") : (value > 0 ? "+" : "") + Lang.trp(_lang, "%1 day", "%1 days", value);
            };
        }
        valueFromText: function (text) { return parseInt(text, 10) || 0; }
    }
    QQC2.TextField {
        id: adhanFile
        Kirigami.FormData.label: t("Adhan audio file:")
        Layout.minimumWidth: 320
        enabled: prayerEnabled.checked
        placeholderText: t("Optional: path to an .mp3, .ogg or .wav file")
    }
    QQC2.CheckBox {
        id: prayerChime
        enabled: prayerEnabled.checked
        text: t("Play a sound at prayer time (the adhan file above, or a soft chime)")
    }
    QQC2.CheckBox {
        id: adhkarEnabled
        Kirigami.FormData.label: t("Adhkar:")
        text: t("Show adhkar and verses")
    }
    MinutesBox {
        id: adhkarMinutes
        lang: form.formLang()
        Kirigami.FormData.label: t("A dhikr or verse every:")
        enabled: adhkarEnabled.checked
        textFromValue: {
            var _lang = form.formLang();
            return function (value) {
                return value === 0 ? Lang.tr(_lang, "Only morning and evening") : Lang.trp(_lang, "%1 minute", "%1 minutes", value);
            };
        }
    }
    QQC2.CheckBox {
        id: adhkarVerses
        enabled: adhkarEnabled.checked
        text: t("Include Quran verses")
    }
    QQC2.CheckBox {
        id: adhkarMorningEvening
        enabled: adhkarEnabled.checked && prayerEnabled.checked
        text: t("Offer the morning and evening adhkar (needs prayer times)")
    }
}
