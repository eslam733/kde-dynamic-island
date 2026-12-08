// WinRT headers first: Qt's keywords (signals, slots, emit) must not reach them.
#include <winrt/Windows.Devices.Radios.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>

#include "Network.h"
#include "WinUtil.h"
#include <netlistmgr.h>
#include <thread>
#include <wlanapi.h>

using namespace winrt::Windows::Devices::Radios;

Network::Network(QObject *parent)
    : QObject(parent)
{
    DWORD version = 0;
    HANDLE handle = nullptr;
    if (WlanOpenHandle(2, nullptr, &version, &handle) == ERROR_SUCCESS) {
        m_wlan = handle;
    }
    connect(&m_timer, &QTimer::timeout, this, &Network::poll);
    m_timer.start(3000);
    poll();
}

Network::~Network()
{
    if (m_wlan) {
        WlanCloseHandle(m_wlan, nullptr);
    }
}

void Network::poll()
{
    // Internet: the Network List Manager knows whether any connection reaches the internet.
    bool connected = false;
    INetworkListManager *nlm = nullptr;
    if (SUCCEEDED(CoCreateInstance(CLSID_NetworkListManager, nullptr, CLSCTX_ALL, IID_INetworkListManager,
                                   reinterpret_cast<void **>(&nlm))) && nlm) {
        NLM_CONNECTIVITY connectivity = NLM_CONNECTIVITY_DISCONNECTED;
        if (SUCCEEDED(nlm->GetConnectivity(&connectivity))) {
            connected = connectivity & (NLM_CONNECTIVITY_IPV4_INTERNET | NLM_CONNECTIVITY_IPV6_INTERNET
                                        | NLM_CONNECTIVITY_IPV4_LOCALNETWORK | NLM_CONNECTIVITY_IPV6_LOCALNETWORK);
        }
        nlm->Release();
    }

    // Wi-Fi: the first adapter's radio and the network it is on.
    QString ssid;
    bool available = false;
    bool radioOn = false;
    WLAN_INTERFACE_INFO_LIST *list = nullptr;
    if (m_wlan && WlanEnumInterfaces(m_wlan, nullptr, &list) == ERROR_SUCCESS && list) {
        available = list->dwNumberOfItems > 0;
        for (DWORD i = 0; i < list->dwNumberOfItems; ++i) {
            const WLAN_INTERFACE_INFO &info = list->InterfaceInfo[i];
            DWORD size = 0;
            WLAN_RADIO_STATE *radio = nullptr;
            if (WlanQueryInterface(m_wlan, &info.InterfaceGuid, wlan_intf_opcode_radio_state, nullptr, &size,
                                   reinterpret_cast<void **>(&radio), nullptr) == ERROR_SUCCESS && radio) {
                for (DWORD r = 0; r < radio->dwNumberOfPhys; ++r) {
                    if (radio->PhyRadioState[r].dot11SoftwareRadioState == dot11_radio_state_on
                        && radio->PhyRadioState[r].dot11HardwareRadioState == dot11_radio_state_on) {
                        radioOn = true;
                    }
                }
                WlanFreeMemory(radio);
            }
            if (info.isState == wlan_interface_state_connected && ssid.isEmpty()) {
                WLAN_CONNECTION_ATTRIBUTES *attributes = nullptr;
                if (WlanQueryInterface(m_wlan, &info.InterfaceGuid, wlan_intf_opcode_current_connection, nullptr,
                                       &size, reinterpret_cast<void **>(&attributes), nullptr) == ERROR_SUCCESS
                    && attributes) {
                    const DOT11_SSID &s = attributes->wlanAssociationAttributes.dot11Ssid;
                    ssid = QString::fromUtf8(reinterpret_cast<const char *>(s.ucSSID), int(s.uSSIDLength));
                    WlanFreeMemory(attributes);
                }
            }
        }
        WlanFreeMemory(list);
    }

    const QString status = connected ? QStringLiteral("Connected") : QStringLiteral("Disconnected");
    const QString name = !connected ? QString() : !ssid.isEmpty() ? ssid : QStringLiteral("Ethernet");
    if (status != m_status || name != m_name) {
        m_status = status;
        m_name = name;
        emit networkChanged();
        emit networkTouched();
    }
    if (available != m_wifiAvailable || radioOn != m_wifiOn) {
        m_wifiAvailable = available;
        m_wifiOn = radioOn;
        emit wifiChanged();
    }
}

void Network::setWifi(bool on)
{
    // Radios are asynchronous WinRT calls; run them off the GUI thread.
    std::thread([on]() {
        try {
            winrt::init_apartment(winrt::apartment_type::multi_threaded);
            if (Radio::RequestAccessAsync().get() != RadioAccessStatus::Allowed) {
                return;
            }
            for (const Radio &radio : Radio::GetRadiosAsync().get()) {
                if (radio.Kind() == RadioKind::WiFi) {
                    radio.SetStateAsync(on ? RadioState::On : RadioState::Off).get();
                }
            }
        } catch (...) {
        }
    }).detach();
    QTimer::singleShot(1500, this, &Network::poll);
}
