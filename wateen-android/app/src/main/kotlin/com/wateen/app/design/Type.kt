package com.wateen.app.design

import android.content.res.AssetManager
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextMotion
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt

// Typography.swift: Figtree for text, Barlow for numbers, El Messiri for the logo.
// Arabic uses the phone's Arabic font, as the iPhone app does.

class Fonts(private val assets: AssetManager) {
    private fun face(name: String, weight: FontWeight) = Font("fonts/$name.ttf", assets, weight)

    val text = FontFamily(face("Figtree-Regular", FontWeight.Normal), face("Figtree-Medium", FontWeight.Medium), face("Figtree-SemiBold", FontWeight.SemiBold),
        face("Figtree-Bold", FontWeight.Bold), face("Figtree-ExtraBold", FontWeight.ExtraBold))
    val number = FontFamily(face("Barlow-Regular", FontWeight.Normal), face("Barlow-Medium", FontWeight.Medium), face("Barlow-SemiBold", FontWeight.SemiBold), face("Barlow-Bold", FontWeight.Bold))
    val logo = FontFamily(face("ElMessiri-Bold", FontWeight.Bold))
}
val LocalFonts = staticCompositionLocalOf<Fonts> { error("Wrap the page in WateenTheme") }

enum class Face { TEXT, NUMBER, LOGO }

/** Text at an exact size: like the iPhone's fixedSize fonts it ignores the phone's font scale. [asTyped] keeps its own digits. [shrinkTo] matches minimumScaleFactor. */
@Composable
fun W(
    text: String, size: Double, weight: FontWeight = FontWeight.Normal, color: Tone = Palette.text, modifier: Modifier = Modifier, face: Face = Face.TEXT,
    tracking: Double = 0.0, lines: Int = Int.MAX_VALUE, align: TextAlign = TextAlign.Unspecified, lineSpacing: Double = 0.0, shrinkTo: Double = 1.0, tint: Color? = null, asTyped: Boolean = false, shadow: Shadow? = null,
) {
    val fonts = LocalFonts.current
    val shown = if (LocalWords.current.arabicDigits && !asTyped) arabicIndic(text) else text
    val tall = isArabic && face != Face.LOGO
    val scale = LocalDensity.current.fontScale
    fun pt(v: Double): TextUnit = (v / scale).sp

    val style = TextStyle(
        color = tint ?: color.now, fontSize = pt(size), fontWeight = weight, letterSpacing = if (tracking == 0.0) 0.em else pt(tracking), textAlign = align,
        fontFamily = when { face == Face.LOGO -> fonts.logo; isArabic -> FontFamily.Default; face == Face.NUMBER -> fonts.number; else -> fonts.text },
        // Exact letter widths: Android otherwise rounds each to whole pixels.
        textMotion = TextMotion.Animated, shadow = shadow,
        // Inside a ring or chart laid out left to right, an Arabic sentence still reads from the right; numbers alone stay as they are.
        textDirection = if (isArabic && LocalLayoutDirection.current == LayoutDirection.Ltr) TextDirection.ContentOrLtr else TextDirection.Unspecified,
        // Digits of one width, so a changing number doesn't jump.
        fontFeatureSettings = if (face == Face.NUMBER) "tnum" else null,
        // Android's Arabic font asks for much taller lines than the iPhone's.
        lineHeight = if (lineSpacing > 0 || tall) pt(size * 1.2 + lineSpacing) else TextUnit.Unspecified,
        lineHeightStyle = if (tall) LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None) else null,
    )
    BasicText(shown, if (tall) modifier.arabicLines(size, lineSpacing) else modifier, style, maxLines = lines, overflow = if (shrinkTo < 1) TextOverflow.Clip else TextOverflow.Ellipsis, softWrap = lines > 1,
        autoSize = if (shrinkTo < 1) TextAutoSize.StepBased(pt(size * shrinkTo), pt(size), pt(0.25)) else null)
}

/**
 * Android leaves extra room above and below Arabic. This keeps the lines and gives the text the iPhone's height,
 * its first line standing where the iPhone's does.
 */
private fun Modifier.arabicLines(size: Double, spacing: Double) = layout { text, limits ->
    // Android's own height, not the shorter one given back below: a row as tall as its content offers only that, and the letters' tails were cut.
    val p = text.measure(limits.copy(minHeight = 0, maxHeight = Constraints.Infinity))
    val line = ((size * 1.2 + spacing) * density).toFloat()
    val lines = maxOf(1, (p.height / line + 0.02f).toInt())
    val height = (lines * line - spacing * density).roundToInt().coerceIn(limits.minHeight, limits.maxHeight)
    val base = p[FirstBaseline]
    layout(p.width, height) { p.place(0, if (base == AlignmentLine.Unspecified) (height - p.height) / 2 else (size * 0.95 * density).roundToInt() - base) }
}

/** WHOOP-style tracked capitals. Arabic has none, so it gets a slightly larger bold instead. */
@Composable
fun Caps(text: String, size: Double, color: Tone = Palette.text, modifier: Modifier = Modifier, spread: Double = 0.1, lines: Int = Int.MAX_VALUE, align: TextAlign = TextAlign.Unspecified, shrinkTo: Double = 1.0) =
    if (isArabic) W(text, size + 1.5, FontWeight.Bold, color, modifier, lines = lines, align = align, shrinkTo = shrinkTo)
    else W(text.uppercase(), size, FontWeight.Bold, color, modifier, tracking = size * spread, lines = lines, align = align, shrinkTo = shrinkTo)
