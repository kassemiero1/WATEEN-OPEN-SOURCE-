package com.wateen.app.lab

import com.wateen.app.design.Words

/** The scoreboard's method names in Arabic, phrase by phrase (MethodNames.swift). Scientists' and projects' names stay as they are. */
object MethodNames {
    fun display(name: String, w: Words): String {
        if (!w.arabic) return name
        var s = name
        for ((en, ar) in phrases) s = s.replace(en, ar)
        for ((from, to) in patterns) s = s.replace(from, to)
        return s.replace(", ", "، ")
    }
    fun versioned(name: String, version: String, w: Words) = if (w.arabic) display(name, w) + " (" + w.tr("v%@", version) + ")" else "$name v$version"

    /** Longest first, so whole phrases win over their parts. */
    private val phrases = listOf(
        "Wake gaps up to" to "دمج فترات الاستيقاظ حتى", "Wake only from bigger movements" to "استيقاظ من الحركات الكبيرة فقط",
        "Wake from smaller movements" to "استيقاظ من الحركات الصغيرة", "Heavy smoothing" to "تنعيم قوي", "Light smoothing" to "تنعيم خفيف",
        "epochs" to "فترات", "More deep" to "عميق أكثر", "Less deep" to "عميق أقل",
        "More REM" to "أحلام أكثر", "Less REM" to "أحلام أقل", "Stillness" to "السكون",
        "-min window" to " د نافذة", "joined" to "مدموجة", "Blend of top 3" to "مزيج أفضل 3",
        "Wateen crossings" to "وتين (التقاطعات)", "Wateen peaks" to "وتين (القمم)", 
        "Waking 5 minutes" to "أول 5 دقائق بعد الاستيقاظ", "At lowest heart rate" to "عند أقل نبض", "Last deep sleep mean" to "متوسط آخر نوم عميق",
        "Last deep sleep" to "آخر نوم عميق", "Deep sleep mean" to "متوسط النوم العميق", "Light + deep mean" to "متوسط الخفيف والعميق",
        "Deep sleep" to "النوم العميق", "Sleep median" to "وسيط النوم", "Settled sleep" to "النوم المستقر",
        "Whole night" to "الليل كله", "Last 3 h mean" to "متوسط آخر 3 س", "Last 3 h" to "آخر 3 س",
        "Peaks, light + deep only" to "القمم، الخفيف والعميق فقط", "Peaks, mean of windows" to "القمم، متوسط النوافذ", "Peaks" to "القمم",
        "All sleep" to "كل النوم", "all sleep" to "كل النوم", "Light + deep" to "الخفيف والعميق",
        "light + deep" to "الخفيف والعميق", "Deep only" to "العميق فقط", "deep only" to "العميق فقط",
        "REM only" to "نوم الأحلام فقط", "First 4 h" to "أول 4 س", "first 4 h" to "أول 4 س",
        "Last 4 h" to "آخر 4 س", "last 4 h" to "آخر 4 س", "calibrated" to "معايَر",
        "pooled" to "مجمّع", "log-mean" to "متوسط لوغاريتمي", "trimmed" to "متوسط مشذّب",
        "HRV-heavy blend" to "مزيج يميل إلى HRV", "HRV only" to "HRV فقط", "resting HR" to "نبض الراحة",
        "sleep, temp" to "النوم، الحرارة", "sleep" to "النوم", "Banister log" to "Banister لوغاريتمي",
        "scale" to "مقياس", "Fox 220 − age" to "Fox 220 − العمر", "Edwards on % HR max" to "Edwards على نسبة أقصى نبض",
        "Lucia 3-zone" to "Lucia بثلاثة نطاقات", "Keytel from" to "Keytel من", "robust" to "متين",
        "linear" to "خطي", "cdf" to "منحنى طبيعي", "step" to "خطوة",
        "-beat" to " نبضات", "Wateen" to "وتين", "median" to "الوسيط",
        "mean" to "المتوسط", "Lowest" to "أقل",
    )
    private val patterns = listOf(
        Regex("""(\d+)th percentile""") to "المئين $1",
        Regex("""(\d+)-min""") to "$1 د",
        Regex("""(\d+) d\b""") to "$1 يوم",
        Regex("""\bmin\b""") to "د",
        Regex("""\bvar p(\d+)""") to "تباين p$1",
        Regex("""\bHR p(\d+)""") to "نبض p$1",
        Regex("""\bHRV p(\d+)""") to "HRV p$1",
        Regex("""\((\d+) فترات\)""") to "($1 فترات)",
    )
}
