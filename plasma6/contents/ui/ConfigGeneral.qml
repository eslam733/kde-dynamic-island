// Plasma 6 settings page: the shared form inside a KCM page (what Plasma 6 expects).
import QtQuick
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_language: form.cfg_language
    property alias cfg_hideKdePopups: form.cfg_hideKdePopups
    property alias cfg_hideWhenIdle: form.cfg_hideWhenIdle
    property alias cfg_topMargin: form.cfg_topMargin
    property alias cfg_remindersEnabled: form.cfg_remindersEnabled
    property alias cfg_waterMinutes: form.cfg_waterMinutes
    property alias cfg_standMinutes: form.cfg_standMinutes
    property alias cfg_eyesMinutes: form.cfg_eyesMinutes
    property alias cfg_postureMinutes: form.cfg_postureMinutes
    property alias cfg_prayerEnabled: form.cfg_prayerEnabled
    property alias cfg_prayerIdleMinutes: form.cfg_prayerIdleMinutes
    property alias cfg_prayerHeadsUpMinutes: form.cfg_prayerHeadsUpMinutes
    property alias cfg_prayerChime: form.cfg_prayerChime
    property alias cfg_lyricsEnabled: form.cfg_lyricsEnabled
    property alias cfg_calendarUrl: form.cfg_calendarUrl
    property alias cfg_meetingMinutes: form.cfg_meetingMinutes
    property alias cfg_keyboardChips: form.cfg_keyboardChips
    property alias cfg_privacyIndicators: form.cfg_privacyIndicators
    property alias cfg_heatWarnings: form.cfg_heatWarnings
    property alias cfg_updateAlerts: form.cfg_updateAlerts
    property alias cfg_clipboardChips: form.cfg_clipboardChips
    property alias cfg_phoneEnabled: form.cfg_phoneEnabled
    property alias cfg_allScreens: form.cfg_allScreens
    property alias cfg_weatherEnabled: form.cfg_weatherEnabled
    property alias cfg_focusMinutes: form.cfg_focusMinutes
    property alias cfg_focusBreakMinutes: form.cfg_focusBreakMinutes
    property alias cfg_hijriOffset: form.cfg_hijriOffset
    property alias cfg_adhanFile: form.cfg_adhanFile
    property alias cfg_locationCity: form.cfg_locationCity
    property alias cfg_locationCountry: form.cfg_locationCountry
    property alias cfg_locationUpdated: form.cfg_locationUpdated

    ConfigForm { id: form }
}
