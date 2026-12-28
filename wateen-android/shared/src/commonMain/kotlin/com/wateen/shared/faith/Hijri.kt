package com.wateen.shared.faith

import com.wateen.shared.hijri
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// Port of HijriDate.swift and Ramadan.swift.

/** Umm al-Qura date, with the person's own offset for local moon sighting. */
data class HijriDate(val day: Int, val month: Int, val year: Int) {
    val englishMonth: String get() = ENGLISH[month - 1]
    val arabicMonth: String get() = ARABIC[month - 1]
    val isRamadan: Boolean get() = month == 9

    companion object {
        val ENGLISH = listOf("Muharram", "Safar", "Rabi al-Awwal", "Rabi al-Thani", "Jumada al-Ula", "Jumada al-Akhirah",
            "Rajab", "Sha'ban", "Ramadan", "Shawwal", "Dhu al-Qa'dah", "Dhu al-Hijjah")
        val ARABIC = listOf("محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة",
            "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة")

        fun of(m: Moment, adjustmentDays: Int = 0, cal: Cal = Cal()): HijriDate =
            hijri(m + adjustmentDays * 86_400.0, cal.zone).let { (d, mo, y) -> HijriDate(d, mo, y) }
    }
}

/** The fast around now, from the times the person set. */
data class FastingDay(val state: State, val fastStart: Moment, val iftar: Moment, val nextChange: Moment, /** 0-1; null while eating. */ val progress: Double?) {
    enum class State { FASTING, EATING }
    val fastSeconds: Double get() = iftar.since(fastStart)

    companion object {
        fun of(now: Moment, suhoorEndMinutes: Int, iftarMinutes: Int, cal: Cal = Cal()): FastingDay {
            val day = cal.startOfDay(now)
            val start = day + suhoorEndMinutes * 60.0
            val iftar = day + iftarMinutes * 60.0
            if (now >= start && now < iftar) return FastingDay(State.FASTING, start, iftar, iftar, now.since(start) / iftar.since(start))
            val base = if (now < start) day else cal.startOfDay(day, plusDays = 1)
            return FastingDay(State.EATING, base + suhoorEndMinutes * 60.0, base + iftarMinutes * 60.0, base + suhoorEndMinutes * 60.0, null)
        }
    }
}
