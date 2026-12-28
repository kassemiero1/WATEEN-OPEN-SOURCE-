package com.wateen.shared.band

import com.wateen.shared.health.DetectedWorkout
import com.wateen.shared.health.StressMonitor
import com.wateen.shared.health.StressPoint
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.abs
import kotlinx.serialization.Serializable

// Port of BandAlerts.swift: which of Wateen's own alerts should buzz the band now.

enum class BuzzStyle(private val repeats: Int) {
    SINGLE(0), DOUBLE(1), TRIPLE(2), LONG(5);
    val pattern: HapticPattern get() = HapticPattern(listOf(47, 152), repeats = repeats)
    /** Seconds to let it play before sending stop. */
    val seconds: Double get() = repeats * 0.8 + 1.5
}

/** In the order used when two are due at once. [key] is what the iPhone saves. */
enum class BandAlertKind(val key: String, val defaultStyle: BuzzStyle) {
    LOW_BATTERY("lowBattery", BuzzStyle.DOUBLE), BEDTIME("bedtime", BuzzStyle.LONG), STRESS("stress", BuzzStyle.DOUBLE),
    STRAIN_TARGET("strainTarget", BuzzStyle.TRIPLE), WORKOUT("workout", BuzzStyle.SINGLE),
}

class BandAlertInputs(
    val now: Moment,
    /** Minutes after midnight of tonight's wind-down. */
    val windDownMinutes: Int?,
    val stress: List<StressPoint>,
    val strain: Double?,
    val strainTarget: ClosedFloatingPointRange<Double>?,
    val workouts: List<DetectedWorkout>,
    val battery: Double?,
    val charging: Boolean,
    val quiet: Boolean,
)

/** What has already buzzed. Saved between launches. */
@Serializable
data class BandAlertMemory(
    val lastFired: Map<String, Moment> = emptyMap(),
    val workoutStarts: List<Moment> = emptyList(),
    val batteryArmed: Boolean = true,
    val lastAny: Moment? = null,
)

object BandAlertRules {
    const val STRESS_LEVEL = 2.0
    const val STRESS_SPAN = 5 * 60.0
    const val STRESS_COOLDOWN = 2 * 3600.0
    const val BATTERY_LOW = 20.0
    const val BATTERY_REARM = 30.0
    const val WORKOUT_FRESH = 30 * 60.0
    const val SPACING = 60.0

    /** The one alert to buzz now, if any, and the memory to save. */
    fun due(x: BandAlertInputs, enabled: Set<BandAlertKind>, memory: BandAlertMemory, cal: Cal = Cal()): Pair<BandAlertKind?, BandAlertMemory> {
        val m = if (x.battery != null && (x.battery >= BATTERY_REARM || x.charging)) memory.copy(batteryArmed = true) else memory
        if (x.quiet || (m.lastAny != null && x.now.since(m.lastAny) < SPACING)) return null to m
        val kind = BandAlertKind.entries.firstOrNull { it in enabled && isDue(it, x, m, cal) } ?: return null to m
        val fired = m.copy(lastFired = m.lastFired + (kind.key to x.now), lastAny = x.now)
        return kind to when (kind) {
            BandAlertKind.LOW_BATTERY -> fired.copy(batteryArmed = false)
            BandAlertKind.WORKOUT -> fired.copy(workoutStarts = (m.workoutStarts + freshWorkout(x, m)!!.start).takeLast(20))
            else -> fired
        }
    }

    private fun isDue(kind: BandAlertKind, x: BandAlertInputs, m: BandAlertMemory, cal: Cal): Boolean {
        val last = m.lastFired[kind.key]
        val firedToday = last != null && cal.sameDay(last, x.now)
        return when (kind) {
            // The 15 minutes after wind-down.
            BandAlertKind.BEDTIME -> x.windDownMinutes != null && !firedToday &&
                (cal.minuteOfDay(x.now) - x.windDownMinutes + 1440) % 1440 < 15
            BandAlertKind.STRESS -> (last == null || x.now.since(last) >= STRESS_COOLDOWN) && stressed(x)
            BandAlertKind.STRAIN_TARGET -> !firedToday && x.strain != null && x.strainTarget != null && x.strain >= x.strainTarget.start
            BandAlertKind.WORKOUT -> freshWorkout(x, m) != null
            BandAlertKind.LOW_BATTERY -> m.batteryArmed && !x.charging && x.battery != null && x.battery > 0 && x.battery <= BATTERY_LOW
        }
    }

    /** Every still reading of the last 5 minutes is high. */
    private fun stressed(x: BandAlertInputs): Boolean {
        val scored = x.stress.filter { it.value != null && !it.active }
        val latest = scored.lastOrNull() ?: return false
        if (x.now.since(latest.time) >= 15 * 60) return false
        val recent = scored.filter { latest.time.since(it.time) <= STRESS_SPAN }
        return latest.time.since(recent.first().time) >= STRESS_SPAN - StressMonitor.STEP && recent.size >= 4 &&
            recent.all { it.value!! >= STRESS_LEVEL }
    }

    private fun freshWorkout(x: BandAlertInputs, m: BandAlertMemory): DetectedWorkout? = x.workouts.lastOrNull { w ->
        x.now.since(w.end) < WORKOUT_FRESH && m.workoutStarts.none { abs(it.since(w.start)) < 60 }
    }

    /** Whether [minute] is inside [start, end), wrapping past midnight. */
    fun inQuietHours(minute: Int, start: Int, end: Int): Boolean = when {
        start == end -> false
        start < end -> minute in start until end
        else -> minute >= start || minute < end
    }
}

/** Learns which message the band sends for a double-tap. */
object TapLearner {
    fun signature(p: WhoopPacket): String? = when (p.kind) {
        WhoopPacket.Kind.EVENT -> if (p.byte10 == 3) null else "event ${p.byte10}" // 3 = battery report
        WhoopPacket.Kind.CONSOLE -> if (ConsoleDecoder.text(p)?.lowercase()?.contains("tap") == true) "console tap" else null
        else -> null
    }
    fun learn(still: List<String>, tapping: List<String>): String? =
        tapping.filter { it !in still }.groupingBy { it }.eachCount().filter { it.value >= 2 }
            .entries.minWithOrNull(compareBy({ -it.value }, { it.key }))?.key
}
