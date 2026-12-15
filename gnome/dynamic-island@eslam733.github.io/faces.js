/*
 * The island's faces, one per mode (idle, music, timer, osd, toast, expanded). Each keeps its
 * own fixed size and fades in at the top centre of the pill, so the content doesn't squash
 * while the pill changes shape. Sizes and colours follow the KDE build (IslandView.qml).
 */
import Clutter from 'gi://Clutter';
import GObject from 'gi://GObject';
import Pango from 'gi://Pango';
import St from 'gi://St';
import {gettext as _} from 'resource:///org/gnome/shell/extensions/extension.js';

import {COLORS} from './logic.js';
import * as AdhkarRules from './adhkarRules.js';
import * as IslandStyle from './islandStyle.js';
import {TodayPanel, TogglesRow} from './panel.js';
import {
    AlbumArt, EqBars, LevelBar, Marquee, MiniBattery, ProgressRing, label, makeChip, makeIconButton, setText, spacer,
    verticalBox,
} from './widgets.js';
import {formatDate} from './util.js';

const TIMER_MINUTES = [5, 15, 25];
const FOCUS_COLORS = {work: '#ff6b5f', break: '#30d158'};

const Face = GObject.registerClass(
class Face extends St.Widget {
    _init(mode, width, height, params = {}) {
        super._init({width, height, opacity: 0, visible: false, ...params});
        this.mode = mode;
        this.shown = false;
        // The island-size setting: the face is laid out at 1/scale of the pill and drawn scaled.
        this.contentScale = 1;
        this.set_pivot_point(0.5, 0);
    }

    setContentScale(scale) {
        if (scale === this.contentScale)
            return;
        this.contentScale = scale;
        this.remove_transition('scale-x');
        this.remove_transition('scale-y');
        this.scale_x = this.scale_y = this.shown ? scale : 0.9 * scale;
    }

    setShown(shown) {
        if (shown === this.shown)
            return;
        this.shown = shown;
        this.remove_all_transitions();
        if (shown)
            this.visible = true;
        this.ease({opacity: shown ? 255 : 0, duration: shown ? 260 : 140, mode: Clutter.AnimationMode.EASE_OUT_CUBIC,
            onComplete: () => {
                if (!this.shown)
                    this.visible = false;
            }});
        const scale = (shown ? 1 : 0.9) * this.contentScale;
        this.ease({scale_x: scale, scale_y: scale, duration: 320, mode: Clutter.AnimationMode.EASE_OUT_CUBIC});
    }
});

// ------------------------------------------------------------ idle: clock + battery (+ countdown)
// The idle island is wider while it counts down to a meeting or a prayer.
export function idleWidth(upcoming) {
    return upcoming ? 270 : 150;
}

export const IdleFace = GObject.registerClass(
class IdleFace extends Face {
    _init(view) {
        super._init('idle', 150, 30, {layout_manager: new Clutter.BinLayout()});
        this._view = view;
        const box = new St.BoxLayout({style_class: 'island-idle', x_expand: true});
        this._clock = label('island-clock');
        this._upcoming = new St.BoxLayout({style: 'spacing: 4px;', x_expand: true});
        this._upcomingEmoji = label('island-emoji-small');
        this._upcomingName = label('island-upcoming-text');
        this._upcomingWhen = label('island-upcoming-text');
        this._upcomingWhen.clutter_text.ellipsize = Pango.EllipsizeMode.NONE;
        for (const child of [spacer(), this._upcomingEmoji, this._upcomingName, this._upcomingWhen, spacer()])
            this._upcoming.add_child(child);
        this._filler = spacer(); // between the clock and the battery while there is no countdown
        this._battery = new St.BoxLayout({style: 'spacing: 5px;'});
        this._percent = label('island-battery-text');
        this._icon = new MiniBattery();
        this._battery.add_child(this._percent);
        this._battery.add_child(this._icon);
        // No battery (a desktop PC): the weather, or the short date until there is a reading.
        this._side = new St.BoxLayout({style: 'spacing: 4px;'});
        this._sideEmoji = label('island-emoji-small');
        this._sideText = label('island-battery-text');
        this._side.add_child(this._sideEmoji);
        this._side.add_child(this._sideText);
        this._clock.clutter_text.ellipsize = Pango.EllipsizeMode.NONE;
        for (const child of [this._clock, this._upcoming, this._filler, this._side, this._battery])
            box.add_child(child);
        this.add_child(box);
    }

    update(logic) {
        setText(this._clock, logic.formatClock(new Date(logic.now)));
        const upcoming = this._view.upcoming;
        this._upcoming.visible = !!upcoming;
        this._filler.visible = !upcoming;
        if (upcoming) {
            setText(this._upcomingEmoji, upcoming.emoji);
            setText(this._upcomingName, upcoming.name);
            setText(this._upcomingWhen, upcoming.when);
            const style = `color: ${upcoming.color};`;
            this._upcomingName.style = style;
            this._upcomingWhen.style = style;
        }
        this.width = idleWidth(upcoming);
        const percent = logic.batteryPercent;
        const weatherText = logic.dayInfo?.weatherText ?? '';
        const side = IslandStyle.idleSideInfo(percent, weatherText);
        this._battery.visible = side === 'battery';
        this._side.visible = side !== 'battery';
        this._sideEmoji.visible = side === 'weather';
        if (side === 'weather') {
            setText(this._sideEmoji, logic.dayInfo.weatherEmoji);
            setText(this._sideText, weatherText);
        } else if (side === 'date') {
            setText(this._sideText, formatDate(new Date(logic.now), '%a %-d'));
        }
        setText(this._percent, `${percent}%`);
        this._percent.style = `color: ${logic.pluggedIn ? COLORS.green : '#a1a1a6'};`;
        this._icon.setState(percent, !!logic.pluggedIn);
    }
});

// ------------------------------------------------------------ music (compact)
export const MusicFace = GObject.registerClass(
class MusicFace extends Face {
    _init() {
        super._init('music', 320, 32, {layout_manager: new Clutter.BinLayout()});
        const box = new St.BoxLayout({style_class: 'island-music', x_expand: true});
        this._art = new AlbumArt(22, 6);
        this._marquee = new Marquee({x_expand: true, y_align: Clutter.ActorAlign.CENTER,
            margin_left: 10, margin_right: 12});
        this._bars = new EqBars();
        for (const child of [this._art, this._marquee, this._bars])
            box.add_child(child);
        this.add_child(box);
    }

    update(logic, view) {
        const {music} = logic;
        this._art.setArt(music.artPath, music.playerGicon);
        this._marquee.setText(music.title, music.artist);
        this._marquee.setLook(view.marqueeHeight, view.pillAlpha);
        this._marquee.setRunning(this.shown);
        this._bars.setActive(logic.isPlaying && this.shown);
        this._bars.setColor(view.musicAccent);
    }
});

// ------------------------------------------------------------ timer (compact)
export const TimerFace = GObject.registerClass(
class TimerFace extends Face {
    _init() {
        super._init('timer', 196, 32, {layout_manager: new Clutter.BinLayout()});
        const box = new St.BoxLayout({style_class: 'island-timer', x_expand: true});
        this._ring = new ProgressRing(COLORS.orange);
        this._label = label('island-timer-text');
        for (const child of [this._ring, spacer(), this._label])
            box.add_child(child);
        this.add_child(box);
    }

    update(logic) {
        this._ring.setValue(logic.timerTotal > 0 ? logic.timerRemaining / logic.timerTotal : 0);
        setText(this._label, logic.formatSeconds(logic.timerRemaining));
    }
});

// ------------------------------------------------------------ focus timer (compact)
export const FocusFace = GObject.registerClass(
class FocusFace extends Face {
    _init() {
        super._init('focus', 210, 32, {layout_manager: new Clutter.BinLayout()});
        const box = new St.BoxLayout({style_class: 'island-timer', x_expand: true, style: 'spacing: 8px;'});
        this._ring = new ProgressRing(FOCUS_COLORS.work);
        this._phase = label('island-focus-phase');
        this._label = label('island-timer-text');
        for (const child of [this._ring, this._phase, spacer(), this._label])
            box.add_child(child);
        this.add_child(box);
    }

    update(logic) {
        const {focus} = logic;
        const color = FOCUS_COLORS[focus.phase] ?? FOCUS_COLORS.work;
        this._ring.setColor(color);
        this._ring.setValue(focus.total > 0 ? focus.remaining / focus.total : 0);
        setText(this._phase, focus.phase === 'break' ? _('Break') : _('Focus'));
        setText(this._label, logic.formatSeconds(focus.remaining));
        const style = `color: ${color};`;
        if (this._label.style !== style) {
            this._label.style = style;
            this._phase.style = style;
        }
    }
});

// ------------------------------------------------------------ volume / brightness
export const OsdFace = GObject.registerClass(
class OsdFace extends Face {
    _init() {
        super._init('osd', 300, 38, {layout_manager: new Clutter.BinLayout()});
        const box = new St.BoxLayout({style_class: 'island-osd', x_expand: true});
        this._icon = new St.Icon({icon_size: 20, style_class: 'island-osd-icon', y_align: Clutter.ActorAlign.CENTER});
        this._bar = new LevelBar(6, {x_expand: true});
        this._bar.setColor('#ffffff');
        this._value = label('island-osd-value', {x_align: Clutter.ActorAlign.END});
        const valueBox = new St.Bin({width: 28, child: this._value, x_align: Clutter.ActorAlign.END});
        for (const child of [this._icon, this._bar, valueBox])
            box.add_child(child);
        this.add_child(box);
    }

    update(logic) {
        if (logic.osdIcon)
            this._icon.gicon = logic.osdIcon;
        setText(this._value, String(logic.osdValue));
        this._bar.setFraction(logic.osdValue / 100);
    }
});

// ------------------------------------------------------------ toast (notifications & messages)
export const ToastFace = GObject.registerClass(
class ToastFace extends Face {
    _init(logic) {
        super._init('toast', 400, 78, {layout_manager: new Clutter.BinLayout()});
        this._logic = logic;
        const box = new St.BoxLayout({style_class: 'island-toast', x_expand: true});
        const iconHolder = new St.Widget({width: 46, height: 46, y_align: Clutter.ActorAlign.CENTER,
            layout_manager: new Clutter.BinLayout()});
        this._icon = new St.Icon({icon_size: 40, style_class: 'island-toast-icon'});
        this._emoji = new St.Bin({style_class: 'island-toast-emoji', width: 46, height: 46,
            child: label('island-emoji', {x_align: Clutter.ActorAlign.CENTER})});
        iconHolder.add_child(this._icon);
        iconHolder.add_child(this._emoji);

        const column = verticalBox({x_expand: true, y_align: Clutter.ActorAlign.CENTER,
            style_class: 'island-toast-text'});
        const captionRow = new St.BoxLayout({style: 'spacing: 6px;'});
        this._dot = new St.Widget({width: 6, height: 6, y_align: Clutter.ActorAlign.CENTER});
        this._caption = label('island-toast-caption', {x_expand: true});
        captionRow.add_child(this._dot);
        captionRow.add_child(this._caption);
        this._title = label('island-toast-title');
        this._title.clutter_text.line_wrap = true;
        this._title.clutter_text.ellipsize = Pango.EllipsizeMode.NONE;
        this._title.clutter_text.line_wrap_mode = Pango.WrapMode.WORD_CHAR;
        this._title.clutter_text.set_line_alignment(Pango.Alignment.RIGHT);
        this._body = label('island-toast-body');
        this._actions = new St.BoxLayout({style: 'spacing: 6px;', x_align: Clutter.ActorAlign.END});
        for (const child of [captionRow, this._title, this._body, this._actions])
            column.add_child(child);
        box.add_child(iconHolder);
        box.add_child(column);
        this.add_child(box);
    }

    // Keeps showing the last toast while it fades out.
    update(logic) {
        const toast = logic.currentToast;
        if (!toast || toast === this._toast)
            return;
        this._toast = toast;
        this._emoji.visible = !!toast.emoji;
        this._icon.visible = !toast.emoji;
        this._emoji.child.text = toast.emoji ?? '';
        if (toast.gicon)
            this._icon.gicon = toast.gicon;
        else
            this._icon.icon_name = toast.iconName ?? 'preferences-system-notifications-symbolic';
        const accent = toast.accent || '';
        this._dot.visible = !!accent;
        this._dot.style = `background-color: ${accent || '#a1a1a6'}; border-radius: 3px;`;
        this._caption.style = `color: ${accent || '#a1a1a6'};`;
        this._caption.text = toast.caption ?? '';
        this._caption.visible = !!toast.caption;
        this._title.text = toast.title ?? '';
        this._title.clutter_text.set_line_alignment(toast.arabic ? Pango.Alignment.RIGHT : Pango.Alignment.LEFT);
        // Arabic sits on the right: the labels fill the row, and St aligns lines by CSS.
        for (const text of [this._title, this._body]) {
            text.x_expand = !!toast.arabic;
            text.x_align = toast.arabic ? Clutter.ActorAlign.END : Clutter.ActorAlign.START;
            text.style = toast.arabic ? 'text-align: right;' : '';
        }
        const lines = toast.arabic ? Math.min(4, Math.max(1, Math.ceil((toast.title ?? '').length / 42))) : 1;
        this.height = Math.max(78, 40 + 22 * lines) + ((toast.actions ?? []).length ? 34 : 0);
        this._body.text = toast.body ?? '';
        this._body.visible = !!toast.body;
        // The buttons are built once per message (update runs every clock tick; rebuilding them
        // would flicker and lose clicks).
        if (this._actionsFor !== toast) {
            this._actionsFor = toast;
            for (const child of this._actions.get_children())
                child.destroy();
            for (const action of toast.actions ?? []) {
                const button = makeChip(action.label, () => this._logic.handleToastAction(action.name));
                this._actions.add_child(button);
            }
        }
        this._actions.visible = (toast.actions ?? []).length > 0;
    }
});

// ------------------------------------------------------------ expanded
export const ExpandedFace = GObject.registerClass(
class ExpandedFace extends Face {
    _init(logic) {
        super._init('expanded', 440, 232, {layout_manager: new Clutter.BinLayout()});
        this._logic = logic;
        const column = verticalBox({x_expand: true, y_expand: true,
            style_class: 'island-expanded'});
        column.add_child(this._buildMusic());
        this._today = new TodayPanel({logic, dayInfo: logic.dayInfo, dailyLog: logic.dailyLog,
            clipboard: logic.clipboard});
        column.add_child(this._today);
        this._toggleRow = new TogglesRow({toggles: logic.toggles, focus: logic.focus});
        column.add_child(this._toggleRow);
        column.add_child(this._buildBottomRow());
        this._counter = this._buildCounter();
        column.add_child(this._counter);
        this.add_child(column);
    }

    _buildCounter() {
        const logic = this._logic;
        const column = verticalBox({x_expand: true, y_expand: true, style: 'spacing: 6px;'});
        this._counterHeader = label('island-expanded-title', {x_align: Clutter.ActorAlign.CENTER});
        // A fixed width (the page minus its padding) so long adhkar wrap, centred.
        this._counterText = label('island-adhkar-text', {width: 396, x_align: Clutter.ActorAlign.CENTER});
        this._counterText.clutter_text.line_wrap = true;
        this._counterText.clutter_text.ellipsize = Pango.EllipsizeMode.NONE;
        this._counterText.clutter_text.line_wrap_mode = Pango.WrapMode.WORD_CHAR;
        this._counterText.clutter_text.set_line_alignment(Pango.Alignment.CENTER);
        // A scroll view needs a scrollable child (a box), not a bare label.
        const textBox = verticalBox({x_expand: true});
        textBox.add_child(this._counterText);
        const scroll = new St.ScrollView({hscrollbar_policy: St.PolicyType.NEVER,
            vscrollbar_policy: St.PolicyType.AUTOMATIC, x_expand: true, y_expand: true});
        // Not reactive: a click on the text is a tap that the island counts, and the island
        // scrolls the text itself (scrollCounter) when the wheel turns.
        scroll.reactive = false;
        scroll.set_child(textBox);
        this._counterScroll = scroll;
        const count = new St.BoxLayout({style: 'spacing: 6px;', x_align: Clutter.ActorAlign.CENTER});
        this._counterRing = new ProgressRing(COLORS.green);
        this._counterCount = label('island-expanded-title');
        count.add_child(this._counterRing);
        count.add_child(this._counterCount);
        const buttons = new St.BoxLayout({style: 'spacing: 8px;', x_align: Clutter.ActorAlign.CENTER});
        buttons.add_child(makeChip(_('Skip'), () => logic.adhkarSkip()));
        buttons.add_child(makeChip(_('Close'), () => logic.closeAdhkar()));
        for (const child of [this._counterHeader, scroll, count, buttons])
            column.add_child(child);
        this._counterControls = [count, buttons];
        return column;
    }

    _buildMusic() {
        const logic = this._logic;
        this._music = verticalBox({style: 'spacing: 6px;'});

        const top = new St.BoxLayout({style: 'spacing: 14px;'});
        this._art = new AlbumArt(64, 14);
        const artButton = new St.Button({child: this._art});
        artButton.connect('clicked', () => logic.music.raise());
        const names = verticalBox({x_expand: true, y_align: Clutter.ActorAlign.CENTER});
        this._title = label('island-expanded-title');
        this._artist = label('island-expanded-artist');
        names.add_child(this._title);
        names.add_child(this._artist);
        this._bars = new EqBars();
        this._bars.y_align = Clutter.ActorAlign.START;
        for (const child of [artButton, names, this._bars])
            top.add_child(child);

        this._lyric = label('island-lyric', {x_align: Clutter.ActorAlign.CENTER});

        const progress = new St.BoxLayout({style_class: 'island-progress-row'});
        this._elapsed = label('island-time-small');
        this._seekBar = new LevelBar(5, {x_expand: true});
        this._seek = new St.Bin({x_expand: true, height: 14, reactive: true, child: this._seekBar,
            y_align: Clutter.ActorAlign.CENTER});
        this._seek.connect('button-release-event', (actor, event) => {
            const [x] = actor.transform_stage_point(...event.get_coords());
            logic.seekTo(Math.max(0, Math.min(1, x / actor.width)));
            return Clutter.EVENT_STOP;
        });
        this._remaining = label('island-time-small');
        for (const child of [this._elapsed, this._seek, this._remaining])
            progress.add_child(child);

        const controls = new St.BoxLayout({style: 'spacing: 22px;', x_align: Clutter.ActorAlign.CENTER});
        this._playButton = makeIconButton('media-playback-start-symbolic', 26, true, () => logic.playPause());
        controls.add_child(makeIconButton('media-skip-backward-symbolic', 22, false, () => logic.music.previous()));
        controls.add_child(this._playButton);
        controls.add_child(makeIconButton('media-skip-forward-symbolic', 22, false, () => logic.music.next()));

        for (const child of [top, this._lyric, progress, controls])
            this._music.add_child(child);
        return this._music;
    }

    _buildBottomRow() {
        const logic = this._logic;
        const row = new St.BoxLayout({style: 'spacing: 8px;'});
        this._battery = new MiniBattery();
        this._batteryText = label('island-expanded-battery');
        row.add_child(this._battery);
        row.add_child(this._batteryText);
        row.add_child(spacer());
        this._adhkarChip = makeChip('', () => logic.openAdhkar(logic.adhkarWindow || 'tasbeeh'));
        row.add_child(this._adhkarChip);
        this._focusChip = makeChip('', () => (logic.focus.phase ? logic.focus.stop() : logic.focus.start()));
        row.add_child(this._focusChip);
        this._timerChips = TIMER_MINUTES.map(minutes => {
            const chip = makeChip(_('%d min').format(minutes), () => logic.startTimer(minutes));
            row.add_child(chip);
            return chip;
        });
        this._cancelChip = makeChip('', () => logic.cancelTimer());
        this._cancelChip.add_style_class_name('island-chip-timer');
        row.add_child(this._cancelChip);
        return row;
    }

    update(logic, view) {
        const {music} = logic;
        this.height = view.expandedHeight;
        this._counter.visible = logic.adhkarPanel;
        this._music.visible = !logic.adhkarPanel && logic.hasPlayer;
        this._today.visible = !logic.adhkarPanel && !logic.hasPlayer;
        this._toggleRow.visible = !logic.adhkarPanel;
        if (logic.adhkarPanel)
            this._updateCounter(logic);
        else if (logic.hasPlayer)
            this._updateMusic(logic, view);
        else
            this._today.update();
        if (!logic.adhkarPanel)
            this._toggleRow.update();

        const percent = logic.batteryPercent;
        this._battery.visible = percent >= 0;
        this._battery.setState(percent, !!logic.pluggedIn);
        setText(this._batteryText, percent >= 0 ? `${percent}%` : '');
        this._batteryText.style = `color: ${logic.pluggedIn ? COLORS.green : '#ffffff'};`;
        for (const chip of this._timerChips)
            chip.visible = !logic.timerRunning && !logic.adhkarPanel;
        this._adhkarChip.visible = logic.adhkarOn && !logic.adhkarPanel;
        this._adhkarChip.label = logic.adhkarWindow === 'morning' ? 'أذكار الصباح'
            : logic.adhkarWindow === 'evening' ? 'أذكار المساء' : 'تسبيح';
        this._cancelChip.visible = logic.timerRunning && !logic.adhkarPanel;
        this._focusChip.visible = !logic.adhkarPanel;
        this._focusChip.label = logic.focus.phase ? _('Stop focus') : _('Focus');
        this._focusChip.style = `color: ${logic.focus.phase ? '#ff453a' : '#ff9f8a'};`;
        this._cancelChip.label = _('Cancel timer · %s').format(logic.formatSeconds(logic.timerRemaining));
    }

    _updateCounter(logic) {
        for (const control of this._counterControls)
            control.visible = !logic.adhkarDone;
        if (logic.adhkarDone) {
            this._counterHeader.text = '';
            this._counterText.text = logic.adhkarDone;
            this._counterText.style = `font-size: ${24 / 13}em; text-align: center;`;
            this._counterCount.text = '';
            return;
        }
        const state = logic.adhkarState;
        const item = state.set[state.index];
        if (!state)
            return;
        const name = state.kind === 'morning' ? _('Morning adhkar') : state.kind === 'evening' ? _('Evening adhkar')
            : state.kind === 'tasbeeh' ? _('Tasbeeh') : _('Dhikr');
        this._counterHeader.text = `${name} · ${_('%d of %d').format(state.index + 1, state.set.length)}`;
        this._counterText.text = item.text;
        this._counterText.style = `font-size: ${AdhkarRules.fontSizeFor(item.text.length, 21) / 13}em; text-align: center;`;
        this._counterRing.setValue(state.count / item.count);
        this._counterCount.text = `${state.count}/${item.count} · ${item.countLabel}`;
    }

    scrollCounter(delta) {
        this._counterScroll.vadjustment.value = Math.max(0,
            Math.min(this._counterScroll.vadjustment.upper, this._counterScroll.vadjustment.value + delta * 28));
    }

    _updateMusic(logic, view) {
        const {music} = logic;
        const accent = view.musicAccent;
        this._art.setArt(music.artPath, music.playerGicon);
        setText(this._title, music.title);
        setText(this._artist, music.artist);
        this._bars.setActive(logic.isPlaying && this.shown);
        this._bars.setColor(accent);
        const lyric = view.currentLyric;
        this._lyric.visible = view.hasLyrics;
        if (this._lyric.text !== (lyric || '♪')) {
            this._lyric.text = lyric || '♪';
            this._lyric.opacity = 50;
            this._lyric.ease({opacity: 255, duration: 150});
        }
        this._lyric.style = `color: ${accent};`;

        const position = logic.position;
        setText(this._elapsed, logic.formatSeconds(position / 1e6));
        setText(this._remaining, music.length > 0 ? `-${logic.formatSeconds((music.length - position) / 1e6)}` : '');
        this._seek.reactive = music.canSeek;
        this._seekBar.setFraction(music.length > 0 ? position / music.length : 0);
        this._seekBar.setColor(accent);
        this._playButton.child.icon_name = logic.isPlaying ? 'media-playback-pause-symbolic' : 'media-playback-start-symbolic';
    }
});
