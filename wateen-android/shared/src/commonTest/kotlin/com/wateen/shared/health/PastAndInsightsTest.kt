package com.wateen.shared.health

import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.MotionState
import com.wateen.shared.imports.WhoopDay
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.imports.WhoopNap
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.PI
import kotlin.math.sin
import kotlin.random.Random
import kotlin.test.*
import kotlinx.datetime.TimeZone

/** Made-up days, nobody's readings. */
class PastAndInsightsTest {
    private val cal = Cal(TimeZone.of("Asia/Riyadh"))
    private val day0 = cal.startOfDay(Moment(1_792_886_400.0))
    private val person = Person(31)
    private fun at(day: Int, hour: Double) = day0 + day * 86400.0 + hour * 3600

    private class Memory(val records: List<BandRecord>) : DayStore {
        var nights = emptyList<SleepNight>(); var days = emptyList<DaySummary>()
        override fun records(from: Moment, to: Moment) = records.filter { it.time >= from && it.time <= to }
        override fun stamp(from: Moment, to: Moment) = "${records.size}"
        override fun nights() = nights
        override fun days() = days
        override fun zones() = emptyList<ZoneDay>()
        override fun save(night: SleepNight, cal: Cal) = Upsert.night(nights, night, cal)?.let { nights = it; true } ?: false
        override fun save(day: DaySummary, cal: Cal): Boolean { days = Upsert.day(days, day, cal); return true }
        override fun save(zones: ZoneDay, cal: Cal) = true
    }
    private val store = Memory(run {
        val random = Random(5); var steps = 0
        generateSequence(at(0, 0.0).t) { it + 5 }.takeWhile { it < at(4, 21.0).t }.map { t ->
            val h = (t - day0.t) / 3600 % 24; val day = ((t - day0.t) / 86400).toInt(); val asleep = h < 6.5 || h >= 23; val run = day == 3 && h in 17.0..17.7
            val bpm = (if (asleep) 54.0 else if (run) 150.0 else 78.0) + random.nextDouble(-2.0, 2.0)
            if (run) steps += 14 else if (!asleep && random.nextInt(4) == 0) steps += 1
            BandRecord(Moment(t), bpm.toInt(), List(5) { 60000 / bpm + 45 * sin(2 * PI * (t + it) / 4) }, steps, 0, if (asleep) 34.5 else 32.0,
                if (asleep) MotionState.SLEEP else MotionState.WAKE, if (asleep) 0.004 else if (run) 0.5 else 0.12)
        }.toList()
    })
    private val naps = NapFinder(store)
    private fun run(now: Moment) = Today.of(store, naps, person, now, cal)

    @Test fun anEarlierDayShowsWhatItShowedThatEvening() {
        val evenings = (0..4).map { run(at(it, 20.0)) }
        val then = evenings[3]
        val p = PastDay.of(store, naps, person, at(3, 0.0), at(4, 20.0), cal)!!
        assertEquals(then.night, p.night); assertEquals(then.recovery!!.score, p.recovery); assertTrue(p.measured)
        assertEquals(then.workouts.map { it.start }, p.workouts.map { it.start })
        // The evening hours after 8 PM add to it, never take away.
        assertTrue(p.strain!! >= then.strain!!.strain - 0.01 && p.strain!! < then.strain!!.strain + 3); assertTrue(p.steps!! >= then.steps!!)
        assertNull(PastDay.of(store, naps, person, at(5, 0.0), at(4, 20.0), cal), "tomorrow")
        val empty = PastDay.of(store, naps, person, at(-3, 0.0), at(4, 20.0), cal)!!
        assertFalse(empty.measured); assertTrue(empty.night == null && empty.strain == null && empty.recovery == null && empty.steps == null && empty.sleepPercent == null)
    }

    @Test fun theSleepNeedCountsWhoopsNapsAndStrainFromBeforeTheBand() {
        val nap = WhoopNap(at(-1, 15.0), at(-1, 17.0), asleepMin = 110.0)
        // A nap while the band was recording is left to the band.
        val seen = WhoopNap(at(1, 15.0), at(1, 17.0), asleepMin = 110.0)
        val with = object : DayStore by store { override fun whoop() = WhoopImport(listOf(WhoopDay(at(-2, 23.0), strain = 12.5, wakeOnset = at(-1, 7.0)), WhoopDay(at(0, 23.0), strain = 3.0, wakeOnset = at(1, 7.0))), emptyList(), 0, listOf(nap, seen)) }
        store.save(DaySummary(at(1, 0.0), 9.0, null), cal)
        val find = NapFinder(with)
        assertEquals(listOf(110.0), find.between(at(-1, 8.0), at(-1, 23.0), emptyList()).map { it.minutes })
        assertEquals(naps.between(at(1, 8.0), at(1, 22.0), emptyList()), find.between(at(1, 8.0), at(1, 22.0), emptyList()))
        val strain = with.strainOf(cal)
        assertEquals(listOf(12.5, 9.0, null), listOf(strain(at(-1, 3.0)), strain(at(1, 0.0)), strain(at(2, 0.0))))
    }

    @Test fun streakCountsDaysInARowAndStopsAtAGap() {
        val worn = setOf(0, 2, 3, 4).map { cal.startOfDay(at(it, 1.0)) }.toSet()
        assertEquals(3, Streak.of(worn, at(4, 9.0), cal)); assertEquals(3, Streak.of(worn, at(5, 9.0), cal)); assertEquals(0, Streak.of(worn, at(6, 9.0), cal))
        val t = (0..4).map { run(at(it, 20.0)) }.last()
        assertEquals(5, Streak.of(Streak.wornDays(t, cal), at(4, 20.0), cal))
    }

    private val time = { m: Double -> "${m.toInt()}m" }
    private fun ids(c: InsightContext, m: InsightMemory = InsightMemory(), now: Moment = at(0, 9.0)) = DailyInsights.stack(c, m, now, cal, time).first.map { it.id }

    @Test fun cardsFollowTheirRulesMostImportantFirst() {
        assertEquals(listOf("calibrating"), ids(InsightContext()))
        assertEquals(listOf("plan-tonight"), ids(InsightContext(baselineReady = true, nightsMeasured = 20)))
        assertEquals(listOf("red", "bounce").take(1), ids(InsightContext(recovery = 33, recoveryYesterday = 50, baselineReady = true, nightsMeasured = 9)))
        val c = InsightContext(recovery = 80, recoveryYesterday = 40, recoveries = listOf(70, 40, 80), asleep = 8.1, need = 8.0, efficiency = 0.93, baselineReady = true, nightsMeasured = 9)
        val cards = DailyInsights.stack(c, InsightMemory(), at(0, 9.0), cal, time).first
        assertEquals(listOf("bounce", "need-met", "efficient"), cards.map { it.id }); assertEquals(listOf("40", "", "93"), cards.map { it.arg })
        assertEquals("350m", DailyInsights.stack(InsightContext(asleep = 5.84), InsightMemory(), at(0, 9.0), cal, time).first.single().arg)
        assertEquals(5, ids(c.copy(streak = 5, wakeups = 9, steps = 12000, nap = 25.0)).size, "never more than five")
    }

    @Test fun theNewerCards() {
        val ready = InsightContext(baselineReady = true, nightsMeasured = 20)
        fun arg(c: InsightContext) = DailyInsights.stack(c, InsightMemory(), at(0, 9.0), cal, time).first.single().let { it.id to it.arg }
        assertEquals("charge" to "18", arg(ready.copy(batteryLow = 18, hour = 21))); assertEquals("plan-tonight" to "", arg(ready.copy(batteryLow = 18, hour = 9)))
        assertEquals("walk" to "2,040", arg(ready.copy(steps = 2040, hour = 17))); assertEquals("walk" to "640", arg(ready.copy(steps = 640, hour = 17)))
        assertEquals("strain-target" to "12.5–15.5", arg(ready.copy(strain = 3.0, target = 12.5..15.5)))
        assertEquals("debt-down" to "83m", arg(ready.copy(debtDrop = 83.0, debt = 0.5))); assertEquals("streak-near" to "2", arg(ready.copy(streak = 8)))
        assertEquals("rhr-down" to "5", arg(ready.copy(restingHR = 50.0, rhrNormal = 55.0))); assertEquals("hrv-low" to "", arg(ready.copy(hrvLow = true)))
        val five = ready.copy(recovery = 80, recoveryYesterday = 40, asleep = 8.0, need = 8.0, efficiency = 0.93, wakeups = 9, steps = 12000, nap = 25.0)
        val first = DailyInsights.stack(five, InsightMemory(), at(0, 9.0), cal, time).first
        assertEquals(4, ids(five, InsightMemory().dismiss(first.first().id, at(0, 9.0), cal)).size, "a removed card doesn't bring up a sixth")
    }

    @Test fun aCardShownOnceRestsForAWeekAndADismissedOneIsGoneToday() {
        val c = InsightContext(recovery = 20, baselineReady = true, nightsMeasured = 9)
        val m = DailyInsights.stack(c, InsightMemory(), at(0, 9.0), cal, time).second
        assertEquals(listOf("red"), ids(c, m, at(0, 22.0))); assertEquals(listOf("plan-tonight"), ids(c, m, at(3, 9.0))); assertEquals(listOf("red"), ids(c, m, at(6, 9.0)))
        val gone = m.dismiss("red", at(0, 10.0), cal)
        assertEquals(emptyList(), ids(c, gone, at(0, 11.0)))
        assertEquals(listOf("red"), ids(c, gone.copy(shown = emptyMap()), at(1, 9.0)))
    }

    @Test fun theFirstWorkoutCardStaysAllThatDay() {
        val t = (0..3).map { run(at(it, 20.0)) }.last()
        assertEquals(1, t.workouts.size)
        val m = DailyInsights.stack(InsightContext.of(t, InsightMemory(), at(3, 20.0), cal, false), InsightMemory(), at(3, 20.0), cal, time)
        assertTrue("first-workout" in m.first.map { it.id })
        assertFalse(InsightContext.of(t, m.second, at(3, 21.0), cal, false).workoutSeenBefore); assertTrue(InsightContext.of(t, m.second, at(4, 21.0), cal, false).workoutSeenBefore)
    }
}
