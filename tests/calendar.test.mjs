// Tests for shared/contents/ui/calendar.js. Run: node --test tests/*.test.mjs
import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';

const ui = path.join(path.dirname(new URL(import.meta.url).pathname), '..', 'shared', 'contents', 'ui');
const box = {};
vm.runInNewContext(fs.readFileSync(path.join(ui, 'calendar.js'), 'utf8').replace(/^\.pragma library\s*$/m, ''), box);

function stamp(date) {
    return date.toISOString().replace(/[-:]/g, '').replace(/\.\d+/, '');
}

function ics(start, end) {
    return ['BEGIN:VCALENDAR', 'BEGIN:VEVENT', 'UID:standup', 'SUMMARY:Standup',
        `DTSTART:${stamp(start)}`, `DTEND:${stamp(end)}`, 'END:VEVENT', 'END:VCALENDAR'].join('\r\n');
}

test('a meeting already in progress stays in the list until it ends', () => {
    const now = Date.UTC(2026, 11, 8, 10, 0);
    const text = ics(new Date(now - 30 * 60000), new Date(now + 30 * 60000));
    const list = box.meetings(text, new Date(now - 5 * 60000), new Date(now + 24 * 3600000), '');
    assert.equal(list.length, 1);
    assert.equal(list[0].title, 'Standup');
});

test('a meeting that already ended is left out', () => {
    const now = Date.UTC(2026, 11, 8, 10, 0);
    const text = ics(new Date(now - 60 * 60000), new Date(now - 10 * 60000));
    const list = box.meetings(text, new Date(now - 5 * 60000), new Date(now + 24 * 3600000), '');
    assert.equal(list.length, 0);
});
