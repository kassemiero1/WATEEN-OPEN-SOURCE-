package com.wateen.shared.band

import com.wateen.shared.time.Moment
import kotlin.test.*

class NoticesTest {
    @Test fun aWorkoutWhoseEdgesMoveIsToldOnce() {
        var last = 0.0; var sent = 0
        for ((s, e) in listOf(1000.0 to 1600.0, 990.0 to 1700.0, 1010.0 to 1900.0)) NotifyOnce.stretch(s, e, last).let { (send, end) -> if (send) sent++; last = end }
        assertEquals(1, sent)
        assertTrue(NotifyOnce.stretch(5000.0, 5600.0, last).first)
    }
    @Test fun oncePerDay() {
        val day = 1_796_000_000.0
        assertTrue(NotifyOnce.daily(day, 0.0)); assertFalse(NotifyOnce.daily(day, day)); assertFalse(NotifyOnce.daily(day, day + 41_000)); assertTrue(NotifyOnce.daily(day + 86_400, day + 41_000))
    }

    private fun OffWrist.run(from: Int, to: Int, step: Int = 10, bpm: Int? = null) = (from..to step step).count { beat(bpm, false, Moment(it.toDouble())) }
    @Test fun offTheWristIsToldOnceAfterTenMinutes() {
        val o = OffWrist()
        assertEquals(0, o.run(0, 590)); assertEquals(1, o.run(600, 3000))
        // Back on, then off again.
        assertEquals(0, o.run(3010, 3020, bpm = 62)); assertEquals(1, o.run(3030, 3700))
    }
    @Test fun silenceProvesNothing() {
        val o = OffWrist()
        assertEquals(0, o.run(0, 500)); assertEquals(0, o.run(900, 1490)); assertEquals(1, o.run(1500, 1510))
    }
    @Test fun chargingStartsOver() {
        val o = OffWrist(); o.run(0, 590)
        assertFalse(o.beat(null, true, Moment(595.0))); assertEquals(0, o.run(600, 1190)); assertEquals(1, o.run(1200, 1200))
    }
}
