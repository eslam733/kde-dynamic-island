/*
 * The Hijri date and the weather for the open island, as in the KDE build.
 * - Hijri: calculated on the laptop (hijri.js, shared with KDE), corrected once a day from
 *   AlAdhan (only the date is sent). hijri-offset shifts it for local moon sighting.
 * - Weather: Open-Meteo every 30 minutes for the prayer-times location (only rough coordinates
 *   are sent; no account needed).
 */
import * as Hijri from './hijri.js';
import {Timer, isCancelled} from './util.js';

const WEATHER_MS = 30 * 60 * 1000;
const HIJRI_MS = 60 * 60 * 1000;

function dayKey(date) {
    return `${String(date.getDate()).padStart(2, '0')}-${String(date.getMonth() + 1).padStart(2, '0')}-${date.getFullYear()}`;
}

function weatherEmoji(code, isDay) {
    if (code === 0)
        return isDay ? '☀️' : '🌙';
    if (code <= 2)
        return isDay ? '🌤️' : '☁️';
    if (code === 3)
        return '☁️';
    if (code === 45 || code === 48)
        return '🌫️';
    if ((code >= 51 && code <= 57) || (code >= 80 && code <= 82))
        return '🌦️';
    if (code >= 61 && code <= 67)
        return '🌧️';
    if (code >= 71 && code <= 77)
        return '❄️';
    if (code >= 85 && code <= 86)
        return '🌨️';
    return code >= 95 ? '⛈️' : '🌡️';
}

export class DayInfo {
    constructor(logic, http) {
        this._logic = logic;
        this._http = http;
        this._settings = logic.settings;
        this.weatherText = '';
        this.weatherEmoji = '';
        this._hijriOnline = null; // { key, day, month, year }
        this._weatherTimer = new Timer(WEATHER_MS, () => this._fetchWeather(), true);
        this._hijriTimer = new Timer(HIJRI_MS, () => this._fetchHijri(), true);
        this._settings.connectObject('changed', (_s, key) => {
            if (['weather-enabled', 'location-updated'].includes(key))
                this._syncWeather();
            if (key === 'hijri-offset')
                this._fetchHijri();
        }, this);
        this._hijriTimer.start();
        this._fetchHijri();
        this._syncWeather();
    }

    destroy() {
        this._weatherTimer.stop();
        this._hijriTimer.stop();
        this._settings.disconnectObject(this);
    }

    // The Gregorian day whose Hijri date is today's here (shifted by hijri-offset).
    _shiftedToday() {
        const d = new Date(this._logic.now);
        d.setDate(d.getDate() + this._settings.get_int('hijri-offset'));
        return d;
    }

    get _hijriToday() {
        const d = this._shiftedToday();
        const online = this._hijriOnline;
        return online && online.key === dayKey(d) ? online : Hijri.fromDate(d, 0);
    }

    hijriText(arabic = false) {
        return Hijri.format(this._hijriToday, arabic);
    }

    get isRamadan() {
        return this._hijriToday.month === 9;
    }

    _fetchHijri() {
        const key = dayKey(this._shiftedToday());
        if (this._hijriOnline?.key === key)
            return;
        this._http.getJson(`https://api.aladhan.com/v1/gToH/${key}`).then(answer => {
            const h = answer.data.hijri;
            this._hijriOnline = {key, day: parseInt(h.day, 10), month: Number(h.month.number), year: parseInt(h.year, 10)};
            this._logic.emit('changed');
        }).catch(e => {
            if (!isCancelled(e))
                console.debug(`Dynamic Island: Hijri date calculated offline (${e.message})`);
        });
    }

    get _weatherOn() {
        return this._settings.get_boolean('weather-enabled') && this._settings.get_string('location-updated') !== '';
    }

    _syncWeather() {
        this._weatherTimer.setRunning(this._weatherOn);
        if (this._weatherOn) {
            this._fetchWeather();
        } else {
            this.weatherText = '';
            this._logic.emit('changed');
        }
    }

    // Keeps the last reading when a request fails.
    _fetchWeather() {
        const lat = this._settings.get_double('latitude').toFixed(2);
        const lng = this._settings.get_double('longitude').toFixed(2);
        this._http.getJson(`https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lng}` +
            '&current=temperature_2m,weather_code,is_day').then(answer => {
            const c = answer.current;
            if (!this._weatherOn || typeof c?.temperature_2m !== 'number')
                return;
            this.weatherEmoji = weatherEmoji(c.weather_code, c.is_day === 1);
            this.weatherText = `${Math.round(c.temperature_2m)}°`;
            this._logic.emit('changed');
        }).catch(e => {
            if (!isCancelled(e))
                console.debug(`Dynamic Island: no weather (${e.message})`);
        });
    }
}
