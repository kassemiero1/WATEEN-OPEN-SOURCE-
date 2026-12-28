package com.wateen.shared.time

import kotlin.jvm.JvmInline
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.truncate
import kotlin.time.Clock
import kotlin.time.Instant
import kotlinx.datetime.DateTimeUnit
import kotlinx.datetime.LocalDate
import kotlinx.datetime.LocalDateTime
import kotlinx.datetime.TimeZone
import kotlinx.datetime.TimeZoneContext
import kotlinx.datetime.TransitionHandler
import kotlinx.datetime.ExperimentalTransitionHandlerApi
import kotlinx.datetime.atStartOfDayIn
import kotlinx.datetime.atTime
import kotlinx.datetime.daysUntil
import kotlinx.datetime.isoDayNumber
import kotlinx.datetime.plus
import kotlinx.datetime.toInstant
import kotlinx.datetime.toLocalDateTime
import kotlinx.serialization.Serializable

/** Seconds since 1970 as a Double, like Swift's Date, so both apps do the same arithmetic. */
@Serializable
@JvmInline
value class Moment(val t: Double) : Comparable<Moment> {
    /** Seconds from [o] to this (Swift's timeIntervalSince). */
    fun since(o: Moment): Double = t - o.t
    operator fun plus(seconds: Double) = Moment(t + seconds)
    operator fun minus(seconds: Double) = Moment(t - seconds)
    override fun compareTo(other: Moment): Int = t.compareTo(other.t)
    internal val instant: Instant
        get() { val s = floor(t); return Instant.fromEpochSeconds(s.toLong(), ((t - s) * 1e9).toLong()) }

    companion object {
        fun now(): Moment = Clock.System.now().let { Moment(it.epochSeconds + it.nanosecondsOfSecond / 1e9) }
    }
}

/** Swift's .rounded(): halves go away from zero. */
fun Double.rounded(): Double {
    val whole = truncate(this)
    return if (abs(this - whole) >= 0.5) whole + (if (this < 0) -1 else 1) else whole
}
fun Double.roundedInt(): Int = rounded().toInt()

/** Calendar maths in one time zone (Swift's Calendar). */
@OptIn(ExperimentalTransitionHandlerApi::class)
class Cal(val zone: TimeZone = TimeZoneContext.System.currentTimeZone()) {
    private fun date(m: Moment): LocalDate = m.instant.toLocalDateTime(zone).date
    fun startOfDay(m: Moment): Moment = start(date(m))
    fun sameDay(a: Moment, b: Moment): Boolean = date(a) == date(b)
    /** Start of the day [n] days after the day of [m]. */
    fun startOfDay(m: Moment, plusDays: Int): Moment = start(date(m).plus(plusDays, DateTimeUnit.DAY))
    /** The same clock time, [n] days later. */
    fun addingDays(m: Moment, n: Int): Moment {
        val local = m.instant.toLocalDateTime(zone)
        return moment(local.date.plus(n, DateTimeUnit.DAY).atTime(local.time))
    }
    fun daysBetween(a: Moment, b: Moment): Int = date(a).daysUntil(date(b))
    /** 1 is January. */
    fun month(m: Moment): Int = date(m).toString().substring(5, 7).toInt()
    fun minuteOfDay(m: Moment): Int = m.instant.toLocalDateTime(zone).let { it.hour * 60 + it.minute }
    /** 1 = Sunday ... 7 = Saturday. */
    fun weekday(m: Moment): Int = date(m).dayOfWeek.isoDayNumber % 7 + 1
    /** A clock time, [plusDays] days after the day of [m]. A time the clocks skip becomes the moment they jump, as in Swift. */
    fun at(m: Moment, plusDays: Int, hour: Int, minute: Int): Moment = moment(date(m).plus(plusDays, DateTimeUnit.DAY).atTime(hour, minute))
    internal fun moment(local: LocalDateTime): Moment =
        local.toInstant(zone, TransitionHandler.FIND_EARLIEST_VALID_TIME).let { Moment(it.epochSeconds + it.nanosecondsOfSecond / 1e9) }
    private fun start(d: LocalDate) = Moment(d.atStartOfDayIn(zone).epochSeconds.toDouble())
}
