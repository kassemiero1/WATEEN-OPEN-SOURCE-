package com.wateen.shared.band

import com.wateen.shared.time.Moment

/**
 * When a notification about something the band measured may go out again (NotifyOnce.swift). Measurements keep moving
 * by seconds as data arrives, so an exact time can't be the key. Seconds since 1970; 0 means none yet.
 */
object NotifyOnce {
    /** One per nap or workout: new only if it starts after the last one ended. Gives the end to remember. */
    fun stretch(start: Double, end: Double, lastEnd: Double): Pair<Boolean, Double> = if (start > lastEnd) true to end else false to maxOf(lastEnd, end)
    /** One per day. */
    fun daily(day: Double, last: Double): Boolean = day > last
}

/**
 * Knows that the band is off the wrist only from proof: heart rate messages without a pulse for 10 minutes, none more
 * than 2 minutes after the one before (OffWristReminder.swift). Silence says nothing.
 */
class OffWrist {
    private var since: Moment? = null
    private var last: Moment? = null
    private var told = false

    /** True once, when it's time to say so. */
    fun beat(bpm: Int?, charging: Boolean, now: Moment): Boolean {
        if (charging) { startOver(); return false }
        val before = last
        last = now
        if (bpm != null && bpm in 25..230) { since = null; told = false; return false }
        if (before != null && now.since(before) > MAX_GAP) since = null
        val from = since ?: now
        since = from
        if (told || now.since(from) < DELAY) return false
        told = true
        return true
    }
    /** The same time off the wrist still isn't announced twice. */
    fun startOver() { since = null; last = null }

    companion object { const val DELAY = 600.0; const val MAX_GAP = 120.0 }
}
