package com.wateen.shared.health

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlinx.serialization.Serializable

/** Your day runs from falling asleep to falling asleep again, dated by the day you woke. Port of TrackingDay.swift. */
object TrackingDay {
    const val MAX_AWAKE_HOURS = 22.0

    /** [end] is null while the day is still going. */
    @Serializable
    data class Span(val label: Moment, val start: Moment, val end: Moment?) {
        fun until(now: Moment): Moment = if (end == null) now else minOf(end, now)
    }

    fun night(on: Moment, nights: List<SleepNight>, cal: Cal): SleepNight? =
        nights.filter { cal.sameDay(it.outOfBed, on) }.maxByOrNull { it.asleepMinutes }

    fun start(of: Moment, nights: List<SleepNight>, cal: Cal): Moment =
        cal.startOfDay(of).let { night(it, nights, cal)?.fellAsleep ?: it }

    fun current(now: Moment, nights: List<SleepNight>, cal: Cal): Span {
        val ended = nights.filter { it.outOfBed <= now }
        val latest = ended.maxByOrNull { it.outOfBed.t }
        val awake = latest != null && now.since(latest.outOfBed) < MAX_AWAKE_HOURS * 3600
        val label = cal.startOfDay(if (awake) latest.outOfBed else now)
        return Span(label, minOf(now, start(label, ended, cal)), null)
    }

    /** null for days after the current one. */
    fun span(day: Moment, nights: List<SleepNight>, cal: Cal, now: Moment): Span? {
        val today = current(now, nights, cal)
        val label = cal.startOfDay(day)
        if (label == today.label) return today
        if (label > today.label) return null
        val next = cal.startOfDay(label, plusDays = 1)
        val start = start(label, nights, cal)
        val nextStart = if (next == today.label) today.start else start(next, nights, cal)
        return Span(label, start, maxOf(nextStart, start + 3600.0))
    }
}
