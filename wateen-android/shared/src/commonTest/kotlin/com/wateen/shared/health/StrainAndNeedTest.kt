package com.wateen.shared.health

import com.wateen.shared.band.MotionState
import com.wateen.shared.imports.WhoopDay
import com.wateen.shared.imports.WhoopWorkout
import com.wateen.shared.time.Moment
import kotlin.math.ln
import kotlin.math.pow
import kotlin.test.*

/** The same numbers as WhoopTuningTests, CoreTests and BandAnalyticsTests in Swift. */
class StrainAndNeedTest {
    private val start = Moment(1_800_000_000.0 - 978_307_200.0)

    @Test fun strainRisesFrom0WithoutAJump() {
        val s = WhoopTuning.STANDARD
        assertEquals(13.525, s.strain(200.0), 0.001); assertEquals(0.0, s.strain(0.0)); assertEquals(0.0, s.load(0.0))
        for (l in listOf(0.01, 1.0, 5.41, 5.43, 123.0, 900.0)) assertEquals(l, s.load(s.strain(l)), 1e-6)
        val edge = WhoopTuning.LIGHTEST_LOAD; val step = 1e-4
        assertEquals((s.strain(edge) - s.strain(edge - step)) / step, (s.strain(edge + step) - s.strain(edge)) / step, 1e-3)
    }

    @Test fun debtAfterAShortNight() {
        assertEquals(120.0, SleepDebt.carried(8.0, 4.0) * 60, 0.01)
        assertEquals(105.0, SleepDebt.carried(8.0, 4.5) * 60, 0.01)
        assertEquals(127.0 / 60, SleepDebt.carried(10.0, 2.0)); assertEquals(0.0, SleepDebt.carried(8.0, 9.0))
        assertEquals(59.9, SleepNeed.strainHours(18.0) * 60, 0.1)
    }

    @Test fun theBaselineFollowsTheNewestNights() {
        val days = (0 until 13).map { i -> val t = start + i * 86400.0
            WhoopDay(t, sleepOnset = t, wakeOnset = t + 8 * 3600.0, sleepDebtMin = 0.0, sleepNeedMin = if (i < 8) 460.0 else 480.0) }
        assertEquals(480.0, WhoopTuningFit.fit(days, emptyList(), emptyList()).sleepBaseHours!! * 60, 0.6)
    }

    private fun splitNight(awake: Int): List<Epoch> {
        val out = mutableListOf<Epoch>()
        fun add(n: Int, hr: Double, motion: MotionState, move: Double) = repeat(n) { i ->
            val bpm = hr + (if (i % 2 == 0) 0.5 else -0.5); val base = 60000 / bpm
            out += Epoch(start + out.size * 30.0, bpm, List(30) { base + (if (it % 2 == 0) 20 else -20) }, move, 0, 34.0, motion)
        }
        add(240, 96.0, MotionState.WAKE, 0.2); add(170, 79.0, MotionState.SLEEP, 0.006); add(awake, 108.0, MotionState.WAKE, 0.5)
        add(800, 63.0, MotionState.SLEEP, 0.006); add(100, 90.0, MotionState.WAKE, 0.2)
        return out
    }

    @Test fun aShortWakeUpDoesNotCutTheNight() {
        val e = splitNight(14); val whole = assertNotNull(SleepAnalyzer.analyze(e))
        assertEquals(0.0, whole.inBed.since(start + 240 * 30.0), 300.0); assertEquals(485.0, whole.asleepMinutes, 3.0)
        assertEquals(400.0, SleepAnalyzer.analyze(splitNight(80))!!.asleepMinutes, 3.0)
        assertEquals(whole.inBed, SleepAnalyzer.rejoined(whole.copy(inBed = whole.inBed + 92 * 60.0, asleepMinutes = 400.0), e)?.inBed)
        assertNull(SleepAnalyzer.rejoined(whole, e))
    }

    private fun sleep(day: Int, hour: Int, hours: Double) = (start + day * 86400.0 + hour * 3600.0).let {
        SleepNight(it, it + hours * 3600, emptyList(), hours * 60, 1.0, 0.0, 0, emptyMap(), null, null, null) }

    /** LiveOnlySleepTests in Swift: with no movement data, the quiet evening before stays out of the night. */
    @Test fun heartRateAloneDoesNotJoinTheEvening() {
        val out = mutableListOf<Epoch>()
        fun add(hr: Double, amp: Double) { val base = 60000 / hr
            out += Epoch(start + out.size * 30.0, hr, List((30 * hr / 60).toInt()) { base + (if (it % 2 == 0) amp else -amp) / 2 }) }
        repeat(240) { add(if (it % 2 == 0) 80.0 else 84.0, 20.0) }
        for (cycle in 0 until 5) {
            repeat(if (cycle < 3) 100 else 0) { add(50.0, 40.0) }
            repeat(if (cycle < 3) 40 else 120) { add(56.0, 24.0) }
            repeat(if (cycle < 3) 40 else 60) { add(if (it % 2 == 0) 58.0 else 64.0, 12.0) }
        }
        repeat(60) { add(56.0, 24.0) }
        repeat(120) { add(if (it % 2 == 0) 85.0 else 90.0, 20.0) }
        val night = SleepAnalyzer.analyze(out)!!
        assertEquals(true, night.liveOnly); assertTrue(night.asleepMinutes / 60 in 6.5..8.8, "${night.asleepMinutes / 60} h")
    }

    @Test fun consistencyComparesTheDaysMinuteByMinute() {
        val early = sleep(1, 22, 4.0); val later = sleep(3, 0, 4.0)
        fun of(n: SleepNight, before: List<SleepNight>, naps: List<Nap> = emptyList()) = SleepScore(n, before, 8.0, naps).regularity
        assertEquals(57.87, of(later, listOf(early))!!, 0.05)
        assertEquals(66.99, of(later, listOf(early), listOf(Nap(start + 2 * 86400.0 + 22 * 3600.0, start + 2 * 86400.0 + 23 * 3600.0)))!!, 0.05)
        // Nearer days count more, a day with no sleep recorded is left out, and over 4 days ago is too old.
        assertEquals(100 * ((0.7 + 0.49 * 20 / 24) / (0.7 + 0.49)).pow(3), of(sleep(5, 0, 4.0), listOf(early, later))!!, 0.05)
        assertNull(of(sleep(9, 0, 4.0), listOf(early, later)))
        assertEquals(100.0, of(sleep(4, 0, 4.0), listOf(later))!!, 1e-9)
    }

    /** WHOOP mornings from known numbers, as WhoopTuningTests.recoveryDays. */
    private fun mornings(truth: WhoopTuning): List<WhoopDay> {
        val hrv = listOf(50, 55, 48, 60, 45, 52, 58, 41, 63, 49, 54, 47, 57, 44, 51).map { it.toDouble() }
        val rhr = listOf(62, 61, 64, 60, 66, 63, 61, 67, 59, 64, 62, 65, 60, 66, 63).map { it.toDouble() }
        val perf = listOf(70, 80, 60, 90, 50, 75, 85, 45, 95, 65, 78, 55, 88, 52, 72).map { it.toDouble() }
        val resp = listOf(15.0, 15.4, 14.8, 15.9, 14.6, 15.2, 15.6, 14.5, 16.0, 15.1, 14.9, 15.7, 15.3, 14.7, 15.5)
        fun z(v: List<Double>, i: Int, floor: Double) = v.subList(0, i).let { (v[i] - it.average()) / maxOf(Stats.sd(it)!!, floor) }
        return hrv.indices.map { i ->
            val y = if (i < 3) null else truth.recovery(z(hrv.map { ln(it) }, i, RecoveryScore.FLOOR_LN_RMSSD), z(rhr, i, RecoveryScore.FLOOR_RHR),
                perf[i], z(resp, i, RecoveryScore.FLOOR_BREATHING)).coerceIn(1.0, 99.0)
            WhoopDay(start + i * 86400.0, recovery = y, hrv = hrv[i], restingHR = rhr[i], sleepPerformance = perf[i], respiratoryRate = resp[i])
        }
    }

    @Test fun recoveryMovesTowardTheExport() {
        val level = WhoopTuningFit.fit(mornings(WhoopTuning(recoveryMiddle = 0.8)), emptyList(), emptyList())
        assertEquals(0.74, level.recoveryMiddle!!, 0.04); assertEquals(0.3, level.wHRV, 0.03)
        val c = WhoopTuningFit.fit(mornings(WhoopTuning(wHRV = 0.5, wSleep = 0.7, wBreathing = 0.1)), emptyList(), emptyList())
        assertEquals(12, c.recoveryPoints); assertTrue(c.wHRV > 0.3 && c.wSleep > 0.5 && c.recoveryErr[1] < c.recoveryErr[0], "$c")
        assertEquals(0, WhoopTuningFit.fit(mornings(WhoopTuning.STANDARD), emptyList(), emptyList()).recoveryPoints)
    }

    @Test fun caloriesCountHardMinutesAndRestPast24Hours() {
        val m = BurnModel.of(60.0, null, 30, false, 80.0, 180.0)
        assertEquals(0.0, m.activePerMin(98.0)); assertEquals(332.45, 30 * m.activePerMin(150.0), 0.1); assertEquals(1.0, BurnModel.effort(0.9))
        assertEquals(2098.0, EnergyBurn.of(emptyList(), 27 * 3600.0, m).restingKcal)
        val whoop = List(3) { WhoopWorkout(start + it * 86400.0, null, "Activity", 8.0, 300.0, 140.0, 165.0, 30.0, null) }
        assertEquals(0.919, BurnModel.of(55.0, null, 25, false, 75.0, 180.0).calibrated(whoop).scale, 0.002)
    }
}
