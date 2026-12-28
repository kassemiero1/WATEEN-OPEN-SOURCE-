package com.wateen.shared.age

import com.wateen.shared.band.BandRecord
import com.wateen.shared.health.Nap
import com.wateen.shared.health.SleepConsistency
import com.wateen.shared.health.DaySummary
import com.wateen.shared.health.HeartZones
import com.wateen.shared.health.SleepNight
import com.wateen.shared.imports.HealthExportDay
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable

// What Wateen Age is worked out from, a row a day (HealthspanData.swift).

/** A day's minutes in zones 1-3 and 4-5. [stamp] changes when more of the day's records arrive. */
@Serializable
data class ZoneSpan(val day: Moment, val low: Double, val high: Double, val maxHR: Double?, val stamp: String = "") {
    companion object {
        /** Null under 600 readings. */
        fun of(day: Moment, records: List<BandRecord>, zones: HeartZones, stamp: String = ""): ZoneSpan? {
            val r = records.filter { it.bpm != null }.sortedBy { it.time.t }
            if (r.size < 600) return null
            var low = 0.0; var high = 0.0
            for (i in 1 until r.size) {
                val dt = minOf(10.0, r[i].time.since(r[i - 1].time))
                val z = zones.zone(r[i - 1].bpm!!.toDouble())
                if (dt > 0 && z != null) { if (z <= 2) low += dt else high += dt }
            }
            // The highest held for 5 readings, so one odd reading doesn't count.
            val top = (0..r.size - 5).maxOf { i -> (i until i + 5).minOf { r[it].bpm!! } }
            return ZoneSpan(day, low / 60, high / 60, top.toDouble(), stamp)
        }
    }
}

/** Wateen Age as it stood at the end of one week, with the last 30 days' averages then. */
data class AgeWeek(val end: Moment, val age: WateenAgeResult, val recent: HealthspanAverages)

/** Everything the Wateen Age page shows. */
class Healthspan(val age: WateenAgeResult?, val vo2: VO2Estimate?, val averages: HealthspanAverages, val weeks: List<AgeWeek>, val profile: HealthspanProfile) {
    companion object {
        /** How many days back it looks. */
        const val DAYS = 181
        private val strengthWords = listOf("weightlifting", "powerlifting", "strength", "functional fitness", "crossfit", "calisthenics", "resistance", "gym", "rowing machine", "olympic", "kettlebell", "bodybuilding",
            "رفع", "قوة", "حديد", "مقاومة", "جيم")
        fun isStrength(name: String) = name.lowercase().let { n -> strengthWords.any { it in n } }

        /** [strength]: minutes by day, null until a workout was ever logged. */
        fun days(nights: List<SleepNight>, summaries: List<DaySummary>, zones: List<ZoneSpan>, strength: Map<Moment, Double>?, from: Moment, cal: Cal, whoop: WhoopImport? = null, apple: List<HealthExportDay> = emptyList(), naps: (SleepNight) -> List<Nap> = { emptyList() }): List<HealthspanDay> {
            val map = HashMap<Double, HealthspanDay>()
            fun add(d: HealthspanDay) { val k = cal.startOfDay(d.day); val row = d.copy(day = k); map[k.t] = map[k.t]?.merged(row) ?: row }
            for (n in nights) if (n.outOfBed >= from) add(HealthspanDay(n.outOfBed, n.asleepMinutes / 60, n.fellAsleep, n.outOfBed,
                consistency = SleepConsistency.percent(n, nights.filter { it.outOfBed <= n.inBed }.sortedBy { it.outOfBed.t }.takeLast(8), naps(n)), restingHR = n.restingHR))
            for (d in summaries) if (d.day >= from) add(HealthspanDay(d.day, steps = d.steps?.toDouble()))
            for (z in zones) if (z.day >= from) add(HealthspanDay(z.day, zoneLowMin = z.low, zoneHighMin = z.high, maxHR = z.maxHR))
            // The WHOOP export fills what the band has no reading for.
            val workouts = whoop?.workouts.orEmpty().groupBy { cal.startOfDay(it.start).t }
            for (d in whoop?.days.orEmpty()) if (d.cycleStart >= from) {
                val done = workouts[cal.startOfDay(d.cycleStart).t].orEmpty()
                add(HealthspanDay(d.wakeOnset ?: d.cycleStart, d.asleepMin?.let { it / 60 }, d.sleepOnset, d.wakeOnset, d.sleepConsistency, restingHR = d.restingHR,
                    zoneLowMin = done.sumOf { it.zoneMinutes.orEmpty().take(3).sum() }, zoneHighMin = done.sumOf { it.zoneMinutes.orEmpty().drop(3).sum() },
                    maxHR = (done.map { it.maxHR } + d.maxHR).filterNotNull().maxOrNull()))
            }
            for (d in apple) if (d.day >= from) add(HealthspanDay(d.day, restingHR = d.restingHR, steps = d.steps))
            val byDay = if (strength == null && workouts.isEmpty()) null else HashMap<Double, Double>().also { m ->
                strength?.forEach { (day, minutes) -> m[day.t] = minutes }
                for ((day, all) in workouts) m[day] = (m[day] ?: 0.0) + all.filter { isStrength(it.name) }.sumOf { it.durationMin ?: 0.0 }
            }
            return map.values.map { d -> if (byDay == null) d else d.copy(strengthMin = byDay[d.day.t] ?: 0.0) }.sortedBy { it.day.t }
        }

        fun of(days: List<HealthspanDay>, p: HealthspanProfile, now: Moment, refs: List<VO2Reference>, cal: Cal): Healthspan {
            val (age, vo2) = WateenAge.compute(days, p, now, refs, cal)
            val weeks = mutableListOf<AgeWeek>()
            // This week and up to eight before it, stopping where there wasn't enough data yet.
            for (back in 0..8) {
                val end = cal.addingDays(now, -7 * back)
                val (a, v) = if (back == 0) age to vo2 else WateenAge.compute(days, p, end, refs.filter { it.date <= end }, cal)
                weeks += AgeWeek(end, a ?: break, WateenAge.averages(days, end, 30, p, v, cal))
            }
            return Healthspan(age, vo2, WateenAge.averages(days, now, 180, p, vo2, cal), weeks, p)
        }
    }
}
