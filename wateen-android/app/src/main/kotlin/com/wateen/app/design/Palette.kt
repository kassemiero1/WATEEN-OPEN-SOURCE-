package com.wateen.app.design

import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

// Colours of ColorTokens.swift, one for one.

val LocalDark = staticCompositionLocalOf { true }

/** A colour with a light and a dark value. */
class Tone(val light: Color, val dark: Color) {
    constructor(light: Long, dark: Long, lightAlpha: Float = 1f, darkAlpha: Float = 1f) : this(hex(light).copy(alpha = lightAlpha), hex(dark).copy(alpha = darkAlpha))
    val now: Color @Composable @ReadOnlyComposable get() = if (LocalDark.current) dark else light
    fun alpha(a: Float) = Tone(light.copy(alpha = a), dark.copy(alpha = a))
}

/** The same colour in light and dark. */
fun always(rgb: Long, alpha: Float = 1f) = Tone(rgb, rgb, alpha, alpha)

fun hex(rgb: Long) = Color(0xFF000000 or rgb)

object Palette {
    val background = Tone(0xF4F5F6, 0x16191C)
    val raised = Tone(0xECEEF0, 0x1C1F22)
    val separator = Tone(0x121315, 0xFFFFFF, 0.08f, 0.07f)
    val track = Tone(0x121315, 0xFFFFFF, 0.08f, 0.10f)
    /** Cards: a 9.5% white layer over the page in dark, white in light. */
    val card = Tone(0xFFFFFF, 0xFFFFFF, 1f, 0.095f)
    val pageTop = Tone(0xEEF0F2, 0x2B3237)
    val pageBottom = Tone(0xF9FAFB, 0x0E1214)

    val text = Tone(0x121315, 0xFFFFFF)
    val text2 = Tone(0x5B6168, 0xA4A9AE)
    val text3 = Tone(0x8B9197, 0x6C7278)
    val body = Tone(0x34393E, 0xD2D4D5)
    val ink = text
    val onInk = Tone(0xFFFFFF, 0x0B0C0D)
    val brand = Tone(0x0077CC, 0x2E9BFF)

    val sleep = Tone(0x4F7A9A, 0x83A0B8)
    val hrv = Tone(0x6A5BD6, 0xA99CFF)
    val heartRate = Tone(0xC46A00, 0xFF8A00)
    val activity = Tone(0x0077CC, 0x0093E7)
    val nutrition = Tone(0x9A7A00, 0xFFD84A)
    val ai = Tone(0x7A3FC0, 0xC04BE0)
    val water = Tone(0x0A7AAF, 0x5EC8F2)
    val caution = Tone(0xC9A800, 0xFFDE00)
    val alert = Tone(0xE0001F, 0xFF3346)
    val mint = Tone(0x0FA86A, 0x5FE3A1)
    val streak = Tone(0xE07000, 0xFF8A00)

    val recoveryHigh = Tone(0x11A904, 0x16EC06)
    val recoveryMid = Tone(0xC9A800, 0xFFDE00)
    val recoveryLow = Tone(0xE0001F, 0xFF0026)
    fun recovery(score: Int) = if (score >= 67) recoveryHigh else if (score >= 34) recoveryMid else recoveryLow
}
