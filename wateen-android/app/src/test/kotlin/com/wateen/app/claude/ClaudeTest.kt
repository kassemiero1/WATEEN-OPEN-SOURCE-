package com.wateen.app.claude

import com.wateen.app.ai.AIStore
import com.wateen.app.pages.ManualActivity
import com.wateen.app.settings.Choices
import com.wateen.app.settings.Profile
import com.wateen.shared.health.*
import com.wateen.shared.intake.IntakeEntry
import com.wateen.shared.journal.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import java.nio.file.Files
import javax.crypto.spec.SecretKeySpec
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class ClaudeTest {
    private val cal = Cal(); private val now = cal.startOfDay(Moment(1_798_000_000.0)) + 15 * 3600.0; private val day = cal.startOfDay(now)
    private fun export() = ClaudeExport(
        listOf(SleepNight(day + 1800.0, day + 7 * 3600.0, emptyList(), 372.0, 0.95, 5.0, 1, mapOf(SleepStage.DEEP to 80.0, SleepStage.REM to 90.4, SleepStage.LIGHT to 201.6, SleepStage.AWAKE to 18.0), 52.4, 55.0, null)),
        listOf(DaySummary(day, 8.44, 61, null, 5200, 2100.0)), null, listOf(TrendPoint(day, 14.6)),
        listOf(ManualActivity("Walk", day + 9 * 3600.0, 32.0, strain = 4.21, avgHR = 104.0, distanceKm = 2.5)), listOf(JournalEntry(day, mapOf("late-meal" to Answer(true, day + 22 * 3600.0), "caffeine" to Answer(true, count = 2)), " Felt fine ")), Habit.library,
        listOf(IntakeEntry("meal", 640.0, day + 13 * 3600.0, "Kabsa", 35.0, 80.0, 20.0), IntakeEntry("caffeine", 95.0, day + 8 * 3600.0, "Coffee"), IntakeEntry("water", 500.0, day + 10 * 3600.0, "Water")),
        Profile("Sara", "woman"), 7.5, "1.0", false)
    private val choices = Choices(RuntimeEnvironment.getApplication().getSharedPreferences("c", 0))
    private val ai = AIStore(Files.createTempDirectory("ai").toFile(), choices, { error(it) }) { SecretKeySpec(ByteArray(32), "AES") }

    @Test fun theSummaryReadsLikeTheIPhones() {
        val t = export().text(7, now)
        assertTrue(t, "slept 6h 12m (00:30-07:00, efficiency 95%, deep 80 min, REM 90 min, light 202 min, awake 18 min), HRV 52 ms, lowest HR 55 bpm, 14.6 breaths/min; recovery 61%; strain 8.4/21; 5200 steps; burned 2100 kcal; ate 640 kcal (35 g protein, 80 g carbs, 20 g fat); water 500 ml; caffeine 95 mg, last at 08:00." in t)
        assertTrue(t, "  Meals: 13:00 Kabsa 640 kcal, 35 g protein\n  Workouts: 09:00 Walk 32 min, strain 4.2, avg HR 104, 2.50 km\n  Journal: Caffeine: yes (2); Late meal: yes at 22:00\n  Notes: Felt fine" in t)
        assertTrue("7.5 h sleep a night" in t); assertEquals(7, export().payload(7, now).days.size)
    }

    @Test fun syncsToYourOwnServerOnly() = runBlocking {
        val sent = mutableListOf<List<Any?>>(); var code = 200
        val c = Connector(ai, choices, ::export) { m, u, k, b -> sent += listOf(m, u, k, b?.decodeToString()); code }
        assertThrows(Connector.Failed::class.java) { runBlocking { c.sync(now) } }
        for (bad in listOf("http://a.dev", "https://", "  ")) { c.server = bad; assertNull(bad, c.address) }
        c.server = " wateen.me.workers.dev/ "; assertEquals("https://wateen.me.workers.dev", c.address)
        c.sync(now); val key = c.key()
        assertEquals(listOf("PUT", "https://wateen.me.workers.dev/sync", key), sent[0].take(3)); assertEquals(43, key.length); assertEquals(now, c.lastSync)
        val body = Json.parseToJsonElement(sent[0][3] as String).jsonObject
        assertEquals(90, body["days"]!!.jsonArray.size); assertEquals(1, body["format"]!!.jsonPrimitive.int); assertFalse("null" in (sent[0][3] as String))
        code = 401; val e = assertThrows(Connector.Failed::class.java) { runBlocking { c.sync(now) } }; assertTrue(e.note.key.startsWith("The server didn't accept"))
        val new = c.newKey(); assertNotEquals(key, new); assertEquals(new, c.key()); assertNull(c.lastSync)
        code = 200; c.delete(); assertEquals("DELETE", sent.last()[0]); assertEquals("https://wateen.me.workers.dev/mcp/$new", c.link(new))
    }
}
