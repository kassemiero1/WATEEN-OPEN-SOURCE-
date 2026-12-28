package com.wateen.shared

import com.wateen.shared.bakeoff.*
import com.wateen.shared.health.*
import com.wateen.shared.imports.WhoopDay
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.*
import kotlinx.datetime.TimeZone

/** The same numbers as CloseRuleTests.swift. */
class CloseRuleTest {
    private val cal = Cal(TimeZone.UTC)
    private fun at(day: Int, hour: Double = 0.0) = Moment(1_800_000_000.0 - 1_800_000_000.0 % 86400 + day * 86400.0 + hour * 3600)
    private fun night(day: Int, hrv: Double, asleep: Double, deep: Double, source: String? = null) =
        SleepNight(at(day, -1.0), at(day, 7.0), emptyList(), asleep, 0.9, 5.0, 0, mapOf(SleepStage.DEEP to deep), hrv, 55.0, 34.0, source = source, respiratoryRate = 15.0)
    private fun whoop(day: Int) = WhoopDay(at(day, -1.0), recovery = 60.0, restingHR = 55.0, hrv = 50.0, strain = 10.0, kcal = 2000.0, wakeOnset = at(day, 7.0), asleepMin = 400.0, deepMin = 90.0, respiratoryRate = 15.2)

    @Test fun limits() {
        assertEquals(Closeness.VERY, CloseRule.of(BakeoffMetric.hrv, 3.0)); assertEquals(Closeness.NEAR, CloseRule.of(BakeoffMetric.hrv, 6.0))
        assertEquals(Closeness.APART, CloseRule.of(BakeoffMetric.hrv, 6.1)); assertEquals(Closeness.WAITING, CloseRule.of(BakeoffMetric.hrv, null))
        assertEquals(9, CloseRule.limits.count { it.target })
        fun d(miss: Double) = CloseRule.distance(BakeoffMetric.recovery, miss)
        assertEquals(listOf(0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 3.0), listOf(0.0, 2.5, 5.0, 7.5, 10.0, 15.0, 20.0, 90.0).map(::d))
    }

    @Test fun comparesTheSameDaysOnly() {
        val nights = (0..5).map { night(it, if (it % 2 == 0) 52.0 else 46.0, 420.0, 60.0) } + night(6, 90.0, 100.0, 0.0, "whoop") + night(9, 90.0, 100.0, 0.0)
        val days = (0..5).map { DaySummary(at(it), 11.0, 57, kcal = 2300.0) }
        val found = CloseRule.compare((0..6).map(::whoop), nights, days, at(5, 12.0), cal).associateBy { it.metric }
        val hrv = found.getValue(BakeoffMetric.hrv)
        assertEquals(6, hrv.days.size); assertEquals(3.0, hrv.miss!!, 1e-9); assertEquals(Closeness.VERY, hrv.closeness); assertEquals(at(0), hrv.days.first().day)
        assertEquals(20.0, found.getValue(BakeoffMetric.sleepTime).miss!!, 1e-9); assertEquals(Closeness.APART, found.getValue(BakeoffMetric.deepMin).closeness)
        assertEquals(3.0, found.getValue(BakeoffMetric.recovery).miss!!, 1e-9)
        // Today is still going, so its strain and calories wait.
        assertEquals(5, found.getValue(BakeoffMetric.strain).days.size); assertEquals(1.0, found.getValue(BakeoffMetric.strain).miss!!, 1e-9)
        assertEquals(300.0, found.getValue(BakeoffMetric.calories).miss!!, 1e-9)
        assertEquals(Closeness.WAITING, found.getValue(BakeoffMetric.skinTemp).closeness)
    }

    @Test fun fourDaysSayNothingYet() {
        val n = CloseRule.compare((0..3).map(::whoop), (0..3).map { night(it, 50.0, 400.0, 90.0) }, emptyList(), at(4), cal).first { it.metric == BakeoffMetric.hrv }
        assertEquals(4, n.days.size); assertNull(n.miss); assertNull(n.distance); assertEquals(Closeness.WAITING, n.closeness)
    }
}
