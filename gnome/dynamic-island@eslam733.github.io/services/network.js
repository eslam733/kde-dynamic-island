// The network connection and VPNs from NetworkManager. Emits 'touched' on any change;
// IslandLogic waits for things to settle before announcing them.
import NM from 'gi://NM';
import {EventEmitter} from 'resource:///org/gnome/shell/misc/signals.js';

const VPN_TYPES = ['vpn', 'wireguard'];
const ONLINE_STATES = [NM.State.CONNECTED_LOCAL, NM.State.CONNECTED_SITE, NM.State.CONNECTED_GLOBAL];

export class Network extends EventEmitter {
    constructor() {
        super();
        this._client = null;
        NM.Client.new_async(null, (_o, result) => {
            try {
                this._client = NM.Client.new_finish(result);
            } catch (e) {
                console.warn(`Dynamic Island: no network information: ${e.message}`);
                return;
            }
            if (this._destroyed)
                return;
            this._client.connectObject(
                'notify::primary-connection', () => this.emit('touched'),
                'notify::state', () => this.emit('touched'),
                'active-connection-added', () => this.emit('touched'),
                'active-connection-removed', () => this.emit('touched'), this);
            this.emit('touched');
        });
    }

    destroy() {
        this._destroyed = true;
        this._client?.disconnectObject(this);
    }

    _active() {
        return this._client?.get_active_connections() ?? [];
    }

    // 'offline', 'online:<connection name>', or null while connecting or unknown.
    currentNetwork() {
        if (!this._client || this._client.state === NM.State.CONNECTING)
            return null;
        if (!ONLINE_STATES.includes(this._client.state))
            return 'offline';
        const isVpn = c => VPN_TYPES.includes(c.get_connection_type());
        let main = this._client.get_primary_connection();
        if (!main || isVpn(main))
            main = this._active().find(c => !isVpn(c)) ?? main;
        return main ? `online:${main.get_id()}` : 'offline';
    }

    vpnNames() {
        return this._active()
            .filter(c => VPN_TYPES.includes(c.get_connection_type()))
            .map(c => c.get_id());
    }
}
