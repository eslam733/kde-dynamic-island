#include <winrt/Windows.Devices.Bluetooth.h>
#include <winrt/Windows.Devices.Enumeration.h>
#include <winrt/Windows.Devices.Radios.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>

#include "Bluetooth.h"
#include "WinUtil.h"
#include <QTimer>
#include <thread>

using namespace winrt;
using namespace winrt::Windows::Devices::Bluetooth;
using namespace winrt::Windows::Devices::Enumeration;
using namespace winrt::Windows::Devices::Radios;

namespace {
// The "is connected" property of Bluetooth device entries.
const hstring connectedKey = L"System.Devices.Aep.IsConnected";
}

struct Bluetooth::Watchers {
    DeviceWatcher classic{nullptr};
    DeviceWatcher le{nullptr};
    int completed = 0;
};

Bluetooth::Bluetooth(QObject *parent)
    : QObject(parent)
    , m_watchers(std::make_unique<Watchers>())
{
    QPointer<Bluetooth> self(this);
    auto start = [self](const hstring &selector, DeviceWatcher &slot) {
        try {
            DeviceWatcher watcher = DeviceInformation::CreateWatcher(
                selector, single_threaded_vector<hstring>({connectedKey}), DeviceInformationKind::AssociationEndpoint);
            auto report = [self](const hstring &id, const hstring &name,
                                 const Windows::Foundation::Collections::IMapView<hstring, Windows::Foundation::IInspectable> &props) {
                bool connected = false;
                if (props && props.HasKey(connectedKey)) {
                    auto value = props.Lookup(connectedKey).try_as<Windows::Foundation::IReference<bool>>();
                    connected = value && value.Value();
                }
                const QString qid = QString::fromWCharArray(id.c_str());
                const QString qname = QString::fromWCharArray(name.c_str());
                const QString lower = qname.toLower();
                const bool audio = lower.contains(QLatin1String("bud")) || lower.contains(QLatin1String("head"))
                    || lower.contains(QLatin1String("pod")) || lower.contains(QLatin1String("speaker"));
                if (self) {
                    onGuiThread(self.data(), [self, qid, qname, connected, audio]() {
                        self->deviceSeen(qid, qname, connected, audio);
                    });
                }
            };
            watcher.Added([report](DeviceWatcher const &, DeviceInformation const &info) {
                report(info.Id(), info.Name(), info.Properties());
            });
            watcher.Updated([report](DeviceWatcher const &, DeviceInformationUpdate const &update) {
                report(update.Id(), hstring(), update.Properties());
            });
            watcher.EnumerationCompleted([self](DeviceWatcher const &, Windows::Foundation::IInspectable const &) {
                if (self) {
                    onGuiThread(self.data(), [self]() { self->enumerated(); });
                }
            });
            watcher.Start();
            slot = watcher;
        } catch (...) {
        }
    };
    start(BluetoothDevice::GetDeviceSelectorFromPairingState(true), m_watchers->classic);
    start(BluetoothLEDevice::GetDeviceSelectorFromPairingState(true), m_watchers->le);
    // Without any watcher there is nothing to wait for.
    QTimer::singleShot(5000, this, [this]() { m_seeded = true; });
    readRadio();
}

Bluetooth::~Bluetooth()
{
    for (DeviceWatcher *w : {&m_watchers->classic, &m_watchers->le}) {
        try {
            if (*w) {
                w->Stop();
            }
        } catch (...) {
        }
    }
}

void Bluetooth::enumerated()
{
    if (++m_watchers->completed >= 2) {
        m_seeded = true;
    }
}

void Bluetooth::deviceSeen(const QString &id, const QString &name, bool connected, bool audio)
{
    if (!name.isEmpty()) {
        m_names.insert(id, name);
    }
    const bool known = m_connected.contains(id);
    const bool was = m_connected.value(id, false);
    m_connected.insert(id, connected);
    if (m_seeded && known && was != connected) {
        const QString icon = audio ? QStringLiteral("audio-headphones") : QStringLiteral("preferences-system-bluetooth");
        emit bluetoothChanged(m_names.value(id, name), icon, connected, -1);
    }
}

void Bluetooth::radioRead(bool available, bool on)
{
    if (available != m_available || on != m_on) {
        m_available = available;
        m_on = on;
        emit radioChanged();
    }
}

void Bluetooth::readRadio()
{
    QPointer<Bluetooth> self(this);
    std::thread([self]() {
        bool available = false, on = false;
        try {
            winrt::init_apartment(winrt::apartment_type::multi_threaded);
            for (const Radio &radio : Radio::GetRadiosAsync().get()) {
                if (radio.Kind() == RadioKind::Bluetooth) {
                    available = true;
                    on = on || radio.State() == RadioState::On;
                }
            }
        } catch (...) {
        }
        if (self) {
            onGuiThread(self.data(), [self, available, on]() { self->radioRead(available, on); });
        }
    }).detach();
}

void Bluetooth::setBluetooth(bool on)
{
    QPointer<Bluetooth> self(this);
    std::thread([self, on]() {
        try {
            winrt::init_apartment(winrt::apartment_type::multi_threaded);
            if (Radio::RequestAccessAsync().get() == RadioAccessStatus::Allowed) {
                for (const Radio &radio : Radio::GetRadiosAsync().get()) {
                    if (radio.Kind() == RadioKind::Bluetooth) {
                        radio.SetStateAsync(on ? RadioState::On : RadioState::Off).get();
                    }
                }
            }
        } catch (...) {
        }
        if (self) {
            onGuiThread(self.data(), [self]() { self->readRadio(); });
        }
    }).detach();
}
