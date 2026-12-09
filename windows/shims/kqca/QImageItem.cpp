#include "QImageItem.h"
#include <QPainter>

QImageItem::QImageItem(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
}

void QImageItem::setImage(const QImage &image)
{
    m_image = image;
    update();
    emit imageChanged();
}

void QImageItem::setFillMode(FillMode mode)
{
    if (mode != m_fillMode) {
        m_fillMode = mode;
        update();
        emit fillModeChanged();
    }
}

void QImageItem::paint(QPainter *painter)
{
    if (m_image.isNull()) {
        return;
    }
    painter->setRenderHint(QPainter::SmoothPixmapTransform);
    const QRectF target = boundingRect();
    if (m_fillMode == Stretch) {
        painter->drawImage(target, m_image);
        return;
    }
    QSizeF size = m_image.size();
    size.scale(target.size(), m_fillMode == PreserveAspectCrop ? Qt::KeepAspectRatioByExpanding : Qt::KeepAspectRatio);
    const QRectF placed(target.center().x() - size.width() / 2, target.center().y() - size.height() / 2,
                        size.width(), size.height());
    painter->save();
    painter->setClipRect(target);
    painter->drawImage(placed, m_image);
    painter->restore();
}
