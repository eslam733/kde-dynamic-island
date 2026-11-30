/*
 * Synced lyrics from lrclib.net for the open music panel. Looked up once per song when
 * lyrics are on; only the title and artist are sent.
 */
import {Timer, isCancelled} from './util.js';

const SETTLE_MS = 800; // wait until the title and artist have both settled
const MAX_LENGTH_DIFFERENCE_S = 5;
const LOOKAHEAD_US = 300000;

export class Lyrics {
    constructor(logic, http) {
        this._logic = logic;
        this._http = http;
        this.lines = []; // [{ time: microseconds, text }]
        this._key = '';
        this._delay = new Timer(SETTLE_MS, () => this._fetch());
        this._lastKey = this._songKey();
        logic.music.connectObject('changed', () => {
            const key = this._songKey();
            if (key !== this._lastKey) {
                this._lastKey = key;
                this._delay.restart();
            }
        }, this);
        logic.settings.connectObject('changed::lyrics-enabled', () => this._delay.restart(), this);
        this._delay.restart();
    }

    destroy() {
        this._delay.stop();
        this._logic.music.disconnectObject(this);
        this._logic.settings.disconnectObject(this);
    }

    _songKey() {
        const {artist, title} = this._logic.music;
        return `${artist}\u0001${title}`;
    }

    // The line being sung at `position` (microseconds).
    currentLine(position) {
        let line = '';
        for (let i = 0; i < this.lines.length && this.lines[i].time <= position + LOOKAHEAD_US; ++i)
            line = this.lines[i].text;
        return line;
    }

    _setLines(lines) {
        this.lines = lines;
        this._logic.emit('changed');
    }

    _fetch() {
        const {title, artist} = this._logic.music;
        const key = this._songKey();
        if (!this._logic.settings.get_boolean('lyrics-enabled') || !title) {
            this._key = '';
            this._setLines([]);
            return;
        }
        if (key === this._key)
            return;
        this._key = key;
        this._setLines([]);
        let url = `https://lrclib.net/api/search?track_name=${encodeURIComponent(title)}`;
        if (artist)
            url += `&artist_name=${encodeURIComponent(artist)}`;
        this._http.getJson(url, {'Lrclib-Client': 'dynamic-island-gnome (https://github.com/eslam733/kde-dynamic-island)'})
            .then(results => {
                if (this._key === key)
                    this._setLines(this._pickLines(results));
            })
            .catch(e => {
                if (!isCancelled(e))
                    console.debug(`Dynamic Island: no lyrics: ${e.message}`);
            });
    }

    // Prefer a synced match whose length is within 5 s of the playing song.
    _pickLines(results) {
        const seconds = this._logic.music.length / 1e6;
        let best = null;
        for (const r of Array.isArray(results) ? results : []) {
            if (!r.syncedLyrics)
                continue;
            if (!best || (seconds > 0 && Math.abs(r.duration - seconds) < Math.abs(best.duration - seconds)))
                best = r;
        }
        if (!best || (seconds > 0 && Math.abs(best.duration - seconds) > MAX_LENGTH_DIFFERENCE_S))
            return [];
        return parseLrc(best.syncedLyrics);
    }
}

export function parseLrc(text) {
    const out = [];
    for (const raw of String(text ?? '').split('\n')) {
        const m = /^\[(\d+):(\d+(?:\.\d+)?)\](.*)$/.exec(raw.trim());
        if (m)
            out.push({time: (parseInt(m[1], 10) * 60 + parseFloat(m[2])) * 1e6, text: m[3].trim()});
    }
    return out;
}
