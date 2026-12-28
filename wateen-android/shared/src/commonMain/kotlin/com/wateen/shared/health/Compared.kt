package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.abs
import kotlin.math.exp

/** A value beside its usual one, and whether it moved. Port of DashValue in Dashboard.swift. */
data class Compared(val value: Double?, val usual: Double?, val direction: Int = 0, val good: Boolean? = null) {
    companion object {
        fun of(v: Double?, usual: Double?, higherIsGood: Boolean?, tolerance: Double = 0.03): Compared {
            if (v == null || usual == null || usual == 0.0) return Compared(v, usual)
            val change = (v - usual) / abs(usual)
            val direction = if (change > tolerance) 1 else if (change < -tolerance) -1 else 0
            return Compared(v, usual, direction, if (direction == 0 || higherIsGood == null) null else (direction == 1) == higherIsGood)
        }
    }
}

/** My Dashboard's rows, each against the last 30 days. */
class DashboardValues(private val t: Today, private val person: Person, now: Moment, cal: Cal) {
    private val month = t.nights.filter { it.outOfBed > now - 30 * 86400.0 && !it.lowQuality }
    private val days = t.days.filter { !cal.sameDay(it.day, now) && it.day > now - 31 * 86400.0 }
    private val weekStart = cal.startOfDay(now, -6)
    private fun zoneMinutes(zones: IntRange) = t.zoneDays.filter { it.day >= weekStart }.sumOf { d -> zones.sumOf { d.minutes.getOrElse(it) { 0.0 } } }.let { Compared(it, it) }

    val hrv get() = Compared.of(t.night?.rmssd, t.baseline.lnRMSSD?.let { exp(it.mean) }, true)
    val restingHR get() = Compared.of(t.night?.restingHR, t.baseline.restingHR?.mean, false)
    val steps get() = Compared.of(t.steps?.toDouble(), Stats.mean(days.mapNotNull { it.steps?.toDouble() }), true)
    val zonesLow get() = zoneMinutes(0..2)
    val zonesHigh get() = zoneMinutes(3..4)
    val calories get() = Compared.of(t.burn?.totalKcal, Stats.mean(days.mapNotNull { it.kcal }), null)
    /** Minutes. */
    val sleepDebt: Compared get() {
        if (month.isEmpty()) return Compared(null, null)
        val debt = SleepDebt.hours(month, person.sleepNeed)
        // The iPhone divides the same debt by 7 for its "usual" line (docs/android/PLAN.md); kept the same until that is settled.
        return Compared.of(debt * 60, debt / 7 * 60, false, 0.05)
    }

    // The rows you can add.
    private val n = t.night
    private fun usual(of: (SleepNight) -> Double?) = Stats.mean(month.mapNotNull(of))
    private fun compared(higherIsGood: Boolean?, of: (SleepNight) -> Double?) = Compared.of(n?.let(of), usual(of), higherIsGood)
    val zonesAll get() = zoneMinutes(0..4)
    val dayStrain get() = Compared.of(t.strain?.strain, Stats.mean(days.mapNotNull { it.strain }), null)
    /** Minutes. */
    val asleep get() = compared(true) { it.asleepMinutes }
    val recovery get() = Compared.of(t.recovery?.score?.toDouble(), Stats.mean(days.mapNotNull { it.recovery?.toDouble() }), true)
    val breathing get() = Compared(n?.respiratoryRate, null)
    private fun restorative(n: SleepNight) = (n.minutes[SleepStage.DEEP] ?: 0.0) + (n.minutes[SleepStage.REM] ?: 0.0)
    val restorativeShare get() = compared(true) { if (it.asleepMinutes > 0) restorative(it) / it.asleepMinutes * 100 else null }
    val restorativeMinutes get() = compared(true, ::restorative)
    val consistency get() = Compared(t.sleep?.regularity, null)
    val performance get() = Compared(t.sleepPercent?.toDouble(), null)
    val efficiency get() = compared(true) { it.efficiency * 100 }
    /** Hours. */
    val needed get() = Compared(t.tonightNeed, null)
    val inBed get() = compared(null) { it.outOfBed.since(it.inBed) / 60 }
    /** Only nights with the band's history carry skin temperature. */
    val skinTemp get() = Compared.of(n?.takeIf { it.liveOnly != true }?.skinTemp, t.baseline.skinTemp, null, 0.01)
}
