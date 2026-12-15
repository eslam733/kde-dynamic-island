// Whether the window in front makes a screen "full screen" (a film, a game, a slideshow).
// Pure, unit-tested; FullScreen.cpp feeds it from Win32.
#pragma once
#include <QRect>
#include <QString>

// SHQueryUserNotificationState results that mean full screen.
enum { QunsRunningD3DFullScreen = 3, QunsPresentationMode = 4 };

// window / monitor: the foreground window's and its monitor's rectangles in physical pixels.
// windowClass: its class name. notificationState: SHQueryUserNotificationState().
// The desktop and the taskbar never count; a maximised window that leaves the taskbar visible
// doesn't cover the monitor, so it doesn't count either. maximisedWithCaption: a maximised window
// with a title bar (it covers a monitor that has no taskbar) is an app, not a film.
bool isFullScreen(const QRect &window, const QRect &monitor, const QString &windowClass,
                  int notificationState, bool maximisedWithCaption = false);
