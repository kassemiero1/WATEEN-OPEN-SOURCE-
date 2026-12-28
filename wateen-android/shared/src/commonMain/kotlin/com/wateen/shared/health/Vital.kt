package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import kotlin.math.abs
import kotlin.math.ln
import kotlinx.serialization.Serializable

/** One night-time reading against your own range (7 nights needed). Port of Vital in VitalsView.swift. */
data class Vital(
    val kind: Kind, val latest: Double?, val low: Double?, val high: Double?, val wideLow: Double? = null, val wideHigh: Double? = null,
    /** Your average ± 1 SD: outside the range but inside this, WHOOP says "near" with a green tick. */
    val nearLow: Double? = null, val nearHigh: Double? = null,
) {
    enum class Kind(val title: String) {
        BREATHING("Respiratory Rate"), RESTING_HR("Resting Heart Rate"), HRV("Heart Rate Variability"), SKIN_TEMP("Skin Temperature")
    }
    enum class Status { IN_RANGE, NEAR, ABOVE, BELOW, CALIBRATING, NONE }

    /** Compared as shown, so a reading never sits on the range's edge and is still called outside it. */
    private fun shown(x: Double) = if (kind == Kind.BREATHING || kind == Kind.SKIN_TEMP) (x * 10).rounded() / 10 else x.rounded()
    val status: Status get() {
        val v = shown(latest ?: return Status.NONE)
        if (low == null || high == null) return Status.CALIBRATING
        if (v > shown(high)) return if (nearHigh != null && v <= shown(nearHigh)) Status.NEAR else Status.ABOVE
        if (v < shown(low)) return if (nearLow != null && v >= shown(nearLow)) Status.NEAR else Status.BELOW
        return Status.IN_RANGE
    }
    /** The end of the range last night is closest to. */
    val nearestEdge: Double? get() = if (latest == null || low == null || high == null) null else if (latest > high) high else low
    private val worseIsHigh get() = kind != Kind.HRV
    /** Outside the range on the worse side. */
    val concern: Boolean get() = status == if (worseIsHigh) Status.ABOVE else Status.BELOW
    /** Outside your average ± 2 SD on the worse side. */
    val unusual: Boolean get() = latest != null && wideLow != null && wideHigh != null && (if (worseIsHigh) shown(latest) > shown(wideHigh) else shown(latest) < shown(wideLow))
    val severe: Boolean get() = concern && unusual
    val flag: String? get() = when {
        !concern -> null
        status == Status.ABOVE -> if (severe) "Very elevated" else "High"
        else -> if (severe) "Very low" else "Low"
    }

    companion object {
        fun of(kind: Kind, nights: List<SleepNight>, now: Moment, cal: Cal): Vital {
            val from = cal.startOfDay(now, -29)
            val measured = nights.filter { !it.isImported && !it.lowQuality }
            val tempMean = Stats.mean(measured.mapNotNull { it.skinTemp })
            // Breathing counts every night it was read on, as the iPhone keeps it apart, to one decimal.
            val series = (if (kind == Kind.BREATHING) nights.filter { !it.isImported } else measured).mapNotNull { n ->
                when (kind) {
                    Kind.BREATHING -> n.respiratoryRate?.let { (it * 10).rounded() / 10 }
                    Kind.RESTING_HR -> n.restingHR
                    Kind.HRV -> n.rmssd
                    Kind.SKIN_TEMP -> n.skinTemp?.let { t -> tempMean?.let { t - it } }
                }?.let { cal.startOfDay(n.outOfBed) to it }
            }.filter { it.first >= from }.sortedBy { it.first.t }
            val values = series.map { it.second }
            val latest = series.lastOrNull()?.takeIf { it.first >= cal.startOfDay(now, -1) }?.second
            if (values.size < 7) return Vital(kind, latest, null, null)
            val mean = Stats.mean(values)!!; val sd = Stats.sd(values)!!
            val low = Stats.percentile(values, 25.0)!!; val high = Stats.percentile(values, 75.0)!!
            val spread = maxOf(2 * sd, when (kind) { Kind.SKIN_TEMP -> 0.3; Kind.BREATHING -> 0.8; else -> 0.0 })
            return Vital(kind, latest, low, high, mean - spread, mean + spread, mean - sd, mean + sd)
        }
    }
}

/** Home's Health monitor tile: null [total] of 0 never happens; no tile state means still calibrating. */
@Serializable
sealed class HealthCheck {
    /** Something is off: the worst one's [word] and name, and how many [more]. */
    @Serializable
    data class Flag(val word: String, /** null: blood oxygen, from a WHOOP export. */ val kind: Vital.Kind?, val more: Int, val severe: Boolean) : HealthCheck()
    @Serializable
    data class Range(val inRange: Int, val total: Int) : HealthCheck()

    companion object {
        fun of(night: SleepNight?, nights: List<SleepNight>, baseline: Baseline, vitals: List<Vital>, cal: Cal, oxygen: List<Pair<Moment, Double>> = emptyList()): HealthCheck? {
            val n = night ?: return null
            val day = cal.startOfDay(n.outOfBed)
            val spo2 = oxygen.lastOrNull { it.first == day }?.second
            val low = if (spo2 != null && spo2 < 90) 1 else 0
            val off = vitals.filter { it.flag != null }
            (off.firstOrNull { it.severe } ?: off.firstOrNull())?.let { return Flag(it.flag!!, it.kind, off.size - 1 + low, it.severe) }
            if (low > 0) return Flag("Low", null, 0, false)
            // Once there are ranges (7 nights), count as the Health monitor page does.
            val judged = vitals.count { it.status != Vital.Status.CALIBRATING && it.status != Vital.Status.NONE }
            if (judged > 0) (judged + if (spo2 == null) 0 else 1).let { return Range(it, it) }
            // Before that: your mean, give or take 2 SD.
            val checks = mutableListOf<Boolean>()
            baseline.lnRMSSD?.let { b -> n.rmssd?.takeIf { it > 0 }?.let { checks += abs(ln(it) - b.mean) <= 2 * b.sd } }
            baseline.restingHR?.let { b -> n.restingHR?.let { checks += abs(it - b.mean) <= 2 * b.sd } }
            if (n.liveOnly != true) baseline.skinTemp?.let { b -> n.skinTemp?.let { checks += abs(it - b) <= 1 } }
            n.respiratoryRate?.let { r ->
                val prior = nights.mapNotNull { x -> x.respiratoryRate?.let { cal.startOfDay(x.outOfBed) to (it * 10).rounded() / 10 } }
                    .filter { it.first < day && it.first >= day - 30 * 86400.0 }.map { it.second }
                if (prior.size >= 5) checks += abs(r - Stats.mean(prior)!!) <= maxOf(0.5, 2 * Stats.sd(prior)!!)
            }
            if (spo2 != null) oxygen.filter { it.first < day && it.first >= day - 30 * 86400.0 }.map { it.second }.let { prior ->
                if (prior.size >= 5) checks += abs(spo2 - Stats.mean(prior)!!) <= maxOf(1.0, 2 * Stats.sd(prior)!!)
            }
            return if (checks.isEmpty()) null else Range(checks.count { it }, checks.size)
        }
    }
}
