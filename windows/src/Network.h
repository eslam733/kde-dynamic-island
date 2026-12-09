// Internet on/off and the Wi-Fi network's name (WLAN API + Network List Manager, checked every
// 3 seconds), and turning Wi-Fi on/off (Windows.Devices.Radios).
#pragma once
#include <QObject>
#include <QTimer>
#include <QtQml/qqml.h>

class Network : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString networkStatus READ networkStatus NOTIFY networkChanged)
    Q_PROPERTY(QString activeConnections READ activeConnections NOTIFY networkChanged)
    Q_PROPERTY(bool wifiAvailable READ wifiAvailable NOTIFY wifiChanged)
    Q_PROPERTY(bool wifiOn READ wifiOn NOTIFY wifiChanged)
public:
    explicit Network(QObject *parent = nullptr);
    ~Network() override;
    QString networkStatus() const { return m_status; }
    QString activeConnections() const { return m_name; }
    bool wifiAvailable() const { return m_wifiAvailable; }
    bool wifiOn() const { return m_wifiOn; }
    Q_INVOKABLE void setWifi(bool on);
signals:
    void networkChanged();
    void networkTouched();
    void wifiChanged();
private:
    void poll();
    QTimer m_timer;
    void *m_wlan = nullptr;
    QString m_status = QStringLiteral("Disconnected");
    QString m_name;
    bool m_wifiAvailable = false;
    bool m_wifiOn = false;
};
