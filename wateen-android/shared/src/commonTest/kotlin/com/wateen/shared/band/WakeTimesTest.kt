package com.wateen.shared.band

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class WakeTimesTest {
    private val cal = Cal()
    /** A Wednesday. */
    private val day = cal.startOfDay(Moment(1_798_000_000.0)).let { cal.startOfDay(it, 4 - cal.weekday(it)) }
    private fun at(plus: Int, h: Int, m: Int = 0) = cal.at(day, plus, h, m)

    @Test fun ringsOnceAtTheNextTime() {
        val once = WakeTimes(7 * 60, emptySet())
        assertEquals(at(0, 7), once.next(at(0, 6), cal))
        assertEquals(at(1, 7), once.next(at(0, 7), cal), "just rang")
        assertEquals(at(1, 7), once.next(at(0, 23), cal))
    }
    @Test fun ringsOnlyOnThePickedDays() {
        assertEquals(at(4, 7), WakeTimes(7 * 60, setOf(1)).next(at(0, 6), cal))
        assertEquals(at(7, 7), WakeTimes(7 * 60, setOf(4)).next(at(0, 8), cal), "the same day next week")
    }
    @Test fun aDaysOwnTimeWins() {
        val t = WakeTimes(7 * 60, (1..7).toSet(), mapOf(5 to 5 * 60 + 30))
        assertEquals(at(1, 5, 30), t.next(at(0, 8), cal))
        assertEquals(at(2, 7), t.next(at(1, 6), cal))
    }
    @Test fun smartModesOnlyMoveItEarlierInsideTheWindow() {
        val base = at(1, 7); val now = at(1, 4); val bed = at(0, 23)
        fun fire(m: AlarmMode, inBed: Moment? = bed, need: Double = 7.5, nights: Int = 5, green: Boolean = false) = m.fire(base, now, nights, inBed, need, green)
        assertEquals(base, fire(AlarmMode.EXACT))
        assertEquals(at(1, 6, 45), fire(AlarmMode.SLEEP_GOAL))
        assertEquals(at(1, 6, 30), fire(AlarmMode.SLEEP_GOAL, need = 5.0), "never before the window")
        assertEquals(base, fire(AlarmMode.SLEEP_GOAL, need = 9.0), "never later")
        assertEquals(base, fire(AlarmMode.SLEEP_GOAL, nights = 1))
        assertEquals(base, fire(AlarmMode.SLEEP_GOAL, inBed = null))
        assertEquals(base, fire(AlarmMode.GREEN))
        assertEquals(at(1, 6, 45), fire(AlarmMode.GREEN, green = true))
        assertNull(WakeTimes(0, setOf(9)).next(now, cal))
    }
}
