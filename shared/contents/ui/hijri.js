.pragma library
/*
 * Gregorian → Hijri date with the tabular ("Kuwaiti") algorithm. Moon-sighting calendars can
 * differ by a day, so callers pass a day offset from the settings.
 */

var MONTHS = ["Muharram", "Safar", "Rabi' al-Awwal", "Rabi' al-Thani", "Jumada al-Ula", "Jumada al-Akhirah",
              "Rajab", "Sha'ban", "Ramadan", "Shawwal", "Dhu al-Qa'dah", "Dhu al-Hijjah"];
var MONTHS_AR = ["محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة",
                 "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة"];

// Returns { day, month (1-12), year }.
function fromDate(date, offsetDays) {
    var d = new Date(date.getFullYear(), date.getMonth(), date.getDate() + (offsetDays || 0));
    var day = d.getDate();
    var m = d.getMonth() + 1;
    var y = d.getFullYear();
    if (m < 3) {
        y -= 1;
        m += 12;
    }
    var a = Math.floor(y / 100);
    var b = 2 - a + Math.floor(a / 4);
    var jd = Math.floor(365.25 * (y + 4716)) + Math.floor(30.6001 * (m + 1)) + day + b - 1524;

    var cycleYears = 10631 / 30;
    var shift = 8.01 / 60;
    var z = jd - 1948084;
    var cycle = Math.floor(z / 10631);
    z -= 10631 * cycle;
    var j = Math.floor((z - shift) / cycleYears);
    var year = 30 * cycle + j;
    z -= Math.floor(j * cycleYears + shift);
    var month = Math.floor((z + 28.5001) / 29.5);
    if (month === 13) {
        month = 12;
    }
    return { day: z - Math.floor(29.5001 * month - 29), month: month, year: year };
}

function format(h, arabic) {
    return arabic ? h.day + " " + MONTHS_AR[h.month - 1] + " " + h.year
                  : h.day + " " + MONTHS[h.month - 1] + " " + h.year;
}

if (typeof module !== "undefined") {
    module.exports = { fromDate: fromDate, format: format };
}
