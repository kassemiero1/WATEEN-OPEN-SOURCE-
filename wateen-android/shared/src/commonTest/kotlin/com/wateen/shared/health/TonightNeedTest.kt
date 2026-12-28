package com.wateen.shared.health

import com.wateen.shared.time.Moment
import kotlin.test.*

class TonightTest {
    private val wake = Moment(1_797_930_000.0)
    private fun need(total: Double) = NightNeed(8.0, 0.2, total - 8.2, 0.0, total)
    @Test fun itFollowsTheDayThenStaysFromBedtimeToWaking() {
        val first = TonightNeed.next(null, need(9.0), wake - 12 * 3600.0, wake)!!
        assertEquals(wake - 9 * 3600.0 - 900.0, first.bed)
        val later = TonightNeed.next(first, need(9.5), wake - 11 * 3600.0, wake)!!; assertEquals(9.5, later.need.total)
        assertEquals(later, TonightNeed.next(later, need(4.0), wake - 3600.0, wake + 86400.0)); assertEquals(later, TonightNeed.next(later, null, wake - 3600.0, wake))
        assertEquals(8.4, TonightNeed.next(later, need(8.4), wake + 1.0, wake + 86400.0)!!.need.total); assertNull(TonightNeed.next(later, null, wake, wake))
    }
    @Test fun anEarlyNightStillGoingDoesNotCountAsANap() {
        val old = TonightNeed(need(9.0), wake); val now = wake - 10 * 3600.0
        assertEquals(old, TonightNeed.next(old, need(6.5), now, wake, now - 300.0)); assertEquals(6.5, TonightNeed.next(old, need(6.5), now, wake, now - 3600.0)!!.need.total)
    }
    @Test fun aChangedBaselineMovesItAndItEndsAtWaking() {
        val t = TonightNeed(need(9.0), wake)
        assertEquals(8.5, t.at(wake - 60.0, 7.5)!!.total, 1e-9); assertEquals(1.0, TonightNeed(need(1.0), wake).at(wake - 60.0, 6.0)!!.total); assertNull(t.at(wake, 8.0))
    }
}
