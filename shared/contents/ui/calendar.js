.pragma library
/*
 * Reads an iCalendar (.ics) file, such as Google Calendar's "Secret address in iCal format",
 * and lists the meetings in a time window, with their video-call link.
 *
 * Handles: UTC / local / TZID times (using the file's own VTIMEZONE rules), recurring events
 * (DAILY, WEEKLY with BYDAY, MONTHLY by day or by weekday, YEARLY; INTERVAL, COUNT, UNTIL),
 * EXDATE, moved or cancelled single occurrences (RECURRENCE-ID), cancelled events, events the
 * calendar owner declined, and all-day events (skipped: they aren't meetings).
 */

var DAYS = { SU: 0, MO: 1, TU: 2, WE: 3, TH: 4, FR: 5, SA: 6 };

// ---------------------------------------------------------------- file structure

// Unfolds continuation lines and splits "NAME;PARAM=x:value" into { name, params, value }.
function parseLines(text) {
    var raw = (text || "").replace(/\r\n/g, "\n").replace(/\n[ \t]/g, "").split("\n");
    var out = [];
    for (var i = 0; i < raw.length; ++i) {
        var line = raw[i];
        if (!line) {
            continue;
        }
        // The value starts at the first ":" that is not inside a quoted parameter.
        var quoted = false, colon = -1;
        for (var j = 0; j < line.length; ++j) {
            var c = line[j];
            if (c === '"') quoted = !quoted;
            else if (c === ":" && !quoted) { colon = j; break; }
        }
        if (colon < 0) {
            continue;
        }
        var head = line.slice(0, colon).split(";");
        var params = {};
        for (var k = 1; k < head.length; ++k) {
            var eq = head[k].indexOf("=");
            if (eq > 0) {
                params[head[k].slice(0, eq).toUpperCase()] = head[k].slice(eq + 1).replace(/^"|"$/g, "");
            }
        }
        out.push({ name: head[0].toUpperCase(), params: params, value: line.slice(colon + 1) });
    }
    return out;
}

// Groups lines into nested components: { type, props: { NAME: [line, ...] }, children: [] }.
function parseComponents(lines) {
    var root = { type: "ROOT", props: {}, children: [] };
    var stack = [root];
    for (var i = 0; i < lines.length; ++i) {
        var l = lines[i];
        var top = stack[stack.length - 1];
        if (l.name === "BEGIN") {
            var comp = { type: l.value.toUpperCase(), props: {}, children: [] };
            top.children.push(comp);
            stack.push(comp);
        } else if (l.name === "END") {
            if (stack.length > 1) stack.pop();
        } else {
            (top.props[l.name] = top.props[l.name] || []).push(l);
        }
    }
    return root;
}

function prop(comp, name) {
    var list = comp.props[name];
    return list ? list[0] : null;
}

function unescapeText(s) {
    return (s || "").replace(/\\n/gi, "\n").replace(/\\([,;\\])/g, "$1");
}

// ---------------------------------------------------------------- date-times

// "20261130T150000" → wall-clock parts; "Z" suffix and VALUE=DATE are reported.
function parseStamp(value) {
    var m = /^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$/.exec(value || "");
    if (!m) {
        return null;
    }
    return {
        y: +m[1], mo: +m[2] - 1, d: +m[3],
        h: m[4] ? +m[4] : 0, mi: m[5] ? +m[5] : 0, s: m[6] ? +m[6] : 0,
        utc: !!m[7], dateOnly: !m[4],
    };
}

// Wall-clock parts as if they were UTC, in ms (handy for adding days without DST surprises).
function wallMs(p) {
    return Date.UTC(p.y, p.mo, p.d, p.h, p.mi, p.s);
}
function wallFromMs(ms) {
    var d = new Date(ms);
    return { y: d.getUTCFullYear(), mo: d.getUTCMonth(), d: d.getUTCDate(),
             h: d.getUTCHours(), mi: d.getUTCMinutes(), s: d.getUTCSeconds() };
}

// "+0200" → minutes.
function offsetMinutes(text) {
    var m = /^([+-])(\d{2})(\d{2})/.exec(text || "");
    return m ? (m[1] === "-" ? -1 : 1) * (+m[2] * 60 + +m[3]) : 0;
}

// The n-th (or last, n < 0) weekday of a month, as a day number.
function nthWeekday(year, month, weekday, n) {
    if (n > 0) {
        var first = new Date(Date.UTC(year, month, 1)).getUTCDay();
        return 1 + ((weekday - first + 7) % 7) + (n - 1) * 7;
    }
    var lastDay = new Date(Date.UTC(year, month + 1, 0)).getUTCDate();
    var lastWeekday = new Date(Date.UTC(year, month, lastDay)).getUTCDay();
    return lastDay - ((lastWeekday - weekday + 7) % 7) + (n + 1) * 7;
}

// Builds a "wall time → UTC offset" function from a VTIMEZONE's STANDARD/DAYLIGHT rules.
function makeZone(vtimezone) {
    var rules = [];
    for (var i = 0; i < vtimezone.children.length; ++i) {
        var c = vtimezone.children[i];
        if (c.type !== "STANDARD" && c.type !== "DAYLIGHT") continue;
        var start = parseStamp((prop(c, "DTSTART") || {}).value);
        var rrule = parseRule((prop(c, "RRULE") || {}).value || "");
        rules.push({ start: start, rrule: rrule, offset: offsetMinutes((prop(c, "TZOFFSETTO") || {}).value),
                     before: offsetMinutes((prop(c, "TZOFFSETFROM") || {}).value) });
    }
    // The transition of `rule` in `year` (wall time, in "as-UTC" ms), or null.
    function transition(rule, year) {
        if (!rule.start) return null;
        if (!rule.rrule.FREQ) {
            return rule.start.y === year ? wallMs(rule.start) : null;
        }
        if (year < rule.start.y) return null;
        var month = rule.rrule.BYMONTH ? +rule.rrule.BYMONTH.split(",")[0] - 1 : rule.start.mo;
        var day = rule.start.d;
        var byday = rule.rrule.BYDAY ? /^(-?\d+)?([A-Z]{2})$/.exec(rule.rrule.BYDAY.split(",")[0]) : null;
        if (byday) {
            day = nthWeekday(year, month, DAYS[byday[2]], byday[1] ? +byday[1] : 1);
        }
        return Date.UTC(year, month, day, rule.start.h, rule.start.mi, rule.start.s);
    }
    return function (wall) {
        var ms = wallMs(wall);
        var best = null, bestAt = -Infinity;
        for (var y = wall.y - 1; y <= wall.y; ++y) {
            for (var i = 0; i < rules.length; ++i) {
                var at = transition(rules[i], y);
                if (at !== null && at <= ms && at > bestAt) {
                    bestAt = at;
                    best = rules[i];
                }
            }
        }
        if (best) return best.offset;
        return rules.length ? rules[0].before : null;
    };
}

// Converts wall-clock parts in a zone to a real Date. `zone` is a function from makeZone,
// "UTC", or null (= the laptop's own time zone).
function toDate(wall, zone) {
    if (zone === "UTC") {
        return new Date(wallMs(wall));
    }
    if (typeof zone === "function") {
        var offset = zone(wall);
        if (offset !== null) {
            return new Date(wallMs(wall) - offset * 60000);
        }
    }
    return new Date(wall.y, wall.mo, wall.d, wall.h, wall.mi, wall.s);
}

function zoneFor(line, zones) {
    if (!line) return null;
    if (/Z$/.test(line.value)) return "UTC";
    var tzid = line.params.TZID;
    return tzid && zones[tzid] ? zones[tzid] : null;
}

// ---------------------------------------------------------------- recurrence

function parseRule(text) {
    var rule = {};
    (text || "").split(";").forEach(function (part) {
        var eq = part.indexOf("=");
        if (eq > 0) rule[part.slice(0, eq).toUpperCase()] = part.slice(eq + 1);
    });
    return rule;
}

// Start times (wall-clock "as-UTC" ms) of a recurring series up to `untilWall` (as-UTC ms).
function expand(startWall, rule, untilWall, untilRule) {
    var freq = rule.FREQ;
    var interval = Math.max(1, +(rule.INTERVAL || 1));
    var count = rule.COUNT ? +rule.COUNT : Infinity;
    var limit = Math.min(untilWall, untilRule);
    var start = wallMs(startWall);
    var out = [];
    var produced = 0;
    var guard = 0;
    var timeOfDay = ((startWall.h * 60 + startWall.mi) * 60 + startWall.s) * 1000;
    var DAY = 86400000;

    function push(ms) {
        if (ms < start) return true;
        if (ms > limit || produced >= count) return false;
        produced++;
        out.push(ms);
        return true;
    }

    if (freq === "DAILY") {
        for (var t = start; guard++ < 20000; t += interval * DAY) {
            if (!push(t)) break;
        }
    } else if (freq === "WEEKLY") {
        var days = rule.BYDAY ? rule.BYDAY.split(",").map(function (d) { return DAYS[d.slice(-2)]; })
                              : [new Date(start).getUTCDay()];
        days.sort();
        var weekStart = start - new Date(start).getUTCDay() * DAY; // Sunday of the first week
        outer: for (var w = weekStart; guard++ < 5000; w += interval * 7 * DAY) {
            for (var i = 0; i < days.length; ++i) {
                if (!push(w + days[i] * DAY)) break outer;
            }
        }
    } else if (freq === "MONTHLY" || freq === "YEARLY") {
        var stepMonths = freq === "MONTHLY" ? interval : interval * 12;
        var byday = rule.BYDAY ? /^(-?\d+)?([A-Z]{2})$/.exec(rule.BYDAY) : null;
        var monthDay = rule.BYMONTHDAY ? +rule.BYMONTHDAY : startWall.d;
        for (var n = 0; guard++ < 2000; n += stepMonths) {
            var y = startWall.y + Math.floor((startWall.mo + n) / 12);
            var mo = (startWall.mo + n) % 12;
            var day = byday ? nthWeekday(y, mo, DAYS[byday[2]], byday[1] ? +byday[1] : 1) : monthDay;
            var lastDay = new Date(Date.UTC(y, mo + 1, 0)).getUTCDate();
            if (day < 1 || day > lastDay) continue; // e.g. the 31st in a short month
            if (!push(Date.UTC(y, mo, day) + timeOfDay)) break;
        }
    } else {
        push(start);
    }
    return out;
}

// ---------------------------------------------------------------- meetings

// The calendar owner's address, from a Google "…/ical/<address>/private-…/basic.ics" link.
function ownerFromUrl(url) {
    var m = /\/ical\/([^\/]+)\//.exec(url || "");
    return m ? decodeURIComponent(m[1]).toLowerCase() : "";
}

var LINK = /https:\/\/(?:meet\.google\.com\/[a-z0-9-]+|[\w.-]*zoom\.us\/j\/[^\s<>"\\]+|teams\.microsoft\.com\/l\/meetup-join\/[^\s<>"\\]+)/i;

function meetingLink(ev) {
    var conf = prop(ev, "X-GOOGLE-CONFERENCE");
    if (conf && /^https:/.test(conf.value)) return conf.value;
    var text = [prop(ev, "LOCATION"), prop(ev, "DESCRIPTION"), prop(ev, "URL")]
        .map(function (l) { return l ? unescapeText(l.value) : ""; }).join("\n");
    var m = LINK.exec(text);
    return m ? m[0] : "";
}

function declinedBy(ev, owner) {
    if (!owner) return false;
    var attendees = ev.props.ATTENDEE || [];
    for (var i = 0; i < attendees.length; ++i) {
        var a = attendees[i];
        if (a.value.toLowerCase().replace(/^mailto:/, "") === owner && a.params.PARTSTAT === "DECLINED") {
            return true;
        }
    }
    return false;
}

/*
 * Meetings starting between `from` and `to` (Dates), sorted by start:
 * [{ uid, title, start: Date, end: Date, link }]
 */
function meetings(text, from, to, calendarUrl) {
    var root = parseComponents(parseLines(text));
    var cal = root.children.filter(function (c) { return c.type === "VCALENDAR"; })[0] || root;
    var owner = ownerFromUrl(calendarUrl);

    var zones = {};
    cal.children.forEach(function (c) {
        if (c.type === "VTIMEZONE" && prop(c, "TZID")) zones[prop(c, "TZID").value] = makeZone(c);
    });

    var events = cal.children.filter(function (c) { return c.type === "VEVENT"; });

    // Single occurrences that were moved or cancelled, by "uid|original start".
    var overrides = {};
    events.forEach(function (ev) {
        var rid = prop(ev, "RECURRENCE-ID");
        if (rid && prop(ev, "UID")) {
            var p = parseStamp(rid.value);
            if (p) overrides[prop(ev, "UID").value + "|" + toDate(p, zoneFor(rid, zones)).getTime()] = true;
        }
    });

    var out = [];
    // Meetings starting in [from, to], and ones already in progress at `from` (so "is a meeting
    // on now?" stays true until it ends).
    function add(ev, start, end) {
        if (start <= to && end > from) {
            out.push({
                uid: (prop(ev, "UID") || {}).value || "",
                title: unescapeText((prop(ev, "SUMMARY") || {}).value) || "Meeting",
                start: start, end: end, link: meetingLink(ev),
            });
        }
    }

    events.forEach(function (ev) {
        var status = (prop(ev, "STATUS") || {}).value;
        var dtstart = prop(ev, "DTSTART");
        if (!dtstart || status === "CANCELLED" || declinedBy(ev, owner)) return;
        var startWall = parseStamp(dtstart.value);
        if (!startWall || startWall.dateOnly || dtstart.params.VALUE === "DATE") return; // all-day
        var zone = zoneFor(dtstart, zones);
        var dtend = prop(ev, "DTEND");
        var endWall = dtend ? parseStamp(dtend.value) : null;
        var durationMs = endWall ? toDate(endWall, zoneFor(dtend, zones)) - toDate(startWall, zone) : 30 * 60000;

        var rrule = prop(ev, "RRULE");
        if (!rrule || prop(ev, "RECURRENCE-ID")) {
            var s = toDate(startWall, zone);
            add(ev, s, new Date(s.getTime() + durationMs));
            return;
        }

        var rule = parseRule(rrule.value);
        var untilRule = Infinity;
        if (rule.UNTIL) {
            var u = parseStamp(rule.UNTIL);
            if (u) untilRule = wallMs(wallFromMs(toDate(u, u.utc ? "UTC" : zone).getTime() + 0)) + 14 * 3600000;
        }
        var excluded = {};
        (ev.props.EXDATE || []).forEach(function (l) {
            l.value.split(",").forEach(function (v) {
                var p = parseStamp(v);
                if (p) excluded[toDate(p, zoneFor(l, zones) || zone).getTime()] = true;
            });
        });
        var uid = (prop(ev, "UID") || {}).value;
        // Expand in wall time a little past `to` (time zones can differ by up to 14 h).
        var untilWall = to.getTime() + 15 * 3600000;
        expand(startWall, rule, untilWall, untilRule).forEach(function (ms) {
            var s = toDate(wallFromMs(ms), zone);
            if (rule.UNTIL && u && s.getTime() > toDate(u, u.utc ? "UTC" : zone).getTime()) return;
            if (excluded[s.getTime()] || overrides[uid + "|" + s.getTime()]) return;
            add(ev, s, new Date(s.getTime() + durationMs));
        });
    });

    out.sort(function (a, b) { return a.start - b.start; });
    return out;
}

if (typeof module !== "undefined") {
    module.exports = { meetings: meetings, parseLines: parseLines, ownerFromUrl: ownerFromUrl };
}
