// Small helpers shared by the island: a QML-like Timer, an HTTP client, time formatting.
import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import Soup from 'gi://Soup?version=3.0';

Gio._promisify(Soup.Session.prototype, 'send_and_read_async');

const HTTP_TIMEOUT_SECONDS = 15;

// Like QML's Timer: start / restart / stop, optionally repeating.
export class Timer {
    constructor(interval, callback, repeat = false) {
        this.interval = interval;
        this.repeat = repeat;
        this._callback = callback;
        this._id = 0;
    }

    get running() {
        return this._id !== 0;
    }

    start() {
        if (!this._id)
            this._schedule();
    }

    restart() {
        this.stop();
        this._schedule();
    }

    stop() {
        if (this._id) {
            GLib.source_remove(this._id);
            this._id = 0;
        }
    }

    setRunning(running) {
        if (running)
            this.start();
        else
            this.stop();
    }

    _schedule() {
        const id = GLib.timeout_add(GLib.PRIORITY_DEFAULT, this.interval, () => {
            if (this._id !== id)
                return GLib.SOURCE_REMOVE;
            if (!this.repeat)
                this._id = 0;
            this._callback();
            return this.repeat && this._id === id ? GLib.SOURCE_CONTINUE : GLib.SOURCE_REMOVE;
        });
        this._id = id;
    }
}

// GET requests with a timeout; everything in flight is cancelled by destroy().
export class Http {
    constructor() {
        this._session = new Soup.Session({
            timeout: HTTP_TIMEOUT_SECONDS,
            user_agent: 'dynamic-island-gnome (https://github.com/eslam733/kde-dynamic-island)',
        });
        this._cancellable = new Gio.Cancellable();
    }

    async getBytes(url, headers = {}) {
        const message = Soup.Message.new('GET', url);
        if (!message)
            throw new Error(`Not a valid URL: ${url}`);
        for (const [name, value] of Object.entries(headers))
            message.request_headers.append(name, value);
        const bytes = await this._session.send_and_read_async(
            message, GLib.PRIORITY_DEFAULT, this._cancellable);
        const status = message.get_status();
        if (status !== Soup.Status.OK)
            throw Object.assign(new Error(`${url} answered HTTP ${status}`), {httpStatus: status});
        return bytes.get_data();
    }

    async getJson(url, headers = {}) {
        return JSON.parse(new TextDecoder().decode(await this.getBytes(url, headers)));
    }

    destroy() {
        this._cancellable.cancel();
        this._session.abort();
    }
}

export function isCancelled(error) {
    return error instanceof GLib.Error && error.matches(Gio.IOErrorEnum, Gio.IOErrorEnum.CANCELLED);
}

// "1:05" or "1:02:05".
export function formatSeconds(total) {
    const s = Math.max(0, Math.floor(total));
    const h = Math.floor(s / 3600);
    const m = Math.floor((s % 3600) / 60);
    const sec = String(s % 60).padStart(2, '0');
    return h > 0 ? `${h}:${String(m).padStart(2, '0')}:${sec}` : `${m}:${sec}`;
}

// The time the way the top bar shows it (GNOME's clock-format setting: '12h' or '24h').
export function formatClock(date, clockFormat) {
    const dateTime = GLib.DateTime.new_from_unix_local(Math.floor(date.getTime() / 1000));
    return dateTime.format(clockFormat === '12h' ? '%-l:%M %p' : '%H:%M');
}

export function formatDate(date, format) {
    return GLib.DateTime.new_from_unix_local(Math.floor(date.getTime() / 1000)).format(format);
}

export function playSound(path) {
    const file = Gio.File.new_for_path(path);
    if (file.query_exists(null))
        global.display.get_sound_player().play_from_file(file, 'Dynamic Island', null);
}
