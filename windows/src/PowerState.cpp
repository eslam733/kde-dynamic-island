#include "PowerState.h"

int batteryPercentFrom(int flag, int percent)
{
    if (flag == 128 || flag == 255 || percent < 0 || percent > 100) {
        return -1;
    }
    return percent;
}

QString batteryStateFrom(int acLine, int flag, int percent)
{
    const int level = batteryPercentFrom(flag, percent);
    if (level < 0) {
        return QStringLiteral("NoCharge");
    }
    if (flag & 8) {
        return QStringLiteral("Charging");
    }
    if (acLine == 1) {
        return level >= 100 ? QStringLiteral("FullyCharged") : QStringLiteral("NoCharge");
    }
    if (acLine == 0) {
        return QStringLiteral("Discharging");
    }
    return QStringLiteral("NoCharge");
}
