// Battery level and charger state from UPower; emits 'changed'.
import Gio from 'gi://Gio';
import {EventEmitter} from 'resource:///org/gnome/shell/misc/signals.js';

import {isCancelled} from '../util.js';

Gio._promisify(Gio.DBusProxy, 'new');

const UPOWER = 'org.freedesktop.UPower';
const DEVICE_TYPE_BATTERY = 2;
const STATES = {1: 'Charging', 2: 'Discharging', 4: 'FullyCharged'};

export class Power extends EventEmitter {
    constructor() {
        super();
        this._cancellable = new Gio.Cancellable();
        this._init().catch(e => {
            if (!isCancelled(e))
                console.warn(`Dynamic Island: no battery information: ${e.message}`);
        });
    }

    async _init() {
        const make = (path, iface) => Gio.DBusProxy.new(Gio.DBus.system, Gio.DBusProxyFlags.NONE, null,
            UPOWER, path, iface, this._cancellable);
        [this._device, this._upower] = await Promise.all([
            make('/org/freedesktop/UPower/devices/DisplayDevice', `${UPOWER}.Device`),
            make('/org/freedesktop/UPower', UPOWER),
        ]);
        for (const proxy of [this._device, this._upower])
            proxy.connectObject('g-properties-changed', () => this.emit('changed'), this);
        this.emit('changed');
    }

    destroy() {
        this._cancellable.cancel();
        this._device?.disconnectObject(this);
        this._upower?.disconnectObject(this);
    }

    _get(proxy, name) {
        return proxy?.get_cached_property(name)?.unpack();
    }

    // 0..100, or -1 without a battery.
    get batteryPercent() {
        const present = this._get(this._device, 'IsPresent');
        const type = this._get(this._device, 'Type');
        return present && type === DEVICE_TYPE_BATTERY
            ? Math.round(this._get(this._device, 'Percentage')) : -1;
    }

    // true / false, or undefined while unknown.
    get pluggedIn() {
        const onBattery = this._get(this._upower, 'OnBattery');
        return onBattery === undefined ? undefined : !onBattery;
    }

    get batteryState() {
        return STATES[this._get(this._device, 'State')] ?? '';
    }
}
