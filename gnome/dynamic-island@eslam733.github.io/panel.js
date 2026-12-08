/*
 * The open island's rows when no music plays (the GNOME port of the KDE open panel):
 * the clock with the date, Hijri date and weather; the rest of today's meetings with Join
 * buttons; today's prayers, water and active time; and recently copied texts. The quick
 * toggles (TogglesRow) show with music too.
 */
import Clutter from 'gi://Clutter';
import GObject from 'gi://GObject';
import St from 'gi://St';
import {gettext as _} from 'resource:///org/gnome/shell/extensions/extension.js';

import {PRAYER_KEYS, formatDuration} from './dailyLog.js';
import {formatDate} from './util.js';
import {label, makeChip, makeToggle, setText, setToggle, spacer, verticalBox} from './widgets.js';

const AGENDA_MAX = 3;
const CLIP_CHIPS = 3;
const CLIP_CHIP_CHARS = 16;
const MEETING_COLOR = '#7fd3ff';

// Row heights, for the island's height (as in the KDE build).
export const ROW_HEIGHT = {agenda: 36, today: 42, clipboard: 38, toggles: 46};

function shorten(text, chars) {
    const line = text.replace(/\s+/g, ' ').trim();
    return line.length > chars ? `${line.slice(0, chars - 1)}…` : line;
}

function rebuild(box, items, makeChild) {
    for (const child of box.get_children())
        child.destroy();
    for (const item of items)
        box.add_child(makeChild(item));
}

export const TodayPanel = GObject.registerClass(
class TodayPanel extends St.BoxLayout {
    _init({logic, dayInfo, dailyLog, clipboard}) {
        super._init({x_expand: true, style: 'spacing: 0;'});
        this._logic = logic;
        this._dayInfo = dayInfo;
        this._dailyLog = dailyLog;
        this._clipboard = clipboard;
        const column = verticalBox({x_expand: true, style_class: 'island-today'});
        for (const row of [this._buildClock(), this._buildAgenda(), this._buildToday(),
            this._buildClipboard()])
            column.add_child(row);
        this.add_child(column);
    }

    // The open island's height without music, including its bottom row (battery and timers).
    static heightFor(logic, clipboard) {
        return 134 + agendaFor(logic).length * ROW_HEIGHT.agenda + ROW_HEIGHT.today +
            (clipboard.items.length ? ROW_HEIGHT.clipboard : 0);
    }

    _buildClock() {
        const row = new St.BoxLayout({style: 'spacing: 12px;'});
        this._bigClock = label('island-big-clock');
        this._date = label('island-date', {x_expand: true});
        this._weather = new St.BoxLayout({style: 'spacing: 6px;'});
        this._weatherEmoji = label('island-weather-emoji');
        this._weatherText = label('island-weather');
        this._weather.add_child(this._weatherEmoji);
        this._weather.add_child(this._weatherText);
        for (const child of [this._bigClock, this._date, this._weather])
            row.add_child(child);
        return row;
    }

    _buildAgenda() {
        this._agenda = verticalBox({style: 'spacing: 0;'});
        this._agendaKey = '';
        return this._agenda;
    }

    _agendaRow(meeting) {
        const row = new St.BoxLayout({style: 'spacing: 10px;', height: ROW_HEIGHT.agenda});
        row.add_child(label('island-agenda-time', {text: this._logic.formatClock(meeting.start), width: 64}));
        row.add_child(label('island-agenda-title', {text: meeting.title, x_expand: true}));
        if (meeting.link) {
            const started = meeting.start.getTime() <= this._logic.now;
            const join = makeChip(started ? _('Join now') : _('Join'), () => this._logic.joinMeeting(meeting));
            join.style = `color: ${MEETING_COLOR};`;
            row.add_child(join);
        }
        return row;
    }

    _buildToday() {
        const row = new St.BoxLayout({style: 'spacing: 6px;', height: ROW_HEIGHT.today});
        // Tap a prayer when you've prayed it; the dots turn green.
        this._prayerDots = PRAYER_KEYS.map(key => {
            const dot = new St.Button({style_class: 'island-prayer-dot', width: 26, height: 26,
                y_align: Clutter.ActorAlign.CENTER, label: key.charAt(0).toUpperCase()});
            dot.connect('clicked', () => this._dailyLog.togglePrayed(key));
            row.add_child(dot);
            return dot;
        });
        this._water = makeChip('', () => this._dailyLog.addWater());
        this._water.style = 'color: #64d2ff; margin-left: 6px;';
        this._active = label('island-time-small');
        for (const child of [this._water, this._active, spacer()])
            row.add_child(child);
        return row;
    }

    _buildClipboard() {
        this._clipRow = new St.BoxLayout({style: 'spacing: 6px;', height: ROW_HEIGHT.clipboard});
        this._clipRow.add_child(new St.Icon({icon_name: 'edit-paste-symbolic', icon_size: 16,
            style_class: 'island-subtle-icon', y_align: Clutter.ActorAlign.CENTER}));
        this._clipChips = new St.BoxLayout({style: 'spacing: 6px;'});
        this._clipRow.add_child(this._clipChips);
        this._clipKey = '';
        return this._clipRow;
    }

    update(arabic = false) {
        const logic = this._logic;
        const now = new Date(logic.now);
        setText(this._bigClock, logic.formatClock(now));
        setText(this._date, `${formatDate(now, '%A, %-d %B')}\n${this._dayInfo.hijriText(arabic)}` +
            `${this._dayInfo.isRamadan ? '  🌙' : ''}`);
        this._weather.visible = this._dayInfo.weatherText !== '';
        setText(this._weatherEmoji, this._dayInfo.weatherEmoji);
        setText(this._weatherText, this._dayInfo.weatherText);

        this._updateAgenda();
        this._updateToday();
        this._updateClipboard();
    }

    _updateAgenda() {
        const agenda = agendaFor(this._logic);
        // Rebuilt only when the meetings (or Join → Join now) change, not on every clock tick.
        const key = agenda.map(m => `${m.uid}|${m.start.getTime()}|${m.start.getTime() <= this._logic.now}`).join(',');
        if (key !== this._agendaKey) {
            this._agendaKey = key;
            rebuild(this._agenda, agenda, m => this._agendaRow(m));
        }
        this._agenda.visible = agenda.length > 0;
    }

    _updateToday() {
        const log = this._dailyLog;
        PRAYER_KEYS.forEach((key, i) => {
            const dot = this._prayerDots[i];
            if (log.prayed[key])
                dot.add_style_pseudo_class('checked');
            else
                dot.remove_style_pseudo_class('checked');
        });
        this._water.label = `💧 ${log.water}/${log.waterGoal}`;
        setText(this._active, _('%s today').format(formatDuration(log.activeMs)));
    }

    _updateClipboard() {
        const items = this._clipboard.items.slice(0, CLIP_CHIPS);
        this._clipRow.visible = items.length > 0;
        const key = items.join('\u0000');
        if (key === this._clipKey)
            return;
        this._clipKey = key;
        rebuild(this._clipChips, items, text => makeChip(shorten(text, CLIP_CHIP_CHARS), () => {
            this._clipboard.copy(text);
            this._logic.setExpanded(false);
        }));
    }

});

// Wi-Fi, Bluetooth, Night Light, microphone and quiet mode (everyday notifications wait).
export const TogglesRow = GObject.registerClass(
class TogglesRow extends St.BoxLayout {
    _init({toggles, focus}) {
        super._init({style: 'spacing: 8px;', height: ROW_HEIGHT.toggles, x_expand: true});
        this._toggles = toggles;
        this._focus = focus;
        const t = this._toggles;
        this._wifi = makeToggle('network-wireless-symbolic', '#0a84ff', () => t.toggleWifi());
        this._bluetoothToggle = makeToggle('bluetooth-active-symbolic', '#0a84ff', () => t.toggleBluetooth());
        this._nightLight = makeToggle('night-light-symbolic', '#ff9f0a', () => t.toggleNightLight());
        this._mic = makeToggle('microphone-sensitivity-high-symbolic', '#ff453a', () => t.toggleMicMute());
        this._quiet = makeToggle('notifications-disabled-symbolic', '#5e5ce6', () => this._focus.toggleQuiet());
        for (const child of [this._wifi, this._bluetoothToggle, this._nightLight, this._mic, this._quiet, spacer()])
            this.add_child(child);
    }

    update() {
        const t = this._toggles;
        this._wifi.visible = t.wifiAvailable;
        setToggle(this._wifi, t.wifiOn, t.wifiOn ? 'network-wireless-symbolic' : 'network-wireless-disabled-symbolic');
        this._bluetoothToggle.visible = t.bluetoothAvailable;
        setToggle(this._bluetoothToggle, t.bluetoothOn,
            t.bluetoothOn ? 'bluetooth-active-symbolic' : 'bluetooth-disabled-symbolic');
        this._nightLight.visible = t.nightLightAvailable;
        setToggle(this._nightLight, t.nightLightOn);
        this._mic.visible = t.micAvailable;
        setToggle(this._mic, t.micMuted,
            t.micMuted ? 'microphone-sensitivity-muted-symbolic' : 'microphone-sensitivity-high-symbolic');
        setToggle(this._quiet, this._focus.quiet,
            this._focus.quiet ? 'notifications-disabled-symbolic' : 'preferences-system-notifications-symbolic');
    }
});

// The rest of today's meetings (up to three), from the calendar link.
export function agendaFor(logic) {
    const upcoming = logic.meetings?.upcoming ?? [];
    const end = new Date(logic.now);
    end.setHours(23, 59, 59, 999);
    return upcoming.filter(m => m.end.getTime() > logic.now && m.start.getTime() <= end.getTime())
        .slice(0, AGENDA_MAX);
}
