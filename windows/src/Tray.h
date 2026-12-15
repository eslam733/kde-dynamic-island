// The tray icon: Settings, hide for an hour, Quit.
#pragma once
#include <QObject>
#include <QtQml/qqml.h>

class QSystemTrayIcon;
class QMenu;

class Tray : public QObject
{
    Q_OBJECT
public:
    explicit Tray(const QString &iconPath, QObject *parent = nullptr);
    ~Tray() override;
signals:
    void settingsRequested();
    void hideRequested();
    void toggleRequested();
private:
    QSystemTrayIcon *m_icon;
    QMenu *m_menu;
};
