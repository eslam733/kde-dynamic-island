// Bluetooth devices connecting and disconnecting (a DeviceWatcher over connected devices), and the
// Bluetooth radio (Windows.Devices.Radios).
#pragma once
#include <QHash>
#include <QObject>
#include <QtQml/qqml.h>
#include <memory>

class Bluetooth : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool bluetoothAvailable READ available NOTIFY radioChanged)
    Q_PROPERTY(bool bluetoothOn READ on NOTIFY radioChanged)
public:
    explicit Bluetooth(QObject *parent = nullptr);
    ~Bluetooth() override;
    bool available() const { return m_available; }
    bool on() const { return m_on; }
    Q_INVOKABLE void setBluetooth(bool on);
    // From the watcher (GUI thread).
    void deviceSeen(const QString &id, const QString &name, bool connected, bool audio);
    void enumerated();
    void radioRead(bool available, bool on);
signals:
    void bluetoothChanged(const QString &name, const QString &icon, bool connected, int batteryPercent);
    void radioChanged();
private:
    void readRadio();
    struct Watchers;
    std::unique_ptr<Watchers> m_watchers;
    QHash<QString, bool> m_connected;
    QHash<QString, QString> m_names;
    bool m_seeded = false;
    bool m_available = false;
    bool m_on = false;
};
