#include "Autostart.h"
#include <QCoreApplication>
#include <QDir>
#include <QSettings>

namespace {
const QString runPath = QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run");
}

bool Autostart::isEnabled()
{
    QSettings key(runPath, QSettings::NativeFormat);
    return key.contains(QStringLiteral("DynamicIsland"));
}

void Autostart::apply(bool on)
{
    QSettings key(runPath, QSettings::NativeFormat);
    if (on) {
        key.setValue(QStringLiteral("DynamicIsland"),
                     QLatin1Char('"') + QDir::toNativeSeparators(QCoreApplication::applicationFilePath()) + QLatin1Char('"'));
    } else {
        key.remove(QStringLiteral("DynamicIsland"));
    }
}

void Autostart::setEnabled(bool on)
{
    if (on != isEnabled()) {
        apply(on);
        emit enabledChanged();
    }
}
