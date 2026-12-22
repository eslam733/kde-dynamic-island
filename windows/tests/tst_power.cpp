#include "PowerState.h"
#include <QTest>

class TestPower : public QObject
{
    Q_OBJECT
private slots:
    void chargingFlag() { QCOMPARE(batteryStateFrom(1, 8, 50), QStringLiteral("Charging")); }
    void fullOnAc() { QCOMPARE(batteryStateFrom(1, 0, 100), QStringLiteral("FullyCharged")); }
    void onBattery() { QCOMPARE(batteryStateFrom(0, 0, 40), QStringLiteral("Discharging")); }
    void noBattery()
    {
        QCOMPARE(batteryStateFrom(1, 128, 255), QStringLiteral("NoCharge"));
        QCOMPARE(batteryPercentFrom(128, 255), -1);
        QCOMPARE(batteryPercentFrom(0, 73), 73);
    }
};

QTEST_GUILESS_MAIN(TestPower)
#include "tst_power.moc"
