package com.wateen.shared

import com.wateen.shared.health.*
import com.wateen.shared.journal.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.*

class JournalTest {
    private val cal = Cal(); private val now = Moment(1_797_930_000.0); private val today = cal.startOfDay(now)
    @Test fun anAIsAnswersFillTheDay() {
        val start = JournalEntry(today, mapOf("sick" to Answer(true)))
        val (day, n) = Journal.apply("Here: {\"caffeine\":{\"yes\":true,\"count\":2.0},\"late-meal\":{\"yes\":true,\"time\":\"23:05\"},\"nap\":{\"yes\":\"maybe\"},\"unknown\":{\"yes\":true},\"shisha\":{\"yes\":false,\"time\":\"99:99\"}}", start, setOf("caffeine", "late-meal", "nap", "shisha"), cal)
        assertEquals(3, n); assertEquals(2, day.answers["caffeine"]!!.count); assertEquals(today + 23 * 3600.0 + 300.0, day.answers["late-meal"]!!.time)
        assertEquals(Answer(false), day.answers["shisha"]); assertTrue(day.answers["sick"]!!.yes); assertNull(day.answers["unknown"])
        assertEquals(0, Journal.apply("no idea", start, setOf("nap"), cal).second)
    }
    @Test fun aStreakMayEndYesterday() {
        fun day(back: Int, on: Boolean = true) = JournalEntry(cal.startOfDay(today, -back), if (on) mapOf("nap" to Answer(true)) else emptyMap(), "x")
        assertEquals(2, Journal.streak(listOf(day(1), day(2), day(4)), now, cal)); assertEquals(3, Journal.streak(listOf(day(0), day(1), day(2)), now, cal)); assertEquals(0, Journal.streak(listOf(day(0, false), day(2)), now, cal))
    }
    @Test fun theLibraryIsWhole() { assertEquals(40, Habit.library.map { it.id }.toSet().size); assertTrue((Habit.defaults + Habit.affecting).all { id -> Habit.library.any { it.id == id } }) }
    @Test fun newCards() {
        fun ids(c: InsightContext) = DailyInsights.stack(c, InsightMemory(), now, cal) { "$it" }.first.map { it.id }
        val calm = InsightContext(baselineReady = true, nightsMeasured = 10)
        assertEquals(listOf("water-5", "protein", "journal"), ids(calm.copy(waterDays = 5, protein = 120.0, proteinGoal = 120.0, journalMissing = true)))
        assertEquals(listOf("article"), ids(calm.copy(article = "A")))
        assertEquals(listOf("age-update", "water-5", "protein", "journal"), ids(calm.copy(ageReady = true, waterDays = 6, protein = 130.0, proteinGoal = 120.0, journalMissing = true, article = "A")))
    }
}
