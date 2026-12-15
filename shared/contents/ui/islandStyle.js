.pragma library
/*
 * Pure sizing, font-scaling and transparency helpers for the Dynamic Island pill.
 * Used by Logic.qml, IslandView.qml and child components; tested in tests/island_style.test.mjs.
 */

var DEFAULT_FONT_SIZE = 13;
var MIN_FONT_SIZE = 8;
var MAX_FONT_SIZE = 28;

var DEFAULT_ISLAND_SIZE = 100;
var MIN_ISLAND_SIZE = 70;
var MAX_ISLAND_SIZE = 200;

var DEFAULT_TRANSPARENCY = 0;
// Past 80% the pill vanishes and its text floats over whatever is behind it.
var MAX_TRANSPARENCY = 80;

function clampNumber(value, fallback, min, max) {
    var n = Number(value);
    if (isNaN(n)) {
        n = fallback;
    }
    return Math.max(min, Math.min(max, n));
}

function clampFontSize(value) {
    return Math.round(clampNumber(value, DEFAULT_FONT_SIZE, MIN_FONT_SIZE, MAX_FONT_SIZE));
}

function clampIslandSize(value) {
    return Math.round(clampNumber(value, DEFAULT_ISLAND_SIZE, MIN_ISLAND_SIZE, MAX_ISLAND_SIZE));
}

function clampTransparency(value) {
    return Math.round(clampNumber(value, DEFAULT_TRANSPARENCY, 0, MAX_TRANSPARENCY));
}

function fontScale(fontSize) {
    return clampFontSize(fontSize) / DEFAULT_FONT_SIZE;
}

function pillScale(islandSize) {
    return clampIslandSize(islandSize) / DEFAULT_ISLAND_SIZE;
}

function pillAlpha(transparency) {
    return 1 - clampTransparency(transparency) / 100;
}

function scalePx(basePx, pScale) {
    return Math.round(basePx * pScale);
}

function scaleFont(basePx, fScale) {
    return Math.max(MIN_FONT_SIZE, Math.round(basePx * fScale));
}

function compactHeight(baseHeight, pScale, fScale) {
    return Math.max(scalePx(baseHeight, pScale), scaleFont(DEFAULT_FONT_SIZE, fScale) + scalePx(14, pScale));
}

function scaledWidth(baseWidth, pScale, fScale) {
    return Math.max(scalePx(baseWidth, pScale), Math.round(baseWidth * fScale * 0.85));
}

function scaledPanelHeight(baseHeight, pScale, fScale) {
    return Math.round(baseHeight * Math.max(pScale, fScale * 0.92));
}

function maxWindowSize(pScale, fScale) {
    return {
        width: scaledWidth(440, pScale, fScale) + 2 * 28,
        height: Math.round(416 * Math.max(pScale, fScale)) + 44
    };
}

// What the closed island shows on its right: the battery when the computer has one, otherwise
// the weather, otherwise the date (a desktop PC or a virtual machine has no battery).
function idleSideInfo(batteryPercent, weatherText) {
    if (batteryPercent >= 0)
        return "battery";
    return weatherText ? "weather" : "date";
}

if (typeof module !== "undefined") {
    module.exports = {
        DEFAULT_FONT_SIZE: DEFAULT_FONT_SIZE,
        MIN_FONT_SIZE: MIN_FONT_SIZE,
        MAX_FONT_SIZE: MAX_FONT_SIZE,
        DEFAULT_ISLAND_SIZE: DEFAULT_ISLAND_SIZE,
        MIN_ISLAND_SIZE: MIN_ISLAND_SIZE,
        MAX_ISLAND_SIZE: MAX_ISLAND_SIZE,
        DEFAULT_TRANSPARENCY: DEFAULT_TRANSPARENCY,
        MAX_TRANSPARENCY: MAX_TRANSPARENCY,
        clampFontSize: clampFontSize,
        clampIslandSize: clampIslandSize,
        clampTransparency: clampTransparency,
        fontScale: fontScale,
        pillScale: pillScale,
        pillAlpha: pillAlpha,
        scalePx: scalePx,
        scaleFont: scaleFont,
        compactHeight: compactHeight,
        scaledWidth: scaledWidth,
        scaledPanelHeight: scaledPanelHeight,
        maxWindowSize: maxWindowSize,
        idleSideInfo: idleSideInfo
    };
}
