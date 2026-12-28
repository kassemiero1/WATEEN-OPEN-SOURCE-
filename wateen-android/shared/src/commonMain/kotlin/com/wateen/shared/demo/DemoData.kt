package com.wateen.shared.demo

import com.wateen.shared.bakeoff.ReferenceStages
import com.wateen.shared.bakeoff.StageSegment
import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.MotionState
import com.wateen.shared.health.Epoch
import com.wateen.shared.health.SleepStage
import com.wateen.shared.health.StrainScore
import com.wateen.shared.imports.WhoopDay
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.imports.WhoopWorkout
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.sin
import kotlin.math.sqrt

// Port of DemoData.swift: about three weeks of believable, made-up band records and a matching WHOOP export, for looking around
// before the band arrives. None of it is real.

/** Small seeded generator, so the demo looks the same every time. */
internal class SeededRandom(seed: ULong) {
    private var state = seed + 0x9E3779B97F4A7C15uL
    fun next(): ULong {
        state += 0x9E3779B97F4A7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
        z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
        return z xor (z shr 31)
    }
    fun unit() = (next() shr 11).toDouble() / (1L shl 53).toDouble()
    fun range(a: Double, b: Double) = a + (b - a) * unit()
    fun normal(): Double { val u = maxOf(1e-12, unit()); val v = unit(); return sqrt(-2 * ln(u)) * cos(2 * PI * v) }
}

/** What WHOOP would have said. The records go out a day at a time: together they are too much for a phone's memory. */
data class DemoSet(val whoop: WhoopImport, val screenshots: List<ReferenceStages>)

object DemoData {
    /** Seconds between records. */
    const val STEP = 4.0
    private enum class Phase { AWAKE, IN_BED, LIGHT, DEEP, REM, WALK, WORKOUT }
    private class Workout(val start: Moment, val end: Moment, val peak: Double, val name: String)
    private fun whole(v: Double) = if (v < 0) -floor(-v + 0.5) else floor(v + 0.5)
    private fun tenth(v: Double) = whole(v * 10) / 10

    fun make(end: Moment, days: Int = 21, seed: ULong = 2026uL, age: Int = 30, female: Boolean = false, cal: Cal = Cal(), save: (List<BandRecord>) -> Unit): DemoSet {
        val rng = SeededRandom(seed)
        val first = cal.startOfDay(end, -days)
        val whoopDays = mutableListOf<WhoopDay>(); val workouts = mutableListOf<WhoopWorkout>(); val shots = mutableListOf<ReferenceStages>()
        var latent = 0.0; var steps = 0; var beatClock = first + 18 * 3600.0; var breath = 0.0; var debt = 0.0
        // Each loop: the evening before the wake-up day, 18:00, to that day's 18:00.
        for (d in 1..days) {
            val wakeDay = cal.startOfDay(first, plusDays = d); val evening = wakeDay - 6 * 3600.0; val dayEnd = minOf(end, wakeDay + 18 * 3600.0)
            if (evening >= end) break
            latent = 0.6 * latent + 0.8 * rng.normal()
            val rest = 54 - 2.5 * latent + rng.normal() * 0.8
            val rmssd = 58 * exp(0.16 * latent + 0.05 * rng.normal())
            val resp = 14.5 + 0.5 * rng.normal()
            val nightTemp = 34.3 + 0.25 * rng.normal() + if (latent < -1.3) 0.5 else 0.0
            val inBed = wakeDay + (-50 * 60 + rng.normal() * 35 * 60)
            val latency = maxOf(4.0, 12 + rng.normal() * 5)
            val onset = inBed + latency * 60
            val sleepHours = minOf(8.8, maxOf(5.2, 7.1 + 0.6 * rng.normal()))
            val wake = onset + sleepHours * 3600; val outOfBed = wake + rng.range(3.0, 12.0) * 60

            val all = mutableListOf<Phase>(); val total = (sleepHours * 60).toInt(); var cycle = 0
            while (all.size < total) {
                val deep = maxOf(0, (38 - 11 * cycle.toDouble() + rng.normal() * 5).toInt())
                val rem = minOf(40, (8 + 8 * cycle.toDouble() + rng.normal() * 4).toInt())
                val light = maxOf(20, 90 - deep - rem + (rng.normal() * 8).toInt()); val lead = light / 2
                repeat(lead) { all += Phase.LIGHT }; repeat(deep) { all += Phase.DEEP }; repeat(light - lead) { all += Phase.LIGHT }; repeat(maxOf(0, rem)) { all += Phase.REM }
                if (rng.unit() < 0.7) repeat(rng.range(1.0, 5.0).toInt()) { all += Phase.IN_BED }
                cycle++
            }
            val stages = all.take(total)

            // The day: walks, and maybe an evening workout.
            val walks = mutableListOf<Pair<Moment, Moment>>(); var t0 = outOfBed + 20 * 60.0
            while (t0 < wakeDay + 17 * 3600.0) { val len = rng.range(6.0, 18.0) * 60; walks += t0 to t0 + len; t0 += len + rng.range(35.0, 80.0) * 60 }
            val workout = if (d % 7 != 0 && rng.unit() < 0.6) {
                val s = wakeDay + (17 * 3600 - 60 * 60 + rng.normal() * 20 * 60)
                val names = listOf("Running", "Functional Fitness", "Cycling", "Weightlifting")
                Workout(s, s + rng.range(35.0, 60.0) * 60, rng.range(140.0, 168.0), names[(rng.unit() * names.size).toInt() % names.size])
            } else null
            fun phase(t: Moment): Phase {
                if (t >= onset && t < wake) stages.getOrNull((t.since(onset) / 60).toInt())?.let { return it }
                if (t >= inBed && t < outOfBed) return Phase.IN_BED
                if (workout != null && t >= workout.start && t < workout.end) return Phase.WORKOUT
                return if (walks.any { t >= it.first && t < it.second }) Phase.WALK else Phase.AWAKE
            }

            val records = ArrayList<BandRecord>(21_600); var t = evening; var lastHR = rest + 18
            while (t < dayEnd) {
                val p = phase(t); val target: Double; val hrv: Double; val accel: Double; val temp: Double; val motion: MotionState; var activity = 0
                when (p) {
                    Phase.DEEP -> { target = rest + 1; hrv = rmssd * 1.3; accel = 0.004; temp = nightTemp + 0.1; motion = MotionState.SLEEP }
                    Phase.LIGHT -> { target = rest + 4; hrv = rmssd; accel = 0.007; temp = nightTemp; motion = MotionState.SLEEP }
                    Phase.REM -> { target = rest + 8 + 3 * rng.normal(); hrv = rmssd * 0.8; accel = 0.006; temp = nightTemp - 0.1; motion = MotionState.SLEEP }
                    Phase.IN_BED -> { target = rest + 12; hrv = rmssd * 0.7; accel = 0.03 + 0.04 * rng.unit(); temp = nightTemp - 0.3; motion = MotionState.STILL }
                    Phase.AWAKE -> { target = rest + 18 + if (cal.minuteOfDay(t) / 60 in 13..14) 4 else 0; hrv = rmssd * 0.5; accel = 0.04 + 0.05 * rng.unit(); temp = 32.8; motion = MotionState.WAKE }
                    Phase.WALK -> { target = rest + 48; hrv = rmssd * 0.3; accel = 0.25; temp = 32.4; motion = MotionState.WAKE; activity = 1 }
                    Phase.WORKOUT -> {
                        val x = t.since(workout!!.start) / workout.end.since(workout.start)
                        target = rest + 30 + (workout.peak - rest - 30) * (minOf(1.0, x / 0.2) * minOf(1.0, (1 - x) / 0.1 + 0.6)) + 4 * sin(x * 20)
                        hrv = 8.0; accel = 0.7; temp = 32.0; motion = MotionState.WAKE; activity = 2
                    }
                }
                lastHR += (target - lastHR) * (if (p == Phase.WORKOUT || p == Phase.WALK) 0.25 else 0.12) + rng.normal() * 0.6
                val hr = maxOf(38.0, lastHR)
                if (activity > 0) steps += if (activity == 2) 5 else rng.range(4.0, 6.0).toInt()
                // Beats for this record, with breathing and noise in them.
                val rr = mutableListOf<Double>(); val recEnd = t + STEP
                if (beatClock < t) beatClock = t
                while (beatClock < recEnd) {
                    val mean = 60000 / hr
                    breath += 2 * PI * resp / 60 * mean / 1000
                    val beat = (mean + hrv * 0.5 * sin(breath) + hrv * 0.45 * rng.normal()).coerceIn(300.0, 2000.0)
                    if (rr.size < 8) rr += beat
                    beatClock += beat / 1000
                }
                records += BandRecord(t, hr.roundedInt(), rr, steps, activity, temp + rng.normal() * 0.05, motion, maxOf(0.0, accel + rng.normal() * 0.002))
                t = recEnd
            }
            save(records)

            // WHOOP's numbers for this night and day, with noise.
            fun minutes(s: Phase) = stages.count { it == s }.toDouble()
            val light = minutes(Phase.LIGHT); val deep = minutes(Phase.DEEP); val rem = minutes(Phase.REM)
            val awake = minutes(Phase.IN_BED) + latency + outOfBed.since(wake) / 60
            val asleep = light + deep + rem; val inBedMin = outOfBed.since(inBed) / 60; val need = 8 * 60 + debt * 0.3
            debt = maxOf(0.0, minOf(180.0, debt + (8 * 60 - asleep)))
            val rec = 100 / (1 + exp(-(1.3 * latent + 0.35 + 0.3 * rng.normal())))
            var day = WhoopDay(cycleStart = onset, recovery = whole(rec * 0.98), restingHR = whole(rest + rng.normal()), hrv = whole(rmssd * (1 + 0.08 * rng.normal())),
                skinTemp = tenth(nightTemp + rng.normal() * 0.1), spo2 = tenth(95.8 + 0.8 * rng.normal()), sleepOnset = onset, wakeOnset = wake,
                asleepMin = whole(asleep * (1 + 0.04 * rng.normal())), inBedMin = whole(inBedMin), lightMin = whole(light * (1 + 0.1 * rng.normal())), deepMin = whole(deep * (1 + 0.12 * rng.normal())),
                remMin = whole(rem * (1 + 0.12 * rng.normal())), awakeMin = whole(awake * (1 + 0.1 * rng.normal())), sleepNeedMin = whole(need), sleepDebtMin = whole(debt),
                efficiency = whole(asleep / inBedMin * 100), sleepPerformance = minOf(100.0, whole(asleep / need * 100)), respiratoryRate = tenth(resp + 0.3 * rng.normal()))
            val dayEpochs = Epoch.build(records.filter { it.time >= outOfBed && it.time < dayEnd }); val hrs = dayEpochs.mapNotNull { it.bpm }
            if (hrs.size > 60) {
                val s = StrainScore.of(dayEpochs, rest, age, female)
                day = day.copy(strain = tenth(s.strain * 1.05 + 1.2 + 0.6 * rng.normal()), avgHR = whole(hrs.average()), maxHR = whole(hrs.max()), kcal = whole(1750 + s.trimp * 5.5 + 80 * rng.normal()))
            }
            if (workout != null && workout.end <= end) {
                val ep = Epoch.build(records.filter { it.time >= workout.start && it.time < workout.end }); val s = StrainScore.of(ep, rest, age, female)
                val wh = ep.mapNotNull { it.bpm }; val dur = workout.end.since(workout.start) / 60
                workouts += WhoopWorkout(workout.start, workout.end, workout.name, strain = tenth(s.strain * 0.95 + 1.0 + 0.5 * rng.normal()), kcal = whole(dur * rng.range(8.0, 11.0)),
                    avgHR = if (wh.isEmpty()) null else whole(wh.average()), maxHR = wh.maxOrNull()?.let(::whole), durationMin = whole(dur), zoneMinutes = s.zoneMinutes.map { maxOf(0.0, whole(it + rng.normal())) })
            }
            whoopDays += day
            // A "checked screenshot" for the last five nights, from the true stages.
            if (d > days - 5) {
                val segments = mutableListOf<StageSegment>(); var i = 0
                while (i < stages.size) {
                    var j = i; while (j < stages.size && stages[j] == stages[i]) j++
                    segments += StageSegment(when (stages[i]) { Phase.DEEP -> SleepStage.DEEP; Phase.REM -> SleepStage.REM; Phase.LIGHT -> SleepStage.LIGHT; else -> SleepStage.AWAKE }, onset + i * 60.0, onset + j * 60.0)
                    i = j
                }
                shots += ReferenceStages(wakeDay, segments, "screenshot", checked = true)
            }
        }
        return DemoSet(WhoopImport(whoopDays, workouts, 0, emptyList()), shots)
    }
}
