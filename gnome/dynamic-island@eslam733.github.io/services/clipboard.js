/*
 * The last few copied texts, for the open island (clipboard-history). Kept in memory only, never
 * written to disk. Password managers mark their secrets (KeePassXC and others use the
 * x-kde-passwordManagerHint type); those are skipped, as are images and other non-text copies.
 */
import Meta from 'gi://Meta';
import St from 'gi://St';
import {EventEmitter} from 'resource:///org/gnome/shell/misc/signals.js';

const KEEP = 5;
const MAX_LENGTH = 2000; // a huge copy isn't worth keeping as a chip
const SECRET_TYPES = ['x-kde-passwordManagerHint'];

export class ClipboardHistory extends EventEmitter {
    constructor(settings) {
        super();
        this._settings = settings;
        this.items = [];
        this._selection = global.display.get_selection();
        this._selection.connectObject('owner-changed', (_s, type) => {
            if (type === Meta.SelectionType.SELECTION_CLIPBOARD)
                this._read();
        }, this);
        this._settings.connectObject('changed::clipboard-history', () => {
            if (!this._enabled) {
                this.items = [];
                this.emit('changed');
            }
        }, this);
    }

    destroy() {
        this._selection.disconnectObject(this);
        this._settings.disconnectObject(this);
        this.items = [];
    }

    get _enabled() {
        return this._settings.get_boolean('clipboard-history');
    }

    _read() {
        if (!this._enabled)
            return;
        const types = this._selection.get_mimetypes(Meta.SelectionType.SELECTION_CLIPBOARD);
        if (types.some(type => SECRET_TYPES.includes(type)))
            return;
        St.Clipboard.get_default().get_text(St.ClipboardType.CLIPBOARD, (_c, text) => {
            if (!text || !text.trim() || text.length > MAX_LENGTH || !this._enabled)
                return;
            this.items = [text, ...this.items.filter(t => t !== text)].slice(0, KEEP);
            this.emit('changed');
        });
    }

    // Copies a remembered text again.
    copy(text) {
        St.Clipboard.get_default().set_text(St.ClipboardType.CLIPBOARD, text);
    }
}
