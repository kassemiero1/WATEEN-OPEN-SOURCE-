package com.wateen.app.design

import android.icu.text.DateFormat
import android.icu.text.RelativeDateTimeFormatter
import android.icu.text.SimpleDateFormat
import android.icu.util.GregorianCalendar
import android.icu.util.ULocale
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import com.wateen.shared.faith.HijriDate
import com.wateen.shared.time.Moment
import com.wateen.shared.time.roundedInt
import java.util.Date

// Fmt.swift: Gregorian dates and Western digits in both languages.

private fun locale(arabic: Boolean) = ULocale(if (arabic) "ar_SA@calendar=gregorian;numbers=latn" else "en_US")
private fun clean(s: String) = s.replace('\u202F', ' ').replace("\u200F", "")

fun timeText(m: Moment, arabic: Boolean): String = locale(arabic).let { clean(DateFormat.getTimeInstance(GregorianCalendar(it), DateFormat.SHORT, it).format(Date((m.t * 1000).toLong()))) }
/** Day first, as the iPhone app shows it. */
fun dateTimeText(m: Moment, arabic: Boolean): String =
    SimpleDateFormat(if (arabic) "d MMMM yyyy" else "d MMM yyyy", locale(arabic)).format(Date((m.t * 1000).toLong())) + (if (arabic) "، " else ", ") + timeText(m, arabic)

@get:Composable @get:ReadOnlyComposable val Moment.clock: String get() = timeText(this, isArabic)
@get:Composable @get:ReadOnlyComposable val Moment.dateAndTime: String get() = dateTimeText(this, isArabic)

/** A clock time without AM or PM, as Tonight's sleep shows it: 11:57, 07:00. */
fun shortTime(m: Moment): String = SimpleDateFormat("hh:mm", locale(false)).format(Date((m.t * 1000).toLong()))
/** An hour under a chart: 12 PM / 12 م. */
fun hour(m: Moment, arabic: Boolean): String = clean(SimpleDateFormat("h a", locale(arabic)).format(Date((m.t * 1000).toLong())))
/** Weekday name, short (SUN) or in full (Sunday). Arabic has no short form that reads well, so it stays whole, as on the iPhone. */
fun weekday(m: Moment, arabic: Boolean, short: Boolean): String = SimpleDateFormat(if (short) "EEE" else "EEEE", locale(arabic)).format(Date((m.t * 1000).toLong()))
/** The day of the month: 22. */
fun dayNumber(m: Moment): String = SimpleDateFormat("d", locale(false)).format(Date((m.t * 1000).toLong()))
/** A day in the pager: Arabic: الاثنين، 21 ديسمبر. */
fun dayTitle(m: Moment, arabic: Boolean): String = weekday(m, arabic, true) + (if (arabic) "، " else ", ") + dayMonth(m, arabic)
fun dayMonth(m: Moment, arabic: Boolean): String = SimpleDateFormat(if (arabic) "d MMMM" else "d MMM", locale(arabic)).format(Date((m.t * 1000).toLong()))
fun monthYear(m: Moment, arabic: Boolean): String = SimpleDateFormat("MMMM yyyy", locale(arabic)).format(Date((m.t * 1000).toLong()))
/** Both calendars. */
fun bothDates(m: Moment, arabic: Boolean, shift: Int = 0, hijri: Boolean = true): String {
    val h = HijriDate.of(m, shift)
    return SimpleDateFormat(if (arabic) "EEEE، d MMMM" else "EEEE, d MMMM", locale(arabic)).format(Date((m.t * 1000).toLong())) + if (hijri) " · ${h.day} ${if (arabic) h.arabicMonth else h.englishMonth} ${h.year}" else ""
}
/** Minutes as 7h 13m / 7 س 13 د, without a zero part. */
fun duration(minutes: Double, arabic: Boolean): String {
    val t = maxOf(0, minutes.roundedInt()); val h = t / 60; val m = t % 60
    if (arabic) return if (h == 0) "$m د" else if (m == 0) "$h س" else "$h س $m د"
    return if (h == 0) "${m}m" else if (m == 0) "${h}h" else "${h}h ${m.toString().padStart(2, '0')}m"
}
fun dayMonthYear(m: Moment, arabic: Boolean): String = SimpleDateFormat(if (arabic) "d MMMM yyyy" else "d MMM yyyy", locale(arabic)).format(Date((m.t * 1000).toLong()))
fun dayMonthShortYear(m: Moment, arabic: Boolean): String = SimpleDateFormat(if (arabic) "d MMMM yy" else "d MMM yy", locale(arabic)).format(Date((m.t * 1000).toLong()))
/** Dec */
fun month(m: Moment, arabic: Boolean): String = SimpleDateFormat(if (arabic) "MMMM" else "MMM", locale(arabic)).format(Date((m.t * 1000).toLong()))
/** Wednesday 23 */
fun weekdayNumber(m: Moment, arabic: Boolean): String = weekday(m, arabic, false) + " " + dayNumber(m)
/** "5 minutes ago", "yesterday". */
fun ago(m: Moment, now: Moment, arabic: Boolean): String {
    val f = RelativeDateTimeFormatter.getInstance(locale(arabic)); val s = maxOf(0.0, now.since(m))
    val (n, unit) = if (s < 60) return clean(f.format(RelativeDateTimeFormatter.Direction.PLAIN, RelativeDateTimeFormatter.AbsoluteUnit.NOW)) else if (s < 3600) s / 60 to RelativeDateTimeFormatter.RelativeUnit.MINUTES
    else if (s < 86400) s / 3600 to RelativeDateTimeFormatter.RelativeUnit.HOURS else if (s < 7 * 86400) s / 86400 to RelativeDateTimeFormatter.RelativeUnit.DAYS else return dayMonth(m, arabic)
    return clean(f.format(kotlin.math.floor(n), RelativeDateTimeFormatter.Direction.LAST, unit))
}
fun dayMonthLong(m: Moment, arabic: Boolean): String = SimpleDateFormat("d MMMM", locale(arabic)).format(Date((m.t * 1000).toLong()))
