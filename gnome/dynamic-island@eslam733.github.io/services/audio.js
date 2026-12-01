// Output volume and "a microphone is recording", from the Shell's own PulseAudio/PipeWire
// connection; emits 'changed'.
import GObject from 'gi://GObject';
import Gvc from 'gi://Gvc';
import {EventEmitter} from 'resource:///org/gnome/shell/misc/signals.js';
import * as Volume from 'resource:///org/gnome/shell/ui/status/volume.js';

// Volume-control apps record to show input levels; that isn't "the mic is in use".
const NOT_RECORDING_APPS = ['org.gnome.VolumeControl', 'org.PulseAudio.pavucontrol'];

export class Audio extends EventEmitter {
    constructor() {
        super();
        this._control = Volume.getMixerControl();
        this._sink = null;
        this._control.connectObject(
            'state-changed', () => this._update(),
            'default-sink-changed', () => this._update(),
            'stream-added', () => this._update(),
            'stream-removed', () => this._update(), this);
        // A microphone starting or stopping (GNOME 51 listens for this too); only connected
        // where the volume library has the signal, since connecting a missing one throws.
        if (GObject.signal_lookup('stream-changed', this._control.constructor.$gtype))
            this._control.connectObject('stream-changed', () => this._update(), this);
        this._update();
    }

    destroy() {
        this._control.disconnectObject(this);
        this._sink?.disconnectObject(this);
    }

    get _ready() {
        return this._control.get_state() === Gvc.MixerControlState.READY;
    }

    _update() {
        const sink = this._ready ? this._control.get_default_sink() : null;
        if (sink !== this._sink) {
            this._sink?.disconnectObject(this);
            this._sink = sink;
            sink?.connectObject('notify::volume', () => this.emit('changed'),
                'notify::is-muted', () => this.emit('changed'), this);
        }
        this.emit('changed');
    }

    // 0..100 (can go above 100 when over-amplified), or -1 without an output.
    get volumePercent() {
        return this._sink ? Math.round(this._sink.volume / this._control.get_vol_max_norm() * 100) : -1;
    }

    get muted() {
        return !!this._sink?.is_muted;
    }

    setVolumePercent(percent) {
        if (!this._sink)
            return;
        // Like GNOME's own volume slider (GNOME 51): push only when the volume really changed.
        if (this._sink.set_volume(percent / 100 * this._control.get_vol_max_norm()))
            this._sink.push_volume();
        if (this._sink.is_muted && percent > 0)
            this._sink.change_is_muted(false);
    }

    // A microphone is in use only while one is actually running (as GNOME 51 checks), so an app
    // that merely keeps an input open doesn't light the orange dot.
    get micActive() {
        return this._ready &&
            this._control.get_sources().some(source => source.state === Gvc.MixerStreamState.RUNNING) &&
            this._control.get_source_outputs().some(
                output => !NOT_RECORDING_APPS.includes(output.get_application_id()));
    }
}
