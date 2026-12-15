#include "HotKey.h"
#include <QCoreApplication>
#include <windows.h>

namespace {
int nextId = 0x4449;   // "DI"
}

HotKey::HotKey(QObject *parent)
    : QObject(parent)
    , m_id(nextId++)
{
    QCoreApplication::instance()->installNativeEventFilter(this);
}

HotKey::~HotKey()
{
    unregister();
    QCoreApplication::instance()->removeNativeEventFilter(this);
}

void HotKey::unregister()
{
    if (m_registered) {
        UnregisterHotKey(nullptr, m_id);
        m_registered = false;
    }
}

void HotKey::setSequence(const QString &sequence)
{
    if (sequence == m_sequence) {
        return;
    }
    unregister();
    m_sequence = sequence;
    UINT modifiers = MOD_NOREPEAT;
    UINT key = 0;
    for (const QString &part : sequence.split(QLatin1Char('+'), Qt::SkipEmptyParts)) {
        const QString p = part.trimmed().toLower();
        if (p == QLatin1String("win") || p == QLatin1String("meta")) modifiers |= MOD_WIN;
        else if (p == QLatin1String("alt")) modifiers |= MOD_ALT;
        else if (p == QLatin1String("ctrl")) modifiers |= MOD_CONTROL;
        else if (p == QLatin1String("shift")) modifiers |= MOD_SHIFT;
        else if (p == QLatin1String("space")) key = VK_SPACE;
        else if (p.size() == 1) key = p.toUpper().at(0).unicode();
    }
    if (key) {
        m_registered = RegisterHotKey(nullptr, m_id, modifiers, key);
    }
    emit sequenceChanged();
}

bool HotKey::nativeEventFilter(const QByteArray &eventType, void *message, qintptr *)
{
    if (eventType != "windows_generic_MSG") {
        return false;
    }
    const MSG *msg = static_cast<MSG *>(message);
    if (msg->message == WM_HOTKEY && int(msg->wParam) == m_id) {
        emit activated();
        return true;
    }
    return false;
}
