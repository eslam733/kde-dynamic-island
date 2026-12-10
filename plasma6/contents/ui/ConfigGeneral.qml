// Plasma 6 settings page: the shared form inside a KCM page (what Plasma 6 expects).
import QtQuick
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_language: form.cfg_language
    property alias cfg_hideKdePopups: form.cfg_hideKdePopups
    property alias cfg_hideWhenIdle: form.cfg_hideWhenIdle
    property alias cfg_topMargin: form.cfg_topMargin
    property alias cfg_fontSize: form.cfg_fontSize
    property alias cfg_islandSize: form.cfg_islandSize
    property alias cfg_islandTransparency: form.cfg_islandTransparency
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
    property alias cfg_claudeEnabled: form.cfg_claudeEnabled
    property alias cfg_claudeFolder: form.cfg_claudeFolder
    property alias cfg_claudeApprovals: form.cfg_claudeApprovals
    property alias cfg_claudeApprovalWait: form.cfg_claudeApprovalWait
    property alias cfg_meetingMinutes: form.cfg_meetingMinutes
    property alias cfg_keyboardChips: form.cfg_keyboardChips
    property alias cfg_privacyIndicators: form.cfg_privacyIndicators
    property alias cfg_heatWarnings: form.cfg_heatWarnings
    property alias cfg_updateAlerts: form.cfg_updateAlerts
    property alias cfg_clipboardChips: form.cfg_clipboardChips
    property alias cfg_phoneEnabled: form.cfg_phoneEnabled
    property alias cfg_allScreens: form.cfg_allScreens
    property alias cfg_hideInFullScreen: form.cfg_hideInFullScreen
    property alias cfg_callActivity: form.cfg_callActivity
    property alias cfg_autoQuiet: form.cfg_autoQuiet
    property alias cfg_githubChecks: form.cfg_githubChecks
    property alias cfg_downloadSpeed: form.cfg_downloadSpeed
    property alias cfg_clipboardHistory: form.cfg_clipboardHistory
    property alias cfg_waterGoal: form.cfg_waterGoal
    property alias cfg_breakMinutes: form.cfg_breakMinutes
    property alias cfg_summaryHour: form.cfg_summaryHour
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
