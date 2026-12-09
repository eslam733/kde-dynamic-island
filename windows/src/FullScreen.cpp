#include "FullScreen.h"
#include "FullScreenRule.h"
#include <windows.h>
#include <dwmapi.h>
#include <shellapi.h>

FullScreen::FullScreen(QObject *parent)
    : QObject(parent)
{
    connect(&m_timer, &QTimer::timeout, this, &FullScreen::check);
    m_timer.start(700);
}

void FullScreen::setScreenRect(const QRect &rect)
{
    if (rect != m_screenRect) {
        m_screenRect = rect;
        emit screenRectChanged();
        check();
    }
}

void FullScreen::setWindow(QWindow *window)
{
    if (window != m_window) {
        m_window = window;
        emit windowChanged();
        check();
    }
}

void FullScreen::check()
{
    const HWND front = GetForegroundWindow();
    if (!front) {
        return;
    }
    DWORD pid = 0;
    GetWindowThreadProcessId(front, &pid);
    if (pid == GetCurrentProcessId()) {
        return;   // our own island or settings window: keep what we had
    }
    if (!m_window) {
        return;
    }
    // Compare monitors by handle: QScreen::name() is a friendly name, not \\.\DISPLAYn.
    const HMONITOR ours = MonitorFromWindow(reinterpret_cast<HWND>(m_window->winId()), MONITOR_DEFAULTTONEAREST);
    const HMONITOR monitor = MonitorFromWindow(front, MONITOR_DEFAULTTONULL);
    MONITORINFO info = {};
    info.cbSize = sizeof(info);
    bool on = false;
    if (monitor && monitor == ours && GetMonitorInfoW(monitor, &info)) {
        // The visible frame, without the invisible resize borders GetWindowRect adds.
        RECT r = {};
        if (FAILED(DwmGetWindowAttribute(front, DWMWA_EXTENDED_FRAME_BOUNDS, &r, sizeof(r)))) {
            GetWindowRect(front, &r);
        }
        wchar_t cls[128] = {};
        GetClassNameW(front, cls, 128);
        QUERY_USER_NOTIFICATION_STATE state = QUNS_ACCEPTS_NOTIFICATIONS;
        SHQueryUserNotificationState(&state);
        const bool maximisedWithCaption = IsZoomed(front)
            && (GetWindowLongW(front, GWL_STYLE) & WS_CAPTION) == WS_CAPTION;
        const QRect window(QPoint(r.left, r.top), QPoint(r.right - 1, r.bottom - 1));
        const QRect mon(QPoint(info.rcMonitor.left, info.rcMonitor.top),
                        QPoint(info.rcMonitor.right - 1, info.rcMonitor.bottom - 1));
        on = !IsIconic(front)
            && isFullScreen(window, mon, QString::fromWCharArray(cls), int(state), maximisedWithCaption);
    }
    if (on != m_active) {
        m_active = on;
        emit activeChanged();
    }
}
