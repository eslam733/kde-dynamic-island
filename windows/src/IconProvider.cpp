#include "IconProvider.h"
#include <QFile>
#include <QPainter>
#include <QSvgRenderer>
#include <QUrl>
#include <QUrlQuery>

IconProvider::IconProvider(const QString &dir)
    : QQuickImageProvider(QQuickImageProvider::Image)
    , m_dir(dir)
{
}

QImage IconProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize)
{
    const int q = id.indexOf(QLatin1Char('?'));
    const QString name = QUrl::fromPercentEncoding((q < 0 ? id : id.left(q)).toUtf8());
    const QColor color(q < 0 ? QString() : QUrlQuery(id.mid(q + 1)).queryItemValue(QStringLiteral("color"),
                                                                                    QUrl::FullyDecoded));
    QString path = m_dir + QLatin1Char('/') + name + QStringLiteral(".svg");
    if (!QFile::exists(path)) {
        qWarning("Dynamic Island: no bundled icon named \"%s\"", qPrintable(name));
        path = m_dir + QStringLiteral("/application-x-executable.svg");
    }
    const QSize target(requestedSize.width() > 0 ? requestedSize.width() : 44,
                       requestedSize.height() > 0 ? requestedSize.height() : 44);
    QImage image(target, QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    QSvgRenderer renderer(path);
    if (renderer.isValid()) {
        QPainter painter(&image);
        QSizeF drawn = renderer.defaultSize();
        drawn.scale(target, Qt::KeepAspectRatio);
        renderer.render(&painter, QRectF(QPointF((target.width() - drawn.width()) / 2,
                                                 (target.height() - drawn.height()) / 2), drawn));
        if (color.isValid()) {
            painter.setCompositionMode(QPainter::CompositionMode_SourceIn);
            painter.fillRect(image.rect(), color);
        }
    }
    if (size) {
        *size = target;
    }
    return image;
}
