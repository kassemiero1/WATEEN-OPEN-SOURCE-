package com.wateen.shared.band

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

/** When the wake alarm rings: at [minutes] after midnight on the picked [days] (1 = Sunday; none: once), or at the day's own time in the [schedule]. */
class WakeTimes(val minutes: Int, val days: Set<Int>, val schedule: Map<Int, Int> = emptyMap()) {
    private fun on(day: Int, now: Moment, cal: Cal): Moment? {
        val weekday = cal.weekday(cal.at(now, day, 12, 0))
        if (days.isNotEmpty() && weekday !in days) return null
        val m = schedule[weekday] ?: minutes
        return cal.at(now, day, m / 60, m % 60)
    }
    fun next(after: Moment, cal: Cal = Cal()): Moment? = (0..8).firstNotNullOfOrNull { on(it, after, cal)?.takeIf { t -> t > after + 1.0 } }
}

/** How the band's alarm picks its moment inside the last 30 minutes. [key] is what the iPhone saves. */
enum class AlarmMode(val key: String, val title: String, val detail: String, /** Smart modes need a few nights of your own data first. */ val nightsNeeded: Int) {
    EXACT("exact", "Exact time", "Wakes you at the time you set.", 0),
    SLEEP_GOAL("sleepGoal", "Sleep goal", "Wakes you once you've slept your goal, up to 30 minutes before your wake-by time.", 2),
    GREEN("green", "In the green", "Wakes you once your recovery is in the green, up to 30 minutes early, or at your wake-by time.", 2);

    /** Moves the buzz earlier, never later, from [inBed] tonight and whether recovery [green] is reached so far. */
    fun fire(base: Moment, now: Moment, nights: Int, inBed: Moment?, needHours: Double, green: Boolean): Moment {
        val window = base - 30 * 60.0
        if (this == EXACT || nights < nightsNeeded || now < window - 3 * 3600.0 || inBed == null) return base
        val goal = if (this == GREEN && !green) base else inBed + (needHours * 3600 + 15 * 60)
        return minOf(base, maxOf(window, goal, now + 120.0))
    }
}

enum class AlarmStrength(val key: String, val title: String, val pattern: HapticPattern) {
    GENTLE("gentle", "Gentle", HapticPattern.gentle), STRONG("strong", "Strong", HapticPattern.strong), MAX("max", "Max", HapticPattern.max)
}

/** What the band answered to a command. */
sealed interface BandReply {
    data object Done : BandReply
    data object NotConnected : BandReply
    data object ListenOnly : BandReply
    data object Timeout : BandReply
    data class Rejected(val code: Int) : BandReply
}
