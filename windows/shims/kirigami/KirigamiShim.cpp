#include "KirigamiShim.h"
#include <QGuiApplication>

QFont ThemeAttached::defaultFont() const
{
    return QGuiApplication::font();
}

QFont ThemeAttached::smallFont() const
{
    QFont font = QGuiApplication::font();
    if (font.pointSizeF() > 0) {
        font.setPointSizeF(font.pointSizeF() * 0.85);
    } else {
        font.setPixelSize(qMax(9, int(font.pixelSize() * 0.85)));
    }
    return font;
}
