.pragma library
/*
 * The island's own translations, so its language can be chosen in its settings independently of
 * the system language. English is the source text; Arabic comes from the tables below.
 *
 *   tr(lang, "Text with %1", [arg])            → translated text with %1… filled in
 *   trp(lang, "%1 minute", "%1 minutes", n, [more args])  → the right plural form for n
 *
 * `lang` is "ar" or anything else (= English). Keep %1, %2 placeholders exactly as in English.
 */

var AR = {
  "Show on every screen": "العرض على كل الشاشات",
  "Notifications:": "الإشعارات:",
  "Hide KDE's own popups (turns on Do Not Disturb)": "إخفاء النوافذ المنبثقة الخاصة بـ KDE (يفعّل وضع عدم الإزعاج)",
  "Island:": "الجزيرة:",
  "Hide when nothing is happening": "إخفاؤها عند عدم وجود نشاط",
  "Distance from top (px):": "المسافة من الأعلى (بكسل):",
  "Music:": "الموسيقى:",
  "Show synced lyrics (looks songs up on lrclib.net)": "عرض كلمات الأغاني المتزامنة (البحث عنها في lrclib.net)",
  "Weather:": "الطقس:",
  "Show the weather in the open island (Open-Meteo)": "عرض الطقس في الجزيرة المفتوحة (Open-Meteo)",
  "Focus timer": "مؤقت التركيز",
  "Focus for:": "مدة التركيز:",
  "Then a break of:": "ثم استراحة مدتها:",
  "Alerts": "التنبيهات",
  "Keyboard layout and Caps Lock changes": "تغييرات تخطيط لوحة المفاتيح وCaps Lock",
  "Dots while the camera is on or the screen is recorded": "نقاط عند تشغيل الكاميرا أو تسجيل الشاشة",
  "Warn when the CPU runs too hot": "تحذير عند ارتفاع حرارة المعالج",
  "Software updates available": "تتوفر تحديثات البرامج",
  "Meetings": "الاجتماعات",
  "Calendar link:": "رابط التقويم:",
  "Paste your calendar's secret iCal address": "ألصق عنوان iCal السري لتقويمك",
  "Google Calendar: Settings → your calendar → Integrate calendar → copy \"Secret address in iCal format\". The link stays on this computer.": "Google Calendar: الإعدادات ← تقويمك ← دمج التقويم ← انسخ «العنوان السري بتنسيق iCal». سيبقى الرابط على هذا الحاسوب.",
  "A short preview of what you copy (never passwords)": "معاينة قصيرة لما تنسخه (ليست كلمات المرور أبدًا)",
  "My phone via KDE Connect: battery, calls, texts, Ring": "هاتفي عبر KDE Connect: البطارية والمكالمات والرسائل والرنين",
  "Heads-up before meetings:": "تنبيه قبل الاجتماعات:",
  "Health reminders": "تذكيرات صحية",
  "Remind me (paused while I'm away or on a call)": "ذكّرني (متوقفة أثناء غيابي أو مكالمتي)",
  "Drink water every:": "اشرب الماء كل:",
  "Stand up every:": "انهض كل:",
  "Rest eyes every:": "أرح عينيك كل:",
  "Check posture every:": "تحقق من وضعيتك كل:",
  "Prayer times": "أوقات الصلاة",
  "Show Islamic prayer times": "إظهار أوقات الصلاة الإسلامية",
  "Location:": "الموقع:",
  "%1, %2 (detected automatically)": "%1، %2 (مكتشف تلقائيًا)",
  "Detecting… (needs an internet connection once)": "جارٍ الاكتشاف… (يتطلب اتصالًا بالإنترنت مرة واحدة)",
  "Calculation:": "الحساب:",
  ", Hanafi Asr": "، عصر حنفي",
  "Show next prayer in island:": "إظهار الصلاة التالية في الجزيرة:",
  "Never": "أبدًا",
  "Heads-up before prayer:": "تنبيه قبل الصلاة:",
  "Hijri date adjustment:": "تعديل التاريخ الهجري:",
  "None": "لا شيء",
  "Adhan audio file:": "ملف صوت الأذان:",
  "Optional: path to an .mp3, .ogg or .wav file": "اختياري: مسار ملف .mp3 أو .ogg أو .wav",
  "Play a sound at prayer time (the adhan file above, or a soft chime)": "تشغيل صوت وقت الصلاة (ملف الأذان أعلاه أو نغمة رقيقة)",
  "Iftar": "الإفطار",
  "Suhoor ends": "ينتهي السحور",
  "in %1h %2m": "خلال %1 س و%2 د",
  "in %1m": "خلال %1 د",
  "%1 in %2": "%1 بعد %2",
  "Focus": "تركيز",
  "Break": "استراحة",
  "REC": "تسجيل",
  "Join now": "انضم الآن",
  "Join": "انضم",
  "Stop focus": "إيقاف التركيز",
  "%1 min": "%1 د",
  "Cancel timer · %1": "إلغاء المؤقت · %1",
  "Image copied": "تم نسخ الصورة",
  "Copied: %1": "تم النسخ: %1",
  "Screenshot": "لقطة شاشة",
  "Incoming call": "مكالمة واردة",
  "Phone": "الهاتف",
  "Phone battery low": "بطارية الهاتف منخفضة",
  "%1 at %2%": "%1 عند %2%",
  "Plug in your phone": "وصّل هاتفك بالشاحن",
  "Failed": "فشل",
  "Done": "تم",
  "Charging": "جارٍ الشحن",
  "On battery": "على البطارية",
  "%1%": "%1%",
  "Fully charged": "مشحونة بالكامل",
  "You can unplug your charger": "يمكنك فصل الشاحن",
  "Low battery": "البطارية منخفضة",
  "%1% left": "متبقٍ %1%",
  "Plug in your charger": "وصّل الشاحن",
  "Connected": "متصل",
  "Disconnected": "غير متصل",
  "%1% battery": "البطارية %1%",
  "%1h %2m": "%1 س و%2 د",
  "%1m": "%1 د",
  "%1 %2%": "%1 %2%",
  "VPN connected": "تم الاتصال بـ VPN",
  "VPN disconnected": "تم قطع اتصال VPN",
  "Offline": "غير متصل",
  "No network connection": "لا يوجد اتصال بالشبكة",
  "Timer": "المؤقت",
  "Time's up": "انتهى الوقت",
  "Hydrate": "اشرب الماء",
  "Time for a glass of water": "حان وقت شرب الماء",
  "Take a few sips of water": "اشرب بضع رشفات من الماء",
  "Refill your water glass": "أعد ملء كوب الماء",
  "Staying hydrated keeps you focused": "يساعدك الترطيب على التركيز",
  "Move": "تحرك",
  "Stand up and stretch": "انهض وتمدد",
  "Take a short walk": "تمشَّ قليلًا",
  "Get up and move for 2 minutes": "انهض وتحرك لمدة دقيقتين",
  "Your back will thank you": "سيشكرك ظهرك",
  "Rest your eyes": "أرح عينيك",
  "Look at something far away for 20 seconds": "انظر إلى شيء بعيد لمدة 20 ثانية",
  "Blink a few times and relax your focus": "ارمش عدة مرات وأرح عينيك",
  "Posture": "وضعية الجسم",
  "Check your posture": "تحقق من وضعيتك",
  "Back straight, shoulders relaxed, screen at eye level": "ظهر مستقيم، وكتفان مرتاحان، والشاشة بمستوى العين",
  "Prayer time": "وقت الصلاة",
  "It's time for %1": "حان وقت %1",
  "%1 · %2": "%1 · %2",
  "Prayer": "الصلاة",
  "At %1": "في %1",
  "The calendar link returned an error (%1)": "أعاد رابط التقويم خطأً (%1)",
  "Couldn't reach the calendar link": "تعذر الوصول إلى رابط التقويم",
  "Couldn't read the calendar": "تعذرت قراءة التقويم",
  "%1 · Click to join": "%1 · انقر للانضمام",
  "Starting now": "يبدأ الآن",
  "Click to join": "انقر للانضمام",
  "Caps Lock on": "تم تشغيل Caps Lock",
  "Caps Lock off": "تم إيقاف Caps Lock",
  "Running hot": "حرارة مرتفعة",
  "CPU at %1 °C": "المعالج عند %1 °م",
  "Close heavy apps or give the laptop some air": "أغلق التطبيقات الثقيلة أو هوِّ الحاسوب المحمول",
  "Updates": "تحديثات",
  "Click to open Discover": "انقر لفتح Discover",
  "Ring": "رنين",
  "While you focused": "أثناء التركيز",
  "Time for a %1-minute break": "حان وقت استراحة مدتها %1 دقيقة",
  "Back to focus for %1 minutes": "العودة إلى التركيز لمدة %1 دقيقة",
  "Off": "إيقاف",
  "Fajr": "الفجر",
  "Dhuhr": "الظهر",
  "Asr": "العصر",
  "Maghrib": "المغرب",
  "Isha": "العشاء",
  "Calls and work": "المكالمات والعمل",
  "Call pill with a mute button while you're in a call": "فقاعة مكالمة مع زر كتم الصوت أثناء المكالمة",
  "Hold notifications during calls and screen sharing": "إيقاف الإشعارات أثناء المكالمات ومشاركة الشاشة",
  "Tell me when checks on my GitHub pull requests finish (gh)": "أخبرني عند اكتمال فحوصات طلبات السحب على GitHub (gh)",
  "Download speed during big downloads": "سرعة التنزيل أثناء التنزيلات الكبيرة",
  "Keep the last few copied texts in the open island": "الاحتفاظ بآخر النصوص المنسوخة في الجزيرة المفتوحة",
  "Daily": "يوميًا",
  "Water goal (glasses):": "هدف الماء (أكواب):",
  "Suggest a break after:": "اقتراح استراحة بعد:",
  "End-of-day summary at:": "ملخص نهاية اليوم عند:",
  "%1 today": "%1 اليوم",
  "Drank one": "شربت كوبًا",
  "Prayed": "أديت الصلاة",
  "Browser call": "مكالمة عبر المتصفح",
  "Call": "مكالمة",
  "Copied again": "نُسخت مجددًا",
  "Take a break": "خذ استراحة",
  "You've been working for %1": "لقد كنت تعمل لمدة %1",
  "Stand up, stretch and rest your eyes for a few minutes": "انهض وتمدد وأرح عينيك لبضع دقائق",
  "Water: %1 of %2": "الماء: %1 من %2",
  "Your day": "يومك",
  "%1 active · %2 focus rounds": "نشاط %1 · %2 جولات تركيز",
  "Water %1 of %2 · Prayers %3 of 5": "الماء %1 من %2 · الصلوات %3 من 5",
  "Checks passed": "نجحت الفحوصات",
  "Checks failed": "فشلت الفحوصات"
};
var AR_PLURAL = {
  "%1 minute before": ["قبل دقيقة", "قبل دقيقتين", "قبل %1 دقائق", "قبل %1 دقيقة"],
  "%1 day": ["يوم", "يومان", "%1 أيام", "%1 يوم"],
  "%1 minute timer finished": ["انتهى مؤقت مدته دقيقة", "انتهى مؤقت مدته دقيقتان", "انتهى مؤقت مدته %1 دقائق", "انتهى مؤقت مدته %1 دقيقة"],
  "%2 in %1 minute": ["%2 بعد دقيقة", "%2 بعد دقيقتين", "%2 بعد %1 دقائق", "%2 بعد %1 دقيقة"],
  "Meeting in %1 minute": ["اجتماع بعد دقيقة", "اجتماع بعد دقيقتين", "اجتماع بعد %1 دقائق", "اجتماع بعد %1 دقيقة"],
  "%1 update available": ["تحديث متاح", "تحديثان متاحان", "%1 تحديثات متاحة", "%1 تحديثًا متاحًا"],
  "%1 notification": ["إشعار", "إشعاران", "%1 إشعارات", "%1 إشعارًا"],
  "%1 focus round done": ["اكتملت جولة تركيز", "اكتملتا جولتا تركيز", "اكتملت %1 جولات تركيز", "اكتملت %1 جولة تركيز"],
  "%1 minute": ["دقيقة", "دقيقتان", "%1 دقائق", "%1 دقيقة"],
  "%1 PR failing": ["PR فاشل", "PR فاشلان", "%1 طلبات PR فاشلة", "%1 طلب PR فاشل"]
};
function fill(text, args) {
    var out = String(text);
    for (var i = 0; i < args.length; ++i) {
        out = out.split("%" + (i + 1)).join(String(args[i]));
    }
    return out;
}

function tr(lang, text, args) {
    var t = lang === "ar" && AR.hasOwnProperty(text) ? AR[text] : text;
    return fill(t, args || []);
}

// Arabic has forms for 1, 2, 3–10 and 11+; English for 1 and the rest. %1 is the count.
function trp(lang, singular, plural, n, args) {
    var all = [n].concat(args || []);
    if (lang === "ar" && AR_PLURAL.hasOwnProperty(singular)) {
        var forms = AR_PLURAL[singular];
        var form = n === 1 ? forms[0] : n === 2 ? forms[1] : (n % 100 >= 3 && n % 100 <= 10) ? forms[2] : forms[3];
        return fill(form, all);
    }
    return fill(n === 1 ? singular : plural, all);
}

if (typeof module !== "undefined") {
    module.exports = { tr: tr, trp: trp, AR: AR, AR_PLURAL: AR_PLURAL };
}
