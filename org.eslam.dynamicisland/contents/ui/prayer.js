.pragma library
/*
 * Islamic prayer times from latitude/longitude, using the standard astronomical formulas
 * (sun declination + equation of time, twilight angles for Fajr/Isha, shadow length for Asr).
 */

// Twilight angles (degrees below the horizon). `ishaMinutes` means a fixed delay after Maghrib.
var METHODS = {
    egypt:    { name: "Egyptian General Authority of Survey", fajr: 19.5, isha: 17.5 },
    mwl:      { name: "Muslim World League", fajr: 18, isha: 17 },
    isna:     { name: "Islamic Society of North America", fajr: 15, isha: 15 },
    makkah:   { name: "Umm al-Qura, Makkah", fajr: 18.5, ishaMinutes: 90 },
    karachi:  { name: "University of Islamic Sciences, Karachi", fajr: 18, isha: 18 },
    dubai:    { name: "Dubai", fajr: 18.2, isha: 18.2 },
    kuwait:   { name: "Kuwait", fajr: 18, isha: 17.5 },
    qatar:    { name: "Qatar", fajr: 18, ishaMinutes: 90 },
    turkey:   { name: "Diyanet, Turkey", fajr: 18, isha: 17 },
    seasia:   { name: "Southeast Asia (JAKIM / Kemenag / MUIS)", fajr: 20, isha: 18 },
};

var COUNTRY_METHOD = {
    EG: "egypt", SD: "egypt", LY: "egypt", SY: "egypt", LB: "egypt", IQ: "egypt", JO: "mwl", PS: "egypt",
    SA: "makkah", YE: "makkah", BH: "makkah", OM: "makkah",
    AE: "dubai", KW: "kuwait", QA: "qatar", TR: "turkey",
    PK: "karachi", IN: "karachi", BD: "karachi", AF: "karachi",
    US: "isna", CA: "isna",
    MY: "seasia", ID: "seasia", SG: "seasia", BN: "seasia",
};

// Countries where the Hanafi (later) Asr is the common convention.
var HANAFI = { PK: true, IN: true, BD: true, AF: true };

function methodForCountry(country) {
    return COUNTRY_METHOD[country] || "mwl";
}

function deg(r) { return r * 180 / Math.PI; }
function rad(d) { return d * Math.PI / 180; }
function fix(a, b) { a = a - b * Math.floor(a / b); return a < 0 ? a + b : a; }

function julian(year, month, day) {
    if (month <= 2) { year -= 1; month += 12; }
    var A = Math.floor(year / 100);
    var B = 2 - A + Math.floor(A / 4);
    return Math.floor(365.25 * (year + 4716)) + Math.floor(30.6001 * (month + 1)) + day + B - 1524.5;
}

// Sun declination (degrees) and equation of time (hours) for a Julian day.
function sun(jd) {
    var D = jd - 2451545.0;
    var g = fix(357.529 + 0.98560028 * D, 360);
    var q = fix(280.459 + 0.98564736 * D, 360);
    var L = fix(q + 1.915 * Math.sin(rad(g)) + 0.020 * Math.sin(rad(2 * g)), 360);
    var e = 23.439 - 0.00000036 * D;
    var RA = fix(deg(Math.atan2(Math.cos(rad(e)) * Math.sin(rad(L)), Math.cos(rad(L)))) / 15, 24);
    return {
        decl: deg(Math.asin(Math.sin(rad(e)) * Math.sin(rad(L)))),
        eqt: q / 15 - RA,
    };
}

/*
 * Returns today's times as Date objects:
 * { fajr, sunrise, dhuhr, asr, maghrib, isha, method }
 * `date` is a JS Date (only its calendar day is used); times are in the laptop's timezone.
 */
function compute(date, lat, lng, methodKey, hanafi) {
    var method = METHODS[methodKey] || METHODS.mwl;
    var y = date.getFullYear(), m = date.getMonth() + 1, d = date.getDate();
    var tz = -new Date(y, m - 1, d, 12).getTimezoneOffset() / 60;
    var jd = julian(y, m, d) - lng / (15 * 24);

    function noon(t) { return fix(12 - sun(jd + t / 24).eqt, 24); }
    // Time when the sun is `angle` degrees below the horizon; before noon if `ccw`.
    function sunAngleTime(angle, t, ccw) {
        var s = sun(jd + t / 24);
        var x = (-Math.sin(rad(angle)) - Math.sin(rad(s.decl)) * Math.sin(rad(lat)))
              / (Math.cos(rad(s.decl)) * Math.cos(rad(lat)));
        var h = deg(Math.acos(Math.max(-1, Math.min(1, x)))) / 15;
        return noon(t) + (ccw ? -h : h);
    }
    function asrTime(factor, t) {
        var s = sun(jd + t / 24);
        var angle = -deg(Math.atan(1 / (factor + Math.tan(rad(Math.abs(lat - s.decl))))));
        return sunAngleTime(angle, t, false);
    }

    // Two passes: estimate, then recompute the sun's position at each estimated time.
    var t = { fajr: 5, sunrise: 6, dhuhr: 12, asr: 13, maghrib: 18, isha: 18 };
    for (var pass = 0; pass < 2; ++pass) {
        t = {
            fajr: sunAngleTime(method.fajr, t.fajr, true),
            sunrise: sunAngleTime(0.833, t.sunrise, true),
            dhuhr: noon(t.dhuhr),
            asr: asrTime(hanafi ? 2 : 1, t.asr),
            maghrib: sunAngleTime(0.833, t.maghrib, false),
            isha: method.ishaMinutes ? 0 : sunAngleTime(method.isha, t.isha, false),
        };
    }
    if (method.ishaMinutes) {
        t.isha = t.maghrib + method.ishaMinutes / 60;
    }

    var out = { method: method.name };
    for (var key in t) {
        var hours = t[key] + tz - lng / 15;
        var minutes = Math.round(hours * 60);
        out[key] = new Date(y, m - 1, d, 0, minutes, 0, 0);
    }
    return out;
}

var PRAYERS = ["fajr", "dhuhr", "asr", "maghrib", "isha"];
var NAMES = { fajr: "Fajr", dhuhr: "Dhuhr", asr: "Asr", maghrib: "Maghrib", isha: "Isha" };

// The next prayer after `now`: { key, name, time } (looks into tomorrow after Isha).
function next(now, lat, lng, methodKey, hanafi) {
    var today = compute(now, lat, lng, methodKey, hanafi);
    for (var i = 0; i < PRAYERS.length; ++i) {
        if (today[PRAYERS[i]] > now) {
            return { key: PRAYERS[i], name: NAMES[PRAYERS[i]], time: today[PRAYERS[i]] };
        }
    }
    var tomorrow = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 12);
    var t = compute(tomorrow, lat, lng, methodKey, hanafi);
    return { key: "fajr", name: NAMES.fajr, time: t.fajr };
}

if (typeof module !== "undefined") {
    module.exports = { compute: compute, next: next, methodForCountry: methodForCountry, HANAFI: HANAFI };
}
