/*
 * Music from any MPRIS player (Spotify, browsers, VLC, …). Follows the player that played
 * last, exposes its song, position and controls, and emits 'changed'.
 * Remote album art (e.g. Spotify's https:// covers) is downloaded to the cache folder,
 * because St only draws local pictures.
 */
import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import Shell from 'gi://Shell';
import {EventEmitter} from 'resource:///org/gnome/shell/misc/signals.js';

import {isCancelled} from '../util.js';

Gio._promisify(Gio.DBusProxy, 'new');

const MPRIS_PREFIX = 'org.mpris.MediaPlayer2.';
const MPRIS_PATH = '/org/mpris/MediaPlayer2';
const PLAYER_IFACE = 'org.mpris.MediaPlayer2.Player';
const ROOT_IFACE = 'org.mpris.MediaPlayer2';
const IGNORED_PLAYERS = ['playerctld'];
const MAX_CACHED_ART = 30;

class Player {
    constructor(busName, onChanged) {
        this.busName = busName;
        this._onChanged = onChanged;
        this._cancellable = new Gio.Cancellable();
        this.positionBase = 0;
        this.positionStamp = Date.now();
        this.lastActive = 0;
        this._init().catch(e => {
            if (!isCancelled(e))
                console.warn(`Dynamic Island: cannot follow ${busName}: ${e.message}`);
        });
    }

    async _init() {
        const make = iface => Gio.DBusProxy.new(Gio.DBus.session, Gio.DBusProxyFlags.GET_INVALIDATED_PROPERTIES,
            null, this.busName, MPRIS_PATH, iface, this._cancellable);
        [this._proxy, this._root] = await Promise.all([make(PLAYER_IFACE), make(ROOT_IFACE)]);
        this._proxy.connectObject(
            'g-properties-changed', () => {
                if (this.isPlaying)
                    this.lastActive = Date.now();
                this._onChanged(this);
            },
            'g-signal', (_p, _sender, signal, params) => {
                if (signal === 'Seeked')
                    this._setPosition(params.deepUnpack()[0]);
            }, this);
        if (this.isPlaying)
            this.lastActive = Date.now();
        this.requestPosition();
        this._onChanged(this);
    }

    destroy() {
        this._cancellable.cancel();
        this._proxy?.disconnectObject(this);
    }

    _get(name, proxy = this._proxy) {
        return proxy?.get_cached_property(name)?.recursiveUnpack();
    }

    get ready() {
        return !!this._proxy;
    }

    get metadata() {
        return this._get('Metadata') ?? {};
    }

    get isPlaying() {
        return this._get('PlaybackStatus') === 'Playing';
    }

    get title() {
        return String(this.metadata['xesam:title'] ?? '');
    }

    get artist() {
        const artists = this.metadata['xesam:artist'];
        return Array.isArray(artists) ? artists.join(', ') : String(artists ?? '');
    }

    get artUrl() {
        return String(this.metadata['mpris:artUrl'] ?? '');
    }

    get length() {
        return Number(this.metadata['mpris:length'] ?? 0);
    }

    get rate() {
        return this._get('Rate') ?? 1;
    }

    get canSeek() {
        return !!this._get('CanSeek');
    }

    get name() {
        return `${this._get('Identity', this._root) ?? ''} ${this._get('DesktopEntry', this._root) ?? ''}`;
    }

    get gicon() {
        const entry = this._get('DesktopEntry', this._root);
        const app = entry ? Shell.AppSystem.get_default().lookup_app(`${entry}.desktop`) : null;
        return app?.get_icon() ?? null;
    }

    _setPosition(position) {
        this.positionBase = Number(position);
        this.positionStamp = Date.now();
        this._onChanged(this);
    }

    // Position is not announced by players, so ask for it.
    requestPosition() {
        this._proxy?.call('org.freedesktop.DBus.Properties.Get',
            new GLib.Variant('(ss)', [PLAYER_IFACE, 'Position']),
            Gio.DBusCallFlags.NONE, -1, this._cancellable, (proxy, result) => {
                try {
                    const [value] = proxy.call_finish(result).deepUnpack();
                    this._setPosition(value.deepUnpack());
                } catch (e) {
                    // Some players don't report a position; the bar then just stays put.
                }
            });
    }

    _callMethod(proxy, method, params = null) {
        proxy?.call(method, params, Gio.DBusCallFlags.NONE, -1, this._cancellable, (p, result) => {
            try {
                p.call_finish(result);
            } catch (e) {
                if (!isCancelled(e))
                    console.warn(`Dynamic Island: ${this.busName} ${method} failed: ${e.message}`);
            }
        });
    }

    call(method, params = null) {
        this._callMethod(this._proxy, method, params);
    }

    raise() {
        this._callMethod(this._root, 'Raise');
    }
}

export class MprisWatcher extends EventEmitter {
    constructor(cacheDir, http) {
        super();
        this._players = new Map();
        this._http = http;
        this._cacheDir = cacheDir;
        this._artPaths = new Map(); // remote url -> local file (or '' while downloading)
        this._nameWatch = Gio.DBus.session.signal_subscribe('org.freedesktop.DBus',
            'org.freedesktop.DBus', 'NameOwnerChanged', '/org/freedesktop/DBus', MPRIS_PREFIX.slice(0, -1),
            Gio.DBusSignalFlags.MATCH_ARG0_NAMESPACE, (_c, _s, _p, _i, _sig, params) => {
                const [name, , newOwner] = params.deepUnpack();
                if (!name.startsWith(MPRIS_PREFIX))
                    return;
                this._removePlayer(name);
                if (newOwner)
                    this._addPlayer(name);
            });
        Gio.DBus.session.call('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus',
            'ListNames', null, null, Gio.DBusCallFlags.NONE, -1, null, (conn, result) => {
                try {
                    const [names] = conn.call_finish(result).deepUnpack();
                    names.filter(n => n.startsWith(MPRIS_PREFIX)).forEach(n => this._addPlayer(n));
                } catch (e) {
                    console.warn(`Dynamic Island: cannot list music players: ${e.message}`);
                }
            });
    }

    destroy() {
        Gio.DBus.session.signal_unsubscribe(this._nameWatch);
        for (const player of this._players.values())
            player.destroy();
        this._players.clear();
    }

    _addPlayer(name) {
        if (IGNORED_PLAYERS.some(ignored => name.startsWith(MPRIS_PREFIX + ignored)) || this._players.has(name))
            return;
        this._players.set(name, new Player(name, () => this._onPlayerChanged()));
    }

    _onPlayerChanged() {
        const url = this.current?.artUrl ?? '';
        if (/^https?:\/\//.test(url) && !this._artPaths.has(url))
            this._download(url);
        this.emit('changed');
    }

    _removePlayer(name) {
        const player = this._players.get(name);
        if (!player)
            return;
        player.destroy();
        this._players.delete(name);
        this.emit('changed');
    }

    // The player that is playing (or played last).
    get current() {
        let best = null;
        for (const player of this._players.values()) {
            if (!player.ready)
                continue;
            if (!best || (player.isPlaying && !best.isPlaying) ||
                (player.isPlaying === best.isPlaying && player.lastActive > best.lastActive))
                best = player;
        }
        return best;
    }

    get hasPlayer() {
        return !!this.current?.title;
    }

    get isPlaying() {
        return !!this.current?.isPlaying;
    }

    get title() {
        return this.current?.title ?? '';
    }

    get artist() {
        return this.current?.artist ?? '';
    }

    get length() {
        return this.current?.length ?? 0;
    }

    get canSeek() {
        return !!this.current?.canSeek;
    }

    get playerName() {
        return this.current?.name ?? '';
    }

    get rate() {
        return this.current?.rate ?? 1;
    }

    get positionBase() {
        return this.current?.positionBase ?? 0;
    }

    get positionStamp() {
        return this.current?.positionStamp ?? Date.now();
    }

    get playerGicon() {
        return this.current?.gicon ?? null;
    }

    // A local file for the album art, or '' (remote art appears once it is downloaded).
    get artPath() {
        const url = this.current?.artUrl ?? '';
        if (url.startsWith('file://')) {
            try {
                return GLib.filename_from_uri(url)[0];
            } catch (e) {
                return '';
            }
        }
        return this._artPaths.get(url) ?? '';
    }

    _download(url) {
        this._artPaths.set(url, '');
        if (this._artPaths.size > MAX_CACHED_ART)
            this._artPaths.delete(this._artPaths.keys().next().value);
        const name = GLib.compute_checksum_for_string(GLib.ChecksumType.SHA256, url, -1);
        const file = Gio.File.new_for_path(GLib.build_filenamev([this._cacheDir, name]));
        const save = bytes => {
            GLib.mkdir_with_parents(this._cacheDir, 0o700);
            file.replace_contents(bytes, null, false, Gio.FileCreateFlags.REPLACE_DESTINATION, null);
        };
        const fetch = file.query_exists(null) ? Promise.resolve() : this._http.getBytes(url).then(save);
        fetch.then(() => {
            this._artPaths.set(url, file.get_path());
            this.emit('changed');
        }).catch(e => {
            if (!isCancelled(e))
                console.debug(`Dynamic Island: no album art: ${e.message}`);
        });
    }

    playPause() {
        this.current?.call('PlayPause');
    }

    next() {
        this.current?.call('Next');
    }

    previous() {
        this.current?.call('Previous');
    }

    raise() {
        this.current?.raise();
    }

    requestPosition() {
        this.current?.requestPosition();
    }

    seekTo(position) {
        const player = this.current;
        const trackId = player?.metadata['mpris:trackid'];
        if (trackId)
            player.call('SetPosition', new GLib.Variant('(ox)', [trackId, Math.round(position)]));
    }
}
