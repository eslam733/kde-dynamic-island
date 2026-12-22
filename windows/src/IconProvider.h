// image://icon/<name>[?color=#rrggbb]: a bundled Breeze icon by freedesktop name, drawn at the
// requested size, optionally in one colour (Kirigami's isMask).
#pragma once
#include <QQuickImageProvider>

class IconProvider : public QQuickImageProvider
{
public:
    explicit IconProvider(const QString &dir);
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;
private:
    QString m_dir;
};
