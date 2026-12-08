/*
 * The quick toggles in the open island: Wi-Fi, Bluetooth, Night Light and the microphone.
 * Each one switches what GNOME's own quick settings switch, the same way. Emits 'changed'.
 */
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import 'gi://GnomeBluetooth?version=3.0';
import GnomeBluetooth from 'gi://GnomeBluetooth';
import NM from 'gi://NM';
import {EventEmitter} from 'resource:///org/gnome/shell/misc/signals.js';
import * as Volume from 'resource:///org/gnome/shell/ui/status/volume.js';

import {isCancelled} from '../util.js';

const RFKILL = 'org.gnome.SettingsDaemon.Rfkill';
const NIGHT_LIGHT_SCHEMA = 'org.gnome.settings-daemon.plugins.color';

Gio._promisify(Gio.DBusProxy, 'new');

export class QuickToggles extends EventEmitter {
    constructor() {
        super();
        this._cancellable = new Gio.Cancellable();
        const changed = () => this.emit('changed');

        // Wi-Fi (NetworkManager)
        this._nm = null;
        NM.Client.new_async(this._cancellable, (_o, result) => {
            try {
                this._nm = NM.Client.new_finish(result);
            } catch (e) {
                if (!isCancelled(e))
                    console.warn(`Dynamic Island: no Wi-Fi switch: ${e.message}`);
                return;
            }
            this._nm.connectObject('notify::wireless-enabled', changed, 'device-added', changed,
                'device-removed', changed, this);
            changed();
        });

        // Bluetooth: like GNOME's switch, the rfkill "airplane mode" for Bluetooth, and the adapter.
        this._bluetooth = new GnomeBluetooth.Client();
        this._bluetooth.connectObject('notify::default-adapter-state', changed,
            'notify::default-adapter-powered', changed, this);
        this._rfkill = null;
        Gio.DBusProxy.new(Gio.DBus.session, Gio.DBusProxyFlags.NONE, null, RFKILL,
            '/org/gnome/SettingsDaemon/Rfkill', RFKILL, this._cancellable)
            .then(proxy => (this._rfkill = proxy))
            .catch(e => {
                if (!isCancelled(e))
                    console.debug(`Dynamic Island: no Bluetooth airplane mode: ${e.message}`);
            });

        // Night Light
        this._monitors = global.backend.get_monitor_manager();
        this._monitors.connectObject('notify::night-light-supported', changed, this);
        const schema = Gio.SettingsSchemaSource.get_default().lookup(NIGHT_LIGHT_SCHEMA, true);
        this._nightLight = schema ? new Gio.Settings({schema_id: NIGHT_LIGHT_SCHEMA}) : null;
        this._nightLight?.connectObject('changed::night-light-enabled', changed, this);

        // Microphone (the default input)
        this._mixer = Volume.getMixerControl();
        this._source = null;
        this._mixer.connectObject('default-source-changed', () => this._watchSource(),
            'state-changed', () => this._watchSource(), this);
        this._watchSource();
    }

    destroy() {
        this._cancellable.cancel();
        for (const source of [this._nm, this._bluetooth, this._monitors, this._nightLight, this._mixer,
            this._source])
            source?.disconnectObject(this);
    }

    _watchSource() {
        const source = this._mixer.get_default_source();
        if (source !== this._source) {
            this._source?.disconnectObject(this);
            this._source = source;
            source?.connectObject('notify::is-muted', () => this.emit('changed'), this);
        }
        this.emit('changed');
    }

    // ------------------------------------------------------------ Wi-Fi
    get wifiAvailable() {
        return !!this._nm?.get_devices().some(d => d.get_device_type() === NM.DeviceType.WIFI);
    }

    get wifiOn() {
        return !!this._nm?.wireless_enabled;
    }

    toggleWifi() {
        if (this._nm)
            this._nm.wireless_enabled = !this._nm.wireless_enabled;
    }

    // ------------------------------------------------------------ Bluetooth
    get bluetoothAvailable() {
        return this._bluetooth.default_adapter_state !== GnomeBluetooth.AdapterState.ABSENT;
    }

    get bluetoothOn() {
        return this._bluetooth.default_adapter_powered;
    }

    toggleBluetooth() {
        const on = !this.bluetoothOn;
        this._rfkill?.call('org.freedesktop.DBus.Properties.Set',
            new GLib.Variant('(ssv)', [RFKILL, 'BluetoothAirplaneMode', new GLib.Variant('b', !on)]),
            Gio.DBusCallFlags.NONE, -1, this._cancellable, (proxy, result) => {
                try {
                    proxy.call_finish(result);
                } catch (e) {
                    if (!isCancelled(e))
                        console.warn(`Dynamic Island: couldn't switch Bluetooth: ${e.message}`);
                }
            });
        if (on && !this._bluetooth.default_adapter_powered)
            this._bluetooth.default_adapter_powered = true;
    }

    // ------------------------------------------------------------ Night Light
    get nightLightAvailable() {
        return !!this._nightLight && this._monitors.night_light_supported;
    }

    get nightLightOn() {
        return !!this._nightLight?.get_boolean('night-light-enabled');
    }

    toggleNightLight() {
        this._nightLight?.set_boolean('night-light-enabled', !this.nightLightOn);
    }

    // ------------------------------------------------------------ microphone
    get micAvailable() {
        return !!this._source;
    }

    get micMuted() {
        return !!this._source?.is_muted;
    }

    toggleMicMute() {
        this._source?.change_is_muted(!this._source.is_muted);
    }
}
