package com.wateen.shared.faith

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.*
import kotlinx.datetime.LocalDate
import kotlinx.datetime.toLocalDateTime

// Port of SunTimes.swift and SolarMath.swift: about a minute off at most between 1950 and 2050, worked out on the phone.

data class Coordinates(val latitude: Double, val longitude: Double)

/** Null when the sun never gets there, near the poles. */
class SunTimes(val at: Coordinates, date: LocalDate) {
    private val midnight = date.toEpochDays().toLong() * 86_400.0
    private val jd = julian(date) - at.longitude / 360
    val firstLight = solve(6.0, 5.5, true)
    val sunrise = solve(HORIZON, 6.0, true)
    val solarNoon: Moment = local(noon(noon(12.0)))
    val sunset = solve(HORIZON, 18.0, false)
    val lastLight = solve(6.0, 18.5, false)

    /** Local mean hours as a moment. */
    private fun local(hours: Double) = Moment(midnight + (hours - at.longitude / 15) * 3600)
    private fun solve(below: Double, guess: Double, morning: Boolean): Moment? {
        var h: Double? = guess
        repeat(2) { h = time(below, h ?: guess, morning) }
        return h?.let(::local)
    }
    private fun noon(guess: Double) = turn(12 - sun(jd + guess / 24).second, 24.0)
    private fun time(below: Double, guess: Double, morning: Boolean): Double? {
        val lat = rad(at.latitude); val decl = rad(sun(jd + guess / 24).first)
        val x = (-sin(rad(below)) - sin(decl) * sin(lat)) / (cos(decl) * cos(lat))
        if (x !in -1.0..1.0) return null
        val t = deg(acos(x)) / 15
        return noon(guess).let { if (morning) it - t else it + t }
    }

    companion object {
        val RIYADH = Coordinates(24.7136, 46.6753)
        private const val HORIZON = 0.833
        fun of(m: Moment, at: Coordinates, cal: Cal = Cal()) = SunTimes(at, m.instant.toLocalDateTime(cal.zone).date)

        private fun rad(d: Double) = d * PI / 180
        private fun deg(r: Double) = r * 180 / PI
        private fun turn(v: Double, whole: Double) = v - whole * floor(v / whole)
        private fun julian(d: LocalDate): Double {
            var y = d.year.toDouble(); var m = d.toString().substring(5, 7).toDouble()
            if (m <= 2) { y -= 1; m += 12 }
            val a = floor(y / 100); val b = 2 - a + floor(a / 4)
            return floor(365.25 * (y + 4716)) + floor(30.6001 * (m + 1)) + d.day + b - 1524.5
        }
        /** Declination in degrees, and the equation of time in hours. */
        private fun sun(jd: Double): Pair<Double, Double> {
            val d = jd - 2451545.0
            val g = turn(357.529 + 0.98560028 * d, 360.0); val q = turn(280.459 + 0.98564736 * d, 360.0)
            val l = turn(q + 1.915 * sin(rad(g)) + 0.020 * sin(rad(2 * g)), 360.0)
            val e = 23.439 - 0.00000036 * d
            val ra = turn(deg(atan2(cos(rad(e)) * sin(rad(l)), cos(rad(l)))) / 15, 24.0)
            return deg(asin(sin(rad(e)) * sin(rad(l)))) to q / 15 - ra
        }
    }
}
