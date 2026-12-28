package com.wateen.app.home

import com.wateen.app.band.BandStore
import com.wateen.app.design.Icon
import com.wateen.app.design.Words
import com.wateen.shared.imports.WhoopDay
import com.wateen.shared.imports.WhoopImport
import com.wateen.shared.band.BandRecord
import com.wateen.shared.band.MotionState
import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.io.File
import java.security.GeneralSecurityException
import javax.crypto.KeyGenerator
import kotlin.math.PI
import kotlin.math.sin
import kotlin.random.Random
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Made-up seconds through the real sealed files to what Home shows. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class HomeFromBandTest {
    @get:Rule val temp = TemporaryFolder()
    private val folder by lazy { File(temp.root, "band") }
    private val master = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()
    private val said = mutableListOf<String>()
    private fun store() = BandStore(folder, { said += it }) { master }
    private val cal = Cal()
    private val day0 = cal.startOfDay(Moment(1_792_900_000.0))
    private fun at(day: Int, hour: Double) = day0 + day * 86400.0 + hour * 3600

    private fun band(from: Moment, to: Moment): List<BandRecord> {
        val random = Random(3); var steps = 0
        return generateSequence(from.t) { it + 5 }.takeWhile { it < to.t }.map { t ->
            val h = (t - day0.t) / 3600 % 24; val asleep = h < 6.5 || h >= 23; val run = h in 17.0..17.7
            val bpm = (if (asleep) 54.0 else if (run) 150.0 else 78.0) + random.nextDouble(-2.0, 2.0)
            if (run) steps += 14 else if (!asleep && random.nextInt(4) == 0) steps += 1
            BandRecord(Moment(t), bpm.toInt(), List(5) { 60000 / bpm + 45 * sin(2 * PI * (t + it) / 4) }, steps, 0, if (asleep) 34.5 else 32.0,
                if (asleep) MotionState.SLEEP else MotionState.WAKE, if (asleep) 0.004 else if (run) 0.5 else 0.12)
        }.toList()
    }

    @Test fun fourNightsFillHome() {
        val store = store()
        assertTrue(store.save(band(at(0, 0.0), at(4, 0.0))))
        val insights = Insights(store, { false }, { said += it }, Dispatchers.Unconfined)
        for (d in 0..3) insights.compute(at(d, 20.0))
        val now = at(3, 20.0)
        val words = Words(false, emptyMap())
        val s = homeState(insights.today.value, insights.person(now), now, words, cal)
        assertTrue("sleep ${s.sleep}", s.sleep!! in 50..100)
        assertTrue("recovery ${s.recovery}", s.recovery!! in 1..99)
        assertTrue("strain ${s.strain}", s.strain!! in 5.0..21.0)
        assertEquals(0, s.nightsLeft); assertNotNull(s.target); assertNotNull(s.stress); assertTrue(s.health is HealthCheck.Range)
        assertEquals("Sleep", s.activities.first().title); assertEquals("6:30 AM", s.activities.first().end)
        val run = s.activities.single { it.icon == Icon.RUN }
        assertEquals("Run", run.title); assertEquals("Auto-detected", run.tag)
        assertEquals(listOf(DashMetric.VO2, DashMetric.STRESS_CHART, DashMetric.WEEK_CHART), s.dashboard.filter { it.value == null }.map { it.metric })
        assertEquals(listOf(false, false, false, true, true, true, false), s.days.map { it.strain != null })
        assertTrue(s.stressChart!!.points.size > 300)
        // The same after the app is closed and opened again, from disk alone.
        val again = Insights(store(), { false }, { said += it }, Dispatchers.Unconfined).apply { compute(now) }
        assertEquals(s, homeState(again.today.value, again.person(now), now, words, cal))
        // Opened again, Home shows the same numbers before anything is worked out, but never on another day or in another version.
        fun opened(at: Moment, version: String = "") = Insights(BandStore(folder, { said += it }, version) { master }, { false }, { said += it }, Dispatchers.Unconfined).also { it.open(at) }
        val last = opened(now + 60.0)
        assertFalse(last.settled.value); assertEquals(s, homeState(last.today.value, last.person(now), now, words, cal))
        last.compute(now); assertTrue(last.settled.value); assertEquals(s, homeState(last.today.value, last.person(now), now, words, cal))
        assertNull(opened(at(4, 20.0)).today.value); assertNull(opened(now + 60.0, "2").today.value)
        assertFalse(File(folder, "last-today.sealed").readBytes().toString(Charsets.ISO_8859_1).contains("recovery"))
        // An earlier day, from the same files.
        val past = pastState(again.past(at(2, 0.0), now), at(2, 0.0), now, words, cal)
        assertEquals(true, past.past!!.measured); assertNotNull(past.sleep); assertTrue(past.strain!! > 1); assertEquals("Sleep", past.activities.first().title)
        assertEquals(cal.startOfDay(at(0, 0.0)), store.firstDay(cal))
        // A card taken away stays away after a restart.
        val cards = again.cards(again.today.value!!, now, false); assertTrue(cards.size > 1)
        again.dismiss(cards[0].id, now)
        assertEquals(cards.drop(1).map { it.id }, Insights(store(), { false }, { said += it }, Dispatchers.Unconfined).cards(again.today.value!!, now, false).map { it.id }.take(cards.size - 1))
        assertEquals(emptyList<String>(), said)

        insights.eraseAll()
        assertNull(opened(now + 60.0).today.value); assertTrue(store.naps.isEmpty())
        assertNull(insights.today.value); assertTrue(store.nights().isEmpty() && store().days().isEmpty() && store().highestSeen == null)
    }

    @Test fun beforeAnyDataThereAreNoNumbers() {
        val now = at(0, 9.0)
        val s = homeState(null, Person(31), now, Words(false, emptyMap()), cal)
        assertTrue(s.sleep == null && s.recovery == null && s.strain == null && s.dashboard.all { it.value == null }); assertEquals(3, s.nightsLeft)
    }

    private fun night(day: Int) = SleepNight(at(day, -1.0), at(day, 7.0), listOf(SleepStage.LIGHT, SleepStage.DEEP), 460.0, 0.95, 5.0, 1, mapOf(SleepStage.DEEP to 80.0), 50.0, 54.0, 34.0)

    @Test fun oldNightsMoveAsideAndNoneIsLost() {
        val s = store(); for (d in 0 until 203) assertTrue(s.save(night(d), cal))
        assertEquals((3 until 203).map(::night), store().nights())
        assertTrue(File(folder, "nights-archive.sealed").length() > 0)
        assertFalse(File(folder, "nights.sealed").readBytes().toString(Charsets.ISO_8859_1).contains("LIGHT"))
    }

    @Test fun aListThatCantBeOpenedIsNeverSavedOver() {
        store().save(night(0), cal); val before = File(folder, "nights.sealed").readBytes()
        val locked = BandStore(folder, { said += it }) { throw GeneralSecurityException("keystore") }
        assertFalse(locked.save(night(1), cal)); assertTrue(locked.nights().isEmpty())
        assertArrayEquals(before, File(folder, "nights.sealed").readBytes())
        assertEquals(listOf(night(0)), store().nights())
    }

    @Test fun aDamagedListIsCopiedAsideFirst() {
        store().save(night(0), cal)
        val file = File(folder, "nights.sealed"); val bad = file.readBytes().also { it[40] = (it[40] + 1).toByte() }; file.writeBytes(bad)
        val s = store(); assertTrue(s.save(night(1), cal))
        assertEquals(listOf(night(1)), store().nights())
        assertArrayEquals(bad, folder.listFiles()!!.single { "damaged" in it.name }.readBytes())
    }

    @Test fun anImportFillsNightsAndTheBandsOwnStay() {
        val s = store(); for (d in 5 until 8) s.save(night(d), cal)
        val days = (0 until 300).map { i -> val d = i - 290; WhoopDay(at(d, -1.0), recovery = 60.0, hrv = 60.0, restingHR = 55.0, strain = 10.0, sleepOnset = at(d, -1.0), wakeOnset = at(d, 7.0), asleepMin = 400.0) }
        assertTrue(s.saveImport(WhoopImport(days, emptyList(), 0), at(10, 0.0), cal))
        val again = store()
        assertEquals(300, again.whoop()!!.days.size); assertEquals(at(10, 0.0).t, again.whoopAt!!, 0.0)
        assertEquals(200, again.nights().size); assertEquals((5 until 8).map(::night), again.nights().filter { !it.isImported })
        assertEquals(cal.startOfDay(at(-290, 7.0)), again.firstDay(cal))
        // Taken away again, only the band's are left.
        assertTrue(again.removeImport()); assertNull(store().whoop()); assertEquals((5 until 8).map(::night), store().nights())
    }

    /** The Lab's scoreboard on made-up nights, and an import that tunes the numbers. */
    @Test fun importTunesAndTheLabPicks() {
        val store = store(); store.save(band(at(0, 0.0), at(4, 0.0)))
        val before = com.wateen.shared.health.WhoopTuning.current
        try {
            val insights = Insights(store, { false }, { said += it }, Dispatchers.Unconfined); var need = 0.0; insights.need = { need = it }
            for (d in 0..3) insights.compute(at(d, 20.0))
            val random = Random(5)
            val days = (0 until 40).map { i -> val d = i - 36; val hrv = random.nextInt(45, 75).toDouble()
                WhoopDay(at(d, -1.0), recovery = (hrv - 45) * 3 + 5, hrv = hrv, restingHR = 55.0, strain = 10.0, sleepOnset = at(d, -1.0), wakeOnset = at(d, 7.0), asleepMin = 400.0, sleepNeedMin = 460.0, sleepDebtMin = 0.0, sleepPerformance = 70.0, respiratoryRate = 16.0) }
            store.saveImport(WhoopImport(days, emptyList(), 0), at(4, 0.0), cal)
            insights.compute(at(3, 21.0))
            val tuned = store().tuned
            assertTrue("weights ${tuned.tuning}", tuned.tuning.recoveryPoints > 20); assertTrue("need $need", need in 7.0..8.0); assertEquals(8.0, tuned.needBefore!!, 0.0)
            val stamp = tuned.import; insights.compute(at(3, 21.5)); assertEquals("fitted once", stamp, store().tuned.import)
            val lab = com.wateen.app.lab.Lab(store, com.wateen.app.pages.Kept(java.io.File(java.nio.file.Files.createTempDirectory("x").toFile(), "x.sealed"), com.wateen.shared.health.Experiment.serializer(), { javax.crypto.spec.SecretKeySpec(ByteArray(32), "AES") }, { error(it) })); val boards = lab.run(insights.person(at(3, 21.0)), at(3, 21.0), cal)
            assertTrue(boards.first { it.metric == com.wateen.shared.bakeoff.BakeoffMetric.hrv }.whoopNights >= 3)
            lab.pick(com.wateen.shared.bakeoff.BakeoffMetric.hrv, "hrv.none"); lab.lock(at(3, 22.0)); assertEquals("hrv.none", store().picks.manual[com.wateen.shared.bakeoff.BakeoffMetric.hrv]); assertNotNull(store().picks.locked)
            lab.unlock(); assertNull(store().picks.locked)
            assertEquals(emptyList<String>(), said)
        } finally { com.wateen.shared.health.WhoopTuning.current = before }
    }
}
