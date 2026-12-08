/*
 * Today's water, prayers and active time (the GNOME port of shared/contents/ui/DailyLog.qml).
 * Kept in the daily-log setting so it survives restarts, and started afresh each day.
 * After long stretches of work it suggests a break.
 */
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {gettext as _} from 'resource:///org/gnome/shell/extensions/extension.js';

import {Timer} from './util.js';

export const PRAYER_KEYS = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
const CHECK_MS = 30 * 1000;
const AWAY_AFTER_MS = 5 * 60 * 1000;
const IDLE_COUNTS_AS_ACTIVE_MS = 60 * 1000;
const MAX_STEP_MS = 60 * 1000; // a longer gap is sleep or suspend, not work
const NEXT_BREAK_EVERY_MS = 60 * 60 * 1000;
const DEFAULT_WATER_GOAL = 8;

function todayKey() {
    const d = new Date();
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}

export function formatDuration(ms) {
    const totalMinutes = Math.floor(ms / 60000);
    const h = Math.floor(totalMinutes / 60);
    const m = totalMinutes % 60;
    return h > 0 ? `${h}h ${String(m).padStart(2, '0')}m` : `${m}m`;
}

export class DailyLog {
    constructor(logic) {
        this._logic = logic;
        this._settings = logic.settings;
        this._lastActivity = Date.now();
        this._streakMs = 0;
        this._breaksSuggested = 0;
        this._load();
        this._timer = new Timer(CHECK_MS, () => this._recordActivity(), true);
        this._timer.start();
    }

    destroy() {
        this._timer.stop();
    }

    get waterGoal() {
        return this._settings.get_int('water-goal') || DEFAULT_WATER_GOAL; // 0 means the default
    }

    get prayedCount() {
        return PRAYER_KEYS.filter(key => this.prayed[key]).length;
    }

    addWater() {
        this._rollOver();
        this.water++;
        this._save();
    }

    togglePrayed(key) {
        if (!PRAYER_KEYS.includes(key))
            return;
        this._rollOver();
        this.prayed = {...this.prayed, [key]: !this.prayed[key]};
        this._save();
    }

    _load() {
        this._reset();
        try {
            const state = JSON.parse(this._settings.get_string('daily-log') || '{}');
            if (state.date !== this._date)
                return;
            this.water = Math.max(0, Number(state.water) || 0);
            for (const key of PRAYER_KEYS)
                this.prayed[key] = !!state.prayed?.[key];
            this.activeMs = Math.max(0, Number(state.activeMs) || 0);
            this._longestStreakMs = Math.max(0, Number(state.longestStreakMs) || 0);
        } catch (e) {
            console.debug(`Dynamic Island: starting a new daily log (${e.message})`);
        }
    }

    _reset() {
        this._date = todayKey();
        this.water = 0;
        this.prayed = Object.fromEntries(PRAYER_KEYS.map(key => [key, false]));
        this.activeMs = 0;
        this._streakMs = 0;
        this._longestStreakMs = 0;
        this._breaksSuggested = 0;
    }

    _rollOver() {
        if (this._date !== todayKey())
            this._reset();
    }

    _save() {
        this._settings.set_string('daily-log', JSON.stringify({
            date: this._date, water: this.water, prayed: this.prayed, activeMs: this.activeMs,
            longestStreakMs: this._longestStreakMs,
        }));
        this._logic.emit('changed');
    }

    _recordActivity() {
        this._rollOver();
        const now = Date.now();
        const step = Math.min(now - this._lastActivity, MAX_STEP_MS);
        this._lastActivity = now;
        const idleMs = global.backend.get_core_idle_monitor().get_idletime();
        if (Main.sessionMode.isLocked || idleMs >= AWAY_AFTER_MS) {
            this._streakMs = 0;
            this._breaksSuggested = 0;
            return;
        }
        if (idleMs >= IDLE_COUNTS_AS_ACTIVE_MS || step <= 0)
            return;
        this.activeMs += step;
        this._streakMs += step;
        this._longestStreakMs = Math.max(this._longestStreakMs, this._streakMs);
        this._maybeSuggestBreak();
        this._save();
    }

    // After `break-minutes` of work without a 5-minute break, then every hour after that.
    _maybeSuggestBreak() {
        const minutes = this._settings.get_int('break-minutes');
        if (minutes <= 0 || this._streakMs < minutes * 60000)
            return;
        const due = 1 + Math.floor((this._streakMs - minutes * 60000) / NEXT_BREAK_EVERY_MS);
        if (due <= this._breaksSuggested)
            return;
        this._breaksSuggested = due;
        this._logic.pushToast({
            emoji: '🧘',
            caption: _('Take a break'),
            title: _("You've been working for %s").format(formatDuration(this._streakMs)),
            body: _('Stand up, stretch and rest your eyes for a few minutes'),
            accent: '#30d158',
            duration: 10000,
        });
    }
}
