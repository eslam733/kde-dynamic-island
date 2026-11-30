// Today's water, prayers and active time, kept in the widget's settings so they survive restarts.
// Written with Cursor; reviewed.
import QtQuick 2.15

Item {
    id: log
    visible: false

    property var cfg
    property int waterGoal: 8
    property int breakAfterMinutes: 120
    property double now: Date.now()

    readonly property int water: _water
    readonly property var prayed: _prayed
    readonly property int prayedCount: _prayedCount
    readonly property double activeMs: _activeMs
    readonly property double streakMs: _streakMs

    // Internal state
    property int _water: 0
    property var _prayed: ({ "fajr": false, "dhuhr": false, "asr": false, "maghrib": false, "isha": false })
    property int _prayedCount: 0
    property double _activeMs: 0
    property double _streakMs: 0
    property double _longestStreakMs: 0
    property string _date: ""

    property double _lastActivityTime: 0
    property int _lastBreakThreshold: 0

    signal breakSuggested(int minutes)

    function addWater() {
        _water++;
        _save();
    }

    function removeWater() {
        if (_water > 0) {
            _water--;
            _save();
        }
    }

    function togglePrayed(key) {
        if (_prayed[key] !== undefined) {
            setPrayed(key, !_prayed[key]);
        }
    }

    function setPrayed(key, value) {
        if (_prayed[key] !== undefined) {
            // Reassign new object to trigger QML bindings
            const newPrayed = {
                "fajr": _prayed.fajr,
                "dhuhr": _prayed.dhuhr,
                "asr": _prayed.asr,
                "maghrib": _prayed.maghrib,
                "isha": _prayed.isha
            };
            newPrayed[key] = !!value;
            _prayed = newPrayed;
            _updatePrayedCount();
            _save();
        }
    }

    function recordActivity(idleMs, away) {
        const today = _getTodayStr();
        if (_date !== today) {
            _resetForToday();
            _save();
        }

        // The real clock, not `now`: the widget only ticks `now` while something on screen needs it.
        const nowMs = Date.now();
        const timeSinceLast = nowMs - _lastActivityTime;
        _lastActivityTime = nowMs;

        if (away) {
            _streakMs = 0;
            _lastBreakThreshold = 0;
        } else if (idleMs < 60000) {
            // Cap single step at 60s to ignore sleep/suspend gaps
            const step = Math.min(timeSinceLast, 60000);
            if (step > 0) {
                _activeMs += step;
                _streakMs += step;
                
                if (_streakMs > _longestStreakMs) {
                    _longestStreakMs = _streakMs;
                }

                _checkBreak();
                _save();
            }
        }
    }

    function formatDuration(ms) {
        const totalMinutes = Math.floor(ms / 60000);
        const h = Math.floor(totalMinutes / 60);
        const m = totalMinutes % 60;
        
        if (h > 0) {
            return h + "h " + (m < 10 ? "0" : "") + m + "m";
        } else {
            return m + "m";
        }
    }

    function _checkBreak() {
        if (breakAfterMinutes <= 0) return;

        const thresholdMs = breakAfterMinutes * 60000;
        const furtherMs = 60 * 60000; // Next breaks every 60 mins

        const currentMinutes = Math.floor(_streakMs / 60000);

        if (_streakMs >= thresholdMs) {
            const overThreshold = _streakMs - thresholdMs;
            const periods = 1 + Math.floor(overThreshold / furtherMs);
            
            if (periods > _lastBreakThreshold) {
                _lastBreakThreshold = periods;
                breakSuggested(currentMinutes);
            }
        }
    }

    function _save() {
        if (!cfg) return;
        const state = {
            date: _date,
            water: _water,
            prayed: _prayed,
            activeMs: _activeMs,
            longestStreakMs: _longestStreakMs
        };
        cfg.dailyLog = JSON.stringify(state);
    }

    function _getTodayStr() {
        const d = new Date();
        const y = d.getFullYear();
        const m = d.getMonth() + 1;
        const day = d.getDate();
        return y + "-" + (m < 10 ? "0" : "") + m + "-" + (day < 10 ? "0" : "") + day;
    }

    function _resetForToday() {
        _date = _getTodayStr();
        _water = 0;
        _prayed = { "fajr": false, "dhuhr": false, "asr": false, "maghrib": false, "isha": false };
        _prayedCount = 0;
        _activeMs = 0;
        _streakMs = 0;
        _longestStreakMs = 0;
        _lastBreakThreshold = 0;
    }

    function _updatePrayedCount() {
        let count = 0;
        const keys = ["fajr", "dhuhr", "asr", "maghrib", "isha"];
        for (let i = 0; i < keys.length; i++) {
            if (_prayed[keys[i]]) {
                count++;
            }
        }
        _prayedCount = count;
    }

    Component.onCompleted: {
        _lastActivityTime = Date.now();
        const today = _getTodayStr();
        let loaded = false;
        
        if (cfg && cfg.dailyLog) {
            try {
                const state = JSON.parse(cfg.dailyLog);
                if (state && state.date === today) {
                    _date = state.date;
                    _water = state.water || 0;
                    
                    // Copy to avoid reference mutations
                    const p = state.prayed || {};
                    _prayed = {
                        "fajr": !!p.fajr,
                        "dhuhr": !!p.dhuhr,
                        "asr": !!p.asr,
                        "maghrib": !!p.maghrib,
                        "isha": !!p.isha
                    };
                    
                    _activeMs = state.activeMs || 0;
                    _longestStreakMs = state.longestStreakMs || 0;
                    _updatePrayedCount();
                    loaded = true;
                }
            } catch (e) {
                // Ignore parse errors, fallback to reset
            }
        }
        
        if (!loaded) {
            _resetForToday();
            _save();
        }
    }
}
