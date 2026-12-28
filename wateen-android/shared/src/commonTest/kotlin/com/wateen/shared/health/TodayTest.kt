package com.wateen.shared.health

import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.MotionState
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.PI
import kotlin.math.sin
import kotlin.random.Random
import kotlin.test.*
import kotlinx.datetime.TimeZone

/** Made-up days, nobody's readings. */
class TodayTest {
    private val cal = Cal(TimeZone.of("Asia/Riyadh"))
    private val day0 = cal.startOfDay(Moment(1_792_886_400.0))
    private val person = Person(31)
    private fun at(day: Int, hour: Double) = day0 + day * 86400.0 + hour * 3600

    private class Memory(var records: List<BandRecord> = emptyList()) : DayStore {
        var nights = emptyList<SleepNight>(); var days = emptyList<DaySummary>(); var zones = emptyList<ZoneDay>()
        var reads = 0
        override fun records(from: Moment, to: Moment) = records.filter { it.time >= from && it.time <= to }.also { reads++ }
        override fun stamp(from: Moment, to: Moment) = "${records.size}"
        override fun nights() = nights
        override fun days() = days
        override fun zones() = zones
        override fun save(night: SleepNight, cal: Cal) = Upsert.night(nights, night, cal)?.let { nights = it; true } ?: false
        override fun save(day: DaySummary, cal: Cal): Boolean { days = Upsert.day(days, day, cal); return true }
        override fun save(zones: ZoneDay, cal: Cal): Boolean { this.zones = Upsert.zones(this.zones, zones, cal); return true }
    }

    private class Span(val from: Moment, val to: Moment, val bpm: Double, val asleep: Boolean, val steps: Int = 0)

    /** Every 5 seconds: awake at about 78 unless a span says otherwise. */
    private fun band(from: Moment, to: Moment, vararg spans: Span): List<BandRecord> {
        val random = Random(7)
        var steps = 0
        return generateSequence(from.t) { it + 5 }.takeWhile { it < to.t }.map { t ->
            val s = spans.firstOrNull { t >= it.from.t && t < it.to.t }
            val bpm = (s?.bpm ?: 78.0) + random.nextDouble(-2.0, 2.0)
            if (random.nextInt(3) == 0) steps = (steps + (s?.steps ?: 1)) % 65536
            BandRecord(Moment(t), bpm.toInt(), List(5) { 60000 / bpm + 45 * sin(2 * PI * (t + it) / 4) }, steps, if (s?.steps ?: 0 > 0) 1 else 0,
                if (s?.asleep == true) 34.5 else 32.0, if (s?.asleep == true) MotionState.SLEEP else MotionState.WAKE, if (s?.asleep == true) 0.004 else if ((s?.steps ?: 0) > 0) 0.5 else 0.12)
        }.toList()
    }
    private fun night(day: Int, from: Double = -1.0, to: Double = 6.5, bpm: Double = 54.0) = Span(at(day, from), at(day, to), bpm, true)
    private fun run(m: Memory, now: Moment, naps: NapFinder = NapFinder(m)) = Today.of(m, naps, person, now, cal)

    @Test fun nothingRecordedIsNotAZero() {
        val m = Memory(); val t = run(m, at(0, 9.0))
        assertNull(t.night); assertNull(t.sleepPercent); assertNull(t.recovery); assertNull(t.strain); assertNull(t.steps); assertNull(t.burn); assertNull(t.stress); assertNull(t.health)
        assertEquals(3, t.nightsLeft)
        assertTrue(m.days.isEmpty() && m.nights.isEmpty())
    }

    @Test fun fourNightsMakeARecovery() {
        val m = Memory(band(at(0, -6.0), at(3, 21.0), night(0), night(1, bpm = 55.0), night(2, bpm = 53.0), night(3, bpm = 54.0),
            Span(at(3, 17.0), at(3, 17.75), 150.0, false, 8)))
        val left = (0..2).map { d -> run(m, at(d, 12.0)).also { assertNotNull(it.sleepPercent); assertNull(it.recovery) }.nightsLeft }
        assertEquals(listOf(3, 2, 1), left)
        val t = run(m, at(3, 20.0))
        assertEquals(0, t.nightsLeft)
        val n = assertNotNull(t.night)
        assertTrue(cal.sameDay(n.outOfBed, at(3, 6.5)) && n.asleepMinutes in 420.0..455.0, "${n.asleepMinutes}")
        assertEquals(4, m.nights.size)

        // The same numbers the calculations give when called one by one.
        val before = m.nights.dropLast(1)
        assertEquals(RecoveryScore.of(n, Baseline(before), t.lastNeed!!.total, before, cal = cal), t.recovery)
        assertEquals(n.fellAsleep, t.day.start)
        val whole = Epoch.build(m.records(t.day.start - 60.0, at(3, 20.0))).filter { it.start >= t.day.start }
        assertEquals(StrainScore.of(whole, Baseline(before).effortRestingHR!!, 31, false, t.zones).strain, t.strain!!.strain)
        assertTrue(t.strain.strain > 5)
        assertTrue(t.workouts.any { it.start < at(3, 17.4) && it.end > at(3, 17.4) }, "the run is found")
        assertTrue(t.steps!! > 0 && t.burn!!.totalKcal > 1000 && t.stress!!.latest != null)
        assertEquals(listOf(null, null, null, true, true, true, true), t.week(cal).map { it.strain?.let { true } })
        assertEquals(t.strain.strain, m.days.last().strain)
        assertIs<HealthCheck.Range>(t.health)
        val dash = DashboardValues(t, person, at(3, 20.0), cal)
        assertEquals(n.rmssd, dash.hrv.value); assertNotNull(dash.steps.usual)
        assertEquals(m.zones.sumOf { z -> z.minutes.drop(3).sum() }, dash.zonesHigh.value)
    }

    @Test fun lastNightUsesTheStrainOfTheDayBefore() {
        val quiet = Memory(band(at(0, -6.0), at(1, 12.0), night(0), night(1)))
        val hard = Memory(band(at(0, -6.0), at(1, 12.0), night(0), night(1), Span(at(0, 17.0), at(0, 19.0), 165.0, false, 8)))
        val need = listOf(quiet, hard).map { run(it, at(0, 22.0)); run(it, at(1, 12.0)).lastNeed!! }
        assertTrue(need[1].strain > need[0].strain && need[1].total > need[0].total)
    }

    @Test fun aNapComesOffTonightsNeedAndShows() {
        val m = Memory(band(at(0, -6.0), at(0, 20.0), night(0), Span(at(0, 15.0), at(0, 16.5), 56.0, true)))
        val before = run(m, at(0, 14.5)); val after = run(m, at(0, 19.0))
        assertNull(before.nap)
        assertTrue(after.nap!!.minutes in 80.0..95.0, "${after.nap.minutes}")
        assertTrue(before.tonightNeed!! - after.tonightNeed!! > 1.0)
    }

    @Test fun aSleepBegunBeforeSixIsReadWhole() {
        val m = Memory(band(at(0, -14.0), at(0, 9.0), Span(at(0, -8.0), at(0, -0.5), 54.0, true)))
        val t = run(m, at(0, 1.0))
        assertTrue(m.nights.single().inBed < at(0, -7.8), "starts at the real beginning")
        assertTrue(t.steps != null)
    }

    @Test fun aLongerSleepIsNeverReplacedByAShorterOne() {
        fun sleep(from: Double, to: Double) = SleepNight(at(0, from), at(0, to), emptyList(), (to - from) * 60, 1.0, 0.0, 0, emptyMap(), null, null, null)
        val long = sleep(-1.0, 6.0)
        assertNull(Upsert.night(listOf(long), sleep(10.0, 14.0), cal))
        assertEquals(listOf(sleep(8.0, 17.0)), Upsert.night(listOf(long), sleep(8.0, 17.0), cal))
        assertEquals(listOf(sleep(-1.0, 6.5)), Upsert.night(listOf(long), sleep(-1.0, 6.5), cal), "the same sleep, now longer")
        assertEquals(listOf(sleep(0.0, 5.0)), Upsert.night(listOf(long), sleep(0.0, 5.0), cal), "the same sleep, read again")
    }

    @Test fun napsAreReadOnceUntilRecordsChange() {
        val m = Memory(band(at(0, -6.0), at(0, 20.0), night(0))); val naps = NapFinder(m)
        run(m, at(0, 12.0), naps); val first = m.reads
        run(m, at(0, 12.0), naps); assertTrue(m.reads - first < first)
    }

    @Test fun aReadingOutsideItsRangeIsFlagged() {
        fun night(d: Int, rhr: Double) = SleepNight(at(d, -1.0), at(d, 7.0), emptyList(), 460.0, 0.95, 5.0, 1, emptyMap(), 50.0, rhr, 34.0, respiratoryRate = 15.0)
        val nights = (0..8).map { night(it, 54.0 + it % 3) } + night(9, 66.0)
        val vitals = Vital.Kind.entries.map { Vital.of(it, nights, at(9, 9.0), cal) }
        assertEquals(HealthCheck.Flag("Very elevated", Vital.Kind.RESTING_HR, 0, true), HealthCheck.of(nights.last(), nights, Baseline(nights.dropLast(1)), vitals, cal))
        assertEquals(Vital.Status.CALIBRATING, Vital.of(Vital.Kind.HRV, nights.take(6), at(5, 9.0), cal).status)
        assertEquals(Vital.Status.NONE, Vital.of(Vital.Kind.HRV, nights, at(12, 9.0), cal).status, "an old night isn't last night's")
    }

    @Test fun aReadingJustOutsideItsRangeIsNearAndNotFlagged() {
        fun vital(last: Double, kind: Vital.Kind = Vital.Kind.RESTING_HR) = Vital.of(kind, (listOf(50.0, 54.0, 55.0, 55.0, 56.0, 56.0, 57.0, 57.0, 58.0, 62.0) + last).mapIndexed { d, v ->
            SleepNight(at(d, -1.0), at(d, 7.0), emptyList(), 460.0, 0.95, 5.0, 1, emptyMap(), v, v, 34.0, respiratoryRate = 15.0) }, at(10, 9.0), cal)
        assertEquals(Vital.Status.IN_RANGE, vital(56.0).status)
        for (v in listOf(vital(59.0), vital(54.0), vital(54.0, Vital.Kind.HRV))) { assertEquals(Vital.Status.NEAR, v.status); assertNull(v.flag) }
        assertEquals(58.0, vital(59.0).nearestEdge!!, 0.6)
        assertEquals("High", vital(61.0).flag)
        assertEquals("Low", vital(51.0, Vital.Kind.HRV).flag)
        assertEquals("Very elevated", vital(70.0).flag)
    }
}
