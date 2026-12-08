// Idle time, the lock screen, the keyboard layout and Caps Lock.
#pragma once
#include <QObject>
#include <QTimer>
#include <QtQml/qqml.h>

class SystemInfo : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString keyboardLayout READ keyboardLayout NOTIFY keyboardChanged)
    Q_PROPERTY(int keyboardLayoutCount READ keyboardLayoutCount NOTIFY keyboardChanged)
    Q_PROPERTY(bool capsLock READ capsLock NOTIFY keyboardChanged)
public:
    explicit SystemInfo(QObject *parent = nullptr);
    // Milliseconds since the last key press or mouse move.
    Q_INVOKABLE double idleMs() const;
    // Whether the session is locked.
    Q_INVOKABLE bool locked() const;
    // Lets a process we start (the Claude helper) bring a window to the front.
    Q_INVOKABLE void allowForeground() const;
    QString keyboardLayout() const { return m_layout; }
    int keyboardLayoutCount() const { return m_layoutCount; }
    bool capsLock() const { return m_caps; }
signals:
    void keyboardChanged();
private:
    void poll();
    QTimer m_timer;
    QString m_layout;
    int m_layoutCount = 0;
    bool m_caps = false;
};
