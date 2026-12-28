package com.wateen.app.intro

import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.min
import kotlin.math.roundToInt

/** Draws the introduction scenes: light, glass and glow in a space where (0, 0) is the middle and x, y run to ±175. The iPhone's IntroPen.swift. */
internal class Pen {
    private lateinit var g: DrawScope
    private val points = ArrayList<Offset>(96)
    private val path = Path()

    fun DrawScope.scene(id: String, t: Double, a: Double, colors: Pair<Int, Int>) {
        val k = min(size.width, size.height) / 350
        withTransform({ translate(size.width / 2, size.height / 2); scale(k, k, Offset.Zero) }) { g = this; points.clear(); IntroScenes.draw(id, this@Pen, t, a, colors.first, colors.second) }
    }

    private fun at(x: Double, y: Double) = Offset(x.toFloat(), y.toFloat())
    private fun color(c: Int, o: Double) = Color((c shr 16 and 255) / 255f, (c shr 8 and 255) / 255f, (c and 255) / 255f, o.coerceIn(0.0, 1.0).toFloat())
    private fun toward(c: Int, end: Int, k: Double): Int {
        fun part(shift: Int): Int { val v = c shr shift and 255; return (v + (end - v) * k).roundToInt() shl shift }
        return part(16) or part(8) or part(0)
    }
    private fun lighter(c: Int, k: Double) = toward(c, 255, k)
    private fun darker(c: Int, k: Double) = toward(c, 0, k)
    private fun down(y0: Double, y1: Double, a: Color, b: Color) = Brush.verticalGradient(listOf(a, b), y0.toFloat(), y1.toFloat())
    private fun stops(x: Double, y: Double, r: Double, list: List<Pair<Float, Color>>) = Brush.radialGradient(*list.toTypedArray(), center = at(x, y), radius = r.toFloat())

    // Lines and shapes

    fun to(x: Double, y: Double) { points.add(at(x, y)) }
    private fun shape(closed: Boolean): Path {
        path.rewind()
        points.forEachIndexed { i, p -> if (i == 0) path.moveTo(p.x, p.y) else path.lineTo(p.x, p.y) }
        if (closed) path.close()
        points.clear()
        return path
    }
    fun stroke(w: Double, c: Int, o: Double) = g.drawPath(shape(false), color(c, o), style = Stroke(w.toFloat(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    fun fill(c: Int, o: Double) = g.drawPath(shape(true), color(c, o))
    /** Filled, fading out from y0 to y1. */
    fun fade(c: Int, o: Double, y0: Double, y1: Double) = g.drawPath(shape(true), down(y0, y1, color(c, o), color(c, 0.0)))
    fun line(x0: Double, y0: Double, x1: Double, y1: Double, w: Double, c: Int, o: Double) = g.drawLine(color(c, o), at(x0, y0), at(x1, y1), w.toFloat(), StrokeCap.Round)
    fun dot(x: Double, y: Double, r: Double, c: Int, o: Double) { if (r > 0 && o > 0) g.drawCircle(color(c, o), r.toFloat(), at(x, y)) }
    fun glow(x: Double, y: Double, r: Double, c: Int, o: Double) {
        if (o > 0 && r > 0) g.drawCircle(stops(x, y, r, listOf(0f to color(c, o * 0.75), 0.35f to color(c, o * 0.36), 0.7f to color(c, o * 0.08), 1f to color(c, 0.0))), r.toFloat(), at(x, y))
    }
    /** Part of a circle, from [a] to [b] turns. */
    fun arc(x: Double, y: Double, r: Double, w: Double, c: Int, o: Double, a: Double, b: Double) {
        if (b <= a || o <= 0 || r <= 0) return
        val f = r.toFloat(); val s = Stroke(w.toFloat(), cap = StrokeCap.Round)
        if (b - a >= 1) g.drawCircle(color(c, o), f, at(x, y), style = s)
        else g.drawArc(color(c, o), (a * 360 - 90).toFloat(), ((b - a) * 360).toFloat(), false, at(x - r, y - r), Size(2 * f, 2 * f), style = s)
    }
    fun ring(x: Double, y: Double, r: Double, w: Double, c: Int, o: Double, a: Double, b: Double) = arc(x, y, r, w, c, o, a, b)

    // Objects

    private fun box(x: Double, y: Double, w: Double, h: Double, r: Double, brush: Brush, style: androidx.compose.ui.graphics.drawscope.DrawStyle = androidx.compose.ui.graphics.drawscope.Fill) =
        g.drawRoundRect(brush, at(x - w / 2, y - h / 2), Size(w.toFloat(), h.toFloat()), CornerRadius(minOf(r, w / 2, h / 2).toFloat()), style = style)
    private fun plain(c: Color) = androidx.compose.ui.graphics.SolidColor(c)
    fun bar(x: Double, y: Double, w: Double, h: Double, r: Double, c: Int, o: Double) { if (w > 0 && h > 0 && o > 0) box(x, y, w, h, r, plain(color(c, o))) }
    /** A lit bar: bright at the top, with light round it. */
    fun beam(x: Double, y: Double, w: Double, h: Double, r: Double, c: Int, o: Double) {
        glow(x, y - h / 2 + r, w * 1.7, c, o * 0.5)
        box(x, y, w, h, r, down(y - h / 2, y + h / 2, color(lighter(c, 0.35), o), color(darker(c, 0.35), o * 0.75)))
    }
    fun glass(x: Double, y: Double, w: Double, h: Double, r: Double, c: Int, o: Double) {
        if (o <= 0) return
        box(x, y, w, h, r, plain(color(0x15191D, o * 0.72)))
        box(x, y, w, h, r, down(y - h / 2, y + h / 2, color(lighter(c, 0.3), o * 0.42), color(c, o * 0.1)))
        box(x, y, w, h, r, down(y - h / 2, y + h / 2, color(0xFFFFFF, o * 0.6), color(c, o * 0.25)), Stroke(1.5f))
    }
    /** Black glass with a coloured rim. */
    fun disc(x: Double, y: Double, r: Double, c: Int, o: Double) {
        if (r <= 0) return
        g.drawCircle(stops(x, y, r, listOf(0f to color(0x0B0E11, 0.9), 0.55f to color(0x0B0E11, 0.88), 1f to color(darker(c, 0.35), 0.25 + 0.6 * o))), r.toFloat(), at(x, y))
        g.drawCircle(color(lighter(c, 0.2), 0.25 + 0.7 * o), r.toFloat(), at(x, y), style = Stroke(1.8f))
    }
    fun ball(x: Double, y: Double, r: Double, c: Int, o: Double) {
        if (o <= 0 || r <= 0) return
        val fx = -r * 0.32; val fy = -r * 0.38
        g.drawCircle(stops(x + fx, y + fy, r + hypot(fx, fy), listOf(0f to color(lighter(c, 0.55), o), 0.45f to color(c, o), 1f to color(darker(c, 0.45), o))), r.toFloat(), at(x, y))
    }
    fun bubble(x: Double, y: Double, r: Double, c: Int, o: Double) {
        dot(x, y, r, c, o * 0.25)
        ring(x, y, r, 1.4, lighter(c, 0.5), o * 0.9, 0.0, 1.0)
        dot(x - r * 0.35, y - r * 0.35, r * 0.18, 0xFFFFFF, o)
    }
    fun petal(x: Double, y: Double, r: Double, c: Int, o: Double) {
        if (r <= 0) return
        g.drawCircle(stops(x, y, r, listOf(0f to color(c, o * 0.25), 0.7f to color(c, o * 0.55), 1f to color(lighter(c, 0.2), o))), r.toFloat(), at(x, y))
        g.drawCircle(color(lighter(c, 0.5), min(1.0, o * 1.6)), r.toFloat(), at(x, y), style = Stroke(1.5f))
    }
    fun knob(x: Double, y: Double, r: Double, c: Int) {
        glow(x, y, r * 2.6, c, 0.7)
        dot(x, y, r, 0xFFFFFF, 1.0)
        dot(x, y, r * 0.5, c, 1.0)
    }

    /** A sheet lying in space: u runs along it, v towards you. */
    private fun onSlab(x: Double, y: Double, s: Double, k: Double, u: Double, v: Double) = at(x + (u * 0.95 + v * 0.32) * s, y + (v * k - u * 0.13) * s)
    fun slab(x: Double, y: Double, s: Double, k: Double, c: Int, o: Double) {
        val corners = listOf(-1.0 to -1.0, 1.0 to -1.0, 1.0 to 1.0, -1.0 to 1.0).map { (u, v) -> onSlab(x, y, s, k, u, v) }
        points += corners.map { Offset(it.x, it.y + 7) }
        fill(0x2A2F34, 0.95)
        points += corners
        fill(darker(c, 0.55), 0.96)
        points += corners + corners[0]
        stroke(1.5, c, min(1.0, o * 2))
    }
    fun slabLine(x: Double, y: Double, s: Double, k: Double, v: Double, u0: Double, u1: Double, w: Double, c: Int, o: Double) {
        points += onSlab(x, y, s, k, u0, v); points += onSlab(x, y, s, k, u1, v)
        stroke(w, c, o)
    }

    /** The band: a woven strap and the screenless sensor on it. */
    fun band(x: Double, y: Double, s: Double, c: Int) {
        val outer = g
        outer.withTransform({ translate(x.toFloat(), y.toFloat()); scale(s.toFloat(), s.toFloat(), Offset.Zero) }) {
            g = this
            val cloth = color(darker(c, 0.45), 1.0)
            box(0.0, 0.0, 84.0, 330.0, 6.0, Brush.verticalGradient(0f to color(c, 0.0), 0.32f to cloth, 0.68f to cloth, 1f to color(c, 0.0), startY = -165f, endY = 165f))
            for (i in 0 until 33) { val q = -160.0 + i * 10; line(-37.0, q, 37.0, q, 1.6, 0xFFFFFF, 0.13 * (1 - abs(q) / 165)) }
            box(0.0, 0.0, 96.0, 118.0, 24.0, down(-59.0, 59.0, color(0x3A4148, 1.0), color(0x0E1114, 1.0)))
            box(0.0, 0.0, 96.0, 118.0, 24.0, down(-59.0, 59.0, color(0xFFFFFF, 0.75), color(c, 0.35)), Stroke(2f))
            bar(0.0, -49.0, 58.0, 3.0, 1.5, 0xFFFFFF, 0.35)
            bar(0.0, 50.0, 30.0, 3.0, 1.5, c, 0.9)
        }
        g = outer
    }
}
