// Tests for shared/contents/ui/adhkarRules.js. Run: node --test tests/
import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';

const ui = path.join(path.dirname(new URL(import.meta.url).pathname), '..', 'shared', 'contents', 'ui');
function load(file) {
    const box = {};
    vm.runInNewContext(fs.readFileSync(path.join(ui, file), 'utf8').replace(/^\.pragma library\s*$/m, ''), box);
    return box;
}
const R = load('adhkarRules.js');
const D = load('adhkar.js');

const at = (h, m = 0, day = 8) => new Date(2026, 11, day, h, m, 0, 0);
const times = (day = 8) => ({fajr: at(5, 10, day), dhuhr: at(11, 50, day), asr: at(14, 40, day), maghrib: at(17, 0, day)});
const MIN = 60 * 1000;

test('windowAt: morning is [fajr, dhuhr), evening is [asr, maghrib)', () => {
    const t = times();
    assert.equal(R.windowAt(new Date(t.fajr - 1), t), '');
    assert.equal(R.windowAt(t.fajr, t), 'morning');
    assert.equal(R.windowAt(new Date(t.dhuhr - 1), t), 'morning');
    assert.equal(R.windowAt(t.dhuhr, t), '');
    assert.equal(R.windowAt(t.asr, t), 'evening');
    assert.equal(R.windowAt(t.maghrib, t), '');
    assert.equal(R.windowAt(at(23, 30), t), '');
    assert.equal(R.windowAt(at(9), null), '');
});

test('windowKey is the local date and the kind', () => {
    assert.equal(R.windowKey(at(9), 'morning'), '2026-12-08:morning');
    assert.equal(R.windowKey(new Date(2026, 0, 3, 16), 'evening'), '2026-01-03:evening');
});

test('shouldOffer: 20 minutes into the window, once a day, after Later', () => {
    const t = times();
    const offer = (now, last = '', until = 0, later = 0) => R.shouldOffer(now, t, 'morning', last, until, later);
    assert.equal(offer(new Date(+t.fajr + 19 * MIN)), false);
    assert.equal(offer(new Date(+t.fajr + 20 * MIN)), true);
    assert.equal(offer(at(9), '2026-12-08:morning'), false);
    assert.equal(R.shouldOffer(at(9, 0, 9), times(9), 'morning', '2026-12-08:morning', 0, 0), true);
    assert.equal(offer(at(9), '', +at(9, 10), 1), false);
    assert.equal(offer(at(9, 10), '', +at(9, 10), 1), true);
    assert.equal(offer(at(9, 30), '', +at(9, 10), 3), false);
    assert.equal(offer(at(13)), false);
    assert.equal(R.shouldOffer(at(15, 5), t, 'evening', '', 0, 0), true);
    assert.equal(R.shouldOffer(at(9), null, 'morning', '', 0, 0), false);
});

test('setFor returns the right set', () => {
    assert.equal(R.setFor(D, 'morning').length, 26);
    assert.equal(R.setFor(D, 'evening').length, 24);
    assert.equal(R.setFor(D, 'tasbeeh').length, 4);
    assert.equal(R.setFor(D, 'nothing').length, 0);
});

function seeded(seed) {
    return () => (seed = (seed * 16807) % 2147483647) / 2147483647;
}

test('nextHourly alternates dhikr and verse and never repeats an item back to back', () => {
    let state = null;
    let last = null;
    const kinds = [];
    for (let i = 0; i < 200; i++) {
        const r = R.nextHourly(D, state, true, seeded(7 + i));
        assert.notEqual(r.item, last);
        last = r.item;
        kinds.push(r.kind);
        state = r.state;
    }
    for (let i = 1; i < kinds.length; i++)
        assert.notEqual(kinds[i], kinds[i - 1]);
});

test('nextHourly shows only adhkar when verses are off, and is deterministic', () => {
    let state = null;
    for (let i = 0; i < 20; i++) {
        const r = R.nextHourly(D, state, false, seeded(3));
        assert.equal(r.kind, 'dhikr');
        assert.ok(D.SHORT.includes(r.item));
        state = r.state;
    }
    const a = R.nextHourly(D, null, true, seeded(42)).item;
    const b = R.nextHourly(D, null, true, seeded(42)).item;
    assert.equal(a, b);
});

test('tap counts to each target, advances, and finishes after 100 taps of tasbeeh', () => {
    let state = {set: R.setFor(D, 'tasbeeh'), index: 0, count: 0};
    let r;
    for (let i = 1; i <= 32; i++) {
        r = R.tap(state);
        state = r.state;
        assert.equal(r.advanced, false);
    }
    r = R.tap(state);
    assert.equal(r.advanced, true);
    assert.deepEqual([r.state.index, r.state.count], [1, 0]);
    state = r.state;
    let taps = 33;
    while (!r.finished) {
        r = R.tap(state);
        state = r.state;
        taps++;
    }
    assert.equal(taps, 100);
});

test('skip moves on, and finishes on the last item', () => {
    const set = R.setFor(D, 'tasbeeh');
    const next = R.skip({set, index: 0, count: 5}).state;
    assert.equal(next.set, set);
    assert.deepEqual([next.index, next.count], [1, 0]);
    assert.equal(R.skip({set, index: 0, count: 5}).finished, false);
    assert.equal(R.skip({set, index: 3, count: 0}).finished, true);
});

test('fontSizeFor shrinks long texts down to 12', () => {
    assert.equal(R.fontSizeFor(30, 17), 17);
    assert.equal(R.fontSizeFor(60, 17), 17);
    assert.equal(R.fontSizeFor(714, 17), 12);
    let previous = Infinity;
    for (let n = 0; n <= 800; n += 10) {
        const size = R.fontSizeFor(n, 20);
        assert.ok(size <= previous && size >= 12);
        previous = size;
    }
});

test('tapPaused: taps right after moving to the next dhikr are ignored for a moment', () => {
    assert.equal(R.tapPaused(0, 5000), false);           // nothing advanced yet
    assert.equal(R.tapPaused(10000, 10000), true);
    assert.equal(R.tapPaused(10000, 10599), true);
    assert.equal(R.tapPaused(10000, 10600), false);
});
