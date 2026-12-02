import Foundation

/// App language: English, Arabic, Persian. Arabic and Persian are right-to-left; Persian uses Persian digits.
enum Lang: Int, CaseIterable, Identifiable {
    case en = 0, ar = 1, fa = 2

    var id: Int { rawValue }
    var name: String { ["English", "العربية", "فارسی"][rawValue] }
    var pill: String { ["EN", "ع", "فا"][rawValue] }
    var rtl: Bool { self != .en }

    /// The language the app was set to (the widget follows the phone's language instead).
    static var current: Lang { Lang(rawValue: UserDefaults.standard.integer(forKey: "lang")) ?? .en }

    static var device: Lang {
        let p = Locale.preferredLanguages.first ?? "en"
        if p.hasPrefix("fa") { return .fa }
        if p.hasPrefix("ar") { return .ar }
        return .en
    }

    /// Persian gets ۰-۹ and Persian separators; English and Arabic keep 0-9.
    func num(_ s: String) -> String {
        guard self == .fa else { return s }
        var out = ""
        for ch in s {
            if let d = ch.wholeNumberValue, ch.isASCII {
                out.append(Character(UnicodeScalar(0x06F0 + d)!))
            } else if ch == "," {
                out.append("\u{066C}")
            } else if ch == "." {
                out.append("\u{066B}")
            } else {
                out.append(ch)
            }
        }
        return out
    }
}

/// One text in the three languages.
struct T {
    let en: String, ar: String, fa: String
    init(_ en: String, _ ar: String, _ fa: String) { self.en = en; self.ar = ar; self.fa = fa }
    func callAsFunction(_ l: Lang) -> String { [en, ar, fa][l.rawValue] }
}

enum S {
    static let title = T("Exchange Rates", "أسعار الصرف", "نرخ ارز")
    static let updated = T("Updated %@", "آخر تحديث %@", "به‌روزرسانی %@")
    static let tapRefresh = T("Tap refresh to get the rates", "اضغط تحديث لجلب الأسعار", "برای دریافت نرخ‌ها، دکمهٔ به‌روزرسانی را بزنید")
    static let updating = T("Updating…", "جارٍ التحديث…", "در حال به‌روزرسانی…")
    static let oneUsd = T("1 $ =", "1 دولار =", "۱ دلار =")
    static let toman = T("Toman", "تومان", "تومان")
    static let iqd = T("IQD", "دينار", "دینار")
    static let gold21 = T("Gold 21 · mithqal", "ذهب عيار 21 · مثقال", "طلای ۲۱ عیار · مثقال")
    static let goldShort = T("Gold 21", "ذهب 21", "طلای ۲۱")
    static let usdLabel = T("US Dollar", "دولار أمريكي", "دلار آمریکا")
    static let tomanLabel = T("Iranian Toman", "تومان إيراني", "تومان ایران")
    static let iqdLabel = T("Iraqi Dinar", "دينار عراقي", "دینار عراق")
    static let iqdUnit = T("IQD", "د.ع", "دینار")
    static let ratesUpdated = T("Rates updated", "تم تحديث الأسعار", "نرخ‌ها به‌روز شد")
    static let noConnection = T("No connection — showing the last rates", "لا يوجد اتصال — تُعرض آخر الأسعار", "اتصال برقرار نشد — آخرین نرخ‌ها نمایش داده می‌شود")
    static let couldnt = T("Couldn't update:", "تعذّر تحديث:", "به‌روزرسانی نشد:")
    static let goldWord = T("Gold", "الذهب", "طلا")
    static let shareHead = T("💱 Exchange rates", "💱 أسعار الصرف", "💱 نرخ ارز")
    static let perMithqal = T("IQD / mithqal", "دينار / مثقال", "دینار / مثقال")
    static let notifTitle = T("Exchange rates updated", "تم تحديث أسعار الصرف", "نرخ ارز به‌روز شد")
    static let language = T("Language", "اللغة", "زبان")
    static let about = T("About", "حول التطبيق", "درباره")
    static let aboutText = T(
        "Toman rate: arzdigital.com\nDinar rate (Baghdad Al-Kifah) and gold 21: IQWealth (iraqsm.com)\n\nRates update by themselves (see Settings). You get a notification when a rate changes.\nLong-press the dinar or toman rate to type it by hand.",
        "سعر التومان: arzdigital.com\nسعر الدينار (بورصة الكفاح، بغداد) وذهب عيار 21: IQWealth (iraqsm.com)\n\nتتحدث الأسعار تلقائيًا (راجع الإعدادات)، ويصلك إشعار عند تغيّر أي سعر.\nاضغط مطولًا على سعر الدينار أو التومان لإدخاله يدويًا.",
        "نرخ تومان: arzdigital.com\nنرخ دینار (بورس الکفاح بغداد) و طلای ۲۱ عیار: IQWealth (iraqsm.com)\n\nنرخ‌ها خودکار به‌روز می‌شوند (تنظیمات را ببینید) و با تغییر هر نرخ، اعلان دریافت می‌کنید.\nبرای وارد کردن دستی نرخ دینار یا تومان، روی آن نگه دارید.")
    static let ok = T("OK", "حسنًا", "باشه")
    static let cancel = T("Cancel", "إلغاء", "لغو")
    static let save = T("Save", "حفظ", "ذخیره")
    static let enterAmount = T("Type an amount first", "اكتب مبلغًا أولًا", "اول یک مبلغ وارد کنید")
    static let manualToman = T("Toman for 1 $", "التومان مقابل 1 دولار", "تومان برای ۱ دلار")
    static let manualIqd = T("Dinar for 1 $", "الدينار مقابل 1 دولار", "دینار برای ۱ دلار")
    static let badRate = T("That doesn't look like a dollar rate", "هذا لا يبدو سعر دولار", "این عدد شبیه نرخ دلار نیست")
    static let settings = T("Settings", "الإعدادات", "تنظیمات")
    static let auto = T("Auto update", "التحديث التلقائي", "به‌روزرسانی خودکار")
    static let autoSub = T("Update the rates in the background", "تحديث الأسعار في الخلفية", "به‌روزرسانی نرخ‌ها در پس‌زمینه")
    static let every = T("Update every", "التحديث كل", "به‌روزرسانی هر")
    static let intervals: [T] = [
        T("15 min", "15 دقيقة", "۱۵ دقیقه"), T("30 min", "30 دقيقة", "۳۰ دقیقه"),
        T("1 hour", "ساعة", "۱ ساعت"), T("3 hours", "3 ساعات", "۳ ساعت")]
    static let notify = T("Notifications", "الإشعارات", "اعلان‌ها")
    static let notifySub = T("Alert me when a rate changes", "نبّهني عند تغيّر أي سعر", "وقتی نرخی تغییر کرد خبرم کن")
    static let sound = T("Notification sound", "صوت الإشعار", "صدای اعلان")
    static let soundSub = T("Play a sound with the alert", "تشغيل صوت مع التنبيه", "پخش صدا همراه اعلان")
    static let bgTitle = T("Background updates", "التحديث في الخلفية", "به‌روزرسانی در پس‌زمینه")
    static let bgOn = T("Background App Refresh: on ✓", "تحديث التطبيقات في الخلفية: مفعّل ✓", "بازخوانی برنامه در پس‌زمینه: روشن ✓")
    static let bgOff = T("Background App Refresh is off for this app", "تحديث التطبيقات في الخلفية متوقف لهذا التطبيق", "بازخوانی برنامه در پس‌زمینه برای این برنامه خاموش است")
    static let bgNote = T(
        "iPhone decides the exact time of background updates (usually several times a day, more often the more you use the app). Low Power Mode pauses them. The widget refreshes itself.",
        "يحدد الآيفون توقيت التحديث في الخلفية (عادةً عدة مرات يوميًا، وأكثر كلما استخدمت التطبيق). وضع توفير الطاقة يوقفه. الأداة (الويدجت) تتحدث بنفسها.",
        "آیفون زمان دقیق به‌روزرسانی در پس‌زمینه را تعیین می‌کند (معمولاً چند بار در روز، و هرچه بیشتر از برنامه استفاده کنید بیشتر). حالت کم‌مصرف آن را متوقف می‌کند. ویجت خودش به‌روز می‌شود.")
    static let openSettings = T("Open iPhone Settings", "فتح إعدادات الآيفون", "باز کردن تنظیمات آیفون")
    static let chartTitle = T("Price Index", "مؤشر الأسعار", "شاخص قیمت")
    static let viewChart = T("📈  Price Index", "📈  مؤشر الأسعار", "📈  شاخص قیمت")
    static let per1000 = T("1,000 IQD =", "1,000 دينار عراقي =", "۱٬۰۰۰ دینار عراق =")
    static let done = T("Done", "تم", "تمام")
    static let tabs: [T] = [T("Dinar", "الدينار", "دینار"), T("Toman", "التومان", "تومان"), T("Gold 21", "ذهب 21", "طلای ۲۱")]
    static let ranges: [T] = [T("Day", "يوم", "روز"), T("Week", "أسبوع", "هفته"), T("Month", "شهر", "ماه"), T("Year", "سنة", "سال")]
    static let perUsdIqd = T("IQD per 1 $", "دينار لكل 1 دولار", "دینار برای ۱ دلار")
    static let perUsdToman = T("Toman per 1 $", "تومان لكل 1 دولار", "تومان برای ۱ دلار")
    static let high = T("High", "الأعلى", "بیشترین")
    static let low = T("Low", "الأدنى", "کمترین")
    static let noData = T("No data for this period yet", "لا توجد بيانات لهذه الفترة بعد", "هنوز داده‌ای برای این بازه نیست")
    static let shareText = T("Share as text", "مشاركة كنص", "اشتراک به صورت متن")
    static let widgetName = T("Exchange rates", "أسعار الصرف", "نرخ ارز")
}
