// Battery state words the shared Logic.qml expects, from SYSTEM_POWER_STATUS (pure, unit-tested).
#pragma once
#include <QString>

// acLine: 0 offline, 1 online, 255 unknown. flag: BatteryFlag (8 charging, 128 no battery,
// 255 unknown). percent: 0..100 or 255 unknown.
QString batteryStateFrom(int acLine, int flag, int percent);
// -1 when there is no battery or the level is unknown.
int batteryPercentFrom(int flag, int percent);
