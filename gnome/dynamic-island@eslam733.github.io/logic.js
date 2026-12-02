/*
 * Everything the island knows and decides (the GNOME port of shared/contents/ui/Logic.qml).
 * It reads system data from the services and emits 'changed' whenever what the island
 * shows may have changed; IslandView draws it.
 *
 * Priority of what is shown: osd > toast > expanded > timer > music > idle.
 */
import Gio from 'gi://Gio';
import {EventEmitter} from 'resource:///org/gnome/shell/misc/signals.js';
import {gettext as _, ngettext} from 'resource:///org/gnome/shell/extensions/extension.js';

import {Timer, formatClock, formatSeconds, playSound} from './util.js';

export const SOUNDS = '/usr/share/sounds/freedesktop/stereo';
export const COLORS = {
    green: '#30d158', red: '#ff453a', blue: '#0a84ff', orange: '#ff9f0a', cyan: '#64d2ff',
};

const STARTUP_QUIET_MS = 3000; // ignore the burst of "changes" every source reports at start
const OSD_MS = 1600;
const TOAST_MS = 5000;
const TOAST_AFTER_HOVER_MS = 2500;
const COLLAPSE_MS = 900;
const PAUSE_LINGER_MS = 8000;
const NETWORK_SETTLE_MS = 2000;
const CLOCK_TICK_MS = 500;
const END_POLL_MS = 2000;
const BROWSER = /chrom|firefox|brave|edge|opera|vivaldi|browser|epiphany|falkon|konqueror/i;
const VOLUME_STEP = 5;
const LOW_BATTERY_LEVELS = [5, 10, 20];

export class IslandLogic extends EventEmitter {
    constructor({settings, music, power, audio, bluetooth, network}) {
        super();
        this.settings = settings;
        this.music = music;
        this.power = power;
        this.audio = audio;
        this._bluetooth = bluetooth;
        this._interfaceSettings = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});

        this.ready = false;
        this.expanded = false;
        this.hovering = false;
        this.now = Date.now();
        this.osdActive = false;
        this.osdIcon = null;
        this.osdValue = 0;
        this.toastQueue = [];
        this.currentToast = null;
        this.recentlyPlaying = false;
        this.timerEnd = 0;
        this.timerTotal = 0;
        this._lowBatteryWarned = 101;
        this._fullAnnounced = true;
        this._lastPluggedIn = power.pluggedIn;
        this._wasPlaying = music.isPlaying;
        this._lastEndPoll = 0;
        this._lastTitle = music.title;

        this._timers = [
            this._readyTimer = new Timer(STARTUP_QUIET_MS, () => (this.ready = true)),
            this._collapseTimer = new Timer(COLLAPSE_MS, () => this.setExpanded(false)),
            this._clock = new Timer(CLOCK_TICK_MS, () => this._tick(), true),
            this._osdTimer = new Timer(OSD_MS, () => {
                this.osdActive = false;
                this._changed();
            }),
            this._toastTimer = new Timer(TOAST_MS, () => this.finishToast()),
            this._pauseLinger = new Timer(PAUSE_LINGER_MS, () => {
                this.recentlyPlaying = false;
                this._changed();
            }),
            this._networkSettle = new Timer(NETWORK_SETTLE_MS, () => this._onNetworkSettled()),
        ];

        this._network = network;
        this.announcedNetwork = network.currentNetwork() ?? '';
        this._vpnNames = null; // null until the first reading

        music.connectObject('changed', () => this._onMusicChanged(), this);
        power.connectObject('changed', () => this._onPowerChanged(), this);
        audio.connectObject('changed', () => this._changed(), this);
        bluetooth.connectObject('device-changed', (_b, ...args) => this._onBluetooth(...args), this);
        network.connectObject('touched', () => this._networkSettle.restart(), this);
        this._interfaceSettings.connectObject('changed::clock-format', () => this._changed(), this);
        settings.connectObject('changed', () => this._changed(), this);

        this._readyTimer.start();
        this._updateClock();
    }

    destroy() {
        for (const timer of this._timers)
            timer.stop();
        for (const source of [this.music, this.power, this.audio, this._bluetooth, this._network,
            this.settings, this._interfaceSettings])
            source.disconnectObject(this);
    }

    _changed() {
        this._updateClock();
        this.emit('changed');
    }

    // ------------------------------------------------------------ mode
    get mode() {
        if (this.osdActive)
            return 'osd';
        if (this.currentToast)
            return 'toast';
        if (this.expanded)
            return 'expanded';
        if (this.timerRunning)
            return 'timer';
        return this.musicActive ? 'music' : 'idle';
    }

    get compactMode() {
        return ['idle', 'music', 'timer'].includes(this.mode);
    }

    get hideWhenIdle() {
        return this.settings.get_boolean('hide-when-idle');
    }

    // Any small pill opens the panel - also while the volume bar is showing (it gives way).
    // A message keeps its own click (open the app) and is handled before this.
    openIsland() {
        if (this.osdActive) {
            this.osdActive = false;
            this._osdTimer.stop();
        }
        this.setExpanded(true);
    }

    setExpanded(expanded) {
        if (this.expanded === expanded)
            return;
        this.expanded = expanded;
        if (expanded)
            this.music.requestPosition();
        this._collapseTimer.setRunning(this.expanded && !this.hovering);
        this._changed();
    }

    // Hovering a toast keeps it on screen; leaving gives a little time to read the end.
    setHovering(hovering) {
        if (this.hovering === hovering)
            return;
        this.hovering = hovering;
        this._collapseTimer.setRunning(this.expanded && !this.hovering);
        if (!this.currentToast)
            return;
        if (hovering) {
            this._toastTimer.stop();
        } else {
            this._toastTimer.interval = TOAST_AFTER_HOVER_MS;
            this._toastTimer.restart();
        }
    }

    // A clock other parts can bind to; ticks only while something needs it.
    _updateClock() {
        const needed = this.mode === 'idle' || this.expanded || this.timerRunning ||
            this.music.isPlaying || this.settings.get_boolean('prayer-enabled');
        if (needed && !this._clock.running)
            this.now = Date.now();
        this._clock.setRunning(needed);
    }

    _tick() {
        this.now = Date.now();
        if (this.isPlaying !== this._wasPlaying)
            this._onPlayingChanged();
        // Ask again now and then, so playing the next clip in the same tab shows again.
        if (this.playedToEnd && this.now - this._lastEndPoll >= END_POLL_MS) {
            this._lastEndPoll = this.now;
            this.music.requestPosition();
        }
        if (this.timerRunning && this.timerRemaining === 0)
            this._finishTimer();
        this._changed();
    }

    formatClock(date) {
        return formatClock(date, this._interfaceSettings.get_string('clock-format'));
    }

    // ------------------------------------------------------------ on-screen display
    showOsd(gicon, value) {
        if (!this.ready)
            return;
        this.osdIcon = gicon;
        this.osdValue = Math.round(Math.max(0, Math.min(100, value)));
        this.osdActive = true;
        this._osdTimer.restart();
        this._changed();
    }

    // ------------------------------------------------------------ toasts
    // A toast is { gicon, iconName, emoji, title, body, caption, accent, duration, notification, url }.
    // `url` (a meeting link) is opened when the toast is clicked.
    pushToast(toast) {
        if (!this.ready)
            return;
        this.toastQueue.push(toast);
        if (!this.currentToast)
            this._nextToast();
    }

    _nextToast() {
        this.currentToast = this.toastQueue.shift() ?? null;
        if (this.currentToast) {
            this._toastTimer.interval = this.currentToast.duration || TOAST_MS;
            this._toastTimer.restart();
        } else {
            this._toastTimer.stop();
        }
        this._changed();
    }

    // The notification stays in GNOME's list (it is already marked as seen).
    finishToast() {
        this._nextToast();
    }

    dismissToast() {
        this.finishToast();
    }

    activateToast() {
        const toast = this.currentToast;
        if (toast?.url)
            openLink(toast.url);
        if (toast?.notification)
            toast.notification.activate();
        this._nextToast();
    }

    // ------------------------------------------------------------ music
    // Browser tabs (chat voice notes, videos) show only while playing and shortly after;
    // music apps stay in the open island while paused.
    get browserPlayer() {
        return BROWSER.test(this.music.playerName);
    }

    // A tab can stay "Playing" after its clip ended (Cliq voice notes); at its end that is stopped.
    get playedToEnd() {
        const m = this.music;
        return this.browserPlayer && m.isPlaying && m.length > 0 && this.position >= m.length - 500000;
    }

    get isPlaying() {
        return this.music.isPlaying && !this.playedToEnd;
    }

    get hasPlayer() {
        return this.music.hasPlayer && (!this.browserPlayer || this.isPlaying || this.recentlyPlaying);
    }

    get musicActive() {
        return this.hasPlayer && (this.isPlaying || this.recentlyPlaying);
    }

    // Players only report the position now and then; count forward from the last report.
    get position() {
        const m = this.music;
        const extra = m.isPlaying ? (this.now - m.positionStamp) * 1000 * (m.rate || 1) : 0;
        return Math.max(0, Math.min(m.length || Infinity, m.positionBase + extra));
    }

    _onPlayingChanged() {
        this._wasPlaying = this.isPlaying;
        if (this._wasPlaying) {
            this.recentlyPlaying = true;
            this._pauseLinger.stop();
            this.music.requestPosition();
        } else {
            this._pauseLinger.restart();
        }
    }

    _onMusicChanged() {
        const {title} = this.music;
        if (this.isPlaying !== this._wasPlaying)
            this._onPlayingChanged();
        if (title !== this._lastTitle) {
            this._lastTitle = title;
            this.music.requestPosition();
        }
        this._changed();
    }

    playPause() {
        this.music.playPause();
    }

    seekTo(fraction) {
        if (this.music.canSeek && this.music.length > 0)
            this.music.seekTo(Math.round(this.music.length * fraction));
    }

    // ------------------------------------------------------------ volume
    changeVolume(steps) {
        if (this.audio.volumePercent < 0)
            return;
        const percent = Math.max(0, Math.min(100, this.audio.volumePercent + steps * VOLUME_STEP));
        this.audio.setVolumePercent(percent);
        this.showOsd(Gio.ThemedIcon.new(volumeIconName(percent, false)), percent);
    }

    // ------------------------------------------------------------ battery
    get batteryPercent() {
        return this.power.batteryPercent;
    }

    get pluggedIn() {
        return this.power.pluggedIn;
    }

    _onPowerChanged() {
        const {pluggedIn, batteryPercent} = this.power;
        const changed = this._lastPluggedIn !== undefined && pluggedIn !== undefined &&
            pluggedIn !== this._lastPluggedIn;
        this._lastPluggedIn = pluggedIn;
        if (changed && batteryPercent >= 0) {
            this._lowBatteryWarned = 101;
            this.pushToast({
                iconName: pluggedIn ? 'battery-level-100-charging-symbolic' : 'battery-level-100-symbolic',
                caption: pluggedIn ? _('Charging') : _('On battery'),
                title: `${batteryPercent}%`,
                accent: pluggedIn ? COLORS.green : '',
            });
        }
        this._checkLowBattery();
        this._checkFullBattery();
        this._changed();
    }

    // "Fully charged" once per charge (reset when unplugged).
    _checkFullBattery() {
        const {pluggedIn, batteryPercent, batteryState} = this.power;
        if (!pluggedIn) {
            this._fullAnnounced = false;
            return;
        }
        const full = batteryState === 'FullyCharged' || batteryPercent >= 100;
        if (this._fullAnnounced || batteryPercent < 0 || !full)
            return;
        this._fullAnnounced = true;
        this.pushToast({
            iconName: 'battery-level-100-charged-symbolic',
            caption: _('Fully charged'),
            title: `${batteryPercent}%`,
            body: _('You can unplug your charger'),
            accent: COLORS.green,
        });
    }

    _checkLowBattery() {
        const {pluggedIn, batteryPercent, batteryState} = this.power;
        if (pluggedIn || batteryPercent < 0 || batteryState === 'Charging')
            return;
        const level = LOW_BATTERY_LEVELS.find(l => batteryPercent <= l && this._lowBatteryWarned > l);
        if (level === undefined)
            return;
        this._lowBatteryWarned = level;
        this.pushToast({
            iconName: 'battery-caution-symbolic',
            caption: _('Low battery'),
            title: _('%d%% left').format(batteryPercent),
            body: _('Plug in your charger'),
            accent: COLORS.red,
        });
    }

    // ------------------------------------------------------------ Bluetooth
    _onBluetooth(name, iconName, connected, batteryPercent) {
        this.pushToast({
            iconName: iconName ? `${iconName}-symbolic` : 'bluetooth-active-symbolic',
            caption: connected ? _('Connected') : _('Disconnected'),
            title: name,
            body: connected && batteryPercent >= 0 ? _('%d%% battery').format(batteryPercent) : '',
            accent: connected ? COLORS.blue : '',
        });
    }

    // ------------------------------------------------------------ network & VPN
    _onNetworkSettled() {
        this._checkVpn();
        const state = this._network.currentNetwork();
        if (state === null) // still connecting
            return;
        const previous = this.announcedNetwork;
        this.announcedNetwork = state;
        if (!previous || previous === state)
            return;
        const online = state !== 'offline';
        this.pushToast({
            iconName: online ? 'network-wireless-signal-excellent-symbolic' : 'network-wireless-offline-symbolic',
            caption: online ? _('Connected') : _('Offline'),
            title: online ? state.slice('online:'.length) : _('No network connection'),
            accent: online ? COLORS.green : COLORS.orange,
        });
    }

    _checkVpn() {
        const now = this._network.vpnNames();
        const before = this._vpnNames;
        this._vpnNames = now;
        if (before === null)
            return;
        for (const name of now.filter(n => !before.includes(n))) {
            this.pushToast({
                iconName: 'network-vpn-symbolic', caption: _('VPN connected'), title: name, accent: COLORS.blue,
            });
        }
        for (const name of before.filter(n => !now.includes(n))) {
            this.pushToast({
                iconName: 'network-vpn-disconnected-symbolic', caption: _('VPN disconnected'), title: name,
                accent: COLORS.orange,
            });
        }
    }

    // ------------------------------------------------------------ timer
    get timerRunning() {
        return this.timerEnd > 0;
    }

    get timerRemaining() {
        return this.timerRunning ? Math.max(0, Math.ceil((this.timerEnd - this.now) / 1000)) : 0;
    }

    startTimer(minutes) {
        this.timerTotal = minutes * 60;
        this.timerEnd = Date.now() + this.timerTotal * 1000;
        this.now = Date.now();
        this.expanded = false;
        this._changed();
    }

    cancelTimer() {
        this.timerEnd = 0;
        this._changed();
    }

    _finishTimer() {
        this.timerEnd = 0;
        playSound(`${SOUNDS}/alarm-clock-elapsed.oga`);
        const minutes = Math.round(this.timerTotal / 60);
        this.pushToast({
            iconName: 'alarm-symbolic',
            caption: _('Timer'),
            title: _("Time's up"),
            body: ngettext('%d minute timer finished', '%d minute timer finished', minutes).format(minutes),
            accent: COLORS.orange,
        });
    }

    formatSeconds(seconds) {
        return formatSeconds(seconds);
    }
}

// Opens a web link (only http/https: meeting links come from a downloaded calendar).
function openLink(url) {
    if (!/^https?:\/\//i.test(url))
        return;
    try {
        Gio.AppInfo.launch_default_for_uri(url, global.create_app_launch_context(0, -1));
    } catch (e) {
        console.warn(`Dynamic Island: couldn't open the meeting link: ${e.message}`);
    }
}

export function volumeIconName(percent, muted) {
    if (muted || percent <= 0)
        return 'audio-volume-muted-symbolic';
    if (percent < 34)
        return 'audio-volume-low-symbolic';
    return percent < 67 ? 'audio-volume-medium-symbolic' : 'audio-volume-high-symbolic';
}
