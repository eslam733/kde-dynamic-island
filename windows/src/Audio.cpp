#include "Audio.h"
#include "ConsentStore.h"
#include "WinUtil.h"
#include <cmath>
#include <endpointvolume.h>
#include <mmdeviceapi.h>
#include <windows.h>

// ------------------------------------------------------------------ COM callbacks

class VolumeCallback : public IAudioEndpointVolumeCallback
{
public:
    explicit VolumeCallback(Audio *owner) : m_owner(owner) {}
    ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&m_ref); }
    ULONG STDMETHODCALLTYPE Release() override
    {
        const ULONG ref = InterlockedDecrement(&m_ref);
        if (!ref) delete this;
        return ref;
    }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void **out) override
    {
        if (iid == __uuidof(IUnknown) || iid == __uuidof(IAudioEndpointVolumeCallback)) {
            AddRef();
            *out = static_cast<IAudioEndpointVolumeCallback *>(this);
            return S_OK;
        }
        *out = nullptr;
        return E_NOINTERFACE;
    }
    HRESULT STDMETHODCALLTYPE OnNotify(PAUDIO_VOLUME_NOTIFICATION_DATA) override
    {
        QMetaObject::invokeMethod(m_owner, "readVolume", Qt::QueuedConnection);
        return S_OK;
    }
private:
    Audio *m_owner;
    LONG m_ref = 1;
};

class DeviceCallback : public IMMNotificationClient
{
public:
    explicit DeviceCallback(Audio *owner) : m_owner(owner) {}
    ULONG STDMETHODCALLTYPE AddRef() override { return InterlockedIncrement(&m_ref); }
    ULONG STDMETHODCALLTYPE Release() override
    {
        const ULONG ref = InterlockedDecrement(&m_ref);
        if (!ref) delete this;
        return ref;
    }
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void **out) override
    {
        if (iid == __uuidof(IUnknown) || iid == __uuidof(IMMNotificationClient)) {
            AddRef();
            *out = static_cast<IMMNotificationClient *>(this);
            return S_OK;
        }
        *out = nullptr;
        return E_NOINTERFACE;
    }
    HRESULT STDMETHODCALLTYPE OnDefaultDeviceChanged(EDataFlow, ERole role, LPCWSTR) override
    {
        if (role == eConsole) {
            QMetaObject::invokeMethod(m_owner, "rebind", Qt::QueuedConnection);
        }
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnDeviceAdded(LPCWSTR) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE OnDeviceRemoved(LPCWSTR) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE OnDeviceStateChanged(LPCWSTR, DWORD) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE OnPropertyValueChanged(LPCWSTR, const PROPERTYKEY) override { return S_OK; }
private:
    Audio *m_owner;
    LONG m_ref = 1;
};

// ------------------------------------------------------------------ Audio

Audio::Audio(QObject *parent)
    : QObject(parent)
{
    CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, __uuidof(IMMDeviceEnumerator),
                     reinterpret_cast<void **>(&m_enumerator));
    if (m_enumerator) {
        m_deviceCallback = new DeviceCallback(this);
        m_enumerator->RegisterEndpointNotificationCallback(m_deviceCallback);
    }
    rebind();

    m_meterTimer.setInterval(50);
    connect(&m_meterTimer, &QTimer::timeout, this, [this]() {
        float peak = 0;
        if (m_meter && SUCCEEDED(m_meter->GetPeakValue(&peak))) {
            m_level = std::sqrt(double(peak));   // closer to how loud it sounds
            emit audioLevelChanged();
        }
    });
    connect(&m_consentTimer, &QTimer::timeout, this, &Audio::pollConsent);
    m_consentTimer.start(2000);
    pollConsent();
}

Audio::~Audio()
{
    release();
    if (m_enumerator) {
        if (m_deviceCallback) {
            m_enumerator->UnregisterEndpointNotificationCallback(m_deviceCallback);
            m_deviceCallback->Release();
        }
        m_enumerator->Release();
    }
}

void Audio::release()
{
    if (m_volumeControl) {
        if (m_volumeCallback) {
            m_volumeControl->UnregisterControlChangeNotify(m_volumeCallback);
        }
        m_volumeControl->Release();
        m_volumeControl = nullptr;
    }
    if (m_volumeCallback) {
        m_volumeCallback->Release();
        m_volumeCallback = nullptr;
    }
    if (m_micVolume) {
        m_micVolume->Release();
        m_micVolume = nullptr;
    }
    if (m_meter) {
        m_meter->Release();
        m_meter = nullptr;
    }
}

void Audio::rebind()
{
    release();
    if (!m_enumerator) {
        return;
    }
    IMMDevice *speakers = nullptr;
    if (SUCCEEDED(m_enumerator->GetDefaultAudioEndpoint(eRender, eConsole, &speakers)) && speakers) {
        speakers->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr,
                           reinterpret_cast<void **>(&m_volumeControl));
        speakers->Activate(__uuidof(IAudioMeterInformation), CLSCTX_ALL, nullptr,
                           reinterpret_cast<void **>(&m_meter));
        speakers->Release();
    }
    if (m_volumeControl) {
        m_volumeCallback = new VolumeCallback(this);
        m_volumeControl->RegisterControlChangeNotify(m_volumeCallback);
    }
    IMMDevice *mic = nullptr;
    if (SUCCEEDED(m_enumerator->GetDefaultAudioEndpoint(eCapture, eConsole, &mic)) && mic) {
        mic->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, nullptr, reinterpret_cast<void **>(&m_micVolume));
        mic->Release();
    }
    readVolume();
    readMic();
}

void Audio::readVolume()
{
    float level = 0;
    BOOL mute = FALSE;
    if (m_volumeControl) {
        m_volumeControl->GetMasterVolumeLevelScalar(&level);
        m_volumeControl->GetMute(&mute);
    }
    const int percent = int(std::lround(level * 100));
    const bool changed = percent != m_volume || bool(mute) != m_muted;
    m_volume = percent;
    m_muted = mute;
    if (changed) {
        emit volumeChanged();
        emit volumeTouched();
    }
    readMic();
}

void Audio::readMic()
{
    BOOL mute = FALSE;
    if (m_micVolume) {
        m_micVolume->GetMute(&mute);
    }
    if (bool(mute) != m_micMuted) {
        m_micMuted = mute;
        emit micChanged();
    }
}

void Audio::setVolumePercent(int percent)
{
    if (!m_volumeControl) {
        return;
    }
    m_volumeControl->SetMute(FALSE, nullptr);
    m_volumeControl->SetMasterVolumeLevelScalar(qBound(0, percent, 100) / 100.0f, nullptr);
}

void Audio::toggleMicMute()
{
    if (m_micVolume) {
        m_micVolume->SetMute(!m_micMuted, nullptr);
        readMic();
    }
}

void Audio::setMetering(bool on)
{
    if (on == metering()) {
        return;
    }
    if (on) {
        m_meterTimer.start();
    } else {
        m_meterTimer.stop();
        m_level = -1;
        emit audioLevelChanged();
    }
    emit meteringChanged();
}

namespace {
QList<ConsentEntry> readConsent(HKEY root, const std::wstring &path)
{
    QList<ConsentEntry> entries;
    HKEY key = nullptr;
    if (RegOpenKeyExW(root, path.c_str(), 0, KEY_READ, &key) != ERROR_SUCCESS) {
        return entries;
    }
    wchar_t name[512];
    for (DWORD i = 0;; ++i) {
        DWORD length = 512;
        if (RegEnumKeyExW(key, i, name, &length, nullptr, nullptr, nullptr, nullptr) != ERROR_SUCCESS) {
            break;
        }
        const std::wstring child(name, length);
        if (child == L"NonPackaged") {
            entries += readConsent(root, path + L"\\NonPackaged");
            continue;
        }
        ConsentEntry entry;
        entry.key = QString::fromStdWString(child);
        DWORD size = sizeof(quint64);
        RegGetValueW(key, child.c_str(), L"LastUsedTimeStart", RRF_RT_REG_QWORD, nullptr, &entry.lastUsedStart, &size);
        size = sizeof(quint64);
        RegGetValueW(key, child.c_str(), L"LastUsedTimeStop", RRF_RT_REG_QWORD, nullptr, &entry.lastUsedStop, &size);
        entries.append(entry);
    }
    RegCloseKey(key);
    return entries;
}
}

void Audio::pollConsent()
{
    const QString client = consentInUse(readConsent(HKEY_CURRENT_USER,
        L"Software\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\microphone"));
    if (client != m_micClient) {
        m_micClient = client;
        emit micChanged();
    }
}
