package com.wateen.shared

import com.wateen.shared.time.Moment
import java.text.Normalizer
import java.time.chrono.HijrahDate
import java.time.temporal.ChronoField
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toJavaLocalDate
import kotlinx.datetime.toLocalDateTime

private val latinMarks = Regex("[\\u0300-\\u036F]")

internal actual fun stripMarks(s: String): String =
    Normalizer.normalize(Normalizer.normalize(s, Normalizer.Form.NFD).replace(latinMarks, ""), Normalizer.Form.NFC)

internal actual fun hijri(m: Moment, zone: TimeZone): Triple<Int, Int, Int> {
    val d = HijrahDate.from(m.instant.toLocalDateTime(zone).date.toJavaLocalDate())
    return Triple(d.get(ChronoField.DAY_OF_MONTH), d.get(ChronoField.MONTH_OF_YEAR), d.get(ChronoField.YEAR))
}
