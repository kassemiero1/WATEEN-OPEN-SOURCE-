package com.wateen.app.pages

import com.wateen.shared.health.*
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import javax.crypto.spec.SecretKeySpec

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class ActivitiesTest {
    @get:Rule val folder = TemporaryFolder()
    private fun open() = Activities(folder.root, { SecretKeySpec(ByteArray(32), "AES") }, { fail(it) })
    private val at = Moment(1_797_930_000.0)
    private fun w(start: Moment = at, pace: Double? = 100.0, minutes: Double = 40.0, avg: Double = 120.0, max: Double = 150.0) = DetectedWorkout(start, start + minutes * 60, avg, max, 8.0, pace)
    private val types = listOf(ActivityType("lift", "Weights", "x", "strength", false), ActivityType("walk", "Walk", "x", "cardio", true))

    @Test fun namesAndTypesAreKept() {
        val a = open()
        assertEquals("walk", a.typeId(w()))
        a.confirm(w(), "lift"); a.rename(w(), "Leg day")
        val b = open()
        assertEquals("lift", b.typeId(w())); assertEquals("Leg day", b.nameOf(w())?.name); assertNull(b.nameOf(w(at + 3600.0)))
        assertEquals(1, b.names.all.size)
    }

    @Test fun guesses() {
        assertEquals("run", Activities.guess(w(pace = 160.0))); assertEquals("sprint", Activities.guess(w(pace = 160.0, minutes = 10.0, avg = 110.0)))
        assertEquals("hike", Activities.guess(w(minutes = 80.0))); assertEquals("other", Activities.guess(w(pace = null)))
    }

    @Test fun strengthMinutesNeedAStrengthType() {
        val a = open(); val cal = Cal()
        a.manual.change { listOf(ManualActivity("Gym", at, 50.0, "gym"), ManualActivity("Walk", at, 30.0, "walk"), ManualActivity("Old", at - 9 * 86400.0, 20.0, "lift")) }
        assertEquals(50.0, a.strengthMinutes(listOf(w()), at, types, cal), 0.0)
        a.confirm(w(), "lift")
        assertEquals(90.0, a.strengthMinutes(listOf(w()), at, types, cal), 0.0)
        assertEquals(50.0, a.strengthWeek(at + 3600.0, types), 0.0)
    }

    @Test fun theLogReplacesWhatWasMeasuredAgain() {
        val a = open()
        fun log(start: Moment, strain: Double) = LoggedActivity(start, 30.0, strain, 200.0, 120.0, 150.0)
        a.note(listOf(log(at, 5.0), log(at + 7200.0, 6.0)))
        // Found again five minutes earlier, and the second one no longer counts.
        a.note(listOf(log(at - 300.0, 5.5)), (at - 3600.0).t..(at + 9000.0).t)
        assertEquals(listOf(5.5), a.log.all.map { it.strain })
        assertEquals(1, a.month(at + 86400.0).size); assertEquals(0, a.month(at - 300.0).size); assertEquals(0, a.month(at + 40 * 86400.0).size)
    }

    @Test fun pagesOpenAndClose() {
        val s = Stack()
        s.go("strain"); s.go("nowhere"); s.go("trend/HRV"); s.go("trend/HRV")
        assertEquals(listOf("strain", "trend/HRV"), s.pages)
        s.go("live"); s.go("="); s.go("workout/1")
        assertEquals("workout/1", s.pages.last()); assertEquals(3, s.pages.size)
        repeat(5) { s.go("") }
        assertTrue(s.pages.isEmpty())
    }

    @Test fun caloriesFallBackToTheAverageWithoutHeartRate() {
        val model = BurnModel.of(60.0, 185.0, 30, false, 75.0, 175.0)
        assertEquals(model.kcal(120.0, 40.0), kcalOf(w(), emptyList(), model), 1e-9)
        assertTrue(kcalOf(w(), List(80) { Epoch(at + it * 30.0, 140.0) }, model) > 0)
    }
}
