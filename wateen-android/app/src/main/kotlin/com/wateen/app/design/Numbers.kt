package com.wateen.app.design

import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import com.wateen.shared.time.rounded
import com.wateen.shared.time.roundedInt
import java.util.Locale

// Fmt.swift: how numbers are written. Western digits here; W() turns them when Arabic digits are chosen.

/** 7:05 */
fun clock(minutes: Double): String = maxOf(0, minutes.roundedInt()).let { "${it / 60}:${"%02d".format(Locale.ROOT, it % 60)}" }
/** 1:07:05 */
fun clockSeconds(seconds: Double): String = maxOf(0, seconds.roundedInt()).let { "%d:%02d:%02d".format(Locale.ROOT, it / 3600, it / 60 % 60, it % 60) }
fun percent(v: Double): String = "${v.roundedInt()}%"
/** 12,345 */
fun grouped(v: Double): String = "%,d".format(Locale.ROOT, v.rounded().toLong())
fun decimal(v: Double, digits: Int = 1): String = "%.${digits}f".format(Locale.ROOT, v)
/** +1.2, −0.4, 0.0 */
fun signed(v: Double, digits: Int = 1): String {
    val s = decimal(kotlin.math.abs(v), digits)
    return if (s.all { it == '0' || it == '.' }) s else (if (v < 0) "−" else "+") + s
}
@Composable @ReadOnlyComposable fun bpm(v: Double): String = tr("%lld bpm", v.roundedInt())
@Composable @ReadOnlyComposable fun minutesText(v: Double): String = tr("%lld min", v.roundedInt())
@Composable @ReadOnlyComposable fun lasting(minutes: Double): String = duration(minutes, isArabic)
/** Litres with up to 2 decimals: 2.45, 2.5, 3. */
fun litres(ml: Double) = decimal(ml / 1000, 2).trimEnd('0').trimEnd('.')
/** 750 ml, 2.5 L */
fun water(ml: Double, w: Words): String = if (ml < 1000) w.tr("%lld ml", ml.roundedInt()) else w.tr("%@ L", litres(ml))
@Composable @ReadOnlyComposable fun water(ml: Double): String = water(ml, LocalWords.current)
