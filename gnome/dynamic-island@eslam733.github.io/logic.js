/*
 * Everything the island knows and decides (the GNOME port of shared/contents/ui/Logic.qml).
 * It reads system data from the services and emits 'changed' whenever what the island
 * shows may have changed; IslandView draws it.
 *
 * Priority of what is shown: osd > toast > expanded > focus > timer > music > idle.
 */
import Gio from 'gi://Gio';
import {EventEmitter} from 'resource:///org/gnome/shell/misc/signals.js';
import {gettext as _, ngettext} from 'resource:///org/gnome/shell/extensions/extension.js';

import {Timer, formatClock, formatSeconds, playSound} from './util.js';
import * as Adhkar from './adhkar.js';
import * as AdhkarRules from './adhkarRules.js';
import * as Prayer from './prayer.js';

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
const ADHKAR_INACTIVE_MS = 5 * 60 * 1000;
const ADHKAR_SPACING_MS = 10 * 60 * 1000;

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
        this.prayer = null;
        this.meetings = null;
        // The open island's other parts (set by the extension with setParts).
        this.focus = null;
        this.fullScreen = false;   // a film or game is full screen (see Island._updateVisibility)
        this.dailyLog = null;
        this.dayInfo = null;
        this.clipboard = null;
        this.toggles = null;
        this.adhkarPanel = false;
        this.adhkarState = null;
        this._adhkarSaved = null; // the set put aside while a single dhikr is open
        this._adhkarAdvancedAt = 0; // when the counter last moved to the next dhikr
        this.adhkarDone = '';
        this._adhkarHourly = null;
        this._adhkarDue = 0;
        this._adhkarOfferAt = 0;
        this._adhkarLater = new Map();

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
            this._adhkarDoneTimer = new Timer(3000, () => this.closeAdhkar()),
            this._adhkarInactiveTimer = new Timer(ADHKAR_INACTIVE_MS, () => this.closeAdhkar()),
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
        settings.connectObject('changed', (_s, key) => {
            if (key === 'adhkar-minutes')
                this._adhkarDue = 0;
            if (key === 'adhkar-enabled' && !this.adhkarOn) {
                this.closeAdhkar();
                this.adhkarState = null;
                this._adhkarSaved = null;
                this.toastQueue = this.toastQueue.filter(t => !t.adhkar);
                if (this.currentToast?.adhkar)
                    this.finishToast();
            }
            this._changed();
        }, this);

        this._readyTimer.start();
        this._updateClock();
    }

    destroy() {
        for (const timer of this._timers)
            timer.stop();
        for (const source of [this.music, this.power, this.audio, this._bluetooth, this._network,
            this.settings, this._interfaceSettings, this.clipboard, this.toggles])
            source?.disconnectObject(this);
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
        if (this.focus?.phase)
            return 'focus';
        if (this.timerRunning)
            return 'timer';
        return this.musicActive ? 'music' : 'idle';
    }

    get compactMode() {
        return ['idle', 'music', 'timer', 'focus'].includes(this.mode);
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
        else
            this.adhkarPanel = false; // closing the island closes the counter page; its place is kept
        this._collapseTimer.setRunning(this.expanded && !this.hovering && !this.adhkarPanel);
        this._changed();
    }

    // Hovering a toast keeps it on screen; leaving gives a little time to read the end.
    setHovering(hovering) {
        if (this.hovering === hovering)
            return;
        this.hovering = hovering;
        this._collapseTimer.setRunning(this.expanded && !this.hovering && !this.adhkarPanel);
        if (!this.currentToast)
            return;
        if (hovering) {
            this._toastTimer.stop();
        } else {
            this._toastTimer.interval = TOAST_AFTER_HOVER_MS;
            this._toastTimer.restart();
        }
    }

    setPrayer(prayer) {
        this.prayer = prayer;
    }

    setMeetings(meetings) {
        this.meetings = meetings;
    }

    setParts({focus, dailyLog, dayInfo, clipboard, toggles}) {
        Object.assign(this, {focus, dailyLog, dayInfo, clipboard, toggles});
        for (const source of [clipboard, toggles])
            source.connectObject('changed', () => this._changed(), this);
    }

    joinMeeting(meeting) {
        if (meeting?.link)
            openLink(meeting.link);
        this.setExpanded(false);
    }

    // The island reports whether a film or game is full screen in front of it.
    setFullScreen(on) {
        if (this.fullScreen === on)
            return;
        this.fullScreen = on;
        if (on)
            this.setExpanded(false);
        else
            this.focus?.fullScreenEnded();
    }

    // A notification from an app: it waits during focus and in quiet mode (urgent ones don't).
    pushNotification(toast) {
        if (this.ready && this.focus?.hold(toast))
            return;
        this.pushToast(toast);
    }

    get adhkarOn() {
        return this.settings.get_boolean('adhkar-enabled');
    }

    get adhkarWindow() {
        return AdhkarRules.windowAt(new Date(this.now), this._todayPrayerTimes());
    }

    _todayPrayerTimes() {
        if (!this.prayer?.enabled || !this.prayer.hasLocation)
            return null;
        const country = this.settings.get_string('location-country');
        return Prayer.compute(new Date(this.now), this.settings.get_double('latitude'),
            this.settings.get_double('longitude'), Prayer.methodForCountry(country), !!Prayer.HANAFI[country]);
    }

    _meetingInProgress(now) {
        return this.meetings?.upcoming.some(m => m.start <= now && now < m.end) ?? false;
    }

    _nearPrayer(nowMs) {
        const times = this._todayPrayerTimes();
        if (!times)
            return false;
        return ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'].some(key =>
            Math.abs(times[key].getTime() - nowMs) < ADHKAR_SPACING_MS);
    }

    checkAdhkar(paused) {
        this.now = Date.now();
        if (!this.adhkarOn || paused || this.audio.micActive || this._meetingInProgress(new Date(this.now)))
            return;
        const now = new Date(this.now);
        const state = this.adhkarState;
        if (state && !this.adhkarPanel && (state.kind === 'morning' || state.kind === 'evening') &&
            this.adhkarWindow !== state.kind)
            this.adhkarState = null;
        for (const kind of ['morning', 'evening']) {
            const later = this._adhkarLater.get(kind) ?? {until: 0, count: 0, key: ''};
            const key = AdhkarRules.windowKey(now, kind);
            if (later.key !== key) {
                this._adhkarLater = new Map(this._adhkarLater).set(kind, {until: 0, count: 0, key});
            }
            if (this.settings.get_boolean('adhkar-morning-evening') &&
                AdhkarRules.shouldOffer(now, this._todayPrayerTimes(), kind,
                    this.settings.get_string(`adhkar-offered-${kind}`), later.until, later.count)) {
                this._offerAdhkar(kind, key);
                return;
            }
        }
        const minutes = this.settings.get_int('adhkar-minutes');
        if (minutes <= 0 || this._nearPrayer(this.now) || this.now - this._adhkarOfferAt < ADHKAR_SPACING_MS ||
            this.toastQueue.some(t => t.adhkar) || this.currentToast?.adhkar)
            return;
        if (!this._adhkarDue)
            this._adhkarDue = this.now + minutes * 60000;
        if (this.now < this._adhkarDue)
            return;
        this._adhkarDue = this.now + minutes * 60000;
        const next = AdhkarRules.nextHourly(Adhkar, this._adhkarHourly,
            this.settings.get_boolean('adhkar-verses'), Math.random);
        this._adhkarHourly = next.state;
        const item = next.item;
        const verse = next.kind === 'verse';
        const body = verse ? `${item.surah} · ${arabicDigits(item.ayah)}${item.ayahEnd !== item.ayah ? `–${arabicDigits(item.ayahEnd)}` : ''}`
            : item.countLabel;
        this.pushToast({emoji: verse ? '📖' : '📿', caption: verse ? _('Verse') : _('Dhikr'), title: item.text,
            body, accent: verse ? COLORS.cyan : COLORS.green,
            duration: 8000 + Math.min(7000, 20 * item.text.length), arabic: true, adhkar: true,
            local: verse ? '' : `adhkar-one:${Adhkar.SHORT.indexOf(item)}`});
    }

    _offerAdhkar(kind, key) {
        const items = AdhkarRules.setFor(Adhkar, kind);
        this._adhkarOfferAt = this.now;
        this.settings.set_string(`adhkar-offered-${kind}`, key);
        const friday = new Date(this.now).getDay() === 5 && kind === 'morning';
        this.pushToast({emoji: kind === 'morning' ? '☀️' : '🌙',
            caption: kind === 'morning' ? _('Morning adhkar') : _('Evening adhkar'),
            title: kind === 'morning' ? 'أذكار الصباح' : 'أذكار المساء',
            body: `${items.length} ${_('adhkar')} · ${_('about 10 minutes')}${friday ? ` · ${_('Also: Surat al-Kahf today')}` : ''}`,
            accent: kind === 'morning' ? COLORS.orange : COLORS.blue, duration: 60000, adhkar: true,
            actions: [{name: `adhkar-start:${kind}`, label: _('Start')}, {name: `adhkar-later:${kind}`, label: _('Later')} ]});
    }

    handleToastAction(name) {
        if (name.startsWith('adhkar-start:')) {
            this.openAdhkar(name.slice('adhkar-start:'.length));
            this.finishToast();
        } else if (name.startsWith('adhkar-later:')) {
            const kind = name.slice('adhkar-later:'.length);
            const old = this._adhkarLater.get(kind) ?? {until: 0, count: 0, key: ''};
            this._adhkarLater = new Map(this._adhkarLater).set(kind,
                {until: this.now + 30 * 60000, count: old.count + 1, key: old.key});
            this.settings.set_string(`adhkar-offered-${kind}`, '');
            this.finishToast();
        }
    }

    // Opens the counter with a set ("morning", "evening", "tasbeeh"), continuing one in progress.
    openAdhkar(kind) {
        this._putBackSet();
        if (!this.adhkarState || this.adhkarState.kind !== kind)
            this.adhkarState = {kind, set: AdhkarRules.setFor(Adhkar, kind), index: 0, count: 0};
        this._showAdhkarPage();
    }

    // Brings back the set put aside for a single dhikr.
    _putBackSet() {
        if (this.adhkarState?.kind === 'one') {
            this.adhkarState = this._adhkarSaved;
            this._adhkarSaved = null;
        }
    }

    _showAdhkarPage() {
        this.adhkarDone = '';
        this._adhkarAdvancedAt = 0;
        this.adhkarPanel = true;
        this._adhkarInactiveTimer.restart();
        this.setExpanded(true);
        this._collapseTimer.stop();
        this._changed();
    }

    // Opens the counter with one dhikr from the hourly message.
    openSingleDhikr(index) {
        const item = Adhkar.SHORT[index];
        if (!item)
            return;
        // A set in progress is put aside, not lost, and comes back when this dhikr is done or closed.
        if (this.adhkarState && this.adhkarState.kind !== 'one')
            this._adhkarSaved = this.adhkarState;
        this.adhkarState = {kind: 'one', set: [item], index: 0, count: 0};
        this._showAdhkarPage();
    }

    adhkarTap() {
        if (!this.adhkarState || this.adhkarDone)
            return;
        if (AdhkarRules.tapPaused(this._adhkarAdvancedAt, Date.now()))
            return; // just moved on: let the next dhikr be read first
        this._adhkarStep(AdhkarRules.tap(this.adhkarState));
    }

    adhkarSkip() {
        if (!this.adhkarState || this.adhkarDone)
            return;
        this._adhkarStep(AdhkarRules.skip(this.adhkarState));
    }

    _adhkarStep(result) {
        this._adhkarInactiveTimer.restart();
        const kind = this.adhkarState.kind;
        if (result.finished) {
            this.adhkarDone = 'تقبل الله';
            this.adhkarState = kind === 'one' ? this._adhkarSaved : null;
            this._adhkarSaved = null;
            this._adhkarDoneTimer.restart();
        } else {
            this.adhkarState = {kind, set: result.state.set, index: result.state.index, count: result.state.count};
            if (result.advanced)
                this._adhkarAdvancedAt = Date.now();
        }
        this._changed();
    }

    // Closes the page and the island; a set in progress keeps its place.
    closeAdhkar() {
        this._putBackSet();
        this._adhkarInactiveTimer.stop();
        this._adhkarDoneTimer.stop();
        this.adhkarDone = '';
        if (this.adhkarPanel) {
            this.adhkarPanel = false;
            this.setExpanded(false);
        }
        this._changed();
    }

    // A clock other parts can bind to; ticks only while something needs it.
    _updateClock() {
        const needed = this.mode === 'idle' || this.expanded || this.timerRunning || !!this.focus?.phase ||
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
        this.focus?.tick();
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
        if (this.fullScreen && this.focus?.holdForFullScreen(toast))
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
        if (toast?.local?.startsWith('adhkar-one:'))
            this.openSingleDhikr(Number(toast.local.split(':')[1]));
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

function arabicDigits(value) {
    return String(value).replace(/[0-9]/g, digit => '٠١٢٣٤٥٦٧٨٩'[digit]);
}
