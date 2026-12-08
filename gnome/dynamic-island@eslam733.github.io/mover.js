/*
 * Moving the island with the mouse: press and hold it for half a second, then drag. It stays
 * where you let go (saved as an offset from its usual spot under the top bar). A quick drag still
 * opens or closes it, because moving the mouse during the hold cancels it.
 */
import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';

const HOLD_MS = 500;
const HOLD_SLOP = 4; // pixels the mouse may wander while holding
const LIFT_SCALE = 1.06; // the pill grows a little while it's being moved

export class Mover {
    // clamp([dx, dy]) keeps an offset on screen; onMove() re-places the pill.
    constructor({actor, settings, clamp, onMove}) {
        this._actor = actor;
        this._settings = settings;
        this._clamp = clamp;
        this._onMove = onMove;
        this._holdId = 0;
        this._grab = null;
        this._live = null; // the offset while moving, before it is saved
    }

    destroy() {
        this._cancelHold();
        this._grab?.dismiss();
        this._grab = null;
    }

    get moving() {
        return this._grab !== null;
    }

    get offset() {
        return this._live ?? [this._settings.get_int('offset-x'), this._settings.get_int('offset-y')];
    }

    // A primary-button press: starts the hold.
    press(event) {
        this._cancelHold();
        this._pressAt = event.get_coords();
        this._holdId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, HOLD_MS, () => {
            this._holdId = 0;
            this._lift();
            return GLib.SOURCE_REMOVE;
        });
    }

    // True when the motion belongs to a move (the caller then ignores it).
    motion(event) {
        const [x, y] = event.get_coords();
        if (this.moving) {
            const [startX, startY] = this._startOffset;
            this._live = this._clamp([Math.round(startX + x - this._pressAt[0]),
                Math.round(startY + y - this._pressAt[1])]);
            this._onMove();
            return true;
        }
        if (this._holdId && Math.hypot(x - this._pressAt[0], y - this._pressAt[1]) > HOLD_SLOP)
            this._cancelHold();
        return false;
    }

    // True when the release ended a move (so it isn't a click).
    release() {
        this._cancelHold();
        if (!this.moving)
            return false;
        this._grab.dismiss();
        this._grab = null;
        const [dx, dy] = this._live;
        this._live = null;
        this._settings.set_int('offset-x', dx);
        this._settings.set_int('offset-y', dy);
        this._actor.ease({scale_x: 1, scale_y: 1, duration: 200, mode: Clutter.AnimationMode.EASE_OUT_BACK});
        return true;
    }

    // Back to the usual spot.
    reset() {
        this._settings.set_int('offset-x', 0);
        this._settings.set_int('offset-y', 0);
    }

    _lift() {
        // The grab keeps the mouse with the pill even when it moves faster than the pill.
        this._grab = global.stage.grab(this._actor);
        this._startOffset = this.offset;
        this._live = this._startOffset;
        this._actor.ease({scale_x: LIFT_SCALE, scale_y: LIFT_SCALE, duration: 150,
            mode: Clutter.AnimationMode.EASE_OUT_QUAD});
    }

    _cancelHold() {
        if (this._holdId)
            GLib.source_remove(this._holdId);
        this._holdId = 0;
    }
}
