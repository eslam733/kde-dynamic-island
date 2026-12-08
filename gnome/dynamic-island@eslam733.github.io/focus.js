/*
 * The focus timer and quiet mode, as in the KDE build.
 * Focus: 25 minutes of work, then a 5-minute break, repeating until stopped (focus-minutes,
 * focus-break-minutes). During work and in quiet mode, everyday notifications wait and are shown
 * afterwards; urgent ones (red) still come through.
 */
import {gettext as _, ngettext} from 'resource:///org/gnome/shell/extensions/extension.js';

import {COLORS, SOUNDS} from './logic.js';
import {playSound} from './util.js';

export class Focus {
    constructor(logic) {
        this._logic = logic;
        this._settings = logic.settings;
        this.phase = ''; // '', 'work' or 'break'
        this.end = 0;
        this.rounds = 0;
        this.quiet = false;
        this._held = [];
        this.heldInFullScreen = false;
    }

    get _workMinutes() {
        return this._settings.get_int('focus-minutes') || 25; // 0 means the default
    }

    get _breakMinutes() {
        return this._settings.get_int('focus-break-minutes') || 5;
    }

    get remaining() {
        return this.phase ? Math.max(0, Math.ceil((this.end - this._logic.now) / 1000)) : 0;
    }

    get total() {
        return (this.phase === 'work' ? this._workMinutes : this._breakMinutes) * 60;
    }

    get holding() {
        return this.phase === 'work' || this.quiet;
    }

    start() {
        this.rounds = 0;
        this._enter('work');
        this._logic.setExpanded(false);
    }

    stop() {
        this.phase = '';
        this._releaseHeld();
        this._logic.emit('changed');
    }

    toggleQuiet() {
        this.quiet = !this.quiet;
        if (!this.quiet)
            this._releaseHeld();
        this._logic.emit('changed');
    }

    // Anything shown while a film or game is full screen waits, except calls and urgent alerts.
    holdForFullScreen(toast) {
        if (toast.accent === COLORS.red || toast.emoji === '📞')
            return false;
        this._held.push(toast);
        this.heldInFullScreen = true;
        return true;
    }

    // Full screen ended: show what waited, unless focus or quiet mode still holds it.
    fullScreenEnded() {
        if (!this.holding)
            this._releaseHeld();
    }

    // A notification that should wait: true when it was held.
    hold(toast) {
        if (!this.holding || toast.accent === COLORS.red)
            return false;
        this._held.push(toast);
        return true;
    }

    _enter(phase) {
        this.phase = phase;
        this.end = Date.now() + (phase === 'work' ? this._workMinutes : this._breakMinutes) * 60000;
        this._logic.now = Date.now();
        this._logic.emit('changed');
    }

    // Called on every clock tick: moves between work and break.
    tick() {
        if (!this.phase || this.remaining > 0)
            return;
        playSound(`${SOUNDS}/complete.oga`);
        if (this.phase === 'work') {
            this.rounds++;
            this._enter('break');
            const minutes = this._breakMinutes;
            this._logic.pushToast({
                emoji: '☕', caption: _('Break'), title: _('Time for a %d-minute break').format(minutes),
                body: ngettext('%d focus round done', '%d focus rounds done', this.rounds).format(this.rounds),
                accent: COLORS.green, duration: 8000,
            });
            this._releaseHeld();
        } else {
            this._enter('work');
            this._logic.pushToast({
                emoji: '🎯', caption: _('Focus'), title: _('Back to focus for %d minutes').format(this._workMinutes),
                accent: COLORS.red, duration: 6000,
            });
        }
    }

    _releaseHeld() {
        if (this._logic.fullScreen)
            return;
        const held = this._held;
        const caption = this.heldInFullScreen ? _('While in full screen') : _('While you focused');
        this._held = [];
        this.heldInFullScreen = false;
        if (held.length === 1) {
            this._logic.pushToast(held[0]);
        } else if (held.length > 1) {
            this._logic.pushToast({
                iconName: 'preferences-system-notifications-symbolic',
                caption,
                title: ngettext('%d notification', '%d notifications', held.length).format(held.length),
                body: held.slice(0, 3).map(t => t.caption || t.title).join(', '),
                accent: COLORS.blue,
                duration: 8000,
            });
        }
    }
}
