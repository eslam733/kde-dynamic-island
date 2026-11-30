/*
 * Hooks into GNOME Shell's notification banners and volume/brightness pop-up, so the island
 * shows them instead. Everything is undone by destroy().
 */
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as MessageTray from 'resource:///org/gnome/shell/ui/messageTray.js';
import {InjectionManager} from 'resource:///org/gnome/shell/extensions/extension.js';

export class ShellHooks {
    // onNotification(notification), onOsd(gicon, percent); shouldHideBanners() is read per banner.
    constructor({onNotification, onOsd, shouldHideBanners}) {
        this._injections = new InjectionManager();
        this._hookBanners(onNotification, shouldHideBanners);
        this._hookOsd(onOsd);
    }

    destroy() {
        this._injections.clear();
    }

    /*
     * GNOME decides when a banner may appear (Do Not Disturb, per-app settings, low urgency,
     * full-screen apps) and then calls MessageTray._showNotification(). That is the moment the
     * island takes it. With "hide GNOME's banners" on, the notification is marked as seen (as
     * GNOME does when it shows a banner) and stays in the notification list.
     */
    _hookBanners(onNotification, shouldHideBanners) {
        this._injections.overrideMethod(MessageTray.MessageTray.prototype, '_showNotification',
            original => function () {
                if (!shouldHideBanners()) {
                    onNotification(this._notificationQueue[0]);
                    original.call(this);
                    return;
                }
                while (this._notificationQueue.length > 0) {
                    const notification = this._notificationQueue.shift();
                    notification.acknowledged = true;
                    notification.playSound();
                    onNotification(notification);
                }
                this.emit('queue-changed');
            });
    }

    // Volume and brightness keys reach the Shell as ShowOSD(icon, label, level); a pop-up
    // without a level (e.g. "Airplane mode") stays GNOME's.
    _hookOsd(onOsd) {
        this._injections.overrideMethod(Main.osdWindowManager, 'show',
            original => function (monitorIndex, icon, label, level, maxLevel) {
                if (typeof level !== 'number' || Main.sessionMode.isLocked) {
                    original.call(this, monitorIndex, icon, label, level, maxLevel);
                    return;
                }
                onOsd(icon, level * 100);
            });
    }
}

const ENTITIES = {amp: '&', lt: '<', gt: '>', quot: '"', apos: "'"};

function plainText(text, isMarkup) {
    if (!isMarkup)
        return text ?? '';
    return (text ?? '').replace(/<[^>]*>/g, '').replace(/&(amp|lt|gt|quot|apos);/g, (_m, name) => ENTITIES[name]);
}

// A notification as an island toast; `notification` is cleared if the app closes it.
export function notificationToToast(notification) {
    const source = notification.source;
    const toast = {
        gicon: notification.gicon ?? source?.icon ?? null,
        caption: source?.title ?? '',
        title: notification.title || source?.title || '',
        body: plainText(notification.body, notification.useBodyMarkup).split('\n')[0],
        accent: notification.urgency === MessageTray.Urgency.CRITICAL ? '#ff453a' : '',
        notification,
    };
    notification.connect('destroy', () => (toast.notification = null));
    return toast;
}
