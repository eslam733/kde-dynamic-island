// Emits 'device-changed' (name, iconName, connected, batteryPercent) when a Bluetooth device
// connects or disconnects.
import 'gi://GnomeBluetooth?version=3.0';
import GnomeBluetooth from 'gi://GnomeBluetooth';
import {EventEmitter} from 'resource:///org/gnome/shell/misc/signals.js';

export class Bluetooth extends EventEmitter {
    constructor() {
        super();
        this._client = new GnomeBluetooth.Client();
        this._devices = new Set();
        const store = this._client.get_devices();
        for (let i = 0; i < store.get_n_items(); ++i)
            this._watch(store.get_item(i));
        this._client.connectObject(
            'device-added', (_c, device) => this._watch(device),
            'device-removed', (_c, path) => this._forget(path), this);
    }

    destroy() {
        this._client.disconnectObject(this);
        for (const device of this._devices)
            device.disconnectObject(this);
        this._devices.clear();
    }

    _watch(device) {
        this._devices.add(device);
        device.connectObject('notify::connected', () => {
            const hasBattery = device.battery_type !== GnomeBluetooth.BatteryType.NONE;
            this.emit('device-changed', device.alias || device.name || '', device.icon || '',
                device.connected, hasBattery ? Math.round(device.battery_percentage) : -1);
        }, this);
    }

    _forget(path) {
        for (const device of this._devices) {
            if (device.get_object_path() === path) {
                device.disconnectObject(this);
                this._devices.delete(device);
            }
        }
    }
}
