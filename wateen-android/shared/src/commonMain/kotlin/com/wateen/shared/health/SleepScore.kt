package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt
import kotlin.math.ceil
import kotlin.math.pow
import kotlinx.serialization.Serializable

// Port of SleepScore.swift, and SleepNeed from Recovery.swift.

@Serializable
class SleepScore private constructor(
    /** Hours slept against hours needed, 0-100. */
    val hours: Double,
    /** Same hours as the last nights, 0-100; null without earlier nights. */
    val regularity: Double?,
    val efficiency: Double,
    val score: Int?,
) {
    enum class Band { GOOD, FAIR, LOW }

    val band: Band? get() = score?.let { if (it >= 85) Band.GOOD else if (it >= 70) Band.FAIR else Band.LOW }

    companion object {
        operator fun invoke(night: SleepNight, previous: List<SleepNight>, needHours: Double, naps: List<Nap> = emptyList(), cal: Cal = Cal()): SleepScore {
            if (needHours <= 0 || night.asleepMinutes <= 0) return SleepScore(0.0, null, 0.0, null)
            val hours = minOf(100.0, night.asleepMinutes / 60 / needHours * 100)
            val efficiency = (night.efficiency * 100).coerceIn(0.0, 100.0)
            val regularity = SleepConsistency.percent(night, previous, naps)
            return SleepScore(hours, regularity, efficiency, WhoopTuning.current.sleepScore(hours, regularity, efficiency).roundedInt())
        }
    }
}

/** A night's sleep need: baseline + strain + debt (naps are taken off by the caller). */
object SleepNeed {
    data class Parts(val strain: Double, val debt: Double)

    fun hours(base: Double, strain: Double?, recentNights: List<SleepNight>, naps: List<Nap> = emptyList(),
              cal: Cal = Cal(), strainOfDay: ((Moment) -> Double?)? = null): Double {
        val p = parts(base, strain, recentNights, naps, cal, strainOfDay)
        return ((base + p.strain + p.debt) * 60).rounded() / 60
    }

    fun parts(base: Double, strain: Double?, recentNights: List<SleepNight>, naps: List<Nap> = emptyList(),
              cal: Cal = Cal(), strainOfDay: ((Moment) -> Double?)? = null) =
        Parts(strain?.let(::strainHours) ?: 0.0, SleepDebt.hours(recentNights, base, naps, cal, strainOfDay))

    fun strainHours(strain: Double): Double = 12.4 * (strain.coerceIn(0.0, 21.0) / 10).pow(2.68) / 60
}

object SleepDebt {
    const val MAX_HOURS = 127.0 / 60
    const val MIN_NEED_HOURS = 1.0

    /** The debt one night leaves: 9/14 of its shortfall, half after under 57 % of the need, never over [MAX_HOURS]. */
    fun carried(need: Double, slept: Double): Double =
        minOf(MAX_HOURS, maxOf(0.0, need - slept) * (if (slept < 0.57 * need) 0.5 else 9.0 / 14))

    fun hours(nights: List<SleepNight>, needHours: Double, naps: List<Nap> = emptyList(), cal: Cal = Cal(),
              strainOfDay: ((Moment) -> Double?)? = null): Double {
        val sorted = nights.sortedBy { it.outOfBed.t }
        val chain = sorted.takeLast(4)
        var prevWake = sorted.dropLast(chain.size).lastOrNull()?.outOfBed
        var debt = 0.0
        for (n in chain) {
            val strain = strainOfDay?.invoke(cal.startOfDay(prevWake ?: (n.inBed - 12 * 3600.0)))?.let(SleepNeed::strainHours) ?: 0.0
            val from = prevWake ?: (n.inBed - 86400.0)
            val napHours = naps.filter { it.start >= from && it.end <= n.inBed }.sumOf { it.asleepMinutes } / 60
            val need = maxOf(MIN_NEED_HOURS, needHours + strain + debt - napHours)
            debt = carried(need, n.asleepMinutes / 60)
            prevWake = n.outOfBed
        }
        return debt
    }

    fun nightsToRepay(debt: Double, extraPerNight: Double = 1.0): Int =
        if (debt <= 0.25) 0 else ceil(debt / extraPerNight).toInt()
}

@Serializable
data class Nap(val start: Moment, val end: Moment, /** Minutes asleep between the two; null: all of them. */ val asleep: Double? = null) {
    val minutes: Double get() = end.since(start) / 60
    /** What comes off the sleep need: WHOOP takes a nap's minutes asleep, not its length. */
    val asleepMinutes: Double get() = asleep ?: minutes
}

object NapDetector {
    const val SETTLE_MINUTES = 15.0

    fun detect(epochs: List<Epoch>, minMinutes: Double = 45.0): Nap? {
        val n = SleepAnalyzer.analyze(epochs, minHours = 1.0 / 3) ?: return null
        if (n.asleepMinutes < minMinutes || n.outOfBed.since(n.inBed) > 4.5 * 3600) return null
        return Nap(n.fellAsleep, n.outOfBed, n.asleepMinutes)
    }

    private fun measured(epochs: List<Epoch>) = epochs.filter { it.motion != null || it.movement != null }

    fun all(epochs: List<Epoch>): List<Nap> = search(measured(epochs), 0)

    private fun search(epochs: List<Epoch>, depth: Int): List<Nap> {
        if (depth > 3 || epochs.size < 40) return emptyList()
        val n = detect(epochs) ?: return emptyList()
        return search(epochs.filter { it.start < n.start - 1800.0 }, depth + 1) + n +
            search(epochs.filter { it.start > n.end + 1800.0 }, depth + 1)
    }

    /** Naps that ended at least [SETTLE_MINUTES] before the newest data. */
    fun finished(epochs: List<Epoch>): List<Nap> {
        val known = measured(epochs)
        val last = known.maxOfOrNull { it.start.t }?.plus(Epoch.LENGTH) ?: return emptyList()
        return search(known, 0).filter { last - it.end.t >= SETTLE_MINUTES * 60 }
    }
}

/** Sleeps under 12 hours apart: the shortest one is a nap. */
object MainSleep {
    const val APART_HOURS = 12.0
    data class Split(val mains: List<SleepNight>, val naps: List<SleepNight>)

    fun split(nights: List<SleepNight>): Split {
        val mains = nights.sortedBy { it.outOfBed.t }.toMutableList()
        val naps = mutableListOf<SleepNight>()
        while (true) {
            var shortest = -1
            for (i in 1 until mains.size) {
                if (mains[i].inBed.since(mains[i - 1].outOfBed) >= APART_HOURS * 3600) continue
                for (k in listOf(i - 1, i)) if (shortest < 0 || mains[k].asleepMinutes < mains[shortest].asleepMinutes) shortest = k
            }
            if (shortest < 0) break
            naps += mains.removeAt(shortest)
        }
        return Split(mains, naps.sortedBy { it.outOfBed.t })
    }
}
