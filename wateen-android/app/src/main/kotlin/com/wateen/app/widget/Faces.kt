package com.wateen.app.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.vector.PathParser
import com.wateen.app.design.Icon
import com.wateen.app.design.Words
import com.wateen.app.design.NAME_ASPECT
import com.wateen.app.design.NAME_LINES
import com.wateen.app.design.arabicIndic
import com.wateen.shared.time.roundedInt
import java.util.Locale
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

// What the home-screen widgets look like (WidgetFaces.swift, FuelFace.swift): Drawn as one picture, because Android's widgets can't use the app's fonts or draw a ring.

enum class Look { OVERVIEW, SLEEP, RECOVERY, STRAIN, RINGS, AGE }

/** Today's numbers. [today] is false without scores for today; the age stays. */
data class Scores(
    val today: Boolean, val ever: Boolean = true, val recovery: Int? = null, val sleep: Int? = null, val strain: Double? = null, val hrv: Double? = null, val calories: Double? = null,
    val streak: Int = 0, val battery: Int? = null, val target: ClosedFloatingPointRange<Double>? = null, val age: Double? = null, val gap: Double? = null,
)

data class Fuel(val left: Int, val over: Boolean, val share: Double, val water: Double, val waterGoal: Double, val protein: Double, val proteinGoal: Double, val caffeine: Int, val fast: String?)

/** The iPhone's numbers are for a widget 164 points high; [k] is this one's pixels for each of those. */
class Faces(context: Context, private val words: Words, private val width: Int, private val height: Int, private val wide: Boolean) {
    private val fonts = context.assets
    private fun face(name: String) = Typeface.createFromAsset(fonts, "fonts/$name.ttf")
    private val number = if (words.arabic) Typeface.DEFAULT_BOLD else face("Barlow-Bold")
    private val label = if (words.arabic) Typeface.DEFAULT_BOLD else face("Figtree-Bold")
    private val k = minOf(height.toFloat(), if (wide) width / 2.12f else width.toFloat()) / 164
    private val w = width / k; private val h = height / k
    private val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    private val c = Canvas(bitmap).apply { scale(k, k) }
    /** What a screen reader says. */
    val spoken = mutableListOf<String>()

    fun draw(look: Look, s: Scores): Bitmap {
        val top = if (s.today) s else Scores(false, s.ever)
        when (look) {
            Look.OVERVIEW -> if (wide) overviewWide(top) else overview(top)
            Look.SLEEP -> single("Sleep", top.sleep?.let { it / 100.0 }, SLEEP, top.sleep?.toString(), true)
            Look.RECOVERY -> single("Recovery", top.recovery?.let { it / 100.0 }, color(top.recovery), top.recovery?.toString(), true)
            Look.STRAIN -> single("Strain", top.strain?.let { it / 21 }, STRAIN, top.strain?.let(::one), false, top.target)
            Look.RINGS -> three(top)
            Look.AGE -> age(s)
        }
        corners(top)
        return bitmap
    }

    private fun overview(s: Scores) {
        double(s, w / 2, h / 2 - 4, 108f, 6.7f)
        if (empty(s)) return hint(s, h - 17)
        say("Recovery", s.recovery?.let { "$it%" }); say("Strain", s.strain?.let(::one))
        value(s.recovery?.toString(), true, 15.5f, s.recovery?.let(::color) ?: SOFT, 16f, h - 16, START)
        value(s.strain?.let(::one), false, 15.5f, STRAIN, w - 16, h - 16, END)
    }

    private fun overviewWide(s: Scores) {
        val y = h / 2 - 3; val left = w / 2 - 49 - 16; val right = w / 2 + 49 + 16; val tint = s.recovery?.let(::color) ?: SOFT
        double(s, w / 2, y, 98f, 6f)
        value(s.recovery?.toString(), true, 17.5f, tint, left, y - 20, END); caps("Recovery", 10.5f, tint, left, y - 6, END)
        caps("HRV", 10.5f, SOFT, left, y + 16, END); value(s.hrv?.roundedInt()?.toString(), false, 16f, SOFT, left, y + 32, END)
        value(s.strain?.let(::one), false, 17.5f, STRAIN, right, y - 20, START); caps("Strain", 10.5f, STRAIN, right, y - 6, START)
        caps("Calories", 10.5f, SOFT, right, y + 16, START); value(s.calories?.let { "%,d".format(Locale.ROOT, it.roundedInt()) }, false, 16f, SOFT, right, y + 32, START)
        if (empty(s)) hint(s, h - 15) else { say("Recovery", s.recovery?.let { "$it%" }); say("HRV", s.hrv?.roundedInt()?.toString()); say("Strain", s.strain?.let(::one)); say("Calories", s.calories?.roundedInt()?.toString()) }
    }

    private fun single(name: String, share: Double?, color: Int, text: String?, percent: Boolean, target: ClosedFloatingPointRange<Double>? = null) {
        ring(w / 2, h / 2 - 5, 108f, 6.7f, share, color, target)
        value(text, percent, 35f, WHITE, w / 2, h / 2 - 5 + 12.3f, MIDDLE, 84f)
        caps(name, 11f, WHITE, w / 2, h - 15, MIDDLE); mark(x(22.5f), h - 20.5f, 19f, 0.65f)
        say(name, text?.let { if (percent) "$it%" else it })
    }

    private fun three(s: Scores) {
        val logo = paint(WHITE).apply { typeface = face("ElMessiri-Bold"); textSize = 13f; alpha = 190 }; val name = "وتين"; val tall = 11f; val long = if (words.arabic) logo.measureText(name) else tall * NAME_ASPECT
        val from = w / 2 - (long + 18) / 2
        c.drawCircle(from + 6.5f, 19.5f, 6.5f, stroke(WHITE, 0.8f).apply { alpha = 190 }); mark(from + 6.6f, 19.7f, 8f, 0.75f, 0.9f)
        if (words.arabic) c.drawText(name, from + 18, 24f, logo) else {
            c.save(); c.translate(from + 18, 19.5f - tall / 2); c.scale(tall / 100, tall / 100); c.clipRect(0f, 0f, 616f, 100f)
            c.drawPath(parse(NAME_LINES), stroke(WHITE, 13f).apply { strokeCap = Paint.Cap.BUTT; strokeJoin = Paint.Join.ROUND; alpha = 190 }); c.restore()
        }
        val step = (w - 24) / 3; val y = h / 2 + 2 - if (empty(s)) 5 else 0
        fun one(i: Int, name: String, share: Double?, color: Int, text: String?, percent: Boolean, target: ClosedFloatingPointRange<Double>? = null) {
            val at = x(12 + step * (i + 0.5f))
            ring(at, y, 72f, 4.7f, share, color, target); value(text, percent, 22f, WHITE, at, y + 7.7f, MIDDLE, 56f, placed = true); caps(name, 10f, WHITE, at, y + 53, MIDDLE, placed = true); say(name, text?.let { if (percent) "$it%" else it })
        }
        one(0, "Sleep", s.sleep?.let { it / 100.0 }, SLEEP, s.sleep?.toString(), true); one(1, "Recovery", s.recovery?.let { it / 100.0 }, color(s.recovery), s.recovery?.toString(), true)
        one(2, "Strain", s.strain?.let { it / 21 }, STRAIN, s.strain?.let(::one), false, s.target)
        if (empty(s)) hint(s, h - 10)
    }

    private fun age(s: Scores) {
        val gap = s.gap.takeIf { s.age != null }; val x = w / 2; val y = h / 2
        val rim = if (gap == null) 0xFF74787E to 0xFFA9ADB3 else if (gap <= -0.25) 0xFF1FA86C to 0xFF35E69A else if (gap < 0.25) 0xFF4A8FCB to 0xFF3FD0BC else 0xFFB8701F to 0xFFE0AE34
        val r = 122 / 2 * 0.93
        val edge = Path().apply {
            for (i in 0 until 120) {
                val g = i / 120.0 * 2 * PI; val e = r * (1 + 0.075 * (0.55 * sin(3 * g + 1.9) + 0.42 * sin(5 * g + 0.6) + 0.3 * sin(2 * g + 2.4)))
                val px = (x + sin(g) * e).toFloat(); val py = (y - cos(g) * e).toFloat(); if (i == 0) moveTo(px, py) else lineTo(px, py)
            }
            close()
        }
        c.drawPath(edge, paint(0xFF000000.toInt()))
        // Rings of falling light inside the rim: the same glow as a blur, which not every phone draws in a widget.
        c.save(); c.clipPath(edge)
        val fade = LinearGradient(0f, y - r.toFloat(), 0f, y + r.toFloat(), rim.first.toInt(), rim.second.toInt(), Shader.TileMode.CLAMP)
        for (i in 0 until 14) c.drawPath(edge, stroke(WHITE, 30f - i * 2.1f).apply { shader = fade; alpha = 8 + i * 2 })
        c.restore(); c.drawPath(edge, stroke(WHITE, 1.2f).apply { shader = fade })
        value(s.age?.let(::one), false, 23f, WHITE, x, y - 1, MIDDLE); caps("Wateen Age", 8.5f, SOFT, x, y + 12, MIDDLE)
        val line = when { gap == null -> tr("Not ready yet"); abs(gap) < 0.25 -> tr("Same as your age"); gap < 0 -> tr("%@ years younger", one(abs(gap))); else -> tr("%@ years older", one(abs(gap))) }
        text(line, label, 10.5f, if (gap == null) SOFT else if (gap <= -0.25) 0xFF2FE79A.toInt() else if (gap < 0.25) 0xFF6FD9E8.toInt() else 0xFFF0BC4A.toInt(), x, y + 28, MIDDLE, 94f)
        mark(x(22.5f), h - 20.5f, 19f, 0.65f); say("Wateen Age", s.age?.let(::one)); spoken += line
    }

    fun fuel(f: Fuel): Bitmap {
        val left = (if (f.over) "+" else "") + f.left; val name = SHORT[if (f.over) "kcal over" else "kcal left"]!!.let { if (words.arabic) it else if (f.over) "kcal over" else "kcal left" }
        val cx = if (wide) x(18 + 56f) else w / 2; val cy = if (wide) h / 2 else h / 2 - 7
        ring(cx, cy, if (wide) 112f else 108f, 6.7f, f.share, FOOD, null)
        value(left, false, 25f, WHITE, cx, cy + 5, MIDDLE, 84f, placed = true); text(name, label, 9f, SOFT, cx, cy + 18, MIDDLE, 84f, placed = true)
        spoken += "$left $name"
        val litre = if (words.arabic) "لتر" else "L"; val gram = if (words.arabic) "غ" else "g"
        val water = "${litres(f.water)} $litre"; spoken += tr("Water") + " " + water
        if (!wide) {
            icon(Icon.DROP_FILL, x(20f), h - 19, 11f, WATER); text(water, number, 12.5f, WATER, 28f, h - 14.5f, START)
            val long = text("${f.caffeine}", number, 12.5f, FOOD, w - 15, h - 14.5f, END); icon(Icon.CUP_FILL, x(w - 15 - long - 10), h - 19, 12f, FOOD)
            return bitmap
        }
        val from = 18 + 112 + 18f; val to = w - 18; val rows = if (f.fast == null) 3 else 4; var y = h / 2 - (rows * 30f - 12) / 2 + 9
        if (f.fast != null) { icon(Icon.MOON, x(from + 6), y - 4, 12f, 0xFFA88CFF.toInt()); text(if (words.arabic) if (f.fast == "Iftar") "الإفطار" else "ينتهي السحور" else f.fast, label, 11f, WHITE, from + 17, y, START); y += 27 }
        fun bar(name: String, text: String, share: Double, color: Int) {
            text(tr(name), label, 10.5f, SOFT, from, y, START); text(text, number, 11.5f, WHITE, to, y, END)
            val box = { until: Float -> RectF(minOf(x(from), x(until)), y + 7, maxOf(x(from), x(until)), y + 11.5f) }
            c.drawRoundRect(box(to), 2.25f, 2.25f, paint(TRACK)); val end = from + (to - from) * share.coerceIn(0.0, 1.0).toFloat(); if (end > from + 1) c.drawRoundRect(box(end), 2.25f, 2.25f, paint(color))
            y += 31
        }
        bar("Water", "${litres(f.water)} / ${litres(f.waterGoal)} $litre", f.water / f.waterGoal, WATER); bar("Protein", "${f.protein.roundedInt()} / ${f.proteinGoal.roundedInt()} $gram", f.protein / f.proteinGoal, FOOD)
        icon(Icon.CUP_FILL, x(from + 6), y - 3.5f, 12f, FOOD); text(if (words.arabic) "${f.caffeine} ملغ كافيين نشط" else "${f.caffeine} mg caffeine active", label, 10.5f, SOFT, from + 17, y, START, to - from - 17)
        return bitmap
    }
    /** Where the countdown goes, in pixels: from the reading side's far edge, and its baseline's box. */
    fun countdown(): Rect { val y = h / 2 - (4 * 30f - 12) / 2 + 9; return Rect(0, ((y - 13) * k).toDouble().roundedInt(), (18 * k).toDouble().roundedInt(), ((h - y - 5) * k).toDouble().roundedInt()) }

    // Pieces

    private fun corners(s: Scores) {
        val y = if (wide) 15f else 12f; val side = if (wide) 18f else 15f
        if (s.streak > 0) {
            val n = "${s.streak}"; val long = paint(WHITE).apply { typeface = number; textSize = 11.5f }.measureText(digits(n))
            if (wide) { flame(x(side + 4), y, 13f); text(n, number, 11.5f, WHITE, side + 13, y + 10.6f, START) }
            else { val mid = side + maxOf(8f, long) / 2; flame(x(mid), y, 13f); text(n, number, 11.5f, WHITE, mid, y + 26, MIDDLE) }
            spoken += words.tr("Day streak, %lld days", s.streak)
        }
        s.battery?.let { b ->
            val n = "$b%"; val long = paint(WHITE).apply { typeface = number; textSize = 11.5f }.measureText(digits(n)); val end = w - if (wide) 18f else 13f
            if (wide) { battery(x(end - 7.5f), y + 6.5f, b); text(n, number, 11.5f, WHITE, end - 20, y + 10.6f, END) }
            else { val mid = end - maxOf(15f, long) / 2; battery(x(mid), y + 6.5f, b); text(n, number, 11.5f, WHITE, mid, y + 26, MIDDLE) }
            spoken += tr("Band battery") + " " + n
        }
    }
    private fun battery(cx: Float, cy: Float, percent: Int) {
        val l = cx - 7.5f; c.drawRoundRect(l, cy - 4, l + 13.4f, cy + 4, 1.6f, 1.6f, stroke(WHITE, 1.2f))
        c.drawRect(l + 0.9f, cy - 3.1f, l + 0.9f + maxOf(1f, 11.6f * percent.coerceIn(0, 100) / 100), cy + 3.1f, paint(if (percent <= 20) 0xFFFF0026.toInt() else 0x9EFFFFFF.toInt()))
        c.drawRoundRect(l + 14.2f, cy - 1.7f, l + 15.5f, cy + 1.7f, 0.6f, 0.6f, paint(WHITE))
    }
    private fun flame(cx: Float, top: Float, size: Float) {
        fun part(d: String, w: Float, h: Float, y: Float, a: Long, b: Long) { c.save(); c.translate(cx - w / 2, y); c.scale(w, h); c.drawPath(parse(d), paint(WHITE).apply { shader = LinearGradient(0f, 0f, 0f, 1f, a.toInt(), b.toInt(), Shader.TileMode.CLAMP) }); c.restore() }
        part("M.48 0 C.52 .06 .6 .12 .66 .2 C.72 .27 .74 .33 .71 .38 C.86 .46 1 .58 1 .75 C1 .9 .78 1 .5 1 C.22 1 0 .9 0 .75 C0 .6 .1 .5 .22 .42 C.28 .38 .26 .3 .32 .22 C.38 .14 .44 .08 .48 0 Z", size * 0.62f, size, top, 0xFFEE8450, 0xFFE9632C)
        part("M.5 0 C.62 .22 1 .42 1 .72 C1 .9 .78 1 .5 1 C.22 1 0 .9 0 .72 C0 .42 .38 .22 .5 0 Z", size * 0.26f, size * 0.45f, top + size * 0.52f, 0xFFF6BE8A, 0xFFF6BE8A)
    }
    private fun mark(cx: Float, cy: Float, size: Float, opacity: Float, line: Float = size / 10) {
        c.save(); c.translate(cx - size / 2, cy - size / 2); val u = size / 100; c.scale(u, u)
        c.drawPath(parse(if (!words.arabic) "M9 23 L26 67 L42 31 L57 67 L68 34 C73 18 88 20 88 36 L88 51" else "M71 38 C71 30.27 64.73 24 57 24 C49.27 24 43 30.27 43 38 C43 45.73 49.27 52 57 52 C64.73 52 71 45.73 71 38 C71 66 55 82 29 84"), stroke(WHITE, line / u).apply { strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND; alpha = (opacity * 255).toInt() }); c.restore()
    }
    private fun icon(i: Icon, cx: Float, cy: Float, size: Float, color: Int) {
        c.save(); c.translate(cx - size / 2, cy - size / 2); c.scale(size / 24, size / 24)
        c.drawPath(parse(i.fill.ifEmpty { i.line }), if (i.fill.isEmpty()) stroke(color, 2.2f) else paint(color)); c.restore()
    }
    private fun double(s: Scores, x: Float, y: Float, size: Float, line: Float) {
        ring(x, y, size, line, s.strain?.let { it / 21 }, STRAIN, s.target); ring(x, y, size * 0.775f, line, s.recovery?.let { it / 100.0 }, color(s.recovery), null); mark(x, y, size * 0.24f, 1f)
    }
    /** WHOOP's arc: flat ends with slightly rounded corners. [target] is the Strain target: a lighter stretch with a white mark in its middle. */
    private fun ring(x: Float, y: Float, size: Float, line: Float, share: Double?, color: Int, target: ClosedFloatingPointRange<Double>?) {
        val r = size / 2 - line / 2; val box = RectF(x - r, y - r, x + r, y + r); val zone = target?.let { (it.start / 21).coerceIn(0.0, 1.0)..(it.endInclusive / 21).coerceIn(0.0, 1.0) }
        c.drawOval(box, stroke(TRACK, line))
        if (zone != null) c.drawArc(box, (zone.start * 360 - 90).toFloat(), ((zone.endInclusive - zone.start) * 360).toFloat(), false, stroke(0x3DFFFFFF, line))
        if (share != null && share > 0) {
            if (share >= 0.995) c.drawOval(box, stroke(color, line)) else {
                val end = 1.4 / r / 2 / PI; val arc = Path().apply { addArc(box, (end * 360 - 90).toFloat(), ((maxOf(0.02, share) - 2 * end) * 360).toFloat()) }; val body = Path()
                stroke(color, line - 2.8f).getFillPath(arc, body)
                c.drawPath(body, paint(color)); c.drawPath(body, stroke(color, 2.8f).apply { strokeJoin = Paint.Join.ROUND })
            }
        }
        if (zone != null) { c.save(); c.rotate(((zone.start + zone.endInclusive) * 180).toFloat(), x, y); c.drawRect(x - 0.8f, y - size / 2, x + 0.8f, y - size / 2 + line, paint(WHITE)); c.restore() }
    }

    private fun hint(s: Scores, y: Float) { val t = tr(if (s.ever) "Open Wateen after you wake up." else "Wear your band tonight."); text(t, label, 10f, SOFT, w / 2, y, MIDDLE, w - 24); spoken += t }
    private fun caps(name: String, size: Float, color: Int, x: Float, y: Float, side: Int, placed: Boolean = false) = text(tr(name).let { if (words.arabic) it else it.uppercase(Locale.ROOT) }, label, size, color, x, y, side, spaced = !words.arabic, placed = placed)
    /** "82%" with a smaller percent sign, always in that order. */
    private fun value(v: String?, percent: Boolean, size: Float, color: Int, x: Float, y: Float, side: Int, most: Float = 200f, placed: Boolean = false) {
        val big = paint(color).apply { typeface = number; textSize = size }; val small = paint(color).apply { typeface = number; textSize = size * 0.6f }
        val a = digits(v ?: "–"); val b = if (percent && v != null) "%" else ""; val long = big.measureText(a) + small.measureText(b); val fit = minOf(1f, most / long)
        big.textSize *= fit; small.textSize *= fit; val at = if (placed) x else x(x); val total = long * fit
        val left = when (side) { MIDDLE -> at - total / 2; START -> if (words.arabic) at - total else at; else -> if (words.arabic) at else at - total }
        c.drawText(a, left, y, big); c.drawText(b, left + big.measureText(a), y, small)
    }
    /** Returns how wide it is. [x] counts from the side reading starts on, unless it is [placed] already. */
    private fun text(s: String, face: Typeface, size: Float, color: Int, x: Float, y: Float, side: Int, most: Float = 400f, spaced: Boolean = false, placed: Boolean = false): Float {
        val p = paint(color).apply { typeface = face; textSize = size; if (spaced) letterSpacing = 0.1f }; val shown = digits(s); val fit = minOf(1f, most / p.measureText(shown)); p.textSize *= fit
        val long = p.measureText(shown); val at = if (placed) x else x(x)
        c.drawText(shown, when (side) { MIDDLE -> at - long / 2 + if (spaced) size * 0.05f else 0f; START -> if (words.arabic) at - long else at; else -> if (words.arabic) at else at - long }, y, p)
        return long
    }

    /** Arabic reads from the right, so the page is laid out from there. */
    private fun x(from: Float) = if (words.arabic) w - from else from
    private fun digits(s: String) = if (words.arabicDigits) arabicIndic(s) else s
    private fun tr(key: String, vararg args: Any) = if (words.arabic) SHORT[key] ?: words.tr(key, *args) else words.tr(key, *args)
    private fun say(name: String, value: String?) { if (value != null) spoken += "${tr(name)} $value" }
    private fun empty(s: Scores) = s.recovery == null && s.sleep == null && s.strain == null
    private fun one(v: Double) = "%.1f".format(Locale.ROOT, v)
    private fun litres(ml: Double) = "%.2f".format(Locale.ROOT, ml / 1000).trimEnd('0').trimEnd('.')
    private fun color(recovery: Int?) = (if (recovery == null) 0xFFFFFFFF else if (recovery >= 67) 0xFF16EC06 else if (recovery >= 34) 0xFFFFDE00 else 0xFFFF0026).toInt()
    private fun paint(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).also { it.color = color }
    private fun stroke(color: Int, width: Float) = paint(color).apply { style = Paint.Style.STROKE; strokeWidth = width }
    private fun parse(d: String) = PathParser().parsePathString(d).toPath().asAndroidPath()

    companion object {
        private const val START = 0; private const val MIDDLE = 1; private const val END = 2
        private const val WHITE = -1; private const val TRACK = 0x24FFFFFF; private const val SOFT = 0x8CFFFFFF.toInt()
        private const val SLEEP = 0xFF7097B5.toInt(); private const val STRAIN = 0xFF0093E7.toInt(); private const val FOOD = 0xFFFFCC57.toInt(); private const val WATER = 0xFF6FCFF5.toInt()
        private val SHORT = mapOf("Not ready yet" to "غير جاهز بعد", "Wear your band tonight." to "ارتدِ السوار الليلة.", "Open Wateen after you wake up." to "افتح وتين بعد أن تستيقظ.", "Band battery" to "بطارية السوار",
            "kcal left" to "سعرة متبقية", "kcal over" to "سعرة زائدة", "Recovery" to "التعافي", "Sleep" to "النوم", "Strain" to "الإجهاد", "Calories" to "السعرات", "Water" to "الماء", "Protein" to "البروتين", "HRV" to "تقلّب النبض")
    }
}
