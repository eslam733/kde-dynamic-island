/*
 * The black pill that morphs between modes (the GNOME port of IslandView.qml and
 * IslandMouseArea.qml). It sits at the top centre of the primary monitor, just under the top bar.
 *
 * Mouse: click opens it (or opens a notification), right-click dismisses, middle-click
 * plays/pauses, scrolling changes the volume, sideways scrolling slides a notification away,
 * dragging down opens it and dragging up closes it. Press and hold, then drag, to move it;
 * double-click to put it back (mover.js).
 */
import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GObject from 'gi://GObject';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import {gettext as _} from 'resource:///org/gnome/shell/extensions/extension.js';

import {accentForArt} from './artColor.js';
import * as IslandStyle from './islandStyle.js';
import {COLORS} from './logic.js';
import {ExpandedFace, FocusFace, IdleFace, MusicFace, OsdFace, TimerFace, ToastFace, idleWidth} from './faces.js';
import {TodayPanel} from './panel.js';
import {Mover} from './mover.js';

const MORPH_MS = 420;
const MIC_DOT_ROOM = 18;
const DRAG_DISTANCE = 24;
const SWIPE_DISTANCE = 140;
const SWIPE_SCROLL = 2; // smooth-scroll units of sideways movement that count as a swipe
const RETURN_MS = 300;
const DOUBLE_CLICK_DISTANCE = 5; // px, Clutter's usual double-click distance
const DOUBLE_CLICK_MS = 600; // a click that opened the island this recently is undone by a double-click

function fadeTo(actor, opacity) {
    if (actor._fadeTarget !== opacity) {
        actor._fadeTarget = opacity;
        actor.ease({opacity, duration: 250});
    }
}

export const IslandView = GObject.registerClass(
class IslandView extends St.Widget {
    _init({logic, prayer, meetings, lyrics, settings}) {
        super._init({style_class: 'island-pill', reactive: true, track_hover: true, clip_to_allocation: true});
        this._logic = logic;
        this._prayer = prayer;
        this._meetings = meetings;
        this._lyrics = lyrics;
        this._settings = settings;
        this.set_pivot_point(0.5, 0);

        this._faces = [
            new IdleFace(this), new MusicFace(), new TimerFace(), new FocusFace(), new OsdFace(), new ToastFace(logic),
            new ExpandedFace(logic),
        ];
        for (const face of this._faces)
            this.add_child(face);
        this._micDot = new St.Widget({style_class: 'island-mic-dot', width: 8, height: 8, opacity: 0});
        this.add_child(this._micDot);

        this._target = null;
        this._sideways = 0;
        this._vertical = 0;
        this._press = null;
        this._mover = new Mover({
            actor: this, settings, clamp: offset => this._clampOffset(offset), onMove: () => this._place(),
        });

        this.connect('notify::hover', () => logic.setHovering(this.hover));
        this.connect('button-press-event', (_a, event) => this._onPress(event));
        this.connect('motion-event', (_a, event) => this._onMotion(event));
        this.connect('button-release-event', (_a, event) => this._onRelease(event));
        this.connect('scroll-event', (_a, event) => this._onScroll(event));

        logic.connectObject('changed', () => this.sync(), this);
        settings.connectObject('changed::top-margin', () => this._place(),
            'changed::offset-x', () => this._placeAfterMove(),
            'changed::offset-y', () => this._placeAfterMove(), this);
        Main.layoutManager.connectObject('monitors-changed', () => this._place(), this);
        Main.layoutManager.panelBox.connectObject('notify::height', () => this._place(), this);
        Main.overview.connectObject('showing', () => this._updateVisibility(),
            'hidden', () => this._updateVisibility(), this);
        Main.sessionMode.connectObject('updated', () => this._updateVisibility(), this);
        global.display.connectObject('in-fullscreen-changed', () => this._updateVisibility(), this);
        settings.connectObject('changed::hide-in-fullscreen', () => this._updateVisibility(), this);
        // Font size, island size and transparency (islandStyle.js, shared with the KDE build).
        settings.connectObject('changed::font-size', () => this._lookChanged(),
            'changed::island-size', () => this._lookChanged(),
            'changed::island-transparency', () => this._lookChanged(), this);

        // Receives input by default; GNOME 50 removed the affectsInputRegion option (it throws).
        Main.layoutManager.addTopChrome(this);
        this._lookChanged();
        this._updateVisibility();
    }

    destroy() {
        this._mover.destroy();
        for (const source of [this._logic, this._settings, Main.layoutManager, Main.layoutManager.panelBox,
            Main.overview, Main.sessionMode, global.display])
            source.disconnectObject(this);
        super.destroy();
    }

    // ------------------------------------------------------------ what to show
    get musicAccent() {
        return accentForArt(this._logic.music.artPath);
    }

    // The idle countdown: a meeting within its heads-up window comes before the next prayer.
    // { emoji, name, when, color } or null; the name may be shortened, `when` ("in 4m") never is.
    get upcoming() {
        const now = this._logic.now;
        const meeting = this._meetings.nextMeeting(now);
        const prayer = meeting ? null : this._prayer.idlePrayer(now);
        if (!meeting && !prayer)
            return null;
        const target = meeting ? meeting.start : prayer.time;
        const minutes = Math.max(0, Math.ceil((target.getTime() - now) / 60000));
        const when = minutes >= 60
            ? _('in %dh %dm').format(Math.floor(minutes / 60), minutes % 60)
            : _('in %dm').format(minutes);
        return meeting
            ? {emoji: '📅', name: meeting.title, when, color: '#7fd3ff'}
            : {emoji: '🕌', name: prayer.name, when, color: '#8ee6a3'};
    }

    get hasLyrics() {
        return this._lyrics.lines.length > 0;
    }

    get currentLyric() {
        return this._lyrics.currentLine(this._logic.position);
    }

    // The music panel grows a line when the song has synced lyrics; without music the panel
    // grows with today's meetings and copied texts. The quick toggles row comes on top of both.
    get expandedHeight() {
        if (this._logic.adhkarPanel)
            return 300;
        const toggles = 46;
        if (!this._logic.hasPlayer)
            return TodayPanel.heightFor(this._logic, this._logic.clipboard) + toggles;
        return (this.hasLyrics ? 256 : 232) + toggles;
    }

    get _showMicDot() {
        return this._logic.audio.micActive && this._logic.compactMode;
    }

    get _hiddenWhenIdle() {
        return this._logic.mode === 'idle' && this._logic.hideWhenIdle && !this._logic.audio.micActive;
    }

    // ------------------------------------------------------------ size settings
    // The island-size setting scales the pill and everything in it; the font-size setting
    // scales the text, and the pill grows to fit it (the same math as the KDE build).
    get _pillScale() {
        return IslandStyle.pillScale(this._settings.get_int('island-size'));
    }

    get _fontScale() {
        return IslandStyle.fontScale(this._settings.get_int('font-size'));
    }

    get pillAlpha() {
        return IslandStyle.pillAlpha(this._settings.get_int('island-transparency'));
    }

    _sc(px) {
        return IslandStyle.scalePx(px, this._pillScale);
    }

    // The music title line, in the face's own (unscaled) pixels: room for the font plus a little.
    get marqueeHeight() {
        const p = this._pillScale;
        return Math.round(Math.max(IslandStyle.scalePx(18, p), IslandStyle.scaleFont(13, this._fontScale) + 6) / p);
    }

    _lookChanged() {
        for (const face of this._faces)
            face.setContentScale(this._pillScale);
        // Jump to the new size (no spring) even if the mode is the same.
        for (const property of ['x', 'y', 'width', 'height'])
            this.remove_transition(property);
        this._target = null;
        this.sync();
    }

    // Each mode's size at 100% with the default font.
    _baseSize(mode) {
        switch (mode) {
        case 'music': return [320, 32];
        case 'timer': return [196, 32];
        case 'focus': return [210, 32];
        case 'osd': return [300, 38];
        // natural_height: what the face asked for, not the size it was last given
        case 'toast': return [400, this._faces.find(face => face.mode === 'toast').natural_height];
        case 'expanded': return [440, this.expandedHeight];
        default: return [idleWidth(this.upcoming), 30];
        }
    }

    // A mode's pill size with the size settings applied (no mic dot).
    _scaledSize(mode) {
        const [width, height] = this._baseSize(mode);
        const p = this._pillScale, f = this._fontScale;
        const panel = mode === 'toast' || mode === 'expanded';
        return [IslandStyle.scaledWidth(width, p, f),
            panel ? IslandStyle.scaledPanelHeight(height, p, f) : IslandStyle.compactHeight(height, p, f)];
    }

    _targetSize(mode) {
        if (mode === 'idle' && this._hiddenWhenIdle)
            return [this._sc(60), this._sc(8)];
        const [width, height] = this._scaledSize(mode);
        const withMic = ['idle', 'music', 'timer', 'focus'].includes(mode);
        return [width + (withMic && this._showMicDot ? this._sc(MIC_DOT_ROOM) : 0), height];
    }

    // The box a face is laid out in: the pill's size in the face's own pixels (it is drawn scaled).
    _faceSize(face) {
        const p = this._pillScale;
        const [width, height] = this._scaledSize(face.mode);
        return [Math.round(width / p), Math.round(height / p)];
    }

    get _targetRadius() {
        const mode = this._logic.mode;
        return mode === 'expanded' ? this._sc(32) : mode === 'toast' ? this._sc(28) : 999;
    }

    sync() {
        const logic = this._logic;
        const mode = logic.mode;
        for (const face of this._faces) {
            face.setShown(face.mode === mode && !(mode === 'idle' && this._hiddenWhenIdle));
            if (face.visible)
                face.update(logic, this);
        }
        fadeTo(this._micDot, this._showMicDot ? 255 : 0);
        fadeTo(this, this._hiddenWhenIdle ? 0 : 255);
        this._morphTo(this._targetSize(mode));
        this._updateRadius();
        this.queue_relayout();
        if (this._logic.fullScreen)   // a call or urgent alert shows over a full-screen film
            this._updateVisibility();
    }

    // ------------------------------------------------------------ shape & motion
    _morphTo([width, height]) {
        if (this._target && this._target[0] === width && this._target[1] === height)
            return;
        const previous = this._target;
        this._target = [width, height];
        if (!previous) {
            this.set_size(width, height);
            this._place();
            return;
        }
        // x and y move with the size (same easing), so the top centre stays put while it springs.
        const [x, y] = this._topLeft(width, height);
        this.ease({x, width, duration: MORPH_MS, mode: Clutter.AnimationMode.EASE_OUT_BACK});
        this.ease({y, height, duration: MORPH_MS + 40, mode: Clutter.AnimationMode.EASE_OUT_BACK,
            onStopped: () => this._updateRadius()});
        this.get_transition('height')?.connect('new-frame', () => this._updateRadius());
        this._jelly(width * height >= previous[0] * previous[1] ? 1 : -1);
    }

    // Besides springing to its new size, the pill squashes and stretches for a moment:
    // wider-and-flatter when it grows, narrower-and-taller when it shrinks.
    _jelly(direction) {
        this.ease({
            scale_x: 1 + 0.035 * direction,
            scale_y: 1 - 0.06 * direction,
            duration: 130,
            mode: Clutter.AnimationMode.EASE_OUT_QUAD,
            onComplete: () => this.ease({
                scale_x: 1, scale_y: 1, duration: 420, mode: Clutter.AnimationMode.EASE_OUT_ELASTIC,
            }),
        });
    }

    // The pill's look: its corners follow its height; the font-size and transparency settings.
    // The faces are drawn at the island-size scale, so their text is set 1/scale as big.
    _updateRadius() {
        const radius = Math.round(Math.min(this.height / 2, this._targetRadius));
        const fontPx = IslandStyle.clampFontSize(this._settings.get_int('font-size')) / this._pillScale;
        const alpha = this.pillAlpha;
        const style = `border-radius: ${radius}px; font-size: ${fontPx.toFixed(2)}px; ` +
            `background-color: rgba(0, 0, 0, ${alpha}); border-color: rgba(255, 255, 255, ${alpha < 0.2 ? 0.14 : 0.07});`;
        if (this.style !== style)
            this.style = style;
        const dot = this._sc(8);
        const dotStyle = `border-radius: ${dot / 2}px;`;
        if (this._micDot.style !== dotStyle)
            this._micDot.style = dotStyle;
    }

    // The faces sit at the pill's top centre at their own size; the mic dot at the right.
    vfunc_allocate(box) {
        this.set_allocation(box);
        const width = box.get_width();
        const offset = this._showMicDot && this._logic.mode === 'idle' ? -this._sc(MIC_DOT_ROOM) / 2 : 0;
        // Each face is scaled about its top centre, so centring its unscaled box centres it.
        for (const face of this._faces) {
            const [faceWidth, faceHeight] = this._faceSize(face);
            const x = Math.round(width / 2 + offset - faceWidth / 2);
            face.allocate(new Clutter.ActorBox({x1: x, y1: 0, x2: x + faceWidth, y2: faceHeight}));
        }
        const dot = this._sc(8);
        const dotX = width - this._sc(12) - dot;
        const dotY = Math.round((box.get_height() - dot) / 2);
        this._micDot.allocate(new Clutter.ActorBox({x1: dotX, y1: dotY, x2: dotX + dot, y2: dotY + dot}));
    }

    // The usual top centre: the middle of the primary monitor, just under the top bar.
    _homeTopCentre() {
        const monitor = Main.layoutManager.primaryMonitor;
        const top = Main.layoutManager.panelBox.visible ? Main.layoutManager.panelBox.height : 0;
        return [monitor.x + monitor.width / 2, monitor.y + top + this._settings.get_int('top-margin')];
    }

    // The top centre moved by `offset`, kept so a `width` × `height` pill stays on screen.
    _topCentre(width, height, offset = this._mover.offset) {
        const monitor = Main.layoutManager.primaryMonitor;
        const [homeX, homeY] = this._homeTopCentre();
        const clamp = (v, min, max) => Math.max(min, Math.min(Math.max(min, max), v));
        return [
            clamp(homeX + offset[0], monitor.x + width / 2, monitor.x + monitor.width - width / 2),
            clamp(homeY + offset[1], monitor.y, monitor.y + monitor.height - height),
        ];
    }

    _topLeft(width, height) {
        const [centreX, top] = this._topCentre(width, height);
        return [Math.round(centreX - width / 2), Math.round(top)];
    }

    _size() {
        return this._target ?? [this.width, this.height];
    }

    // The offset the pill can actually have at its current size.
    _clampOffset(offset) {
        const [homeX, homeY] = this._homeTopCentre();
        const [centreX, top] = this._topCentre(...this._size(), offset);
        return [Math.round(centreX - homeX), Math.round(top - homeY)];
    }

    _place() {
        if (!Main.layoutManager.primaryMonitor)
            return;
        this.remove_transition('x');
        this.remove_transition('y');
        this.set_position(...this._topLeft(...this._size()));
    }

    // A saved offset changed: glide there, unless it's the end of a drag (already in place).
    _placeAfterMove() {
        if (this._mover.moving || !Main.layoutManager.primaryMonitor)
            return;
        const [x, y] = this._topLeft(...this._size());
        this.ease({x, y, duration: RETURN_MS, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
    }

    // Hidden on the lock screen, in the overview, and while a film or game is full screen
    // (calls and urgent alerts still show then; other messages wait, see Focus).
    _updateVisibility() {
        const fullscreen = (Main.layoutManager.primaryMonitor?.inFullscreen ?? false) &&
            this._settings.get_boolean('hide-in-fullscreen');
        this._logic.setFullScreen(fullscreen);
        const urgent = this._logic.currentToast?.accent === COLORS.red || this._logic.currentToast?.emoji === '📞';
        this.visible = !Main.sessionMode.isLocked && !Main.overview.visible && (!fullscreen || urgent);
    }

    // ------------------------------------------------------------ mouse
    // The adhkar counter is what's showing (not a message over it).
    _counterOpen() {
        return this._logic.adhkarPanel && this._logic.mode === 'expanded';
    }

    // Whether the event is on one of the island's buttons (chips, music controls). Those get
    // the press and release themselves: on newer GNOME a button only clicks when its ancestors
    // let the events through.
    _onButton(event) {
        for (let actor = global.stage.get_event_actor(event); actor && actor !== this; actor = actor.get_parent()) {
            if (actor instanceof St.Button)
                return true;
        }
        return false;
    }

    _onPress(event) {
        if (this._onButton(event))
            return Clutter.EVENT_PROPAGATE;
        const primary = event.get_button() === Clutter.BUTTON_PRIMARY;
        // On the counter, quick taps are counts, not double-clicks.
        if (primary && !this._counterOpen() && this._isDoubleClick(event)) {
            this._returnHome();
            return Clutter.EVENT_STOP;
        }
        this._press = {y: event.get_coords()[1]};
        this._dragged = false;
        if (primary)
            this._mover.press(event);
        return Clutter.EVENT_STOP;
    }

    // Clutter no longer counts clicks, so compare with the previous primary press
    // (GNOME's double-click time and distance).
    _isDoubleClick(event) {
        const [x, y] = event.get_coords();
        const time = event.get_time();
        const previous = this._lastPrimaryPress;
        this._lastPrimaryPress = {x, y, time};
        if (!previous)
            return false;
        // GNOME's own double-click time (Clutter.Settings.get_default() is gone in GNOME 51).
        this._mouseSettings ??= new Gio.Settings({schema_id: 'org.gnome.desktop.peripherals.mouse'});
        const isDouble = time - previous.time <= this._mouseSettings.get_int('double-click') &&
            Math.hypot(x - previous.x, y - previous.y) <= DOUBLE_CLICK_DISTANCE;
        if (isDouble)
            this._lastPrimaryPress = null; // a third click starts over
        return isDouble;
    }

    // A double-click puts the island back where it started, closing it again if the first
    // click of the double-click opened it.
    _returnHome() {
        this._press = null;
        if (Date.now() - (this._openedByClickAt ?? 0) < DOUBLE_CLICK_MS)
            this._logic.setExpanded(false);
        this._mover.reset();
    }

    _onMotion(event) {
        if (this._mover.motion(event))
            return Clutter.EVENT_STOP;
        if (!this._press || this._dragged)
            return Clutter.EVENT_PROPAGATE;
        const dy = event.get_coords()[1] - this._press.y;
        if (Math.abs(dy) >= DRAG_DISTANCE) {
            this._dragged = true;
            this._gesture(dy > 0 ? 'down' : 'up');
        }
        return Clutter.EVENT_PROPAGATE;
    }

    _onRelease(event) {
        if (!this._press && this._onButton(event))
            return Clutter.EVENT_PROPAGATE;
        const wasPressed = !!this._press;
        this._press = null;
        if (this._mover.release())
            return Clutter.EVENT_STOP;
        if (wasPressed && !this._dragged && this._counterOpen() &&
            event.get_button() === Clutter.BUTTON_PRIMARY) {
            this._logic.adhkarTap();
            return Clutter.EVENT_STOP;
        }
        if (wasPressed && !this._dragged)
            this._click(event.get_button());
        return Clutter.EVENT_STOP;
    }

    _click(button) {
        const logic = this._logic;
        if (button === Clutter.BUTTON_MIDDLE)
            logic.playPause();
        else if (button === Clutter.BUTTON_SECONDARY)
            this._dismissOrClose();
        else if (button === Clutter.BUTTON_PRIMARY && logic.mode === 'toast')
            logic.activateToast();
        else if (button === Clutter.BUTTON_PRIMARY && logic.mode !== 'expanded')
            this._openByClick();
    }

    _openByClick() {
        this._openedByClickAt = Date.now();
        this._logic.openIsland();
    }

    _dismissOrClose() {
        if (this._logic.mode === 'toast')
            this._logic.dismissToast();
        else
            this._logic.setExpanded(false);
    }

    _gesture(direction) {
        if (direction === 'down' && !['toast', 'expanded'].includes(this._logic.mode))
            this._logic.openIsland();
        else if (direction === 'up')
            this._dismissOrClose();
    }

    _onScroll(event) {
        if (event.is_pointer_emulated())
            return Clutter.EVENT_STOP;
        let [dx, dy] = [0, 0];
        switch (event.get_scroll_direction()) {
        case Clutter.ScrollDirection.SMOOTH: [dx, dy] = event.get_scroll_delta(); break;
        case Clutter.ScrollDirection.UP: dy = -1; break;
        case Clutter.ScrollDirection.DOWN: dy = 1; break;
        case Clutter.ScrollDirection.LEFT: dx = -1; break;
        case Clutter.ScrollDirection.RIGHT: dx = 1; break;
        }
        // Touchpads send both directions at once; follow the stronger one.
        if (Math.abs(dx) > Math.abs(dy)) {
            this._sideways += dx;
            if (Math.abs(this._sideways) >= SWIPE_SCROLL && this._logic.mode === 'toast') {
                this._swipeAway(this._sideways > 0 ? 1 : -1);
                this._sideways = 0;
            }
            return Clutter.EVENT_STOP;
        }
        this._sideways = 0;
        if (this._counterOpen()) {
            this._faces.find(face => face.mode === 'expanded').scrollCounter(dy);
            return Clutter.EVENT_STOP;
        }
        this._vertical += dy;
        while (Math.abs(this._vertical) >= 1) {
            const step = this._vertical > 0 ? 1 : -1;
            this._logic.changeVolume(-step);
            this._vertical -= step;
        }
        return Clutter.EVENT_STOP;
    }

    // A sideways swipe slides the notification out before it is dismissed.
    _swipeAway(direction) {
        const face = this._faces.find(f => f.mode === 'toast');
        face.ease({
            translation_x: direction * SWIPE_DISTANCE,
            opacity: 0,
            duration: 180,
            mode: Clutter.AnimationMode.EASE_IN_CUBIC,
            onComplete: () => {
                this._logic.dismissToast();
                face.translation_x = 0;
                face.opacity = face.shown ? 255 : 0;
            },
        });
    }
});
