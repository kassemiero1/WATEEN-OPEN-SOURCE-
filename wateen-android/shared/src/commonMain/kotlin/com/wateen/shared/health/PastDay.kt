package com.wateen.shared.health

import com.wateen.shared.imports.WhoopWorkout
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt

/** One earlier day from what was saved that day. A number with nothing saved stays empty. Port of DayHistory.swift. */
data class PastDay(
    val span: TrackingDay.Span, val night: SleepNight?, val sleep: SleepScore?, val need: NightNeed?, val recovery: Int?, val strain: Double?,
    val workouts: List<DetectedWorkout>, val nap: Nap?, val steps: Int?, val kcal: Double?, val zones: HeartZones,
    /** The band recorded heart rate that day. */
    val measured: Boolean,
    val score: StrainScore? = null,
    /** Worked out from the band alone. */
    val own: RecoveryScore? = null,
    /** Imported workouts, shown when the band recorded nothing. */
    val whoopWorkouts: List<WhoopWorkout> = emptyList(),
) {
    val sleepPercent: Int? get() = sleep?.score?.coerceIn(0, 100)

    companion object {
        /** null for days still to come. */
        fun of(store: DayStore, naps: NapFinder, person: Person, label: Moment, now: Moment, cal: Cal): PastDay? {
            val nights = store.nights().sortedBy { it.outOfBed.t }
            val span = TrackingDay.span(label, nights, cal, now) ?: return null
            val end = span.until(now)
            val night = TrackingDay.night(span.label, nights, cal)
            val before = nights.filter { it.outOfBed < (night?.outOfBed ?: span.start) }
            val baseline = Baseline(before)
            val days = store.days()
            val saved = days.firstOrNull { cal.sameDay(it.day, span.label) }
            val need = night?.let { n -> NightNeed.of(n, nights, person.sleepNeed, store.strainOf(cal), naps, cal) }
            val nightNaps = night?.let { naps.recent(it, nights) }.orEmpty()
            val sleep = night?.let { SleepScore(it, before.takeLast(8), need!!.total, nightNaps, cal) }
            val recovery = night?.let { store.choice.recovery(RecoveryScore.of(it, baseline, need!!.total, before.takeLast(8), nightNaps, cal), it, before, need.total, cal) }
            val whoop = store.whoop()
            val whoopDay = whoop?.days?.firstOrNull { it.morning(cal) == cal.startOfDay(span.label) }

            val epochs = Epoch.build(store.records(span.start, end))
            val measured = epochs.count { it.bpm != null } >= 20
            val resting = night?.effortRestHR ?: baseline.effortRestingHR ?: 60.0
            // Strain counts from the usual resting heart rate, as WHOOP's.
            val usual = baseline.effortRestingHR ?: resting
            val zones = person.zones(baseline.effortRestingHR ?: resting, person.highestSeen)
            val strain = if (measured) store.choice.strain(StrainScore.of(epochs, usual, person.age, person.female, zones), epochs, resting, person.age, person.female) else null
            val awake = epochs.filter { it.start >= (night?.outOfBed ?: span.start) }
            val workouts = if (measured) WorkoutDetector.detect(awake, resting, person.age, person.female, zones = zones, usualHR = usual) else emptyList()
            val since = night?.let { n -> epochs.filter { it.start >= n.outOfBed + 1800.0 } }.orEmpty()
            val nap = (if (span.end == null) NapDetector.finished(since) else NapDetector.all(since)).maxByOrNull { it.minutes }
            val burn = if (measured) EnergyBurn.of(epochs, end.since(span.start), person.burnModel(usual, zones.maxHR)) else null
            return PastDay(span, night?.let { n -> store.shownNights(cal, listOf(n)).single() }, sleep, need, (if (saved?.source == null) saved?.recovery else null) ?: recovery?.score ?: saved?.recovery ?: whoopDay?.recovery?.roundedInt(), strain?.strain ?: saved?.strain ?: whoopDay?.strain, workouts, nap,
                if (epochs.any { it.steps > 0 }) epochs.sumOf { it.steps } else saved?.steps, burn?.totalKcal ?: saved?.kcal ?: whoopDay?.kcal, zones, measured, strain, recovery,
                whoop?.workouts.orEmpty().filter { it.start >= span.start && it.start < end })
        }
    }
}
