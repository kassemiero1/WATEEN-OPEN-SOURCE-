package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.datetime.TimeZone

class AchievementsTest {
    private val cal = Cal(TimeZone.of("Asia/Riyadh"))
    private val now = Moment(1_797_930_000.0)
    private fun day(back: Int) = cal.startOfDay(now, -back)
    /** In bed at 23:00, up at 7:00, asleep nearly all of it. */
    private fun night(back: Int, asleep: Double = 470.0) = SleepNight(day(back) - 3600.0, day(back) + 7 * 3600.0, emptyList(), asleep, asleep / 480, 5.0, 0, emptyMap(), 60.0, 55.0, null)
    private fun of(nights: List<SleepNight> = emptyList(), days: List<DaySummary> = emptyList(), acts: List<LoggedType> = emptyList()) = Achievements.of(nights, days, 8.0, acts, emptyList(), 0, null, now, cal)
    private fun Achievements.get(id: String) = badges.first { it.id == id }

    @Test fun milestones() {
        val b = Badge("x", "", "", Badge.Category.SLEEP, Badge.Outline.HEXAGON, count = 27)
        assertEquals(listOf(5, 10, 25), b.stepsReached); assertEquals(25, b.reached); assertEquals(50, b.next); assertEquals(3, b.times)
        assertEquals(0, b.copy(count = 4).reached); assertTrue(b.copy(count = 4).active && !b.copy(count = 4).earned)
        assertEquals(3000, b.copy(count = 2400).next); assertEquals(1000, b.copy(count = 2400).reached)
    }
    @Test fun levels() {
        assertEquals(1, BandLevel.at(0).number); assertEquals(2, BandLevel.at(4).number); assertEquals("Bronze", BandLevel.at(30).tier); assertEquals(BandLevel(30), BandLevel.at(5000)); assertNull(BandLevel(30).nextNeeded)
    }
    @Test fun streaks() {
        assertEquals(5, StreakMilestones.next(0)); assertEquals(500, StreakMilestones.next(400)); assertNull(StreakMilestones.due(4, 0)); assertEquals(10, StreakMilestones.due(24, 5)); assertNull(StreakMilestones.due(24, 10))
        // Worn 12 to 6 days ago and the last 3 days.
        val a = of((12 downTo 6).map { night(it) } + (2 downTo 0).map { night(it) })
        assertEquals(3, a.streak); assertEquals(7, a.best); assertEquals(10, a.nights); assertEquals(day(12) - 3600.0, a.firstNight)
    }
    @Test fun sleepAndRecovery() {
        val nights = (13 downTo 0).map { night(it) }
        val a = of(nights, (13 downTo 0).map { DaySummary(day(it), 16.0, if (it == 6) 40 else 95, steps = 10_000) })
        assertTrue(a.get("sleep-specialist").count >= 13); assertEquals(13, a.get("green-monster").count); assertEquals(1, a.get("green-week").count)
        assertEquals(day(7), a.get("green-week").dates.single()); assertEquals(14, a.get("steady-stepper").count); assertEquals(14, a.get("strain-seeker").count); assertEquals(0, a.get("all-out-day").count)
        assertTrue(a.get("human-metronome").count >= 1)
        // Imported nights and days earn nothing.
        assertEquals(0, of(nights.map { it.copy(source = "whoop") }, listOf(DaySummary(day(0), 20.5, 99, source = "whoop"))).total)
    }
    @Test fun activities() {
        fun t(id: String, back: Int) = LoggedType(id, id, "s", day(back) + 3600.0)
        val a = of(acts = (9 downTo 1).map { t("padel", it) } + t("run", 3) + t("nap", 2))
        assertEquals(9, a.get("activity-padel").count); assertEquals(5, a.get("activity-padel").reached); assertEquals(2, a.get("jack-of-all-trades").count); assertTrue(a.badges.none { it.id == "activity-nap" })
        assertEquals("activity-padel", a.badges.first { it.category == Badge.Category.ACTIVITIES }.id)
    }
    /** The first look replays nothing; later only what is new is shown, three at most, and the rest is remembered. */
    @Test fun news() {
        fun with(n: Int) = of(days = (n downTo 1).map { DaySummary(day(it), 15.5, 80, steps = 12_000) })
        val (none, first) = with(12).news(null)
        assertTrue(none.isEmpty()); assertEquals(10, first["steady-stepper"])
        assertTrue(with(12).news(first).first.isEmpty())
        val (new, seen) = with(26).news(first)
        assertEquals(3, new.size); assertEquals(first.getValue(new[0].id), seen.getValue(new[0].id))
        val after = new.fold(seen) { s, b -> Achievements.mark(s, listOf(b)) }
        assertTrue(with(26).news(after).first.isEmpty())
    }
    @Test fun longestRun() {
        assertEquals(3, Bests.longest(listOf(day(9), day(5), day(4), day(3), day(3), day(1)), cal)); assertEquals(0, Bests.longest(emptyList(), cal))
    }
}
