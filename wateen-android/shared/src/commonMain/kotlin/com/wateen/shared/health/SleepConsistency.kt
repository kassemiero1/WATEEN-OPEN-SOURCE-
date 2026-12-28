package com.wateen.shared.health

import com.wateen.shared.time.Moment
import kotlin.math.floor
import kotlin.math.pow

/** How alike the days are, minute by minute: the 24 hours up to waking next to each of the 4 days before them. Port of SleepConsistency in SleepScore.swift. */
object SleepConsistency {
    const val DAYS = 4
    private const val FADE = 0.7
    private const val POWER = 3.0
    private const val DAY = 1440

    /** 0-100; null when none of the 4 days before has a recorded sleep. */
    fun percent(night: SleepNight, previous: List<SleepNight>, naps: List<Nap> = emptyList()): Double? =
        percent((previous + night).map { it.fellAsleep to it.outOfBed } + naps.filter { it.end <= night.outOfBed }.map { it.start to it.end }, night.outOfBed)

    fun percent(sleeps: List<Pair<Moment, Moment>>, wake: Moment): Double? {
        fun minute(m: Moment) = floor(m.t / 60).toInt()
        val first = minute(wake) - DAY * (DAYS + 1)
        val asleep = BooleanArray(DAY * (DAYS + 1))
        for ((from, to) in sleeps) for (i in maxOf(0, minute(from) - first) until minOf(asleep.size, minute(to) - first)) asleep[i] = true
        val today = DAY * DAYS
        var sum = 0.0; var weights = 0.0; var weight = 1.0
        for (back in 1..DAYS) {
            val from = today - DAY * back
            if ((0 until DAY).any { asleep[from + it] }) {
                sum += weight * (0 until DAY).count { asleep[from + it] == asleep[today + it] } / DAY
                weights += weight
            }
            weight *= FADE
        }
        return if (weights > 0) 100 * (sum / weights).pow(POWER) else null
    }
}
