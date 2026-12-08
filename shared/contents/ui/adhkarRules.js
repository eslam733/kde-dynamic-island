.pragma library
/*
 * The adhkar rules that need no UI, shared by KDE (QML) and GNOME (turned into an ES module by
 * the GNOME build): when the morning and evening adhkar are due, which dhikr or verse comes next,
 * and the counter. The data (adhkar.js) is passed in, so this file imports nothing.
 * Tests: tests/adhkar_rules.test.mjs.
 */

var OFFER_DELAY_MS = 20 * 60 * 1000;  // offer the morning/evening adhkar 20 min into the window
var MAX_LATER = 2;                     // "Later" can put the offer off twice per window

// "morning" between Fajr and Dhuhr, "evening" between Asr and Maghrib, otherwise "".
// `times` is { fajr, dhuhr, asr, maghrib } (Dates) for today, or null without prayer times.
function windowAt(now, times) {
    if (!times) {
        return "";
    }
    var t = now.getTime();
    if (t >= times.fajr.getTime() && t < times.dhuhr.getTime()) {
        return "morning";
    }
    if (t >= times.asr.getTime() && t < times.maghrib.getTime()) {
        return "evening";
    }
    return "";
}

function pad(n) {
    return (n < 10 ? "0" : "") + n;
}

// The key a window's offer is remembered under, e.g. "2026-12-08:morning" (local date).
function windowKey(now, kind) {
    return now.getFullYear() + "-" + pad(now.getMonth() + 1) + "-" + pad(now.getDate()) + ":" + kind;
}

// Whether to offer `kind` ("morning" / "evening") now: inside its window, at least 20 minutes in,
// not offered yet today (lastOfferedKey), and not put off with "Later" (laterUntil, laterCount).
function shouldOffer(now, times, kind, lastOfferedKey, laterUntil, laterCount) {
    if (windowAt(now, times) !== kind) {
        return false;
    }
    var start = kind === "morning" ? times.fajr : times.asr;
    if (now.getTime() - start.getTime() < OFFER_DELAY_MS) {
        return false;
    }
    if (lastOfferedKey === windowKey(now, kind)) {
        return false;
    }
    return now.getTime() >= (laterUntil || 0) && (laterCount || 0) <= MAX_LATER;
}

// The adhkar of a set: "morning", "evening" or "tasbeeh".
function setFor(data, kind) {
    if (kind === "morning") {
        return data.MORNING;
    }
    if (kind === "evening") {
        return data.EVENING;
    }
    if (kind === "tasbeeh") {
        return data.TASBEEH;
    }
    return [];
}

function shuffled(length, random, avoidFirst) {
    var order = [];
    for (var i = 0; i < length; i++) {
        order.push(i);
    }
    for (var j = length - 1; j > 0; j--) {
        var k = Math.floor(random() * (j + 1));
        var swap = order[j];
        order[j] = order[k];
        order[k] = swap;
    }
    // Don't start a new round with the item the last round ended on.
    if (length > 1 && order[0] === avoidFirst) {
        order.push(order.shift());
    }
    return order;
}

// The next hourly item: a dhikr from SHORT, or (when versesOn) a verse, taking turns. Each pool is
// walked in a shuffled order, reshuffled when it runs out. `state` is what the previous call
// returned (null at first). Returns { item, kind: "dhikr" | "verse", state }.
function nextHourly(data, state, versesOn, random) {
    var s = state ? {
        step: state.step,
        dhikr: { order: state.dhikr.order, pos: state.dhikr.pos, last: state.dhikr.last },
        verse: { order: state.verse.order, pos: state.verse.pos, last: state.verse.last },
    } : { step: 0, dhikr: { order: [], pos: 0, last: -1 }, verse: { order: [], pos: 0, last: -1 } };
    var kind = versesOn && data.VERSES.length && s.step % 2 === 1 ? "verse" : "dhikr";
    var pool = kind === "verse" ? data.VERSES : data.SHORT;
    var walk = s[kind];
    if (walk.pos >= walk.order.length) {
        walk.order = shuffled(pool.length, random, walk.last);
        walk.pos = 0;
    }
    var index = walk.order[walk.pos];
    walk.pos += 1;
    walk.last = index;
    s.step = versesOn ? s.step + 1 : 0;
    return { item: pool[index], kind: kind, state: s };
}

// One tap of the counter. `state` is { set, index, count }. At the dhikr's count the next one comes
// up (advanced); after the last one the set is finished.
function tap(state) {
    var item = state.set[state.index];
    var count = state.count + 1;
    if (count < item.count) {
        return { state: { set: state.set, index: state.index, count: count }, advanced: false, finished: false };
    }
    if (state.index + 1 >= state.set.length) {
        return { state: { set: state.set, index: state.index, count: count }, advanced: false, finished: true };
    }
    return { state: { set: state.set, index: state.index + 1, count: 0 }, advanced: true, finished: false };
}

// After the counter moves to the next dhikr, taps are ignored for a moment, so a quick extra tap
// doesn't count on a dhikr you haven't read yet. `advancedAt` is when it moved (0 = not yet).
var TAP_PAUSE_MS = 600;
function tapPaused(advancedAt, nowMs) {
    return advancedAt > 0 && nowMs - advancedAt < TAP_PAUSE_MS;
}

// Skip to the next dhikr; finished when there is none.
function skip(state) {
    if (state.index + 1 >= state.set.length) {
        return { state: state, finished: true };
    }
    return { state: { set: state.set, index: state.index + 1, count: 0 }, finished: false };
}

// The font size for a text of `textLength` characters: `base` up to 60 characters, then smaller,
// never below 12 (from about 400 characters).
function fontSizeFor(textLength, base) {
    if (textLength <= 60) {
        return base;
    }
    var shrink = (textLength - 60) / 340;   // 0 at 60 characters, 1 at 400
    return Math.max(12, Math.round(base - Math.min(1, shrink) * (base - 12)));
}
