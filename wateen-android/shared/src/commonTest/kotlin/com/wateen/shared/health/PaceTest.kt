package com.wateen.shared.health

import com.wateen.shared.age.HealthspanDay
import com.wateen.shared.age.HealthspanProfile
import com.wateen.shared.age.Sex
import com.wateen.shared.age.WateenAge
import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.datetime.TimeZone

/** When Pace of Aging opens (HealthspanTests.testNeedsEnoughDays). */
class PaceTest {
    private val cal = Cal(TimeZone.of("Asia/Riyadh"))
    private val now = Moment(1_796_000_000.0)
    private val p = HealthspanProfile(30, Sex.MALE, 178.0, 75.0)
    private fun days(back: IntRange, rhr: Double = 55.0, sleep: Double = 7.5) = back.map { HealthspanDay(cal.addingDays(now, -it), sleep, restingHR = rhr, steps = 9000.0, zoneLowMin = 30.0, zoneHighMin = 5.0, strengthMin = 6.0) }
    private fun age(d: List<HealthspanDay>) = WateenAge.compute(d, p, now, cal = cal).first

    @Test fun opensWithTheAge() {
        assertNull(age(days(0..9)))
        assertEquals(1.0, age(days(0..20))!!.pace!!, 1e-9)
        assertTrue(age(days(0..19, 75.0, 5.0) + days(20..44))!!.pace!! > 1.1)
        // The band left off lately: an age, but no pace.
        val off = age(days(15..89)); assertNotNull(off); assertNull(off.pace)
    }
}
