#include "FullScreenRule.h"
#include <QStringList>

bool isFullScreen(const QRect &window, const QRect &monitor, const QString &windowClass,
                  int notificationState, bool maximisedWithCaption)
{
    static const QStringList shell = {QStringLiteral("Progman"), QStringLiteral("WorkerW"),
                                      QStringLiteral("Shell_TrayWnd"), QStringLiteral("Shell_SecondaryTrayWnd")};
    if (shell.contains(windowClass) || monitor.isEmpty()) {
        return false;
    }
    // The window must be on this monitor (its centre inside it).
    if (!monitor.contains(window.center())) {
        return false;
    }
    if (notificationState == QunsRunningD3DFullScreen || notificationState == QunsPresentationMode) {
        return true;
    }
    return !maximisedWithCaption && window.contains(monitor);
}
