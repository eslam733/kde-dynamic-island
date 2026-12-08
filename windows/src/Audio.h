// Volume, mute and the live sound level of the default speakers (Core Audio), the microphone's
// mute, and which app is using the microphone (Windows' privacy records).
#pragma once
#include <QObject>
#include <QTimer>
#include <QtQml/qqml.h>

struct IMMDeviceEnumerator;
struct IAudioEndpointVolume;
struct IAudioMeterInformation;
class VolumeCallback;
class DeviceCallback;

class Audio : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(int volumePercent READ volumePercent NOTIFY volumeChanged)
    Q_PROPERTY(bool muted READ muted NOTIFY volumeChanged)
    Q_PROPERTY(bool metering READ metering WRITE setMetering NOTIFY meteringChanged)
    Q_PROPERTY(double audioLevel READ audioLevel NOTIFY audioLevelChanged)
    Q_PROPERTY(bool micAvailable READ micAvailable NOTIFY micChanged)
    Q_PROPERTY(bool micMuted READ micMuted NOTIFY micChanged)
    Q_PROPERTY(bool micActive READ micActive NOTIFY micChanged)
    Q_PROPERTY(QString micClient READ micClient NOTIFY micChanged)
public:
    explicit Audio(QObject *parent = nullptr);
    ~Audio() override;
    int volumePercent() const { return m_volume; }
    bool muted() const { return m_muted; }
    bool metering() const { return m_meterTimer.isActive(); }
    void setMetering(bool on);
    double audioLevel() const { return m_level; }
    bool micAvailable() const { return m_micVolume != nullptr; }
    bool micMuted() const { return m_micMuted; }
    bool micActive() const { return !m_micClient.isEmpty(); }
    QString micClient() const { return m_micClient; }
    Q_INVOKABLE void setVolumePercent(int percent);
    Q_INVOKABLE void toggleMicMute();
    // Called from Core Audio's threads through queued calls.
    Q_INVOKABLE void readVolume();
    Q_INVOKABLE void rebind();
signals:
    void volumeChanged();
    void volumeTouched();
    void meteringChanged();
    void audioLevelChanged();
    void micChanged();
private:
    void release();
    void readMic();
    void pollConsent();
    IMMDeviceEnumerator *m_enumerator = nullptr;
    IAudioEndpointVolume *m_volumeControl = nullptr;
    IAudioEndpointVolume *m_micVolume = nullptr;
    IAudioMeterInformation *m_meter = nullptr;
    VolumeCallback *m_volumeCallback = nullptr;
    DeviceCallback *m_deviceCallback = nullptr;
    QTimer m_meterTimer;
    QTimer m_consentTimer;
    int m_volume = 0;
    bool m_muted = false;
    double m_level = -1;
    bool m_micMuted = false;
    QString m_micClient;
};
