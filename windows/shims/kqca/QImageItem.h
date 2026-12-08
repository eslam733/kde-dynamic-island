// KQuickControlsAddons.QImageItem: draws a QImage (a notification's picture).
#pragma once
#include <QImage>
#include <QQuickPaintedItem>
#include <QtQml/qqml.h>

class QImageItem : public QQuickPaintedItem
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QImage image READ image WRITE setImage NOTIFY imageChanged)
    Q_PROPERTY(FillMode fillMode READ fillMode WRITE setFillMode NOTIFY fillModeChanged)
    Q_PROPERTY(bool null READ isNull NOTIFY imageChanged)
public:
    enum FillMode { Stretch, PreserveAspectFit, PreserveAspectCrop, Tile, TileVertically, TileHorizontally, Pad };
    Q_ENUM(FillMode)
    explicit QImageItem(QQuickItem *parent = nullptr);
    QImage image() const { return m_image; }
    void setImage(const QImage &image);
    FillMode fillMode() const { return m_fillMode; }
    void setFillMode(FillMode mode);
    bool isNull() const { return m_image.isNull(); }
    void paint(QPainter *painter) override;
signals:
    void imageChanged();
    void fillModeChanged();
private:
    QImage m_image;
    FillMode m_fillMode = Stretch;
};
