#include "Power.h"
#include "PowerState.h"
#include <QCoreApplication>
#include <windows.h>

Power::Power(QObject *parent)
    : QObject(parent)
{
    const QString fakeArg = qApp->property("fakePower").toString();   // "35,0"
    if (!fakeArg.isEmpty()) {
        const QStringList parts = fakeArg.split(QLatin1Char(','));
        fake(parts.value(0).toInt(), parts.value(1) == QLatin1String("1"));
    }
    connect(&m_timer, &QTimer::timeout, this, &Power::read);
    m_timer.start(2000);
    read();
}

void Power::fake(int percent, bool plugged)
{
    m_faked = true;
    m_percent = percent;
    m_plugged = plugged;
    m_state = plugged ? (percent >= 100 ? QStringLiteral("FullyCharged") : QStringLiteral("Charging"))
                      : QStringLiteral("Discharging");
    emit changed();
}

void Power::read()
{
    if (m_faked) {
        return;
    }
    SYSTEM_POWER_STATUS status = {};
    if (!GetSystemPowerStatus(&status)) {
        return;
    }
    const int percent = batteryPercentFrom(status.BatteryFlag, status.BatteryLifePercent);
    const QVariant plugged = status.ACLineStatus == 255 ? QVariant() : QVariant(status.ACLineStatus == 1);
    const QString state = batteryStateFrom(status.ACLineStatus, status.BatteryFlag, status.BatteryLifePercent);
    if (percent != m_percent || plugged != m_plugged || state != m_state) {
        m_percent = percent;
        m_plugged = plugged;
        m_state = state;
        emit changed();
    }
}
