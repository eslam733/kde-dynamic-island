/*
 * Health reminders (water, stand up, rest eyes, posture), as in the KDE version.
 * They pause while you're away (5 minutes without input, or the screen is locked) and while
 * a microphone is in use; a break of 5+ minutes counts as having stood up and rested.
 */
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {gettext as _} from 'resource:///org/gnome/shell/extensions/extension.js';

import {Timer} from './util.js';

const CHECK_MS = 30 * 1000;
const AWAY_AFTER_MS = 5 * 60 * 1000;
const WATER_GRACE_MS = 2 * 60 * 1000;
const REMINDER_TOAST_MS = 10000;

function reminderList() {
    return [
        {
            key: 'water', emoji: '💧', caption: _('Hydrate'), accent: '#64d2ff',
            titles: [_('Time for a glass of water'), _('Take a few sips of water'), _('Refill your water glass')],
            body: _('Staying hydrated keeps you focused'),
        },
        {
            key: 'stand', emoji: '🧍', caption: _('Move'), accent: '#30d158',
            titles: [_('Stand up and stretch'), _('Take a short walk'), _('Get up and move for 2 minutes')],
            body: _('Your back will thank you'),
        },
        {
            key: 'eyes', emoji: '👀', caption: _('Rest your eyes'), accent: '#bf5af2',
            titles: [_('Look at something far away for 20 seconds')],
            body: _('Blink a few times and relax your focus'),
        },
        {
            key: 'posture', emoji: '🪑', caption: _('Posture'), accent: '#ff9f0a',
            titles: [_('Check your posture')],
            body: _('Back straight, shoulders relaxed, screen at eye level'),
        },
    ];
}

export class Reminders {
    constructor(logic) {
        this._logic = logic;
        this._settings = logic.settings;
        this._reminders = reminderList();
        this._due = {}; // when each reminder is next due (ms since epoch)
        this._awaySince = 0;
        this._timer = new Timer(CHECK_MS, () => this._check(), true);

        this._settings.connectObject('changed', (_s, key) => {
            if (key.endsWith('-minutes') && !key.startsWith('prayer'))
                this._due = {};
            this._timer.setRunning(true);
        }, this);
        this._timer.setRunning(true);
    }

    destroy() {
        this._timer.stop();
        this._settings.disconnectObject(this);
    }

    _check() {
        const idleMs = global.backend.get_core_idle_monitor().get_idletime();
        const nowMs = Date.now();

        // No reminders while you're away; a break of 5+ minutes counts as having moved and rested.
        const paused = Main.sessionMode.isLocked || idleMs >= AWAY_AFTER_MS;
        this._logic.checkAdhkar(paused);
        if (paused) {
            if (!this._awaySince)
                this._awaySince = nowMs - idleMs;
            return;
        }
        if (this._awaySince) {
            this._awaySince = 0;
            for (const r of this._reminders) {
                if (r.key !== 'water')
                    delete this._due[r.key];
                else if (this._due.water)
                    this._due.water = Math.max(this._due.water, nowMs + WATER_GRACE_MS);
            }
        }

        // Probably in a call: try again on the next check.
        if (this._logic.audio.micActive || this._logic.focus?.phase === 'work')
            return;

        if (!this._settings.get_boolean('reminders-enabled'))
            return;

        for (const r of this._reminders) {
            const minutes = this._settings.get_int(`${r.key}-minutes`);
            if (minutes <= 0) {
                delete this._due[r.key];
                continue;
            }
            if (!this._due[r.key]) {
                this._due[r.key] = nowMs + minutes * 60 * 1000;
                continue;
            }
            if (nowMs >= this._due[r.key]) {
                this._due[r.key] = nowMs + minutes * 60 * 1000;
                this._show(r);
                return; // one at a time; the next one waits for the next check
            }
        }
    }

    _show(r) {
        this._logic.pushToast({
            emoji: r.emoji,
            caption: r.caption,
            title: r.titles[Math.floor(Math.random() * r.titles.length)],
            body: r.body,
            accent: r.accent,
            duration: REMINDER_TOAST_MS,
        });
    }
}
