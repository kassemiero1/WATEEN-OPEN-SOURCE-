package com.wateen.shared

import com.wateen.shared.strength.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.*

class StrengthTest {
    private val cal = Cal(); private val now = Moment(1_797_930_000.0)
    private fun s(back: Int, vararg sets: Pair<Double?, Int?>, name: String = "Bench press", done: Boolean = true) = Session("W", now - back * 86400.0, listOf(Exercise(name, sets.map { LiftSet(it.first, it.second, done) })))
    @Test fun volumeCountsFinishedSetsOnly() {
        val w = Session("W", now, listOf(Exercise("Dips", listOf(LiftSet(50.0, 10, true), LiftSet(60.0, 8), LiftSet(null, 12, true)))))
        assertEquals(500.0, w.volume); assertEquals(2, w.finished()!!.exercises[0].sets.size); assertNull(s(0, 50.0 to 5, done = false).finished())
    }
    @Test fun aHeavierSetOrMoreRepsIsARecord() {
        val old = listOf(s(9, 80.0 to 5, 70.0 to 12))
        assertEquals(80.0, Strength.records(old)["Bench press"]!!.kg)
        assertEquals(listOf(6), Strength.broken(old, s(0, 80.0 to 6)).map { it.reps }); assertEquals(0, Strength.broken(old, s(0, 80.0 to 5)).size); assertEquals(1, Strength.broken(old, s(0, 20.0 to 5, name = "Lunge")).size)
        assertEquals(15, Strength.bestReps(listOf(s(3, null to 12, null to 15, name = "Pull-up"), s(1, 10.0 to 20, name = "Pull-up")), "Pull-up")!!.reps)
    }
    @Test fun lastTimesWeightsAreFilledIn() {
        val t = Template("T", listOf(Exercise.plain("Bench press", 8), Exercise.plain("Plank", null)))
        val n = Strength.begin(t, "T", now, listOf(s(4, 70.0 to 8), s(2, 80.0 to 6, 82.5 to 4)))
        assertEquals(listOf(80.0, 82.5, 82.5), n.exercises[0].sets.map { it.kg }); assertEquals(listOf<Int?>(8, 8, 8), n.exercises[0].sets.map { it.reps }); assertTrue(n.doneSets.isEmpty()); assertNull(n.exercises[1].sets[0].kg)
    }
    @Test fun weeksStartOnSunday() {
        val w = Strength.weekly(listOf(s(0, 100.0 to 10), s(7, 50.0 to 10)), now, cal)
        assertEquals(8, w.size); assertEquals(1000.0, w[7].second); assertEquals(500.0, w[6].second); assertTrue(w.all { cal.weekday(it.first) == 1 })
    }
    @Test fun anAIsWorkoutIsRead() {
        val t = Strength.parse("Sure! {\"name\":\"يوم الصدر\",\"exercises\":[{\"name\":\"Dips\",\"sets\":9,\"reps\":50.0},{\"name\":\"\"},{\"name\":\"Plank\"}]}")!!
        assertEquals("يوم الصدر", t.name); assertEquals(listOf(6, 3), t.exercises.map { it.sets.size }); assertEquals(30, t.exercises[0].sets[0].reps); assertNull(t.exercises[1].sets[0].reps); assertNull(Strength.parse("no"))
    }
    @Test fun plansUseTheLibrary() = assertTrue(Strength.workouts.all { w -> w.exercises.all { it.name in Strength.all } })
}
