/*
 * Dynamic Island for GNOME Shell: an iPhone-style black pill at the top centre of the screen
 * that shows the time and battery, music, notifications, volume and brightness, a timer,
 * health reminders and prayer times. The GNOME port of the KDE Plasma widget in this repo.
 */
import GLib from 'gi://GLib';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

import {IslandView} from './island.js';
import {IslandLogic} from './logic.js';
import {DailyLog} from './dailyLog.js';
import {DayInfo} from './dayInfo.js';
import {Focus} from './focus.js';
import {Lyrics} from './lyrics.js';
import {Meetings} from './meetings.js';
import {PrayerTimes} from './prayerTimes.js';
import {Reminders} from './reminders.js';
import {Audio} from './services/audio.js';
import {Bluetooth} from './services/bluetooth.js';
import {ClipboardHistory} from './services/clipboard.js';
import {MprisWatcher} from './services/mpris.js';
import {Network} from './services/network.js';
import {Power} from './services/power.js';
import {ShellHooks, notificationToToast} from './services/shellHooks.js';
import {QuickToggles} from './services/toggles.js';
import {Http} from './util.js';

export default class DynamicIslandExtension extends Extension {
    enable() {
        this._settings = this.getSettings();
        this._http = new Http();
        const artCache = GLib.build_filenamev([GLib.get_user_cache_dir(), this.uuid, 'art']);
        this._services = [
            this._music = new MprisWatcher(artCache, this._http),
            this._power = new Power(),
            this._audio = new Audio(),
            this._bluetooth = new Bluetooth(),
            this._network = new Network(),
            this._clipboard = new ClipboardHistory(this._settings),
            this._toggles = new QuickToggles(),
        ];
        this._logic = new IslandLogic({
            settings: this._settings, music: this._music, power: this._power, audio: this._audio,
            bluetooth: this._bluetooth, network: this._network,
        });
        this._reminders = new Reminders(this._logic);
        this._prayer = new PrayerTimes(this._logic, this._http);
        this._meetings = new Meetings(this._logic, this._http);
        this._logic.setPrayer(this._prayer);
        this._logic.setMeetings(this._meetings);
        this._dailyLog = new DailyLog(this._logic);
        this._dayInfo = new DayInfo(this._logic, this._http);
        this._logic.setParts({focus: new Focus(this._logic), dailyLog: this._dailyLog, dayInfo: this._dayInfo,
            clipboard: this._clipboard, toggles: this._toggles});
        this._lyrics = new Lyrics(this._logic, this._http);
        this._view = new IslandView({
            logic: this._logic, prayer: this._prayer, meetings: this._meetings, lyrics: this._lyrics,
            settings: this._settings,
        });
        this._hooks = new ShellHooks({
            onNotification: notification => this._logic.pushNotification(notificationToToast(notification)),
            onOsd: (gicon, percent) => this._logic.showOsd(gicon, percent),
            shouldHideBanners: () => this._settings.get_boolean('hide-gnome-banners'),
        });
    }

    disable() {
        // The extension also runs in the 'unlock-dialog' session mode so that a running timer and
        // the reminder/prayer schedules survive locking the screen; the island hides itself while
        // locked. So disable() runs only when the extension is turned off or the user logs out.
        this._hooks.destroy();
        this._view.destroy();
        for (const part of [this._lyrics, this._dayInfo, this._dailyLog, this._meetings, this._prayer,
            this._reminders, this._logic, ...this._services])
            part.destroy();
        this._http.destroy();
        this._hooks = this._view = this._lyrics = this._meetings = this._prayer = this._reminders = null;
        this._dailyLog = this._dayInfo = this._clipboard = this._toggles = null;
        this._logic = null;
        this._services = this._music = this._power = this._audio = this._bluetooth = this._network = null;
        this._http = this._settings = null;
    }
}
