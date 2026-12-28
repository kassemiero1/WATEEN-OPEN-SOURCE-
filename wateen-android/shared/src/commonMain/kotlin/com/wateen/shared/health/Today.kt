package com.wateen.shared.health

import com.wateen.shared.cycle.CycleModel
import com.wateen.shared.imports.WhoopWorkout
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt
import kotlinx.serialization.Serializable

// Port of BandInsights.compute: the band's saved records become last night's sleep, recovery and today's strain.

/** About the person. The starting values are the iPhone's, used until they say otherwise. */
data class Person(
    val age: Int, val female: Boolean = false, val weightKg: Double = 75.0, val heightCm: Double = 175.0, val sleepNeed: Double = 8.0,
    val maxHR: Double? = null, val highestSeen: Double? = null, val zoneBounds: List<Double>? = null, val cycle: CycleModel? = null,
    /** Imported from WHOOP: calories are scaled to theirs. */
    val whoopWorkouts: List<WhoopWorkout> = emptyList(),
) {
    fun burnModel(resting: Double, maxHR: Double?) = BurnModel.of(resting, maxHR, age, female, weightKg, heightCm).calibrated(whoopWorkouts)
    fun zones(resting: Double, highest: Double?) = HeartZones(resting.rounded(), HeartZones.maxHR(age, maxHR, highest), zoneBounds)
}

/** Everything Home shows about today. Null means there's no reading. */
@Serializable
data class Today(
    val at: Moment, val day: TrackingDay.Span,
    val night: SleepNight?, val sleep: SleepScore?, val lastNeed: NightNeed?, val tonightNeed: Double?,
    val recovery: RecoveryScore?, val baseline: Baseline, val strain: StrainScore?, val zones: HeartZones,
    val steps: Int?, val burn: EnergyBurn?, val stress: StressDay?, val nap: Nap?, val workouts: List<DetectedWorkout>,
    val nights: List<SleepNight>, val days: List<DaySummary>, val zoneDays: List<ZoneDay>, val health: HealthCheck?,
    /** The highest heart rate held for 2 minutes so far, to remember. */
    val highestSeen: Double?,
    /** The last blood oxygen from a WHOOP export; the band doesn't share it. */
    val oxygen: TrendPoint? = null,
    /** This week's days from a WHOOP export. */
    val whoopDays: List<DaySummary> = emptyList(),
    /** [tonightNeed] in its parts, while the band's last sleep is recent. */
    val tonight: NightNeed? = null,
) {
    /** The band's own day, or WHOOP's where it has none. */
    fun summary(day: Moment, cal: Cal) = days.firstOrNull { cal.sameDay(it.day, day) } ?: whoopDays.firstOrNull { cal.sameDay(it.day, day) }
    /** Nights still needed before Recovery has a baseline (3 with HRV and 3 with resting HR). */
    val nightsLeft: Int get() = if (baseline.isReady) 0 else maxOf(1, 3 - minOf(baseline.hrvNights, baseline.rhrNights))
    /** Without the saved lists, for the copy Home opens on; [filled] puts them back. */
    fun light() = copy(nights = emptyList(), days = emptyList(), zoneDays = emptyList())
    fun filled(store: DayStore, cal: Cal) = copy(nights = store.shownNights(cal), days = store.days(), zoneDays = store.zones())
    /** Still the day at [now]: yesterday's numbers must never look like today's. */
    fun stillOn(now: Moment, nights: List<SleepNight>, cal: Cal) = at <= now && now.since(at) < 86400 && TrackingDay.current(now, nights, cal).label == day.label
    val sleepPercent: Int? get() = sleep?.score?.coerceIn(0, 100)

    /** The last 7 days, this one last. */
    fun week(cal: Cal): List<DaySummary> = (6 downTo 0).map { back ->
        val d = cal.startOfDay(day.label, -back)
        summary(d, cal) ?: DaySummary(d, null, null)
    }

    companion object {
        fun of(store: DayStore, naps: NapFinder, person: Person, now: Moment, cal: Cal): Today {
            val midnight = cal.startOfDay(now)
            // Last night is looked for from 6 PM yesterday. The day itself can start before that.
            val windowStart = midnight - 6 * 3600.0
            val records = store.records(minOf(windowStart, TrackingDay.current(now, store.nights(), cal).start), now)
            val all = Epoch.build(records)
            val epochs = all.filter { it.start >= windowStart }
            findNights(store, epochs, windowStart, midnight, cal)

            val history = store.nights()
            val span = TrackingDay.current(now, history, cal)
            // The sleep that started this day; none when the day fell back to the calendar.
            val night = TrackingDay.night(span.label, history, cal)?.takeIf { it.outOfBed <= now && it.fellAsleep <= span.start + 60.0 }
            val past = history.filter { n -> night == null || !cal.sameDay(n.outOfBed, night.outOfBed) }
            val baseline = if (person.cycle != null && night != null) Baseline.cycleAware(past, person.cycle, night.inBed).first else Baseline(past)
            val strainOfDay = store.strainOf(cal)
            val lastNeed = night?.let { NightNeed.of(it, history, person.sleepNeed, strainOfDay, naps, cal) }
            val nightNaps = night?.let { naps.recent(it, history) }.orEmpty()
            val recovery = night?.let { store.choice.recovery(RecoveryScore.of(it, baseline, lastNeed!!.total, past.takeLast(8), nightNaps, cal), it, past, lastNeed.total, cal) }

            // Strain, steps, calories and activities count from falling asleep.
            val dayEpochs = all.filter { it.start >= span.start }
            val awake = dayEpochs.filter { it.start >= (night?.outOfBed ?: span.start) }
            val resting = night?.effortRestHR ?: baseline.effortRestingHR ?: 60.0
            // Strain counts from the usual resting heart rate, as WHOOP's.
            val usual = baseline.effortRestingHR ?: resting
            val highest = highest(epochs, person.highestSeen)
            val zones = person.zones(baseline.effortRestingHR ?: resting, highest)
            val worn = dayEpochs.count { it.bpm != null } >= 20
            val strain = if (worn) store.choice.strain(StrainScore.of(dayEpochs, usual, person.age, person.female, zones), dayEpochs, resting, person.age, person.female) else null
            val hasSteps = dayEpochs.any { it.steps > 0 } || records.any { it.steps != null && it.time >= span.start }
            val steps = if (hasSteps) dayEpochs.sumOf { it.steps } else null
            val model = person.burnModel(usual, zones.maxHR)
            val burn = if (worn) EnergyBurn.of(dayEpochs, now.since(span.start), model) else null
            val napsToday = if (night == null) emptyList() else NapDetector.finished(all.filter { it.start >= night.outOfBed + 1800.0 })
            val stress = baseline.lnRMSSD?.let { StressMonitor.day(awake, baseline.effortRestingHR ?: resting, it.mean) }

            // Long sleeps close to a longer one are naps, and come off tonight's need with today's.
            val split = MainSleep.split(history)
            val lastMain = split.mains.lastOrNull()
            val napped = split.naps.filter { s -> lastMain != null && s.inBed >= lastMain.outOfBed }
            val napsForNeed = if (napped.isEmpty() || lastMain == null) napsToday
                else naps.between(lastMain.outOfBed + 1800.0, napped.last().outOfBed, napped) + napsToday
            val chainNaps = naps.chain(split.mains, split.naps)
            val rawNeed = if (history.isEmpty()) null else SleepNeed.hours(person.sleepNeed, strain?.strain, split.mains, chainNaps, cal, strainOfDay)
            val tonightNeed = rawNeed?.let { NightNeed.lessNap(it, napsForNeed.sumOf { n -> n.asleepMinutes }) }
            val tonight = if (rawNeed == null || tonightNeed == null || lastMain == null || now.since(history.maxOf { it.outOfBed }) > TonightNeed.FRESH) null
                else SleepNeed.parts(person.sleepNeed, strain?.strain, split.mains, chainNaps, cal, strainOfDay).let { NightNeed(person.sleepNeed, it.strain, it.debt, maxOf(0.0, rawNeed - tonightNeed), tonightNeed) }

            val workouts = WorkoutDetector.detect(awake, resting, person.age, person.female, zones = zones, usualHR = usual)
            if (strain != null || recovery != null) store.save(DaySummary(span.label, strain?.strain, recovery?.score, steps = steps, kcal = burn?.totalKcal), cal)
            strain?.let { store.save(ZoneDay(span.label, it.zoneMinutes), cal) }

            val need = lastNeed?.total ?: tonightNeed ?: person.sleepNeed
            val shown = store.shownNights(cal, history)
            val shownNight = night?.let { n -> shown.firstOrNull { it.outOfBed == n.outOfBed && it.inBed == n.inBed } }
            val vitals = Vital.Kind.entries.map { Vital.of(it, shown, now, cal) }
            val export = store.whoop()
            val oxygen = export?.days?.filter { it.spo2 != null }?.maxByOrNull { it.cycleStart.t }?.let { TrendPoint(it.morning(cal), it.spo2!!, true) }
            val imported = export?.days.orEmpty().filter { it.morning(cal) > span.label - 8 * 86400.0 }.map { DaySummary(it.morning(cal), it.strain, it.recovery?.roundedInt(), source = "whoop") }
            return Today(now, span, shownNight, night?.let { SleepScore(it, past.takeLast(8), need, nightNaps, cal) }, lastNeed, tonightNeed,
                recovery, baseline, strain, zones, steps, burn, stress, napsToday.maxByOrNull { it.minutes }, workouts,
                shown, store.days(), store.zones(), HealthCheck.of(shownNight, shown, baseline, vitals, cal, export?.days.orEmpty().mapNotNull { d -> d.spo2?.let { d.morning(cal) to it } }), highest, oxygen, imported, tonight)
        }

        /** The longest sleep in the window, then any long sleep after it, each saved. */
        private fun findNights(store: DayStore, epochs: List<Epoch>, windowStart: Moment, midnight: Moment, cal: Cal) {
            val history = store.nights()
            var rest = epochs
            repeat(3) {
                var n = store.choice.night(rest) ?: return
                var from = epochs
                val after = n.outOfBed + 1800.0
                rest = rest.filter { it.start >= after }
                if (n.outOfBed <= midnight - 3 * 3600.0) return@repeat
                // Cut by the window's start: read up to 6 more hours back for the whole sleep.
                var whole = false
                val cut = n.inBed <= windowStart + 60.0
                if (cut) {
                    val early = Epoch.build(store.records(windowStart - 6 * 3600.0, n.outOfBed + 1800.0))
                    val full = store.choice.night(early)
                    if (full != null && full.inBed < n.inBed && full.outOfBed > n.inBed && full.outOfBed >= n.outOfBed - 1800.0) { n = full; from = early; whole = true }
                }
                // Still cut: keep the whole one saved before.
                if (whole || !cut || history.none { it.inBed < windowStart && it.outOfBed > n.inBed }) {
                    store.save(n, cal)
                    store.choice.respiratoryRate(n, from)?.let { store.keepBreathing(cal.startOfDay(n.outOfBed), (it * 10).rounded() / 10) }
                }
            }
        }

        /** The highest heart rate held for 2 minutes (4 blocks), so one bad beat can't raise it. */
        private fun highest(epochs: List<Epoch>, seen: Double?): Double? {
            val top = epochs.windowed(4) { w -> if (w.all { it.bpm != null }) w.minOf { it.bpm!! } else null }.filterNotNull().maxOrNull()
            return if (top != null && top in 100.0..230.0 && top > (seen ?: 0.0)) top.rounded() else seen
        }
    }
}
