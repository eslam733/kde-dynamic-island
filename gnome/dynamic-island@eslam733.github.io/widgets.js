// The island's small building blocks (St/Clutter versions of the KDE build's QML components).
import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import Meta from 'gi://Meta';
import St from 'gi://St';

function rgb(hex) {
    const n = parseInt(hex.slice(1), 16);
    return [(n >> 16 & 255) / 255, (n >> 8 & 255) / 255, (n & 255) / 255];
}

function roundedRect(cr, x, y, w, h, r) {
    cr.newSubPath();
    cr.arc(x + w - r, y + r, r, -Math.PI / 2, 0);
    cr.arc(x + w - r, y + h - r, r, 0, Math.PI / 2);
    cr.arc(x + r, y + h - r, r, Math.PI / 2, Math.PI);
    cr.arc(x + r, y + r, r, Math.PI, 3 * Math.PI / 2);
    cr.closePath();
}

// A small iPhone-style battery: green while charging, red when low.
export const MiniBattery = GObject.registerClass(
class MiniBattery extends St.DrawingArea {
    _init() {
        super._init({width: 23, height: 11, y_align: Clutter.ActorAlign.CENTER});
        this._percent = 0;
        this._charging = false;
    }

    setState(percent, charging) {
        if (percent === this._percent && charging === this._charging)
            return;
        this._percent = percent;
        this._charging = charging;
        this.queue_repaint();
    }

    vfunc_repaint() {
        const cr = this.get_context();
        const grey = rgb('#8e8e93');
        cr.setSourceRGB(...grey);
        cr.setLineWidth(1);
        roundedRect(cr, 0.5, 0.5, 20, 10, 3);
        cr.stroke();

        const fill = this._charging ? '#30d158' : this._percent <= 20 ? '#ff453a' : '#ffffff';
        cr.setSourceRGB(...rgb(fill));
        roundedRect(cr, 2, 2, Math.max(1, 17 * Math.min(100, this._percent) / 100), 7, 1.5);
        cr.fill();

        cr.setSourceRGB(...grey);
        roundedRect(cr, 22, 3.5, 1.5, 4, 0.75);
        cr.fill();
        cr.$dispose();
    }
});

// A thin ring that empties as the timer runs down.
export const ProgressRing = GObject.registerClass(
class ProgressRing extends St.DrawingArea {
    _init(color) {
        super._init({width: 18, height: 18, y_align: Clutter.ActorAlign.CENTER});
        this._color = rgb(color);
        this._value = 0;
    }

    setColor(color) {
        const next = rgb(color);
        if (next.join() !== this._color.join()) {
            this._color = next;
            this.queue_repaint();
        }
    }

    setValue(value) {
        const clamped = Math.max(0, Math.min(1, value));
        if (clamped === this._value)
            return;
        this._value = clamped;
        this.queue_repaint();
    }

    vfunc_repaint() {
        const cr = this.get_context();
        const [w, h] = this.get_surface_size();
        const r = Math.min(w, h) / 2 - 2;
        cr.setLineWidth(2.5);
        cr.setLineCap(1); // round
        cr.setSourceRGBA(...this._color, 0.25);
        cr.arc(w / 2, h / 2, r, 0, 2 * Math.PI);
        cr.stroke();
        cr.setSourceRGBA(...this._color, 1);
        cr.arc(w / 2, h / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * this._value);
        cr.stroke();
        cr.$dispose();
    }
});

// Little equaliser bars that dance while music plays.
const BAR_STEPS = [[9, 14, 5, 12], [14, 6, 12, 8], [6, 12, 15, 7], [12, 7, 10, 15]];
const BAR_DURATIONS = [[190, 210, 170, 230], [23, 17, 29, 11]]; // base + index * extra

export const EqBars = GObject.registerClass(
class EqBars extends St.BoxLayout {
    _init() {
        super._init({style: 'spacing: 2px;', height: 16, y_align: Clutter.ActorAlign.CENTER});
        this._color = '#ffffff';
        this._active = false;
        this._bars = BAR_STEPS.map(() => {
            const bar = new St.Widget({width: 3, height: 3, y_align: Clutter.ActorAlign.CENTER});
            this.add_child(bar);
            return bar;
        });
        this._paint();
        // Animations on hidden actors finish at once, so the dance starts once on screen.
        this.connect('notify::mapped', () => this._restartDance());
    }

    setColor(color) {
        if (color !== this._color) {
            this._color = color;
            this._paint();
        }
    }

    _paint() {
        for (const bar of this._bars)
            bar.set_style(`background-color: ${this._color}; border-radius: 1.5px;`);
    }

    setActive(active) {
        if (active === this._active)
            return;
        this._active = active;
        this._restartDance();
    }

    // With animations turned off the bars stand still (a finished-at-once ease would loop).
    get _dancing() {
        return this._active && this.mapped && St.Settings.get().enable_animations;
    }

    _restartDance() {
        this._bars.forEach((bar, i) => {
            bar.remove_all_transitions();
            if (this._dancing)
                this._step(bar, i, 0);
            else
                bar.height = this._active ? BAR_STEPS[i][0] : 3;
        });
    }

    _step(bar, index, step) {
        bar.ease({
            height: BAR_STEPS[index][step],
            duration: BAR_DURATIONS[0][step] + index * BAR_DURATIONS[1][step],
            mode: Clutter.AnimationMode.EASE_IN_OUT_SINE,
            onStopped: finished => {
                if (finished && this._dancing)
                    this._step(bar, index, (step + 1) % 4);
            },
        });
    }
});

// One line of text that slides slowly to show the rest when it doesn't fit, pausing at each
// end; the edges fade into the pill's black.
const MARQUEE_HEIGHT = 18;
const MARQUEE_MS_PER_PX = 28;

export const Marquee = GObject.registerClass(
class Marquee extends St.Widget {
    _init(params = {}) {
        super._init({clip_to_allocation: true, height: MARQUEE_HEIGHT, ...params});
        this._row = new St.BoxLayout({style: 'spacing: 6px;', height: MARQUEE_HEIGHT});
        this._title = new St.Label({style_class: 'island-marquee-title', y_align: Clutter.ActorAlign.CENTER});
        this._secondary = new St.Label({style_class: 'island-marquee-secondary', y_align: Clutter.ActorAlign.CENTER});
        this._row.add_child(this._title);
        this._row.add_child(this._secondary);
        this.add_child(this._row);
        this._rightFade = new St.Widget({style_class: 'island-fade-right', width: 14, height: MARQUEE_HEIGHT});
        this._leftFade = new St.Widget({style_class: 'island-fade-left', width: 10, height: MARQUEE_HEIGHT});
        this.add_child(this._rightFade);
        this.add_child(this._leftFade);
        this._running = false;
        this._allocatedWidth = 0;
        this.connect('notify::mapped', () => this._restart());
        this.connect('destroy', () => {
            this._cancelLater();
            this._cancelPause();
        });
    }

    // Restart the slide when the room changes (after layout, not in the middle of it).
    vfunc_allocate(box) {
        super.vfunc_allocate(box);
        const width = box.get_width();
        if (width === this._allocatedWidth || this._laterId)
            return;
        this._laterId = global.compositor.get_laters().add(Meta.LaterType.BEFORE_REDRAW, () => {
            this._laterId = 0;
            this._allocatedWidth = this.allocation.get_width();
            this._restart();
            return GLib.SOURCE_REMOVE;
        });
    }

    _cancelLater() {
        if (this._laterId)
            global.compositor.get_laters().remove(this._laterId);
        this._laterId = 0;
    }

    // Takes whatever room the layout gives it instead of the text's full width.
    vfunc_get_preferred_width(_forHeight) {
        return [0, 0];
    }

    setText(text, secondaryText = '') {
        const secondary = secondaryText ? `· ${secondaryText}` : '';
        if (text === this._title.text && secondary === this._secondary.text)
            return;
        this._title.text = text;
        this._secondary.text = secondary;
        this._secondary.visible = !!secondary;
        this._restart();
    }

    // Taller for a bigger font; the edge fades match the pill's background (transparency setting).
    setLook(height, backgroundAlpha) {
        for (const actor of [this, this._row, this._rightFade, this._leftFade])
            actor.height = height;
        const look = `${height}:${backgroundAlpha}`;
        if (look === this._look)
            return;
        this._look = look;
        const solid = `rgba(0, 0, 0, ${backgroundAlpha})`;
        this._rightFade.style = `background-gradient-end: ${solid};`;
        this._leftFade.style = `background-gradient-start: ${solid};`;
    }

    setRunning(running) {
        if (running !== this._running) {
            this._running = running;
            this._restart();
        }
    }

    _restart() {
        this._cancelPause();
        this._row.remove_all_transitions();
        this._row.translation_x = 0;
        const [, natural] = this._row.get_preferred_width(-1);
        const width = this._allocatedWidth;
        const travel = Math.max(0, natural - width);
        this._rightFade.visible = travel > 0;
        this._rightFade.x = width - this._rightFade.width;
        this._leftFade.visible = false;
        this._travel = travel;
        if (width > 0)
            this._pauseThenSlide(true);
    }

    // Each slide starts from a timer, so a slide that ends at once can't loop on itself.
    _pauseThenSlide(towardsEnd) {
        this._cancelPause();
        if (!this._running || !this.mapped || this._travel <= 0 || !St.Settings.get().enable_animations)
            return;
        this._pauseId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, towardsEnd ? 1800 : 1400, () => {
            this._pauseId = 0;
            this._slide(towardsEnd);
            return GLib.SOURCE_REMOVE;
        });
    }

    _cancelPause() {
        if (this._pauseId)
            GLib.source_remove(this._pauseId);
        this._pauseId = 0;
    }

    _slide(towardsEnd) {
        this._leftFade.visible = !towardsEnd;
        this._row.ease({
            translation_x: towardsEnd ? -this._travel : 0,
            duration: this._travel * MARQUEE_MS_PER_PX,
            mode: Clutter.AnimationMode.EASE_IN_OUT_SINE,
            onStopped: finished => {
                this._leftFade.visible = towardsEnd;
                if (finished)
                    this._pauseThenSlide(!towardsEnd);
            },
        });
    }
});

// A thin rounded bar filled from the left (volume level, song progress).
export const LevelBar = GObject.registerClass(
class LevelBar extends St.Widget {
    _init(height, params = {}) {
        super._init({style_class: 'island-level-track', height, y_align: Clutter.ActorAlign.CENTER, ...params});
        this._fill = new St.Widget({style_class: 'island-level-fill'});
        this.add_child(this._fill);
        this._fraction = 0;
    }

    setFraction(fraction) {
        const clamped = Math.max(0, Math.min(1, fraction));
        if (clamped !== this._fraction) {
            this._fraction = clamped;
            this.queue_relayout();
        }
    }

    setColor(color) {
        const style = `background-color: ${color};`;
        if (this._fill.style !== style)
            this._fill.style = style;
    }

    vfunc_allocate(box) {
        this.set_allocation(box);
        const fillBox = new Clutter.ActorBox({
            x1: 0, y1: 0, x2: Math.round(box.get_width() * this._fraction), y2: box.get_height(),
        });
        this._fill.allocate(fillBox);
    }
});

// Album art with rounded corners, falling back to the player's icon while there is no picture.
export const AlbumArt = GObject.registerClass(
class AlbumArt extends St.Widget {
    _init(size, radius) {
        super._init({
            width: size, height: size, y_align: Clutter.ActorAlign.CENTER,
            layout_manager: new Clutter.BinLayout(),
        });
        this._radius = radius;
        this._fallback = new St.Icon({icon_size: size, fallback_icon_name: 'audio-x-generic-symbolic'});
        this.add_child(this._fallback);
        this._path = null;
        this.setArt('', null);
    }

    setArt(path, fallbackGicon) {
        this._fallback.gicon = fallbackGicon;
        if (path === this._path)
            return;
        this._path = path;
        this._fallback.visible = !path;
        const image = path ? `background-image: url("${path.replace(/"/g, '\\"')}"); background-size: cover;` : '';
        this.set_style(`border-radius: ${this._radius}px; ${image}`);
    }
});

// A small rounded pill button (timer shortcuts).
export function makeChip(text, onClicked) {
    const chip = new St.Button({style_class: 'island-chip', label: text, y_align: Clutter.ActorAlign.CENTER});
    chip.connect('clicked', () => onClicked());
    return chip;
}

// A round icon button for the music controls; the prominent one (play/pause) is white, like iOS.
export function makeIconButton(iconName, size, prominent, onClicked) {
    const button = new St.Button({
        style_class: prominent ? 'island-icon-button prominent' : 'island-icon-button',
        width: size * 2,
        height: size * 2,
        child: new St.Icon({icon_name: iconName, icon_size: size}),
    });
    button.connect('clicked', () => onClicked());
    return button;
}

// ------------------------------------------------------------ layout helpers
// GNOME 51 removed St.BoxLayout's `vertical`; `orientation` replaced it in GNOME 48.
let verticalProps = null;
export function verticalBox(params) {
    if (!verticalProps) {
        try {
            new St.BoxLayout({orientation: Clutter.Orientation.VERTICAL}).destroy();
            verticalProps = {orientation: Clutter.Orientation.VERTICAL};
        } catch (e) {
            verticalProps = {vertical: true};
        }
    }
    return new St.BoxLayout({...params, ...verticalProps});
}

export function label(styleClass, params = {}) {
    return new St.Label({style_class: styleClass, y_align: Clutter.ActorAlign.CENTER, ...params});
}

export function spacer() {
    return new St.Widget({x_expand: true});
}

export function setText(actor, text) {
    if (actor.text !== text)
        actor.text = text;
}

// A round quick toggle (Wi-Fi, Bluetooth, ...): coloured when on, grey when off.
export function makeToggle(iconName, onColor, onClicked) {
    const button = new St.Button({style_class: 'island-toggle', width: 34, height: 34,
        child: new St.Icon({icon_name: iconName, icon_size: 18})});
    button._onColor = onColor;
    button.connect('clicked', () => onClicked());
    return button;
}

export function setToggle(button, on, iconName) {
    const style = on ? `background-color: ${button._onColor};` : '';
    if (button.style !== style)
        button.style = style;
    if (iconName && button.child.icon_name !== iconName)
        button.child.icon_name = iconName;
}
