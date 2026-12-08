#include "FullScreen.h"
#include "FullScreenRule.h"
#include <QGuiApplication>
#include <QScreen>
#include <windows.h>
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
    QScreen *screen = QGuiApplication::screenAt(m_screenRect.center());
    if (!screen) {
        return;
    }
    const HMONITOR monitor = MonitorFromWindow(front, MONITOR_DEFAULTTONULL);
    MONITORINFOEXW info = {};
    info.cbSize = sizeof(info);
    bool on = false;
    if (monitor && GetMonitorInfoW(monitor, &info) && QString::fromWCharArray(info.szDevice) == screen->name()) {
        RECT r = {};
        GetWindowRect(front, &r);
        wchar_t cls[128] = {};
        GetClassNameW(front, cls, 128);
        QUERY_USER_NOTIFICATION_STATE state = QUNS_ACCEPTS_NOTIFICATIONS;
        SHQueryUserNotificationState(&state);
        const QRect window(QPoint(r.left, r.top), QPoint(r.right - 1, r.bottom - 1));
        const QRect mon(QPoint(info.rcMonitor.left, info.rcMonitor.top),
                        QPoint(info.rcMonitor.right - 1, info.rcMonitor.bottom - 1));
        on = !IsIconic(front) && isFullScreen(window, mon, QString::fromWCharArray(cls), int(state));
    }
    if (on != m_active) {
        m_active = on;
        emit activeChanged();
    }
}
