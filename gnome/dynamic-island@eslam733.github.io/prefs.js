// The settings window (the GNOME version of shared/contents/ui/ConfigForm.qml).
import Adw from 'gi://Adw';
import Gio from 'gi://Gio';
import {ExtensionPreferences, gettext as _} from 'resource:///org/gnome/Shell/Extensions/js/extensions/prefs.js';

import * as Prayer from './prayer.js';

function switchRow(settings, key, title, subtitle = '') {
    const row = new Adw.SwitchRow({title, subtitle});
    settings.bind(key, row, 'active', Gio.SettingsBindFlags.DEFAULT);
    return row;
}

function spinRow(settings, key, title, subtitle, max, step = 5) {
    const row = Adw.SpinRow.new_with_range(0, max, step);
    row.set_title(title);
    row.set_subtitle(subtitle);
    settings.bind(key, row, 'value', Gio.SettingsBindFlags.DEFAULT);
    return row;
}

function group(page, title, rows) {
    const prefsGroup = new Adw.PreferencesGroup({title});
    for (const row of rows)
        prefsGroup.add(row);
    page.add(prefsGroup);
    return prefsGroup;
}

export default class DynamicIslandPreferences extends ExtensionPreferences {
    fillPreferencesWindow(window) {
        const settings = this.getSettings();
        const page = new Adw.PreferencesPage({title: _('Dynamic Island'), icon_name: 'preferences-system-symbolic'});
        window.add(page);

        group(page, _('Island'), [
            switchRow(settings, 'hide-gnome-banners', _('Show notifications only in the island'),
                _("Hides GNOME's own banners. Notifications still go to the notification list.")),
            switchRow(settings, 'hide-when-idle', _('Hide when nothing is happening')),
            spinRow(settings, 'top-margin', _('Distance below the top bar'), _('Pixels'), 80, 1),
            switchRow(settings, 'lyrics-enabled', _('Show synced lyrics'),
                _('Looks the playing song up on lrclib.net (only its title and artist are sent)')),
        ]);

        const minutes = _('Minutes, 0 = off');

        // A private link: shown as dots unless you reveal it.
        const calendarUrl = new Adw.PasswordEntryRow({title: _('Calendar link')});
        settings.bind('calendar-url', calendarUrl, 'text', Gio.SettingsBindFlags.DEFAULT);
        const meetingMinutes = spinRow(settings, 'meeting-minutes', _('Heads-up before meetings'), minutes, 60);
        const meetingsGroup = group(page, _('Meetings'), [calendarUrl, meetingMinutes]);
        meetingsGroup.description = _('Google Calendar: Settings → your calendar → Integrate calendar → copy ' +
            '"Secret address in iCal format". The link stays on this computer.');
        const syncMeetingMinutes = () => (meetingMinutes.sensitive = calendarUrl.text.trim().length > 0);
        calendarUrl.connect('changed', syncMeetingMinutes);
        syncMeetingMinutes();

        const reminders = [
            spinRow(settings, 'water-minutes', _('Drink water every'), minutes, 240),
            spinRow(settings, 'stand-minutes', _('Stand up every'), minutes, 240),
            spinRow(settings, 'eyes-minutes', _('Rest eyes every'), minutes, 240),
            spinRow(settings, 'posture-minutes', _('Check posture every'), minutes, 240),
        ];
        group(page, _('Health reminders'), [
            switchRow(settings, 'reminders-enabled', _('Remind me'), _("Paused while you're away or on a call")),
            ...reminders,
        ]);
        for (const row of reminders)
            settings.bind('reminders-enabled', row, 'sensitive', Gio.SettingsBindFlags.GET);

        const location = new Adw.ActionRow({title: _('Location')});
        const method = new Adw.ActionRow({title: _('Calculation')});
        const prayerRows = [
            location,
            method,
            spinRow(settings, 'prayer-idle-minutes', _('Show the next prayer in the island'),
                _('Minutes before it, 0 = never'), 240),
            spinRow(settings, 'prayer-heads-up-minutes', _('Heads-up before prayer'), minutes, 60),
            switchRow(settings, 'prayer-chime', _('Soft chime at prayer time')),
        ];
        group(page, _('Prayer times'), [switchRow(settings, 'prayer-enabled', _('Show Islamic prayer times')),
            ...prayerRows]);
        for (const row of prayerRows)
            settings.bind('prayer-enabled', row, 'sensitive', Gio.SettingsBindFlags.GET);

        // Adhkar work without prayer times; only the morning and evening offer needs them.
        const adhkarRows = [
            spinRow(settings, 'adhkar-minutes', _('A dhikr or verse every'), _('0 = only morning and evening'), 240),
            switchRow(settings, 'adhkar-verses', _('Include Quran verses')),
            switchRow(settings, 'adhkar-morning-evening', _('Offer the morning and evening adhkar'),
                _('Needs prayer times')),
        ];
        group(page, _('Adhkar'), [switchRow(settings, 'adhkar-enabled', _('Show adhkar and verses')), ...adhkarRows]);
        for (const row of adhkarRows)
            settings.bind('adhkar-enabled', row, 'sensitive', Gio.SettingsBindFlags.GET);

        // Detected by the extension (ipinfo.io); only shown here.
        const showLocation = () => {
            const country = settings.get_string('location-country');
            location.subtitle = settings.get_string('location-updated')
                ? _('%s, %s (detected automatically)')
                    .replace('%s', settings.get_string('location-city')).replace('%s', country)
                : _('Detecting… (needs an internet connection once)');
            method.subtitle = Prayer.METHODS[Prayer.methodForCountry(country)].name +
                (Prayer.HANAFI[country] ? _(', Hanafi Asr') : '');
        };
        settings.connect('changed::location-updated', showLocation);
        showLocation();
    }
}
