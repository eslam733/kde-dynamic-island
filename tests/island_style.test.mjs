// Tests for shared/contents/ui/islandStyle.js. Run: node --test tests/
import {test} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';

const ui = path.join(path.dirname(new URL(import.meta.url).pathname), '..', 'shared', 'contents', 'ui');
const S = {};
vm.runInNewContext(fs.readFileSync(path.join(ui, 'islandStyle.js'), 'utf8').replace(/^\.pragma library\s*$/m, ''), S);

test('clampers enforce bounds and fall back on invalid input', () => {
    assert.equal(S.clampFontSize(undefined), 13);
    assert.equal(S.clampFontSize('bad'), 13);
    assert.equal(S.clampFontSize(4), 8);
    assert.equal(S.clampFontSize(18), 18);
    assert.equal(S.clampFontSize(40), 28);

    assert.equal(S.clampIslandSize(undefined), 100);
    assert.equal(S.clampIslandSize(30), 70);
    assert.equal(S.clampIslandSize(135), 135);
    assert.equal(S.clampIslandSize(300), 200);

    assert.equal(S.clampTransparency(undefined), 0);
    assert.equal(S.clampTransparency(-10), 0);
    assert.equal(S.clampTransparency(35), 35);
    assert.equal(S.clampTransparency(100), 80);
    assert.equal(S.clampTransparency(120), 80);
});

test('defaults preserve exact 1:1 pill and font dimensions', () => {
    const p = S.pillScale(100);
    const f = S.fontScale(13);
    assert.equal(p, 1);
    assert.equal(f, 1);
    assert.equal(S.pillAlpha(0), 1);

    assert.equal(S.scalePx(320, p), 320);
    assert.equal(S.scaleFont(13, f), 13);
    assert.equal(S.scaleFont(11, f), 11);
    assert.equal(S.scaleFont(34, f), 34);
    assert.equal(S.compactHeight(30, p, f), 30);
    assert.equal(S.compactHeight(32, p, f), 32);
    assert.equal(S.scaledWidth(150, p, f), 150);
    assert.equal(S.scaledWidth(440, p, f), 440);
    assert.equal(S.scaledPanelHeight(300, p, f), 300);
});

// Capped at 80% so the pill never disappears behind its own text.
test('transparency maps 0..80% to alpha 1..0.2', () => {
    assert.equal(S.pillAlpha(0), 1);
    assert.equal(S.pillAlpha(25), 0.75);
    assert.equal(S.pillAlpha(50), 0.5);
    assert.ok(Math.abs(S.pillAlpha(80) - 0.2) < 1e-9);
    assert.ok(Math.abs(S.pillAlpha(100) - 0.2) < 1e-9);
});

test('bullet size scales pill dimensions independently of font size', () => {
    const p = S.pillScale(150);
    const f = S.fontScale(13);
    assert.equal(S.scalePx(300, p), 450);
    assert.equal(S.compactHeight(32, p, f), 48);
    assert.equal(S.scaleFont(13, f), 13);
});

test('font size scales text with a readable floor and prevents pill clipping', () => {
    const smallF = S.fontScale(8);
    assert.equal(S.scaleFont(11, smallF), 8);
    assert.equal(S.scaleFont(13, smallF), 8);

    const bigF = S.fontScale(24);
    const p = S.pillScale(100);
    assert.equal(S.scaleFont(13, bigF), 24);
    assert.ok(S.compactHeight(30, p, bigF) >= 24 + 14);
    assert.ok(S.scaledWidth(150, p, bigF) > 150);
    assert.ok(S.scaledPanelHeight(300, p, bigF) > 300);

    const win = S.maxWindowSize(p, bigF);
    assert.ok(win.width >= S.scaledWidth(440, p, bigF) + 56);
    assert.ok(win.height >= S.scaledPanelHeight(406, p, bigF) + 44);
});

test('idleSideInfo: battery first, then the weather, then the date', () => {
    assert.equal(S.idleSideInfo(75, '18°'), 'battery');
    assert.equal(S.idleSideInfo(0, '18°'), 'battery');
    assert.equal(S.idleSideInfo(-1, '18°'), 'weather');
    assert.equal(S.idleSideInfo(-1, ''), 'date');
    assert.equal(S.idleSideInfo(-1, undefined), 'date');
    assert.equal(S.idleSideInfo(undefined, '-3°'), 'weather');
});
