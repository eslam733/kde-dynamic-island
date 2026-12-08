// Whether a film, game or slideshow is full screen on one screen (see FullScreenRule.h).
#pragma once
#include <QObject>
#include <QRect>
#include <QTimer>
#include <QtQml/qqml.h>

class FullScreen : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QRect screenRect READ screenRect WRITE setScreenRect NOTIFY screenRectChanged)
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
public:
    explicit FullScreen(QObject *parent = nullptr);
    QRect screenRect() const { return m_screenRect; }
    void setScreenRect(const QRect &rect);
    bool active() const { return m_active; }
signals:
    void screenRectChanged();
    void activeChanged();
private:
    void check();
    QTimer m_timer;
    QRect m_screenRect;
    bool m_active = false;
};
