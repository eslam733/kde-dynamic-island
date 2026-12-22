// Whether a film, game or slideshow is full screen on one screen (see FullScreenRule.h).
#pragma once
#include <QObject>
#include <QRect>
#include <QPointer>
#include <QTimer>
#include <QWindow>
#include <QtQml/qqml.h>

class FullScreen : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QRect screenRect READ screenRect WRITE setScreenRect NOTIFY screenRectChanged)
    // The island's own window on that screen: its monitor is the one watched.
    Q_PROPERTY(QWindow *window READ window WRITE setWindow NOTIFY windowChanged)
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
public:
    explicit FullScreen(QObject *parent = nullptr);
    QRect screenRect() const { return m_screenRect; }
    void setScreenRect(const QRect &rect);
    QWindow *window() const { return m_window; }
    void setWindow(QWindow *window);
    bool active() const { return m_active; }
signals:
    void screenRectChanged();
    void windowChanged();
    void activeChanged();
private:
    void check();
    QTimer m_timer;
    QRect m_screenRect;
    QPointer<QWindow> m_window;
    bool m_active = false;
};
