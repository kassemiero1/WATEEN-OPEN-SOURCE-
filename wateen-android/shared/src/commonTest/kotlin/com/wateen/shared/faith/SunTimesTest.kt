package com.wateen.shared.faith

import com.wateen.shared.time.Cal
import com.wateen.shared.time.Moment
import kotlin.math.abs
import kotlin.test.*
import kotlinx.datetime.LocalDate
import kotlinx.datetime.TimeZone

/** The iPhone's own checks (CoreTests.swift). */
class SunTimesTest {
    private fun close(m: Moment?, hour: Int, minute: Int, zone: String) {
        val got = Cal(TimeZone.of(zone)).minuteOfDay(assertNotNull(m))
        assertTrue(abs(got - hour * 60 - minute) <= 2, "$got")
    }
    @Test fun london() = SunTimes(Coordinates(51.5072, -0.1276), LocalDate(2024, 6, 21)).run {
        close(sunrise, 4, 43, "Europe/London"); close(sunset, 21, 21, "Europe/London"); close(solarNoon, 13, 2, "Europe/London")
    }
    @Test fun raleigh() = SunTimes(Coordinates(35.7750, -78.6336), LocalDate(2015, 7, 12)).run {
        close(sunrise, 6, 8, "America/New_York"); close(sunset, 20, 32, "America/New_York")
    }
    @Test fun inOrder() {
        val s = SunTimes(SunTimes.RIYADH, LocalDate(2026, 11, 27))
        val all = listOf(s.firstLight, s.sunrise, s.solarNoon, s.sunset, s.lastLight).map { assertNotNull(it).t }
        assertEquals(all.sorted(), all)
    }
    @Test fun polarNight() = SunTimes(Coordinates(78.22, 15.65), LocalDate(2026, 12, 21)).run { assertNull(sunrise); assertNull(sunset) }
}
