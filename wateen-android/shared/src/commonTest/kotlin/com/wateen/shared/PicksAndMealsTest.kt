package com.wateen.shared

import com.wateen.shared.intake.*
import com.wateen.shared.journal.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.*

class PicksAndMealsTest {
    private val cal = Cal(); private val today = cal.startOfDay(Moment(1_797_930_000.0)); private val seven = today + 7 * 3600.0
    private fun ids(a: About) = JournalPicks.of(a).map { it.id }

    @Test fun everyPickIsInTheLibraryAndThereAreNeverTooMany() {
        for (age in listOf(13, 17, 20, 30, 50, 70)) for (woman in listOf(false, true)) for (region in listOf("", "SA", "EG", "GB")) for (month in listOf(1, 7)) for (more in listOf(false, true)) {
            val p = JournalPicks.of(About(age, woman, region, month, more, more, more, more))
            assertTrue(p.size in 5..JournalPicks.MOST); assertEquals(p.size, p.map { it.id }.toSet().size)
            for (i in p) assertTrue(Habit.library.any { it.id == i.id }, i.id)
        }
    }
    @Test fun childrenAreNeverOfferedTobaccoOrAlcohol() { for (r in listOf("SA", "EG", "GB", "US", "")) assertTrue(ids(About(16, region = r)).none { it in setOf("shisha", "alcohol", "smoking", "cigarettes") }) }
    @Test fun aPhoneInRiyadhSetToTheUSIsStillInRiyadh() { assertEquals("SA", JournalPicks.region("Asia/Riyadh", "US")); assertEquals("GB", JournalPicks.region("Europe/London", "GB")) }
    @Test fun picksFollowThePerson() {
        val saudi = ids(About(30, region = "SA", month = 7)); assertTrue("hot-day" in saudi && "shisha" in saudi && "alcohol" !in saudi)
        assertFalse("hot-day" in ids(About(30, region = "SA", month = 1))); assertTrue("alcohol" in ids(About(30, region = "GB")))
        assertTrue("period" in ids(About(30, woman = true, cycle = true))); assertFalse("period" in ids(About(30, cycle = true)))
        assertTrue("exams" in ids(About(19))); assertTrue("joint-pain" in ids(About(65))); assertFalse("caffeine" in ids(About(30, caffeine = false)))
    }
    @Test fun theJournalOpensOnceAfterWaking() {
        fun due(now: Moment = seven, woke: Moment? = seven - 600.0, asked: Moment? = null, days: List<JournalEntry> = emptyList()) = MorningJournal.due(now, woke, asked, days, cal)
        val yesterday = JournalEntry(cal.startOfDay(today, -1), mapOf("nap" to Answer(true)))
        assertTrue(due()); assertTrue(due(asked = seven - 86400.0)); assertFalse(due(asked = seven - 60.0)); assertFalse(due(days = listOf(yesterday)))
        assertTrue(due(days = listOf(yesterday.copy(answers = emptyMap())))); assertFalse(due(now = seven + 10 * 3600.0))
        assertFalse(due(woke = null)); assertTrue(due(woke = null, days = listOf(yesterday.copy(day = cal.startOfDay(today, -3))))); assertFalse(due(now = today + 15 * 3600.0, woke = null, days = listOf(yesterday.copy(day = cal.startOfDay(today, -3)))))
    }
    @Test fun mealsGoByTheirTime() {
        assertEquals(MealTime.BREAKFAST, MealTime.of(8 * 60, false)); assertEquals(MealTime.LATE, MealTime.of(30, false)); assertEquals(MealTime.DINNER, MealTime.of(23 * 60, false)); assertEquals(MealTime.SUHOOR, MealTime.of(4 * 60, true)); assertEquals(MealTime.IFTAR, MealTime.of(18 * 60, true))
        for (f in listOf(false, true)) for (m in MealTime.usual(f)) assertEquals(m, MealTime.of(m.minute, f))
    }
    @Test fun eatAgainKeepsTheLastAmountAndItsCaffeine() {
        fun meal(l: String, k: Double, h: Double) = IntakeEntry(IntakeEntry.MEAL, k, seven - h * 3600, l, 10.0)
        val all = listOf(meal("Kabsa", 600.0, 50.0), meal("kabsa ", 700.0, 20.0), meal("Latte", 150.0, 5.0), IntakeEntry(IntakeEntry.CAFFEINE, 75.0, seven - 5 * 3600.0, "Latte"), meal("Old", 1.0, 800.0), meal("Meal", 5.0, 1.0))
        val a = all.again(seven); assertEquals(listOf(700.0, 150.0), a.map { it.meal.amount }); assertEquals(2, a[0].times); assertEquals(75.0, a[1].caffeine); assertNull(a[0].caffeine)
        assertEquals(700.0, all.week(today, cal)[5].kcal); assertEquals(155.0, all.week(today, cal)[6].kcal)
    }
}
