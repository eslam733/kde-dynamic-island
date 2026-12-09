// Battery and charger, from GetSystemPowerStatus (checked every 2 seconds; it costs nothing).
#pragma once
#include <QObject>
#include <QTimer>
#include <QVariant>
#include <QtQml/qqml.h>

class Power : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(int batteryPercent READ batteryPercent NOTIFY changed)
    Q_PROPERTY(QVariant pluggedIn READ pluggedIn NOTIFY changed)
    Q_PROPERTY(QString batteryState READ batteryState NOTIFY changed)
public:
    explicit Power(QObject *parent = nullptr);
    int batteryPercent() const { return m_percent; }
    QVariant pluggedIn() const { return m_plugged; }
    QString batteryState() const { return m_state; }
    // Test hook for machines without a battery (the VM): --fake-power 35,0
    Q_INVOKABLE void fake(int percent, bool plugged);
signals:
    void changed();
private:
    void read();
    QTimer m_timer;
    int m_percent = -1;
    QVariant m_plugged;
    QString m_state = QStringLiteral("NoCharge");
    bool m_faked = false;
};
