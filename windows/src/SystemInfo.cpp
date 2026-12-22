#include "SystemInfo.h"
#include <windows.h>
#include <wtsapi32.h>

SystemInfo::SystemInfo(QObject *parent)
    : QObject(parent)
{
    connect(&m_timer, &QTimer::timeout, this, &SystemInfo::poll);
    m_timer.start(500);
    poll();
}

double SystemInfo::idleMs() const
{
    LASTINPUTINFO info = {sizeof(LASTINPUTINFO), 0};
    if (!GetLastInputInfo(&info)) {
        return 0;
    }
    return double(GetTickCount() - info.dwTime);
}

bool SystemInfo::locked() const
{
    WTSINFOEXW *info = nullptr;
    DWORD bytes = 0;
    bool isLocked = false;
    if (WTSQuerySessionInformationW(WTS_CURRENT_SERVER_HANDLE, WTS_CURRENT_SESSION, WTSSessionInfoEx,
                                    reinterpret_cast<LPWSTR *>(&info), &bytes) && info) {
        // Windows 7 and Windows 10+ report the two flags the other way round; 10+ is what we support.
        isLocked = info->Level == 1 && info->Data.WTSInfoExLevel1.SessionFlags == WTS_SESSIONSTATE_LOCK;
        WTSFreeMemory(info);
    }
    return isLocked;
}

void SystemInfo::allowForeground() const
{
    AllowSetForegroundWindow(ASFW_ANY);
}

void SystemInfo::poll()
{
    const HWND front = GetForegroundWindow();
    const DWORD thread = front ? GetWindowThreadProcessId(front, nullptr) : 0;
    const HKL hkl = GetKeyboardLayout(thread);
    wchar_t name[LOCALE_NAME_MAX_LENGTH] = {};
    LCIDToLocaleName(MAKELCID(LOWORD(reinterpret_cast<quintptr>(hkl)), SORT_DEFAULT), name, LOCALE_NAME_MAX_LENGTH, 0);
    wchar_t language[128] = {};
    GetLocaleInfoEx(name, LOCALE_SLOCALIZEDLANGUAGENAME, language, 128);
    const QString layout = QString::fromWCharArray(language);
    const int count = GetKeyboardLayoutList(0, nullptr);
    const bool caps = (GetKeyState(VK_CAPITAL) & 1) != 0;
    if (layout != m_layout || count != m_layoutCount || caps != m_caps) {
        m_layout = layout;
        m_layoutCount = count;
        m_caps = caps;
        emit keyboardChanged();
    }
}
