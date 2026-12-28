package com.wateen.shared.cycle

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt

/** Calendar-based menstrual cycle from logged period starts. Port of CycleModel.swift. */
class CycleModel(periodStarts: List<Moment>, val periodLength: Int = 5, typicalLength: Int = 28, val cal: Cal = Cal()) {
    enum class Phase { MENSTRUAL, FOLLICULAR, OVULATION, LUTEAL }

    val typicalLength: Int = typicalLength.coerceIn(21, 45)
    val starts: List<Moment> = periodStarts.map { cal.startOfDay(it) }.distinct().sorted()

    val averageLength: Int
        get() {
            val gaps = starts.zipWithNext { a, b -> cal.daysBetween(a, b) }.filter { it in 21..45 }.takeLast(6)
            return if (gaps.isEmpty()) typicalLength else (gaps.sum().toDouble() / gaps.size).roundedInt()
        }

    /** 1-based day of the current cycle. */
    fun day(on: Moment): Int? {
        val d = cal.startOfDay(on)
        val last = starts.lastOrNull { it <= d } ?: return null
        return cal.daysBetween(last, d) + 1
    }

    fun nextPeriod(after: Moment): Moment? =
        starts.lastOrNull { it <= cal.startOfDay(after) }?.let { cal.startOfDay(it, plusDays = averageLength) }

    fun phase(on: Moment): Phase? {
        val day = day(on) ?: return null
        val length = averageLength
        val ovulation = length - 14
        return when {
            day > length -> Phase.LUTEAL
            day <= periodLength -> Phase.MENSTRUAL
            day in (ovulation - 2)..(ovulation + 1) -> Phase.OVULATION
            day < ovulation -> Phase.FOLLICULAR
            else -> Phase.LUTEAL
        }
    }
}
