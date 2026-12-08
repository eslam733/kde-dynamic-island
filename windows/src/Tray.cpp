#include "Tray.h"
#include <QApplication>
#include <QIcon>
#include <QMenu>
#include <QSystemTrayIcon>

Tray::Tray(const QString &iconPath, QObject *parent)
    : QObject(parent)
    , m_icon(new QSystemTrayIcon(QIcon(iconPath)))
    , m_menu(new QMenu)
{
    m_menu->addAction(QObject::tr("Open the island"), this, &Tray::toggleRequested);
    m_menu->addAction(QObject::tr("Settings…"), this, &Tray::settingsRequested);
    m_menu->addAction(QObject::tr("Hide for an hour"), this, &Tray::hideRequested);
    m_menu->addSeparator();
    m_menu->addAction(QObject::tr("Quit Dynamic Island"), qApp, &QApplication::quit);
    m_icon->setToolTip(QStringLiteral("Dynamic Island"));
    m_icon->setContextMenu(m_menu);
    connect(m_icon, &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason reason) {
        if (reason == QSystemTrayIcon::Trigger) {
            emit toggleRequested();
        }
    });
    m_icon->show();
}

Tray::~Tray()
{
    m_icon->hide();
    delete m_icon;
    delete m_menu;
}
