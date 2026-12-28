package com.wateen.shared

import com.wateen.shared.time.Moment
import kotlinx.datetime.TimeZone

/** Removes accents from letters (é becomes e). */
internal expect fun stripMarks(s: String): String

/** Umm al-Qura day, month and year. */
internal expect fun hijri(m: Moment, zone: TimeZone): Triple<Int, Int, Int>
