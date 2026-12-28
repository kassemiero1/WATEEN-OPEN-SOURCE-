import Foundation

/// Arabic names for the scoreboard's method versions (Lab > Scores). The
/// versions are generated in WateenCore with English names; scientists' and
/// methods' names (Banister, Keytel, Malik...) and HRV/SD
/// stay as they are, the rest is translated phrase by phrase.
enum MethodNames {
    static func display(_ name: String) -> String {
        guard AppLanguage.isArabic else { return name }
        var s = name
        for (en, ar) in phrases { s = s.replacingOccurrences(of: en, with: ar) }
        for (pattern, template) in patterns {
            s = s.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return s.replacingOccurrences(of: ", ", with: "، ")
    }

    /// "Wateen v2" / "وتين، الإصدار 2".
    static func versioned(_ name: String, _ version: String) -> String {
        AppLanguage.isArabic ? display(name) + " (" + tr("v%@", version) + ")" : "\(name) v\(version)"
    }

    /// Longest first, so whole phrases win over their parts.
    private static let phrases: [(String, String)] = [
        ("Wake gaps up to", "دمج فترات الاستيقاظ حتى"),
        ("Wake only from bigger movements", "استيقاظ من الحركات الكبيرة فقط"),
        ("Wake from smaller movements", "استيقاظ من الحركات الصغيرة"),
        ("Heavy smoothing", "تنعيم قوي"), ("Light smoothing", "تنعيم خفيف"), ("epochs", "فترات"),
        ("More deep", "عميق أكثر"), ("Less deep", "عميق أقل"), ("More REM", "أحلام أكثر"), ("Less REM", "أحلام أقل"),
        ("Stillness", "السكون"), ("-min window", " د نافذة"), ("joined", "مدموجة"),
        ("Blend of top 3", "مزيج أفضل 3"),
        ("Wateen crossings", "وتين (التقاطعات)"), ("Wateen peaks", "وتين (القمم)"),
        ("Waking 5 minutes", "أول 5 دقائق بعد الاستيقاظ"),
        ("At lowest heart rate", "عند أقل نبض"),
        ("Last deep sleep mean", "متوسط آخر نوم عميق"), ("Last deep sleep", "آخر نوم عميق"),
        ("Deep sleep mean", "متوسط النوم العميق"), ("Light + deep mean", "متوسط الخفيف والعميق"),
        ("Deep sleep", "النوم العميق"), ("Sleep median", "وسيط النوم"), ("Settled sleep", "النوم المستقر"),
        ("Whole night", "الليل كله"), ("Last 3 h mean", "متوسط آخر 3 س"), ("Last 3 h", "آخر 3 س"),
        ("Peaks, light + deep only", "القمم، الخفيف والعميق فقط"), ("Peaks, mean of windows", "القمم، متوسط النوافذ"), ("Peaks", "القمم"),
        ("All sleep", "كل النوم"), ("all sleep", "كل النوم"), ("Light + deep", "الخفيف والعميق"), ("light + deep", "الخفيف والعميق"),
        ("Deep only", "العميق فقط"), ("deep only", "العميق فقط"), ("REM only", "نوم الأحلام فقط"),
        ("First 4 h", "أول 4 س"), ("first 4 h", "أول 4 س"), ("Last 4 h", "آخر 4 س"), ("last 4 h", "آخر 4 س"),
        ("calibrated", "معايَر"), ("pooled", "مجمّع"), ("log-mean", "متوسط لوغاريتمي"), ("trimmed", "متوسط مشذّب"),
        ("HRV-heavy blend", "مزيج يميل إلى HRV"), ("HRV only", "HRV فقط"), ("resting HR", "نبض الراحة"),
        ("sleep, temp", "النوم، الحرارة"), ("sleep", "النوم"),
        ("Banister log", "Banister لوغاريتمي"), ("scale", "مقياس"), ("Fox 220 − age", "Fox 220 − العمر"),
        ("Edwards on % HR max", "Edwards على نسبة أقصى نبض"), ("Lucia 3-zone", "Lucia بثلاثة نطاقات"),
        ("Keytel from", "Keytel من"), ("robust", "متين"), ("linear", "خطي"), ("cdf", "منحنى طبيعي"),
        ("step", "خطوة"), ("-beat", " نبضات"), ("Wateen", "وتين"),
        ("median", "الوسيط"), ("mean", "المتوسط"), ("Lowest", "أقل"),
    ]

    private static let patterns: [(String, String)] = [
        (#"(\d+)th percentile"#, "المئين $1"),
        (#"(\d+)-min"#, "$1 د"),
        (#"(\d+) d\b"#, "$1 يوم"),
        (#"\bmin\b"#, "د"),
        (#"\bvar p(\d+)"#, "تباين p$1"),
        (#"\bHR p(\d+)"#, "نبض p$1"),
        (#"\bHRV p(\d+)"#, "HRV p$1"),
        (#"\((\d+) فترات\)"#, "($1 فترات)"),
    ]
}
