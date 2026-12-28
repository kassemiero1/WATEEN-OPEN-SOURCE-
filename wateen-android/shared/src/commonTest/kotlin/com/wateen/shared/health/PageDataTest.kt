package com.wateen.shared.health

import com.wateen.shared.band.BandRecord
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.*

class PageDataTest {
    private val cal = Cal()
    private val now = cal.startOfDay(Moment(1_797_930_000.0)) + 15 * 3600.0
    private fun day(back: Int) = cal.startOfDay(now, -back)
    private fun night(back: Int, hours: Double = 7.0, hrv: Double? = 50.0, imported: Boolean? = null): SleepNight {
        val n = (hours * 120).toInt()
        return SleepNight(day(back), day(back) + n * 30.0, List(n) { SleepStage.LIGHT }, hours * 60, 0.9, 0.0, 0, mapOf(SleepStage.LIGHT to hours * 60), hrv, 55.0, 34.0 + back, source = if (imported == true) "whoop" else null)
    }
    private class Store(val n: List<SleepNight> = emptyList(), val d: List<DaySummary> = emptyList(), val r: List<BandRecord> = emptyList()) : DayStore {
        override fun records(from: Moment, to: Moment) = r.filter { it.time >= from && it.time < to }
        override fun stamp(from: Moment, to: Moment) = ""
        override fun nights() = n
        override fun days() = d
        override fun zones() = emptyList<ZoneDay>()
        override fun save(night: SleepNight, cal: Cal) = true
        override fun save(day: DaySummary, cal: Cal) = true
        override fun save(zones: ZoneDay, cal: Cal) = true
    }

    @Test fun oneValueADayOldestFirst() {
        val s = Store(listOf(night(40), night(3), night(1, hrv = null), night(0, hrv = 61.0)), listOf(DaySummary(day(2), 12.0, 70, steps = 5000), DaySummary(day(0), 4.0, null)))
        assertEquals(listOf(50.0, 61.0), Trends.series(TrendMetric.HRV, s, 8.0, 7, now, cal).map { it.value })
        assertEquals(listOf(day(2), day(0)), Trends.series(TrendMetric.STRAIN, s, 8.0, 7, now, cal).map { it.day })
        assertEquals(listOf(70.0), Trends.series(TrendMetric.RECOVERY, s, 8.0, 7, now, cal).map { it.value })
        assertEquals(4, Trends.series(TrendMetric.SLEEP_HOURS, s, 8.0, 60, now, cal).size)
        // One night an hour short of the need.
        assertTrue(Trends.series(TrendMetric.SLEEP_DEBT, s, 8.0, 1, now, cal).single().value > 0)
        // Temperature is shown against the average of the measured nights.
        assertEquals(0.0, Trends.series(TrendMetric.SKIN_TEMP, s, 8.0, 60, now, cal).sumOf { it.value }, 1e-9)
    }

    @Test fun theBandsNightReplacesAnImportedOne() {
        val s = Store(listOf(night(1, 7.0), night(1, 6.0, imported = true), night(2, 5.0, imported = true)))
        val p = Trends.series(TrendMetric.SLEEP_HOURS, s, 8.0, 7, now, cal)
        assertEquals(listOf(5.0 to true, 7.0 to false), p.map { it.value to it.imported })
    }

    @Test fun aWeekLeavesTodayOutOfItsUsual() {
        val w = Week.load(listOf(TrendMetric.STEPS), Store(d = listOf(DaySummary(day(9), null, null, steps = 4000), DaySummary(day(1), null, null, steps = 8000), DaySummary(day(0), null, null, steps = 100))), 8.0, now, cal)
        assertEquals(7, w.days.size); assertEquals(day(0), w.days.last())
        assertEquals(listOf(null, null, null, null, null, 8000.0, 100.0), w.of(TrendMetric.STEPS))
        assertEquals(6000.0, w.usual[TrendMetric.STEPS])
        assertEquals(List(7) { null }, w.of(TrendMetric.HRV))
    }

    @Test fun highlights() {
        val h = Highlights { m -> if (m == TrendMetric.STRAIN) listOf(TrendPoint(day(2), 15.0), TrendPoint(day(1), 9.0)) else if (m == TrendMetric.SLEEP_HOURS) listOf(TrendPoint(day(1), 7.2)) else emptyList() }
        assertFalse(h.isEmpty); assertEquals(15.0, h.maxStrain?.value); assertEquals(1, h.hardDays); assertEquals(1, h.sevenHourNights); assertNull(h.bestRecovery)
        assertTrue(Highlights { emptyList() }.isEmpty)
    }

    @Test fun aDayWithoutTheBandHasNoZones() {
        val worn = (0 until 3600).map { BandRecord(day(1) + 36_000.0 + it.toDouble(), 150) }
        val d = StrainDay.before(now, 2, Store(r = worn), 60.0, Person(30), Person(30).zones(60.0, null), cal)
        assertEquals(listOf(day(2), day(1)), d.map { it.day })
        assertNull(d[0].zones); assertEquals(60.0, d[1].zones!!.sum(), 1.0)
    }

    /** The trend of a night's score is the Sleep page's own: each night against its own need. */
    @Test fun sleepTrendsMatchTheSleepPage() {
        val nights = (6 downTo 0).map { b -> night(b, 6.0 + b % 3) }
        val s = Store(n = nights); val naps = NapFinder(s)
        val week = SleepDetail.load(s, naps, null, 8.0, 8.0, 55.0, 4.0, now, cal).week.dropLast(1)
        fun of(m: TrendMetric) = Trends.series(m, s, 8.0, 7, now, cal, naps).dropLast(1).map { it.value }
        assertEquals(week.map { it.hoursPercent!! }, of(TrendMetric.HOURS_NEEDED)); assertEquals(week.mapNotNull { it.consistency }, of(TrendMetric.CONSISTENCY))
        assertEquals(week.map { it.score!!.toDouble() }, of(TrendMetric.SLEEP_SCORE))
        assertTrue(of(TrendMetric.HOURS_NEEDED).toSet().size > 1); assertEquals(6, of(TrendMetric.TIME_IN_BED).size)
        assertEquals(emptyList(), of(TrendMetric.SLEEP_STRESS))
    }

    @Test fun stressSharesCountMinutes() {
        val from = day(0); val p = listOf(0.4, 1.2, 1.9, 2.4, null).mapIndexed { i, v -> StressPoint(from + i * StressMonitor.STEP, v, false) }
        val s = assertNotNull(StressShares.of(p, from, from + 5 * StressMonitor.STEP)); val step = StressMonitor.STEP / 60
        assertEquals(listOf(step, 2 * step, step), listOf(s.high, s.medium, s.low)); assertEquals(25.0, s.highPercent, 1e-9)
        assertNull(StressShares.of(p, from + 4 * StressMonitor.STEP, from + 5 * StressMonitor.STEP))
    }

    /** Recorded live, an hour gives the same strain and zones as the same hour from the band's records. */
    @Test fun aLiveWorkoutMatchesTheRecords() {
        val zones = Person(30).zones(60.0, null); val model = BurnModel.of(60.0, zones.maxHR, 30, false, 75.0, 175.0)
        val m = WorkoutMeter(zones, 60.0, model)
        repeat(3600) { m.second(if (it < 1800) 120.0 else 165.0) }
        val e = Epoch.build((0 until 3600).map { BandRecord(day(0) + it.toDouble(), if (it < 1800) 120 else 165) })
        val s = StrainScore.of(e, 60.0, 30, false, zones)
        assertEquals(s.strain, m.strain, 0.15); assertEquals(60.0, m.zoneMinutes.sum(), 0.1)
        s.zoneMinutes.forEachIndexed { i, v -> assertEquals(v, m.zoneMinutes[i], 0.6) }
        assertEquals(EnergyBurn.of(e, 3600.0, model).totalKcal, m.kcal, 8.0)
        assertEquals(360, m.hr.size); assertEquals(142.5, m.avgHR!!, 0.01); assertEquals(165.0, m.maxHR)
        assertEquals(0.0, WorkoutMeter(zones, 60.0, model).strain); assertNull(WorkoutMeter(zones, 60.0, model).avgHR)
    }
}
