// Small helpers shared by the Windows backends.
#pragma once
#include <QMetaObject>
#include <QObject>
#include <QPointer>
#include <QString>
#include <windows.h>

// Runs `f` on the GUI thread, later, if `target` still exists. WinRT and COM callbacks arrive on
// worker threads; Qt objects may only be touched on the GUI thread.
template <typename F>
inline void onGuiThread(QObject *target, F &&f)
{
    QPointer<QObject> guard(target);
    QMetaObject::invokeMethod(target, [guard, f = std::forward<F>(f)]() mutable {
        if (guard) {
            f();
        }
    }, Qt::QueuedConnection);
}

inline QString fromWide(const wchar_t *text)
{
    return text ? QString::fromWCharArray(text) : QString();
}
