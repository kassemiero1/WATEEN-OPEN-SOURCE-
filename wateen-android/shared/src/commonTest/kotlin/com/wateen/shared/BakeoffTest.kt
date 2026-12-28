package com.wateen.shared

import com.wateen.shared.bakeoff.*
import com.wateen.shared.health.Epoch
import com.wateen.shared.health.SleepStage
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.datetime.TimeZone

class BakeoffTest {
    private val start = Moment(1_800_000_000.0)
    private fun score(id: String, miss: Double, pairs: Int = 20, se: Double = 0.05) = VersionScore(MethodInfo(id, id, "1", ""), pairs, miss, miss, null, se)

    @Test fun everyVersionHasItsOwnName() {
        val lists = listOf(HRVMethods.all.map { it.info }, RHRMethods.all.map { it.info }, SleepMethods.all.map { it.info }, RecoveryMethods.all.map { it.info },
            StrainMethods.all.map { it.info }, RespMethods.all.map { it.info }, TempMethods.all.map { it.info }, CalorieMethods.all.map { it.info })
        for (l in lists) { assertEquals(l.size, l.map { it.id }.toSet().size); assertTrue(l.none { it.id.endsWith(Calibration.SUFFIX) }) }
        assertTrue(lists.sumOf { it.size } > 200)
    }

    @Test fun aLineIsFitted() {
        val x = listOf(40.0, 50.0, 60.0, 70.0, 80.0)
        val (a, b) = Calibration.fit(x, x.map { 5 + 1.2 * it })!!
        assertEquals(5.0, a, 0.001); assertEquals(1.2, b, 0.001)
    }

    @Test fun theSimplerVersionWinsWithinTheNoise() {
        val rows = (0 until 20).map { NightValues(start + it * 86400.0, null, 50.0 + it % 5, mapOf("a" to 1.0)) }
        assertEquals(5, Holdout.testDays(rows).size)
        assertEquals("hrv.wateen.1", MetricBoard(BakeoffMetric.hrv, listOf(score("hrv.sweep.x", 1.9, se = 0.2), score("hrv.wateen.1", 2.0)), rows).winner?.info?.id)
    }

    @Test fun strainOnlyChangesByHand() {
        val b = MetricBoard(BakeoffMetric.strain, listOf(score("strain.wateen.1", 1.9), score("strain.sweep.edwardsmax", 0.9)), emptyList())
        assertEquals("strain.sweep.edwardsmax", b.winner?.info?.id)
        assertEquals("strain.wateen.1", b.inUse(null)?.id)
        assertEquals("strain.sweep.edwardsmax", b.inUse("strain.sweep.edwardsmax")?.id)
    }

    @Test fun lockedPicksStayExceptOnesMadeByHand() {
        val boards = listOf(MetricBoard(BakeoffMetric.hrv, listOf(score("hrv.wateen.1", 5.0), score("hrv.median5.1", 1.0)), emptyList()),
            MetricBoard(BakeoffMetric.restingHR, listOf(score("rhr.wateen.1", 5.0), score("rhr.sweep.p5", 1.0)), emptyList()))
        val frozen = BakeoffChoice(mapOf(BakeoffMetric.hrv to "hrv.lastsws.1", BakeoffMetric.restingHR to "rhr.sweep.p10"))
        val c = BakeoffChoice.from(boards, { if (it == BakeoffMetric.restingHR) "rhr.wateen.1" else null }, frozen)
        assertEquals("hrv.lastsws.1", c.ids[BakeoffMetric.hrv]); assertEquals("rhr.wateen.1", c.ids[BakeoffMetric.restingHR])
        assertEquals("hrv.median5.1", BakeoffChoice.from(boards, { null }).ids[BakeoffMetric.hrv])
    }

    @Test fun aScreenshotAnswerIsRead() {
        val cal = Cal(TimeZone.of("Asia/Riyadh"))
        val wake = Moment(1_796_702_400.0)
        val r = assertNotNull(ReferenceStages.parse("""Here: {"segments":[{"stage":"awake","start":"23:10","end":"23:30"},{"stage":"light","start":"23:30","end":"01:00"},
            {"stage":"SWS","start":"01:00","end":"02:00"},{"stage":"rem","start":"02:00","end":"04:00"},{"stage":"light","start":"04:00","end":"06:40"}]}""", wake, cal))
        assertEquals(5, r.segments.size); assertEquals(430.0, r.asleepMinutes, 0.1); assertEquals(60.0, r.minutes(SleepStage.DEEP), 0.1)
        assertTrue(r.segments.first().start < cal.startOfDay(wake))
        assertNull(ReferenceStages.parse("""{"segments":[]}""", wake, cal)); assertNull(ReferenceStages.parse("no", wake, cal))
    }

    @Test fun sameStagesAgreeFully() {
        val a = (0 until 200).map { SleepStage.entries[(it / 10) % 4] }
        assertEquals(1.0, StageAgreement.score(a.map { it to it })!!.kappa!!, 0.001)
        assertTrue(StageAgreement.score(a.zip(a.drop(20) + a.take(20)))!!.kappa!! < 0.2)
    }

    @Test fun aHardDayScoresAboveAnEasyOne() {
        fun day(hr: Double) = Worn((0 until 240).map { Epoch(start + it * 30.0, hr) })
        for (m in StrainMethods.all) assertTrue((m.run(day(165.0), 55.0, 30, false) ?: 0.0) > (m.run(day(70.0), 55.0, 30, false) ?: 0.0), m.info.id)
    }

    @Test fun numbersAreWrittenLikeSwift() {
        assertEquals(listOf("0", "57", "1.234", "0.05", "1.235e+04", "-2.5", "1e-05", "2346", "1e+04"),
            listOf(0.0, 57.0, 1.2341, 0.05, 12346.0, -2.5, 0.00001, 2345.6, 9999.9).map { significant(it, 4) })
        assertEquals("-0.33", fixed(-0.333, 2)); assertEquals("0.00", fixed(-0.001, 2))
        assertEquals(0.8427007929497149, erf(1.0), 1e-14); assertEquals(0.9999779095030014, erf(3.0), 1e-14); assertEquals(-0.5204998778130465, erf(-0.5), 1e-14)
        val csv = ScoresExport.csv(listOf(MetricBoard(BakeoffMetric.hrv, listOf(VersionScore(MethodInfo("hrv.wateen.1", "Wateen, v1", "1", ""), 1, 2.0, 2.0, null)), listOf(NightValues(start, null, 55.0, mapOf("hrv.wateen.1" to 57.0))))),
            mapOf(BakeoffMetric.hrv to "hrv.wateen.1"), TimeZone.of("Asia/Riyadh")).trim().lines()
        assertEquals(3, csv.size); assertTrue("\"Wateen, v1\"" in csv[1]); assertTrue(csv[2].startsWith("night,hrv,2027-01-15T11:00:00+03:00")); assertTrue(",57,55," in csv[2])
    }
}
