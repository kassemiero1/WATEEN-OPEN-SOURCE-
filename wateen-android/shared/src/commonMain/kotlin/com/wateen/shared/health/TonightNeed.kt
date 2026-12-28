package com.wateen.shared.health

import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable

/** Tonight's need for the planner and the alarm. It follows the day until bedtime, then stays until [wake]: what the band sees of a night still going can't move the alarm. */
@Serializable
data class TonightNeed(val need: NightNeed, val wake: Moment) {
    val bed: Moment get() = wake - (need.total * 3600 + 900)

    /** With the baseline set now, which may have been changed since. Null once the night is over. */
    fun at(now: Moment, base: Double): NightNeed? = if (now >= wake) null else need.copy(base = base, total = maxOf(SleepDebt.MIN_NEED_HOURS, need.total - need.base + base))

    companion object {
        /** [slept]: when the last sleep the band has ended. Less than half an hour ago, it may still be going (an early night). */
        fun next(old: TonightNeed?, need: NightNeed?, now: Moment, wake: Moment, slept: Moment? = null): TonightNeed? =
            if (old != null && now < old.wake && (now >= old.bed || (slept != null && now.since(slept) < 1800))) old else need?.let { TonightNeed(it, wake) }
        /** Strain, debt and naps say nothing about tonight when the last sleep the band has is more than this old. */
        const val FRESH = 30 * 3600.0
    }
}
