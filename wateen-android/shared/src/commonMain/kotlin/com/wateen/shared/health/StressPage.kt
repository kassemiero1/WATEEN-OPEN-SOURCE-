package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment

// What the Stress monitor page reads from the band's records (StressView.swift).

/** Minutes in each stress level. */
data class StressLevels(val low: Double = 0.0, val medium: Double = 0.0, val high: Double = 0.0) {
    val total get() = low + medium + high

    companion object {
        /** Of the days with readings. */
        fun average(all: List<StressLevels>): StressLevels? {
            val has = all.filter { it.total > 0 }
            return if (has.isEmpty()) null else StressLevels(has.sumOf { it.low } / has.size, has.sumOf { it.medium } / has.size, has.sumOf { it.high } / has.size)
        }
    }
}

enum class StressPart(val title: String, val trend: String, val about: String) {
    TOTAL("Total day", "Total day stress", "Stress through the whole day, sleep and activities included."),
    NON_ACTIVITY("Non activity", "Non activity stress", "Stress outside sleep and activities, the ones the band finds and the ones you log."),
    SLEEP("Sleep", "Sleep stress", "Stress while you slept."),
}

/** One stretch of time: its stress readings, and when you slept or were active. */
data class StressSpan(val start: Moment, val end: Moment, val points: List<StressPoint> = emptyList(), val sleep: List<ClosedRange<Moment>> = emptyList(), val activity: List<ClosedRange<Moment>> = emptyList()) {
    val latest: StressPoint? get() = points.lastOrNull { it.value != null }
    val average: Double? get() = Stats.mean(points.mapNotNull { it.value })

    /** Counted from [from] on (today: since you fell asleep). */
    fun levels(part: StressPart, from: Moment? = null): StressLevels {
        var low = 0; var medium = 0; var high = 0
        for (p in points) {
            val v = p.value ?: continue
            if (from != null && p.time < from) continue
            val asleep = sleep.any { p.time in it }
            if (part == StressPart.SLEEP && !asleep || part == StressPart.NON_ACTIVITY && (asleep || activity.any { p.time in it })) continue
            when (StressMonitor.level(v)) { StressMonitor.Level.LOW -> low++; StressMonitor.Level.MEDIUM -> medium++; StressMonitor.Level.HIGH -> high++ }
        }
        val m = StressMonitor.STEP / 60
        return StressLevels(low * m, medium * m, high * m)
    }

    /** With newer live readings after the last one here. */
    fun adding(live: List<StressPoint>): StressSpan {
        val last = points.lastOrNull()?.time
        return copy(points = points + live.filter { (last == null || it.time > last) && it.time >= start })
    }

    companion object {
        /** Slow: it reads the records. [logged] are activities you added yourself. */
        fun load(start: Moment, end: Moment, store: DayStore, restingHR: Double, lnRMSSD: Double, person: Person, zones: HeartZones?, logged: List<ClosedRange<Moment>>): StressSpan {
            val e = Epoch.build(store.records(start, end))
            if (e.isEmpty()) return StressSpan(start, end)
            fun crosses(r: ClosedRange<Moment>) = r.endInclusive > start && r.start < end
            return StressSpan(start, end, StressMonitor.day(e, restingHR, lnRMSSD).points,
                store.nights().filter { !it.isImported }.map { it.inBed..it.outOfBed }.filter(::crosses),
                WorkoutDetector.detect(e, restingHR, person.age, person.female, zones = zones).map { it.start..it.end } + logged.filter(::crosses))
        }

        /** The [count] calendar days that end with [last]'s, oldest first; the one of [now] up to now. */
        fun days(count: Int, last: Moment, now: Moment, cal: Cal, load: (Moment, Moment) -> StressSpan): List<StressSpan> = (count - 1 downTo 0).map { back ->
            val d = cal.startOfDay(last, -back)
            load(d, minOf(cal.startOfDay(d, 1), now))
        }
    }
}
