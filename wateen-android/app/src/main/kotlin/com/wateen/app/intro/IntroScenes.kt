package com.wateen.app.intro

import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

// The moving pictures on the introduction cards, the iPhone's IntroScenes.swift line for line:
// change both together. (0, 0) is the middle, x and y run to about ±160. t = seconds,
// a = 0...1 as the card comes in, A and B = the feature's two colours. Angles are turns,
// clockwise from the top.

private const val TAU = 6.283185307179586
private fun num(i: Int) = i.toDouble()
private fun whole(x: Double) = x.toInt()
private fun pow(x: Double, y: Double) = x.pow(y)
private fun frac(x: Double) = x - floor(x)
private fun rnd(i: Int) = frac(sin(i * 12.9898 + 4.1) * 43758.5453)
private fun mix(x: Double, y: Double, k: Double) = x + (y - x) * k
private fun unit(x: Double) = min(1.0, max(0.0, x))
private fun ease(x: Double): Double { val u = unit(x); return u * u * (3 - 2 * u) }
/** 1 near k = 0, fading to 0 at [w] either side, on a loop of length 1. */
private fun pulse(k: Double, w: Double): Double { val d = min(frac(k), 1 - frac(k)); return ease(1 - d / w) }
private fun pick(c: Boolean, x: Double, y: Double) = if (c) x else y
private fun pick2(c: Boolean, x: Int, y: Int) = if (c) x else y

private const val W = 0xFFFFFF
private const val K = 0x0B0E11
private const val GREEN = 0x19EC8A
private const val YELLOW = 0xFFDE4A
private const val RED = 0xFF4B5C
private const val BLUE = 0x4AA8FF
private const val GOLD = 0xFFC45A

@Suppress("UNUSED_PARAMETER")
internal object IntroScenes {
    private fun dust(p: Pen, t: Double, n: Int, r0: Double, r1: Double, c: Int, o: Double) {
        for (i in 0 until n) {
            val g = (rnd(i) + t * 0.012 * (0.4 + rnd(i + 50))) * TAU
            val r = mix(r0, r1, rnd(i + 100)) + 5 * sin(t * 0.7 + num(i))
            val z = rnd(i + 200)
            val q1 = 0.7 + 2.6 * z * z * z
            val q2 = o * (0.35 + 0.65 * (0.5 + 0.5 * sin(t * 1.4 + num(i) * 1.7)))
            p.dot(sin(g) * r, -cos(g) * r, q1, c, q2)
        }
    }
    private fun moon(p: Pen, x: Double, y: Double, r: Double, c: Int, o: Double) {
        for (i in 0 until 41) {
            val g = 0.98 + (50 + 260 * num(i) / 40) / 360 * TAU - 1.6
            p.to(x + cos(g) * r, y + sin(g) * r)
        }
        for (i in 0 until 31) {
            val g = 0.98 - 1.6 + (287 - 214 * num(i) / 30) / 360 * TAU
            val q3 = x + cos(0.98 - 1.6) * r * 0.413 + cos(g) * r * 0.8
            val q4 = y + sin(0.98 - 1.6) * r * 0.413 + sin(g) * r * 0.8
            p.to(q3, q4)
        }
        p.fill(c, o)
    }
    private fun heart(p: Pen, x: Double, y: Double, s: Double) {
        for (i in 0 until 61) {
            val g = num(i) / 60 * TAU
            val h = sin(g)
            val q5 = x + h * h * h * 0.95 * s
            val h1 = 13 * cos(g) - 5 * cos(2 * g)
            val h2 = 2 * cos(3 * g) + cos(4 * g)
            val q6 = (h1 - h2) / 17 * s
            val q7 = y - q6
            p.to(q5, q7)
        }
    }
    private fun drop(p: Pen, x: Double, y: Double, s: Double) {
        for (i in 0 until 41) {
            val g = num(i) / 40 * TAU
            val q8 = x + sin(g) * pow(abs(sin(g / 2)), 1.5) * s * 0.85
            p.to(q8, y - cos(g) * s)
        }
    }
    private fun check(p: Pen, x: Double, y: Double, s: Double, k: Double, c: Int, o: Double) {
        p.to(x - s, y)
        val q9 = x - s + s * 0.7 * unit(k * 3)
        val q10 = y + s * 0.7 * unit(k * 3)
        p.to(q9, q10)
        val far = unit((k - 0.33) * 1.5)
        val fx = x - s * 0.3 + s * 1.3 * far
        val fy = y + s * 0.7 - s * 1.5 * far
        if (k > 0.33) { p.to(fx, fy) }
        p.stroke(s * 0.32, c, o)
    }
    private fun hills(p: Pen, t: Double, y: Double, c: Int) {
        for (k in 0 until 3) {
            p.to(-230.0, 210.0)
            for (i in 0 until 47) {
                val x = -230 + num(i) * 10
                val q11 = sin(x * 0.016 + num(k) * 1.9 + t * 0.05 * num(k + 1)) * 15
                val q12 = sin(x * 0.037 + num(k)) * 5
                val q13 = y + num(k) * 26 + q11 + q12
                p.to(x, q13)
            }
            p.to(230.0, 210.0)
            p.fade(c, 0.34 - 0.09 * num(k), y + num(k) * 26 - 20, 200.0)
        }
    }
    private fun stars(p: Pen, t: Double, o: Double) {
        for (i in 0 until 34) {
            val q14 = -165 + 210 * rnd(i + 40)
            val q15 = 0.6 + 1.3 * rnd(i + 80)
            val q16 = o * (0.25 + 0.6 * (0.5 + 0.5 * sin(t * (0.6 + rnd(i)) + num(i))))
            p.dot(-170 + 340 * rnd(i), q14, q15, W, q16)
        }
    }
    private fun beat(p: Pen, x0: Double, x1: Double, y: Double, h: Double, head: Double, w: Double, c: Int) {
        // A heartbeat line, bright where the beat is passing.
        for (s in 0 until 24) {
            for (i in 0 until 9) {
                val u = (num(s) + num(i) / 8) / 24
                val q = frac(u * 2) * 10
                val spike = sin((q - 3.6) / 2.8 * TAU * 1.5)
                val v = pick(q > 3.6 && q < 6.4, spike * (1 - abs(q - 5) / 1.5), 0.0)
                p.to(mix(x0, x1, u), y - v * h)
            }
            val d = frac(head - num(s) / 24)
            p.stroke(w, c, 0.14 + 0.86 * pow(1 - d, 4.0))
        }
    }
    private fun barbell(p: Pen, y: Double, tilt: Double, A: Int, B: Int) {
        p.line(-150.0, y + tilt * 150, 150.0, y - tilt * 150, 7.0, 0xC9CED4, 0.9)
        for (s in 0 until 2) {
            val d = pick(s == 0, -1.0, 1.0)
            for (i in 0 until 3) {
                val x = d * (78 + num(i) * 21)
                p.glow(x, y - x * tilt, 46.0, A, 0.22)
                p.glass(x, y - x * tilt, 15.0, 122 - num(i) * 26, 7.0, A, 0.95)
            }
            p.bar(d * 140, y - d * 140 * tilt, 8.0, 20.0, 3.0, B, 0.9)
        }
    }

    // Sleep planner
    private fun sp1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 170.0, A, 0.35)
        for (i in 0 until 60) {
            val g = num(i) / 60 * TAU
            val lit = pick(frac(num(i) / 60 + 0.08) < 0.41 * ease(a), 1.0, 0.0)
            val r = pick(i % 5 == 0, 104.0, 110.0)
            p.line(sin(g) * r, -cos(g) * r, sin(g) * 118, -cos(g) * 118, 2.4, W, 0.18 + 0.6 * lit)
        }
        p.ring(0.0, 0.0, 136.0, 11.0, W, 0.07, 0.0, 1.0)
        p.ring(0.0, 0.0, 136.0, 11.0, A, 1.0, -0.08, -0.08 + 0.41 * ease(a))
        p.knob(sin(-0.08 * TAU) * 136, -cos(-0.08 * TAU) * 136, 11.0, A)
        val e = (-0.08 + 0.41 * ease(a)) * TAU
        p.knob(sin(e) * 136, -cos(e) * 136, 11.0, GOLD)
        p.glow(0.0, 0.0, 80.0, A, 0.5)
        moon(p, -4.0, 2 + 3 * sin(t), 44.0, W, 0.95)
        dust(p, t, 30, 30.0, 95.0, W, 0.7)
    }
    private fun sp2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 190.0, A, 0.28)
        for (i in 0 until 7) {
            val x = -126 + num(i) * 42
            val late = pick(i > 4, 34.0, 0.0)
            val sway = 5 * sin(t * 0.9 + num(i) * 0.8)
            val h = 128 * ease(a * 1.8 - num(i) * 0.12)
            p.bar(x, 0.0, 22.0, 250.0, 11.0, W, 0.05)
            p.beam(x, late - 10 + sway, 22.0, max(22.0, h), 11.0, pick2(i > 4, B, A), 0.95)
            p.dot(x, late - 10 + sway - h / 2 + 11, 5.0, W, 0.95)
            p.dot(x, late - 10 + sway + h / 2 - 11, 5.0, W, 0.55)
        }
    }
    private fun sp4(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        stars(p, t, 0.8)
        val k = ease(a) * (0.86 + 0.05 * sin(t * 0.8))
        p.arc(0.0, 60.0, 130.0, 3.0, W, 0.16, -0.25, 0.25)
        p.arc(0.0, 60.0, 130.0, 5.0, A, 1.0, -0.25, -0.25 + 0.5 * k)
        moon(p, -130.0, 62.0, 17.0, W, 0.95)
        val g = (-0.25 + 0.5 * k) * TAU
        p.glow(sin(g) * 130, 60 - cos(g) * 130, 95.0, GOLD, 0.75)
        for (i in 0 until 12) {
            val h = num(i) / 12 * TAU + t * 0.25
            val q17 = sin(g) * 130 + sin(h) * 25
            val q18 = 60 - cos(g) * 130 - cos(h) * 25
            val q19 = sin(g) * 130 + sin(h) * 32
            val q20 = 60 - cos(g) * 130 - cos(h) * 32
            p.line(q17, q18, q19, q20, 3.0, GOLD, 0.9)
        }
        p.dot(sin(g) * 130, 60 - cos(g) * 130, 18.0, 0xFFE2A0, 1.0)
        hills(p, t, 78.0, A)
    }
    private fun sp5(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.32)
        val c = frac(t / 2.8)
        for (i in 0 until 4) {
            val k = unit((c - 0.05 - pick(i % 2 == 0, 0.0, 0.12) - num(i / 2) * 0.1) * 1.7)
            p.ring(0.0, 0.0, 52 + 105 * k, 3.0, W, 0.75 * (1 - k) * pick(k > 0, 1.0, 0.0), 0.0, 1.0)
        }
        val hit = max(pulse(c - 0.05, 0.05), pulse(c - 0.17, 0.05))
        p.band(0.0, 0.0, 1 - 0.035 * hit, A)
        p.glow(0.0, 0.0, 60.0, W, 0.55 * hit)
        val q21 = unit((c - 0.28) * 5) * pick(c < 0.9, 1.0, 0.0)
        val q22 = pick(c > 0.28 && c < 0.9, 1.0, 0.0)
        check(p, 0.0, -1.0, 14.0, q21, W, q22)
    }
    private fun sp8(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        // Scattered nights settle into one steady rhythm.
        p.glow(0.0, 10.0, 190.0, A, 0.3)
        val calm = ease(0.5 - 0.5 * cos(t * 0.55))
        for (k in 0 until 7) {
            for (i in 0 until 61) {
                val x = -160 + num(i) * 5.334
                val off = (rnd(k) - 0.5) * 95 * (1 - calm)
                val ph = (rnd(k + 9) - 0.5) * 3.4 * (1 - calm)
                val am = 24 * (rnd(k + 5) - 0.5) * (1 - calm)
                val q23 = sin(x * 0.036 + t * 0.6 + ph) * (32 + am)
                val q24 = 10 + off + q23
                p.to(x, q24)
            }
            p.stroke(pick(k == 3, 4.5, 2.0), pick2(k == 3, W, A), pick(k == 3, 1.0, 0.45))
        }
        dust(p, t, 26, 60.0, 160.0, B, 0.8)
    }

    // Journal
    private fun sheets(p: Pen, t: Double, a: Double, A: Int, rows: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.35)
        for (k in 0 until 5) {
            val d = 4 - k
            val q25 = num(4 - d) * 0
            val q26 = num(d) * 21 * ease(a)
            val q27 = 4 * sin(t * 0.9 - num(d) * 0.35)
            val y = 46 - q25 + q26 - 66 + q27
            p.slab(0.0, y, 122.0, 0.42, pick2(d == 0, W, 0x8B9299), pick(d == 0, 0.34, 0.2))
            if (d == 0) {
                for (i in 0 until rows) {
                    val v = -0.62 + 1.24 * num(i) / num(rows - 1)
                    val lit = i == whole(frac(t * 0.28) * num(rows))
                    p.slabLine(0.0, y, 122.0, 0.42, v, -0.72, mix(0.2, 0.72, rnd(i + 3)), pick(lit, 6.0, 4.0), pick2(lit, A, W), pick(lit, 1.0, 0.3))
                }
            }
        }
    }
    private fun j1(p: Pen, t: Double, a: Double, A: Int, B: Int) { sheets(p, t, a, A, 5) }
    private fun j2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.3)
        p.ring(0.0, 0.0, 116.0, 1.5, W, 0.16, 0.0, 1.0)
        for (i in 0 until 5) {
            val g = (num(i) / 5 + t * 0.018) * TAU
            val r = 116 * ease(a * 1.6)
            val x = sin(g) * r
            val y = -cos(g) * r
            val on = pulse(t * 0.16 - num(i) / 5, 0.12)
            p.line(0.0, 0.0, x, y, 2.0, A, 0.15 + 0.8 * on)
            p.dot(x * frac(1 - t * 0.5), y * frac(1 - t * 0.5), 3.0, W, on)
            p.glow(x, y, 56.0, A, 0.6 * on)
            p.disc(x, y, 29.0, A, 0.25 + 0.75 * on)
            if (i == 0) { moon(p, x, y, 13.0, W, 0.95) }
            if (i == 1) { drop(p, x, y, 13.0); p.fill(W, 0.95) }
            if (i == 2) { p.line(x - 12, y, x + 12, y, 4.0, W, 0.95); p.line(x - 9, y - 8, x - 9, y + 8, 5.0, W, 0.95); p.line(x + 9, y - 8, x + 9, y + 8, 5.0, W, 0.95) }
            if (i == 3) { heart(p, x, y, 13.0); p.fill(W, 0.95) }
            if (i == 4) { p.bar(x - 2, y + 2, 17.0, 15.0, 4.0, W, 0.95); p.ring(x + 8, y + 1, 4.5, 2.5, W, 0.95, 0.0, 0.5); p.line(x - 5, y - 9, x - 5, y - 13, 2.0, W, 0.7); p.line(x + 1, y - 9, x + 1, y - 13, 2.0, W, 0.7) }
        }
        p.glow(0.0, 0.0, 70.0, A, 0.6)
        p.disc(0.0, 0.0, 38.0, A, 1.0)
        check(p, 0.0, 0.0, 14.0, 1.0, W, 1.0)
    }
    private fun j5(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.3)
        val k = frac(t / 6)
        for (i in 0 until 9) {
            for (j in 0 until 7) {
                val x = -132 + num(i) * 33
                val y = -99 + num(j) * 33
                val line = 70 - 17 * num(i) + 22 * sin(num(i) * 1.3)
                val close = ease(1 - abs(y - line) / 34)
                val come = ease((k * 1.9 - num(i) / 9) * 6)
                val near = close * come * ease((1 - k) * 8)
                val q29 = 4 + 7 * near + 2 * rnd(i * 7 + j)
                val q30 = 0.22 + 0.25 * rnd(i * 7 + j) + 0.5 * near
                p.dot(x, y, q29, pick2(near > 0.4, W, A), q30)
                if (near > 0.4) { p.glow(x, y, 26.0, A, near) }
            }
        }
    }
    private fun j6(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        for (i in 0 until 4) {
            val k = frac(t * 0.28 + num(i) / 4)
            p.ring(0.0, 0.0, 58 + 100 * k, 2.5, A, 0.7 * (1 - k), 0.0, 1.0)
        }
        p.glow(0.0, 0.0, 150.0, A, 0.55)
        val r = 58 + 3 * sin(t * 1.8)
        p.ball(0.0, 0.0, r, A, 1.0)
        p.line(-21.0, 0.0, 21.0, 0.0, 7.0, W, 1.0)
        p.line(0.0, -21.0, 0.0, 21.0, 7.0, W, 1.0)
        dust(p, t, 40, 70.0, 160.0, W, 0.7)
    }

    // Strength trainer
    private fun st1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 190.0, A, 0.3)
        val lift = ease(0.5 - 0.5 * cos(t * 1.5))
        for (i in 0 until 3) {
            p.line(-60 + num(i) * 60, 110.0, -60 + num(i) * 60, 110 - 60 * lift, 2.0, W, 0.12 * lift)
        }
        barbell(p, 40 - 80 * lift, 0.05 * sin(t * 1.5), A, B)
        p.line(-120.0, 118.0, 120.0, 118.0, 3.0, W, 0.18)
        dust(p, t, 26, 60.0, 165.0, W, 0.55)
    }
    private fun st2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val b = pulse(t * 0.95, 0.22)
        p.glow(0.0, 0.0, 180.0, RED, 0.22 + 0.25 * b)
        heart(p, 0.0, 8.0, 92 + 6 * b)
        p.fade(RED, 0.5, -100.0, 110.0)
        heart(p, 0.0, 8.0, 92 + 6 * b)
        p.stroke(3.0, 0xFF9AA5, 0.9)
        beat(p, -165.0, 165.0, 8.0, 46.0, frac(t * 0.48), 4.0, W)
        dust(p, t, 26, 100.0, 165.0, 0xFF9AA5, 0.7)
    }
    private fun rows(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.3)
        val step = frac(t / 7) * 5.4
        for (i in 0 until 4) {
            val y = -93 + num(i) * 62
            val x = 40 * (1 - ease(a * 1.8 - num(i) * 0.2))
            val k = unit((step - num(i)) * 2)
            p.glass(x, y, 270.0, 50.0, 14.0, pick2(k > 0, A, W), 0.35 + 0.65 * k)
            p.disc(x - 107, y, 13.0, A, 0.15 + 0.85 * k)
            check(p, x - 107, y, 6.0, k, W, pick(k > 0, 1.0, 0.0))
            p.bar(x - 38, y - 7, 78.0, 6.0, 3.0, W, 0.75)
            p.bar(x - 50, y + 8, 54.0, 5.0, 2.5, W, 0.3)
            p.bar(x + 90, y, 46.0, 18.0, 9.0, A, 0.25 + 0.6 * k)
        }
    }
    private fun st3(p: Pen, t: Double, a: Double, A: Int, B: Int) { rows(p, t, a, A, B) }
    private fun st4(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 20.0, 190.0, A, 0.3)
        for (i in 0 until 7) {
            val h = (58 + num(i) * 23 + 14 * sin(num(i) * 2.2)) * ease(a * 1.9 - num(i) * 0.13)
            val x = -120 + num(i) * 40
            p.bar(x, 0.0, 24.0, 220.0, 12.0, W, 0.05)
            p.beam(x, 110 - h / 2, 24.0, max(24.0, h), 12.0, pick2(i == 6, GOLD, A), pick(i == 6, 1.0, 0.5 + 0.07 * num(i)))
        }
        p.glow(120.0, -92.0, 60.0, GOLD, 0.6 * ease(a * 2 - 1))
        for (i in 0 until 8) {
            val g = num(i) / 8 * TAU + t * 0.4
            p.line(120 + sin(g) * 13, -112 - cos(g) * 13, 120 + sin(g) * 20, -112 - cos(g) * 20, 3.0, GOLD, ease(a * 2 - 1))
        }
        p.dot(120.0, -112.0, 8.0, GOLD, ease(a * 2 - 1))
    }
    private fun st5(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        for (i in 0 until 3) {
            val k = frac(t * 0.35 + num(i) / 3)
            p.ring(0.0, 0.0, 60 + 110 * k, 3.0, B, 0.6 * (1 - k), 0.0, 1.0)
        }
        p.glow(0.0, 0.0, 190.0, A, 0.5)
        dust(p, t * 6, 60, 30.0, 165.0, W, 0.9)
        barbell(p, 0.0, 0.12 + 0.05 * sin(t * 2.2), A, B)
    }

    // Stress monitor
    private fun sm1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        for (i in 0 until 4) {
            val k = frac(t * 0.22 + num(i) / 4)
            p.ring(0.0, 0.0, 40 + 125 * k, 2.0, A, 0.6 * (1 - k), 0.0, 1.0)
        }
        p.glow(0.0, 0.0, 150.0, A, 0.45)
        p.disc(0.0, 0.0, 76.0, A, 0.35)
        beat(p, -165.0, 165.0, 0.0, 52.0, frac(t * 0.42), 4.5, W)
    }
    private fun sm2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 20.0, 180.0, A, 0.3)
        val v = ease(a) * (0.5 + 0.34 * sin(t * 0.7) + 0.08 * sin(t * 2.1))
        for (i in 0 until 41) {
            val k = num(i) / 40
            val g = (-0.33 + 0.66 * k) * TAU
            val near = ease(1 - abs(k - v) * 7)
            val c = pick2(k < 0.34, BLUE, pick2(k < 0.67, GREEN, 0xFF9A4A))
            val q31 = sin(g) * (104 - 9 * near)
            val q32 = 24 - cos(g) * (104 - 9 * near)
            val q33 = sin(g) * (128 + 12 * near)
            val q34 = 24 - cos(g) * (128 + 12 * near)
            p.line(q31, q32, q33, q34, 4.5, c, 0.35 + 0.65 * near)
        }
        val g = (-0.33 + 0.66 * v) * TAU
        p.line(0.0, 24.0, sin(g) * 82, 24 - cos(g) * 82, 6.0, W, 1.0)
        p.glow(0.0, 24.0, 46.0, W, 0.35)
        p.dot(0.0, 24.0, 12.0, W, 1.0)
        p.dot(0.0, 24.0, 5.0, K, 1.0)
    }
    private fun sm3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 190.0, A, 0.28)
        for (i in 0 until 5) { p.line(-160.0, -80 + num(i) * 40, 160.0, -80 + num(i) * 40, 1.0, W, 0.08) }
        for (i in 0 until 81) { val x = -160 + num(i) * 4; p.to(x, wave(x, t)) }
        p.to(160.0, 130.0)
        p.to(-160.0, 130.0)
        p.fade(A, 0.42, -70.0, 120.0)
        for (i in 0 until 81) { val x = -160 + num(i) * 4; p.to(x, wave(x, t)) }
        p.stroke(4.0, A, 1.0)
        val hot = ease((-wave(70.0, t) - 12) / 34)
        p.line(70.0, wave(70.0, t), 70.0, 130.0, 1.5, W, 0.35)
        p.glow(70.0, wave(70.0, t), 62.0, pick2(hot > 0.5, 0xFF9A4A, W), 0.75)
        p.dot(70.0, wave(70.0, t), 11.0, pick2(hot > 0.5, 0xFF9A4A, W), 1.0)
        p.dot(70.0, wave(70.0, t), 4.5, K, 1.0)
    }
    private fun wave(x: Double, t: Double): Double {
        val one = sin(x * 0.028 + t * 0.9) * 32
        val two = sin(x * 0.061 + t * 1.3) * 16
        return one + two - 6
    }
    private fun sm4(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val k = ease(0.5 - 0.5 * cos(t * 0.9))
        p.glow(0.0, 0.0, 110 + 80 * k, A, 0.55)
        for (i in 0 until 8) {
            val g = num(i) / 8 * TAU + t * 0.08
            val r = (18 + 48 * k) * ease(a * 1.5)
            p.petal(sin(g) * r, -cos(g) * r, 40 + 24 * k, A, 0.3)
        }
        p.glow(0.0, 0.0, 40 + 20 * k, W, 0.8)
        p.dot(0.0, 0.0, 9 + 5 * k, W, 1.0)
        p.ring(0.0, 0.0, 150.0, 3.0, W, 0.1, 0.0, 1.0)
        p.ring(0.0, 0.0, 150.0, 3.0, W, 0.85, 0.0, frac(t * 0.9 / TAU))
    }
    private fun sm5(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        stars(p, t, 0.8)
        p.glow(0.0, 20.0, 180.0, A, 0.25)
        for (i in 0 until 13) {
            val bell = pow(sin((num(i) + 1.4) / 14 * 3.14), 2.0)
            val tall = 22 + 105 * bell * (0.6 + 0.4 * rnd(i + 4))
            val h = (tall + 5 * sin(t * 1.6 + num(i))) * ease(a * 2 - num(i) * 0.08)
            val c = pick2(h > 88, 0xFF9A4A, pick2(h > 48, GREEN, BLUE))
            p.beam(-132 + num(i) * 22, 62 - h / 2, 12.0, max(12.0, h), 6.0, c, 0.95)
        }
        moon(p, 112.0, -112.0, 20.0, W, 0.95)
        hills(p, t, 92.0, A)
    }

    // Coach
    private fun voice(p: Pen, t: Double, y: Double, s: Double) {
        p.glow(-18 * sin(t * 0.7), y - 10, 120 * s, 0x7B5CFF, 0.65)
        p.glow(26 * cos(t * 0.6), y + 16, 105 * s, 0x3FA9FF, 0.55)
        p.glow(14 * sin(t * 0.9 + 1), y + 4, 85 * s, 0xFF5ED0, 0.45)
        for (k in 0 until 4) {
            for (i in 0 until 49) {
                val g = num(i) / 48 * TAU
                val r1 = 6 * sin(g * 3 + t * 1.1 + num(k))
                val r2 = 4 * sin(g * 5 - t * 0.9 + num(k) * 2)
                val r = s * (62 + num(k) * 7 + r1 + r2)
                p.to(sin(g) * r, y - cos(g) * r)
            }
            p.stroke(pick(k == 0, 3.0, 1.5), pick2(k == 0, W, 0xB9A6FF), pick(k == 0, 0.95, 0.45 - 0.09 * num(k)))
        }
    }
    private fun co1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        voice(p, t, 0.0, 1 + 0.03 * sin(t * 1.5))
        dust(p, t, 46, 20.0, 155.0, W, 0.85)
    }
    private fun co2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        voice(p, t, -62.0, 0.6)
        p.glass(0.0, 88.0, 290.0, 62.0, 31.0, A, 0.8)
        p.bar(36.0, 88.0, 150.0, 7.0, 3.5, W, 0.25)
        val k = pulse(t * 0.36, 0.2)
        p.ring(-112.0, 88.0, 22 + 24 * frac(t * 0.36), 2.5, W, 0.8 * (1 - frac(t * 0.36)), 0.0, 1.0)
        p.glow(-112.0, 88.0, 50.0, A, 0.7)
        p.ball(-112.0, 88.0, 21 + 2 * k, A, 1.0)
        p.line(-121.0, 88.0, -103.0, 88.0, 4.0, W, 1.0)
        p.line(-112.0, 79.0, -112.0, 97.0, 4.0, W, 1.0)
    }
    private fun co3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        voice(p, t, -72.0, 0.55)
        p.glass(0.0, 78.0, 290.0, 62.0, 31.0, A, 0.8)
        val n = frac(t / 4) * 1.35
        for (i in 0 until 5) {
            val q35 = -100 + num(i) * 42 + 4
            val q36 = 0.9 * ease((n * 5 - num(i)) * 2)
            p.bar(q35, 78.0, 32.0, 8.0, 4.0, W, q36)
        }
        p.bar(-118 + 212 * unit(n), 78.0, 3.0, 28.0, 1.5, A, pick(frac(t * 1.6) < 0.6, 1.0, 0.15))
    }
    private fun co4(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.4)
        for (i in 0 until 29) {
            val e = pow(cos(num(i - 14) / 14 * 1.45), 2.0)
            val m1 = sin(t * 2.3 + num(i) * 0.7)
            val m2 = sin(t * 1.1 + num(i) * 0.31)
            val q37 = 118 * e * (0.35 + 0.65 * abs(m1 * m2))
            val h = 12 + q37
            p.beam(-154 + num(i) * 11, 0.0, 5.0, h, 2.5, pick2(i % 3 == 0, 0x3FA9FF, pick2(i % 3 == 1, A, 0xFF5ED0)), 0.95)
        }
    }
    private fun bubbles(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.32)
        val k = frac(t / 7) * 5
        for (i in 0 until 4) {
            val side = pick(i % 2 == 0, -1.0, 1.0)
            val on = ease((k - num(i) * 0.7) * 2.5)
            val y = -102 + num(i) * 68 + 14 * (1 - on)
            val w = 168 - 34 * rnd(i + 2)
            p.glass(side * (140 - w / 2), y, w, 52.0, 20.0, pick2(i % 2 == 0, W, A), on * pick(i % 2 == 0, 0.6, 1.0))
            val q39 = side * (140 - w / 2) - 8
            p.bar(q39, y - 8, w - 56, 6.0, 3.0, W, 0.8 * on)
            val q40 = side * (140 - w / 2) - 26
            p.bar(q40, y + 8, w - 92, 6.0, 3.0, W, 0.4 * on)
        }
    }
    private fun co5(p: Pen, t: Double, a: Double, A: Int, B: Int) { bubbles(p, t, a, A, B) }

    // Coach memory
    private fun cm1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.3)
        for (i in 0 until 61) { val k = num(i) / 60 * ease(a); p.to(-140 + 280 * k, road(k)) }
        p.stroke(4.0, A, 0.9)
        for (i in 0 until 5) {
            val k = num(i) / 4
            val on = pulse(t * 0.22 - k * 0.8, 0.13)
            p.glow(-140 + 280 * k, road(k), 50.0, A, on * ease(a * 3 - k * 2))
            val q41 = (0.4 + 0.6 * on) * ease(a * 3 - k * 2)
            p.disc(-140 + 280 * k, road(k), 13 + 8 * on, A, q41)
            p.dot(-140 + 280 * k, road(k), 5.0, W, ease(a * 3 - k * 2))
        }
        val k = ease(frac(t * 0.22))
        p.glow(-140 + 280 * k, road(k), 34.0, W, 0.8)
        p.dot(-140 + 280 * k, road(k), 7.0, W, 1.0)
    }
    private fun road(k: Double): Double { return 86 - 172 * k + 34 * sin(k * TAU * 1.1) }
    private fun cm2(p: Pen, t: Double, a: Double, A: Int, B: Int) { bubbles(p, t, a, A, B) }
    private fun cm3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.3)
        for (i in 0 until 3) {
            val y = -76 + num(i) * 76
            val on = ease((sin(t * 0.9 - num(i) * 1.6) + 0.35) * 5)
            val q42 = 40 * (1 - ease(a * 1.8 - num(i) * 0.25))
            p.glass(q42, y, 280.0, 60.0, 16.0, pick2(on > 0.5, A, W), 0.4 + 0.6 * on)
            p.bar(-68.0, y - 7, 88.0, 7.0, 3.5, W, 0.8)
            p.bar(-80.0, y + 9, 62.0, 5.0, 2.5, W, 0.35)
            p.bar(94.0, y, 56.0, 30.0, 15.0, W, 0.14)
            p.bar(94.0, y, 56.0, 30.0, 15.0, A, on)
            p.dot(81 + 26 * on, y, 12.0, W, 1.0)
        }
    }

    // Cycle insights
    private fun hc1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.35)
        for (i in 0 until 28) {
            val g = num(i) / 28 * TAU
            val k = pulse(t * 0.07 - num(i) / 28, 0.16)
            val r = 126.0
            p.glow(sin(g) * r, -cos(g) * r, 26.0, A, 0.8 * k)
            val q43 = 4 + 6 * k + 3 * pulse(num(i) / 28 - 0.5, 0.15)
            val q44 = (0.35 + 0.65 * k) * ease(a * 3 - num(i) / 14)
            p.dot(sin(g) * r, -cos(g) * r, q43, pick2(i < 5, A, pick2(i > 11 && i < 17, B, W)), q44)
        }
        p.ball(0.0, 0.0, 58 + 3 * sin(t), A, 1.0)
        moon(p, 0.0, 0.0, 30.0, W, 0.95)
    }
    private fun hc2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.35)
        dust(p, t, 50, 90.0, 160.0, A, 0.9)
        val k = ease(a * 1.6 - 0.5)
        p.ring(0.0, -34 - 16 * (1 - k), 36.0, 11.0, 0xE6E9EC, 0.95, -0.25, 0.25)
        p.line(-36.0, -36 - 16 * (1 - k), -36.0, -8.0, 11.0, 0xE6E9EC, 0.95)
        p.line(36.0, -36 - 16 * (1 - k), 36.0, -20 - 16 * (1 - k), 11.0, 0xE6E9EC, 0.95)
        p.glass(0.0, 34.0, 124.0, 100.0, 22.0, A, 1.0)
        p.glow(0.0, 32.0, 44.0, A, 0.5 + 0.4 * sin(t * 2))
        p.dot(0.0, 26.0, 10.0, W, 1.0)
        p.line(0.0, 28.0, 0.0, 50.0, 7.0, W, 1.0)
    }
    private fun hc3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 190.0, A, 0.3)
        for (k in 0 until 3) {
            for (i in 0 until 81) { val x = -160 + num(i) * 4; p.to(x, hormone(x, k, t)) }
            p.to(160.0, 110.0)
            p.to(-160.0, 110.0)
            p.fade(pick2(k == 1, B, A), 0.22, -60.0, 105.0)
            for (i in 0 until 81) { val x = -160 + num(i) * 4; p.to(x, hormone(x, k, t)) }
            p.stroke(pick(k == 2, 2.0, 4.0), pick2(k == 0, A, pick2(k == 1, B, W)), pick(k == 2, 0.45, 1.0))
        }
        val x = -160 + 320 * frac(t * 0.1)
        p.line(x, -110.0, x, 110.0, 1.5, W, 0.3)
        p.dot(x, hormone(x, 0, t), 8.0, A, 1.0)
        p.dot(x, hormone(x, 1, t), 8.0, B, 1.0)
    }
    private fun hormone(x: Double, k: Int, t: Double): Double {
        val c = pick(k == 0, -30.0, pick(k == 1, 62.0, 10.0))
        val w = pick(k == 0, 40.0, pick(k == 1, 52.0, 90.0))
        val top = pick(k == 0, 135.0, pick(k == 1, 100.0, 46.0))
        val bump = exp(-(x - c) * (x - c) / (2 * w * w))
        return 70 - top * bump + 4 * sin(x * 0.05 + t)
    }
    private fun hc4(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 190.0, A, 0.45)
        for (k in 0 until 2) {
            for (i in 0 until 8) {
                val g = (num(i) + 0.5 * num(k)) / 8 * TAU + 0.05 * sin(t * 0.6)
                val open = ease(a * 1.4) * (1 + 0.04 * sin(t + num(k)))
                val l = pick(k == 0, 128.0, 84.0) * open
                for (j in 0 until 25) {
                    val u = num(j) / 24
                    val v = pick(u < 0.5, u * 2, 2 - u * 2)
                    val side = pick(u < 0.5, 1.0, -1.0) * sin(v * 3.1416) * l * 0.21
                    val q45 = sin(g) * v * l + cos(g) * side
                    val q46 = -cos(g) * v * l + sin(g) * side
                    p.to(q45, q46)
                }
                p.fill(pick2(k == 0, A, 0xFFB3CF), pick(k == 0, 0.42, 0.55))
            }
        }
        p.glow(0.0, 0.0, 50.0, GOLD, 0.9)
        p.dot(0.0, 0.0, 14.0, 0xFFE2A0, 1.0)
        dust(p, t, 36, 40.0, 160.0, 0xFFE2A0, 0.9)
    }

    // Strain & recovery
    private fun dial(p: Pen, t: Double, k: Double, c: Int) {
        p.glow(0.0, 0.0, 185.0, c, 0.32)
        p.disc(0.0, 0.0, 100.0, c, 0.2)
        p.ring(0.0, 0.0, 122.0, 17.0, W, 0.08, 0.0, 1.0)
        p.ring(0.0, 0.0, 122.0, 17.0, c, 1.0, 0.0, k)
        p.glow(sin(k * TAU) * 122, -cos(k * TAU) * 122, 42.0, c, 0.9)
        p.dot(sin(k * TAU) * 122, -cos(k * TAU) * 122, 5.0, W, 1.0)
        dust(p, t, 40, 30.0, 104.0, c, 0.85)
    }
    private fun sv1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val v = 0.5 - 0.46 * cos(t * 0.62)
        dial(p, t, max(0.03, v * ease(a * 1.5)), pick2(v < 0.34, RED, pick2(v < 0.67, YELLOW, GREEN)))
        heart(p, 0.0, 2.0, 27 + 3 * pulse(t, 0.25))
        p.fill(W, 0.95)
    }
    private fun sv2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        dial(p, t, ease(a) * (0.7 + 0.05 * sin(t)), BLUE)
        beat(p, -84.0, 84.0, 0.0, 34.0, frac(t * 0.6), 4.5, W)
    }
    private fun sv3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val s = 12 * sin(t * 0.8)
        p.glow(-52.0, 0.0, 130.0, GREEN, 0.35)
        p.glow(52.0, 0.0, 130.0, BLUE, 0.35)
        p.petal(-46 * ease(a * 1.5), s, 78.0, GREEN, 0.4)
        p.petal(46 * ease(a * 1.5), -s, 78.0, BLUE, 0.4)
        p.glow(0.0, 0.0, 56.0, W, 0.6)
        p.dot(0.0, 0.0, 9.0, W, 1.0)
        p.line(-130.0, 118 + s * 0.6, 130.0, 118 - s * 0.6, 4.0, W, 0.7)
        p.to(0.0, 122.0)
        p.to(-13.0, 146.0)
        p.to(13.0, 146.0)
        p.fill(W, 0.7)
    }
    private fun sv4(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, BLUE, 0.3)
        p.ring(0.0, 0.0, 122.0, 17.0, W, 0.08, 0.0, 1.0)
        p.ring(0.0, 0.0, 122.0, 25.0, W, 0.22, 0.56, 0.7)
        val k = ease(a) * (0.62 + 0.035 * sin(t * 1.1))
        p.ring(0.0, 0.0, 122.0, 17.0, BLUE, 1.0, 0.0, k)
        p.glow(sin(k * TAU) * 122, -cos(k * TAU) * 122, 48.0, W, 0.8)
        for (i in 0 until 3) { p.ring(0.0, 0.0, 20 + num(i) * 24, 4.0, W, 0.9 - 0.28 * num(i), 0.0, 1.0) }
        p.dot(0.0, 0.0, 8.0, W, 1.0)
        dust(p, t, 24, 84.0, 110.0, BLUE, 0.8)
    }

    // Lab
    private fun lb1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 20.0, 180.0, A, 0.35)
        for (i in 0 until 15) {
            val k = frac(t * (0.16 + 0.12 * rnd(i)) + rnd(i + 20))
            val y = 92 - 245 * k
            val q47 = (rnd(i + 5) - 0.5) * pick(y > 0, 100.0, 24.0)
            val q48 = 5 * sin(t * 2 + num(i))
            val q49 = q47 + q48
            val q50 = 3 + 7 * rnd(i + 9)
            p.bubble(q49, y, q50, A, ease((1 - k) * 4))
        }
        for (i in 0 until 21) {
            val x = -72 + num(i) * 7.2
            p.to(x, 30 + 4 * sin(x * 0.07 + t * 2))
        }
        p.to(94.0, 88.0)
        p.to(80.0, 110.0)
        p.to(-80.0, 110.0)
        p.to(-94.0, 88.0)
        p.fade(A, 0.95, 20.0, 125.0)
        p.to(-24.0, -120.0)
        p.to(-24.0, -46.0)
        p.to(-98.0, 88.0)
        p.to(-82.0, 114.0)
        p.to(82.0, 114.0)
        p.to(98.0, 88.0)
        p.to(24.0, -46.0)
        p.to(24.0, -120.0)
        p.stroke(5.0, W, 0.8)
        p.line(-34.0, -122.0, 34.0, -122.0, 7.0, W, 0.9)
        p.line(-52.0, 40.0, -74.0, 80.0, 4.0, W, 0.5)
    }
    private fun lb2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 190.0, A, 0.28)
        for (k in 0 until 9) {
            val best = k == 4
            for (i in 0 until 41) {
                val u = num(i) / 40
                val q51 = 18 * sin(u * 9)
                val sway = 0.8 + 0.3 * sin(t * 0.7 + num(k))
                val q52 = (num(k) - 4) * 21 * u * sway
                val q53 = 60 - 115 * u + q51 + q52
                p.to(-155 + 310 * u, q53)
            }
            p.stroke(pick(best, 5.0, 1.8), pick2(best, A, W), pick(best, 1.0, 0.22))
        }
        val u = 0.5 - 0.5 * cos(t * 0.6)
        val q54 = 60 - 115 * u + 18 * sin(u * 9)
        p.glow(-155 + 310 * u, q54, 50.0, A, 1.0)
        val q55 = 60 - 115 * u + 18 * sin(u * 9)
        p.dot(-155 + 310 * u, q55, 9.0, W, 1.0)
    }
    private fun lb3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 190.0, A, 0.28)
        val gap = 34 * (0.5 + 0.5 * cos(t * 0.6))
        for (i in 0 until 17) {
            val x = -152 + num(i) * 19
            p.line(x, wave(x, t * 0.4) - gap / 2, x, wave(x, t * 0.4) + gap / 2, 2.0, W, 0.2)
        }
        for (i in 0 until 81) { val x = -160 + num(i) * 4; p.to(x, wave(x, t * 0.4) - gap / 2) }
        p.stroke(5.0, A, 1.0)
        for (i in 0 until 81) { val x = -160 + num(i) * 4; p.to(x, wave(x, t * 0.4) + gap / 2) }
        p.stroke(4.0, W, 0.75)
        for (i in 0 until 4) { val x = -114 + num(i) * 76; p.dot(x, wave(x, t * 0.4) - gap / 2, 7.0, W, 1.0) }
    }
    private fun box(p: Pen, t: Double, a: Double, A: Int, down: Double) {
        p.glow(0.0, 30.0, 180.0, A, 0.38)
        for (i in 0 until 3) {
            val k = frac(t * 0.3 + num(i) / 3)
            val y = mix(-150.0, 20.0, pick(down > 0, k, 1 - k))
            p.glass(num(i - 1) * 20, y, 84.0, 56.0, 10.0, A, 0.9 * ease(min(k, 1 - k) * 4))
            p.bar(num(i - 1) * 20, y - 8, 50.0, 5.0, 2.5, W, 0.7 * ease(min(k, 1 - k) * 4))
            val q56 = num(i - 1) * 20 - 8
            val q57 = 0.4 * ease(min(k, 1 - k) * 4)
            p.bar(q56, y + 6, 34.0, 5.0, 2.5, W, q57)
        }
        p.glass(0.0, 80.0, 220.0, 100.0, 24.0, A, 1.0)
        p.line(-34.0, 36.0, 34.0, 36.0, 6.0, W, 0.85)
        check(p, 0.0, 82.0, 17.0, unit(frac(t * 0.3) * 3), W, ease((1 - frac(t * 0.3)) * 5))
    }
    private fun lb4(p: Pen, t: Double, a: Double, A: Int, B: Int) { box(p, t, a, A, 1.0) }

    // Nutrition
    private fun nu1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.32)
        p.disc(0.0, 0.0, 118.0, W, 0.5)
        p.ring(0.0, 0.0, 84.0, 2.0, W, 0.2, 0.0, 1.0)
        val s = t * 0.02
        p.ring(0.0, 0.0, 118.0, 9.0, GREEN, 1.0, s, s + 0.42 * ease(a * 1.6))
        p.ring(0.0, 0.0, 118.0, 9.0, A, 1.0, s + 0.46, s + 0.46 + 0.24 * ease(a * 1.6 - 0.2))
        p.ring(0.0, 0.0, 118.0, 9.0, GOLD, 1.0, s + 0.74, s + 0.74 + 0.22 * ease(a * 1.6 - 0.4))
        p.ball(-26.0, 14.0, 30.0, RED, 1.0)
        p.ball(28.0, 20.0, 26.0, GOLD, 1.0)
        p.ball(4.0, -24.0, 28.0, 0x4FCB6A, 1.0)
        for (i in 0 until 3) {
            for (j in 0 until 13) {
                val k = num(j) / 12
                val q58 = 6 * sin(k * 6 + t * 1.6 + num(i))
                val q59 = -22 + num(i) * 22 + q58
                p.to(q59, -62 - 52 * k)
            }
            p.stroke(3.0, W, 0.3 + 0.15 * sin(t + num(i) * 2))
        }
    }
    private fun nu2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.3)
        val k = 0.5 - 0.5 * cos(t * 1.4)
        for (i in 0 until 23) {
            val w = 2 + 6 * rnd(i + 3)
            val x = -88 + num(i) * 8
            p.bar(x, 0.0, w, 112.0, 1.0, W, 0.5 + 0.5 * ease(1 - abs(k - num(i) / 22) * 5))
        }
        for (i in 0 until 4) {
            val x = pick(i % 2 == 0, -1.0, 1.0) * (122 + 4 * sin(t * 2))
            val y = pick(i < 2, -1.0, 1.0) * (92 + 4 * sin(t * 2))
            p.to(x, y * 0.62)
            p.to(x, y)
            p.to(x * 0.72, y)
            p.stroke(7.0, A, 1.0)
        }
        val x = -100 + 200 * k
        p.glow(x, 0.0, 60.0, A, 0.8)
        p.line(x, -76.0, x, 76.0, 4.0, A, 1.0)
    }
    private fun nu3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 185.0, A, 0.35)
        for (i in 0 until 3) {
            val r = 128 - num(i) * 32
            val c = pick2(i == 0, A, pick2(i == 1, GOLD, GREEN))
            val k = ease(a * 1.5 - num(i) * 0.15) * (0.82 - 0.14 * num(i) + 0.03 * sin(t + num(i)))
            p.ring(0.0, 0.0, r, 20.0, c, 0.16, 0.0, 1.0)
            p.ring(0.0, 0.0, r, 20.0, c, 1.0, 0.0, k)
            p.glow(sin(k * TAU) * r, -cos(k * TAU) * r, 32.0, c, 0.9)
        }
        p.glow(0.0, 0.0, 40.0, W, 0.4)
        drop(p, 0.0, 0.0, 16.0)
        p.fill(W, 0.95)
    }
    private fun nu4(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(-94.0, 0.0, 120.0, A, 0.4)
        p.glow(94.0, 0.0, 120.0, 0x6F8BFF, 0.4)
        for (k in 0 until 3) {
            for (i in 0 until 31) {
                val u = num(i) / 30
                val q60 = sin(u * 3.1416) * (num(k) - 1) * 52
                val q61 = 5 * sin(u * 7 + t * 1.5)
                val q62 = q60 + q61
                p.to(-94 + 188 * u, q62)
            }
            p.stroke(2.0, W, 0.25)
            for (j in 0 until 3) {
                val u = frac(t * 0.24 + num(j) / 3 + num(k) * 0.13)
                val q63 = sin(u * 3.1416) * (num(k) - 1) * 52
                val q64 = 5 * sin(u * 7 + t * 1.5)
                val q65 = q63 + q64
                p.dot(-94 + 188 * u, q65, 4.5, pick2(u < 0.5, A, 0x9DB1FF), sin(u * 3.1416))
            }
        }
        p.disc(-94.0, 0.0, 50.0, A, 1.0)
        p.line(-107.0, -22.0, -107.0, 24.0, 5.0, W, 1.0)
        p.line(-114.0, -22.0, -114.0, -8.0, 3.0, W, 1.0)
        p.line(-100.0, -22.0, -100.0, -8.0, 3.0, W, 1.0)
        p.line(-114.0, -7.0, -100.0, -7.0, 3.0, W, 1.0)
        p.line(-80.0, -22.0, -80.0, 24.0, 5.0, W, 1.0)
        p.line(-76.0, -20.0, -76.0, 0.0, 6.0, W, 1.0)
        p.disc(94.0, 0.0, 50.0, 0x6F8BFF, 1.0)
        moon(p, 94.0, 0.0, 24.0, W, 1.0)
    }

    // Ramadan
    private fun ra1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        stars(p, t, 0.9)
        p.glow(-20.0, -30.0, 170.0, A, 0.4)
        moon(p, -28.0, -28.0, 82.0, 0xFFD98A, 1.0)
        val g = 0.09 * sin(t * 1.1)
        val x = 82 + sin(g) * 90
        p.line(82.0, -165.0, x, -62.0, 1.5, 0xFFD98A, 0.8)
        p.glow(x, -30.0, 74.0, GOLD, 0.65 + 0.12 * sin(t * 5))
        p.to(x - 10, -62.0)
        p.to(x + 10, -62.0)
        p.to(x + 19, -44.0)
        p.to(x + 19, -14.0)
        p.to(x + 10, 2.0)
        p.to(x - 10, 2.0)
        p.to(x - 19, -14.0)
        p.to(x - 19, -44.0)
        p.to(x - 10, -62.0)
        p.stroke(3.0, 0xFFD98A, 1.0)
        p.dot(x, -28.0, 8.0, 0xFFF2CF, 1.0)
        hills(p, t, 70.0, A)
    }
    private fun ra2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        stars(p, t, 0.6)
        p.arc(0.0, 60.0, 130.0, 3.0, W, 0.18, -0.25, 0.25)
        val k = frac(t * 0.16)
        p.arc(0.0, 60.0, 130.0, 5.0, A, 1.0, -0.25, -0.25 + 0.5 * k)
        val g = (-0.25 + 0.5 * k) * TAU
        p.glow(sin(g) * 130, 60 - cos(g) * 130, 90.0, GOLD, 0.8)
        p.dot(sin(g) * 130, 60 - cos(g) * 130, 17.0, 0xFFE2A0, 1.0)
        moon(p, -130.0, 60.0, 15.0, W, 0.95)
        moon(p, 130.0, 60.0, 15.0, 0xFFD98A, 0.95)
        hills(p, t, 80.0, A)
    }
    private fun ra3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        dial(p, t, ease(a) * (0.76 + 0.03 * sin(t)), GOLD)
        moon(p, 0.0, 0.0, 44.0, 0xFFE2A0, 1.0)
    }

    // Import
    private fun im1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        // A stream of days pouring in.
        p.glow(0.0, 0.0, 180.0, A, 0.35)
        for (i in 0 until 90) {
            val k = frac(t * (0.1 + 0.08 * rnd(i)) + rnd(i + 90))
            val g = (rnd(i + 30) + k * 0.6) * TAU
            val r = 165 * (1 - k) + 44
            val q66 = 1 + 3 * rnd(i + 60)
            val q67 = ease(k * 4) * ease((1 - k) * 6)
            p.dot(sin(g) * r, -cos(g) * r, q66, pick2(i % 4 == 0, W, A), q67)
        }
        p.ball(0.0, 0.0, 50 + 2 * sin(t * 2), A, 1.0)
        val d = 4 * sin(t * 2.4)
        p.line(0.0, -22 + d, 0.0, 18 + d, 6.0, W, 1.0)
        p.to(-15.0, 4 + d)
        p.to(0.0, 19 + d)
        p.to(15.0, 4 + d)
        p.stroke(6.0, W, 1.0)
    }
    private fun im2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.35)
        val y = 5 * sin(t * 1.2)
        p.glass(0.0, 8 + y, 230.0, 156.0, 22.0, A, 1.0)
        p.to(-108.0, -58 + y)
        p.to(0.0, 26 + y)
        p.to(108.0, -58 + y)
        p.stroke(5.0, W, 0.75)
        val k = pulse(t * 0.4, 0.2)
        val q68 = 20 + 24 * frac(t * 0.4)
        val q69 = 0.8 * (1 - frac(t * 0.4))
        p.ring(112.0, -66 + y, q68, 2.5, GREEN, q69, 0.0, 1.0)
        p.ball(112.0, -66 + y, 20 + 2 * k, 0x12B96A, ease(a * 2 - 0.8))
        check(p, 112.0, -66 + y, 8.0, ease(a * 2 - 1), W, ease(a * 2 - 1))
        dust(p, t, 26, 130.0, 165.0, W, 0.6)
    }
    private fun im3(p: Pen, t: Double, a: Double, A: Int, B: Int) { box(p, t, a, A, 1.0) }

    // Wateen Age
    private fun wa1(p: Pen, t: Double, a: Double, A: Int, B: Int) { sheets(p, t, a, A, 6) }
    private fun wa2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        // A speedometer of ticks, bent round a drum.
        p.glow(0.0, 0.0, 180.0, A, 0.35)
        val v = 0.22 * sin(t * 0.7)
        for (i in 0 until 25) {
            val g = (num(i) - 12) / 12 * 1.45
            val x = sin(g) * 150
            val near = ease(1 - abs(g - v * 3) * 3.4)
            val h = 62 * cos(g) + 26
            val q70 = -h * (0.72 + 0.5 * near)
            val q71 = h * (0.72 + 0.5 * near)
            val q72 = 3 + 6 * cos(g) + 3 * near
            val q73 = 0.1 + 0.35 * cos(g) + 0.6 * near
            p.line(x, q70, x, q71, q72, pick2(near > 0.5, A, W), q73)
        }
        val x = sin(v * 3) * 150
        p.to(x, 118.0)
        p.to(x - 10, 134.0)
        p.to(x + 10, 134.0)
        p.fill(A, 1.0)
        p.glow(x, 0.0, 80.0, A, 0.7)
    }

    // Home
    private fun td1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        for (i in 0 until 3) {
            val c = pick2(i == 0, 0x9DB2D6, pick2(i == 1, GREEN, BLUE))
            val x = -106 + num(i) * 106
            val y = 10 * sin(t * 0.8 + num(i) * 1.1)
            val r = pick(i == 1, 52.0, 40.0)
            val part = pick(i == 0, 0.84, pick(i == 1, 0.72, 0.56)) + 0.03 * sin(t * 0.9 + num(i))
            val q80 = ease(a * 1.6 - num(i) * 0.2)
            p.glow(x, y, r * 2, c, 0.35)
            p.ring(x, y, r, 11.0, W, 0.09, 0.0, 1.0)
            p.ring(x, y, r, 11.0, c, 1.0, 0.0, max(0.02, part * q80))
            if (i == 0) { moon(p, x, y, 13.0, W, 0.95) }
            if (i == 1) {
                heart(p, x, y + 1, 17 + 2 * pulse(t, 0.25))
                p.fill(W, 0.95)
            }
            if (i == 2) {
                p.to(x + 4, y - 17)
                p.to(x - 11, y + 3)
                p.to(x - 1, y + 3)
                p.to(x - 4, y + 17)
                p.to(x + 11, y - 3)
                p.to(x + 1, y - 3)
                p.fill(W, 0.95)
            }
        }
    }
    private fun td2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val k = frac(t * 0.3)
        val go = ease(k * 2.6 - 1.4)
        p.glow(0.0, 0.0, 180.0, A, 0.35)
        for (i in 0 until 4) {
            val d = 3 - i
            val deep = num(d) - pick(d > 0, go, 0.0)
            val x = pick(d == 0, -330 * go, 0.0)
            val q81 = deep * 26 * ease(a)
            val y = 26 - q81
            val w = 250 - deep * 24
            val q82 = pick(d == 3, go, 1.0)
            val c = pick2(d % 2 == 0, A, B)
            p.bar(x, y, w, 118.0, 20.0, K, 0.9 * q82)
            p.glass(x, y, w, 118.0, 20.0, c, 0.5 * q82)
            if (d < 2) {
                val o = pick(d == 0, 1.0, go)
                p.disc(x - w / 2 + 38, y - 22, 17.0, c, 0.9 * o)
                p.bar(x + 12, y - 28, 120.0, 9.0, 4.5, W, 0.9 * o)
                p.bar(x - 8, y - 10, 80.0, 7.0, 3.5, W, 0.4 * o)
                p.bar(x, y + 24, w - 44, 10.0, 5.0, W, 0.12 * o)
                val q83 = (w - 44) * 0.62
                p.bar(x - (w - 44 - q83) / 2, y + 24, q83, 10.0, 5.0, c, o)
            }
        }
    }
    private fun td3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val step = floor(t * 0.5) + ease(frac(t * 0.5) * 2.4 - 1.4)
        p.glow(0.0, 0.0, 170.0, B, 0.3)
        for (i in 0 until 7) {
            val at = num(i) - 3 + frac(step)
            val near = ease(1 - abs(at))
            val x = at * 66
            val id = num(i) - floor(step)
            val part = 0.35 + 0.55 * frac(sin(id * 7.3 + 2) * 91.7)
            val r = 23 + 27 * near
            val c = pick2(part < 0.5, YELLOW, GREEN)
            val q84 = ease(a) * (1 - 0.24 * abs(at))
            p.glow(x, 0.0, r * 2, c, 0.5 * near)
            p.ring(x, 0.0, r, 6 + 6 * near, W, 0.1 * q84, 0.0, 1.0)
            p.ring(x, 0.0, r, 6 + 6 * near, c, q84, 0.0, part)
        }
        val nudge = 5 * pulse(t * 0.5 - 0.6, 0.3)
        p.to(-92 - nudge, 88.0)
        p.to(-104 - nudge, 100.0)
        p.to(-92 - nudge, 112.0)
        p.stroke(5.0, W, 0.95)
        p.to(92.0, 88.0)
        p.to(104.0, 100.0)
        p.to(92.0, 112.0)
        p.stroke(5.0, W, 0.35)
        p.bar(0.0, 100.0, 92.0, 11.0, 5.5, W, 0.5)
    }

    // Recovery
    private fun rc1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val e = ease(a)
        p.glow(0.0, 0.0, 150.0, GREEN, 0.3)
        p.ring(0.0, 0.0, 62.0, 13.0, W, 0.08, 0.0, 1.0)
        p.ring(0.0, 0.0, 62.0, 13.0, GREEN, 1.0, 0.0, max(0.02, 0.78 * e))
        for (i in 0 until 3) {
            val g = (num(i) / 3 + t * 0.018) * TAU
            val x = sin(g) * 116 * e
            val y = -cos(g) * 116 * e
            for (j in 0 until 3) {
                val k = frac(t * 0.45 + num(j) / 3 + num(i) * 0.21)
                val q85 = 0.72 - 0.16 * k
                p.dot(x * q85, y * q85, 2.6, W, 0.8 * pulse(k - 0.5, 0.5))
            }
            p.disc(x, y, 34.0, pick2(i == 0, A, pick2(i == 1, RED, BLUE)), 0.5)
            if (i == 0) {
                p.to(x - 21, y)
                p.to(x - 9, y)
                p.to(x - 4, y - 14)
                p.to(x + 4, y + 11)
                p.to(x + 8, y)
                p.to(x + 21, y)
                p.stroke(3.2, W, 0.75 + 0.25 * pulse(t, 0.25))
            }
            if (i == 1) {
                heart(p, x, y + 1, 13 + 1.6 * pulse(t, 0.25))
                p.fill(W, 0.95)
            }
            if (i == 2) { moon(p, x - 1, y, 15.0, W, 0.95) }
        }
        p.dot(0.0, 0.0, 7 + 1.5 * pulse(t * 0.5, 0.4), W, 1.0)
    }
    private fun rc2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val e = ease(a)
        p.glow(0.0, 0.0, 158.0, GREEN, 0.16)
        p.bar(0.0, 0.0, 300.0, 86 * e, 2.0, GREEN, 0.16)
        p.line(-150.0, -43 * e, 150.0, -43 * e, 1.6, GREEN, 0.7)
        p.line(-150.0, 43 * e, 150.0, 43 * e, 1.6, GREEN, 0.7)
        for (i in 0 until 8) {
            val q86 = 26 * sin(num(i) * 1.9 + 0.6) - 8 * cos(num(i) * 3.1)
            p.dot(-136 + num(i) * 34, q86, 5.5 * unit(a * 9 - num(i)), W, 0.45)
        }
        val z = -72 + 5 * sin(t * 1.6)
        p.line(136.0, z + 16, 136.0, -46.0, 2.0, W, 0.35)
        p.glow(136.0, z, 46.0, GREEN, 0.8)
        p.knob(136.0, z, 12 * unit(a * 9 - 8), GREEN)
    }
    private fun rc3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val now = floor(frac(t / 6.6 + 0.34) * 3)
        for (i in 0 until 3) {
            val c = pick2(i == 0, RED, pick2(i == 1, YELLOW, GREEN))
            val y = 92 - num(i) * 92
            val on = pick(now == num(i), 1.0, 0.0)
            val part = pick(i == 0, 0.24, pick(i == 1, 0.52, 0.86)) * ease(a * 1.4)
            p.glow(-96.0, y, 80.0, c, 0.15 + 0.45 * on)
            p.ring(-96.0, y, 30.0, 8.0, W, 0.1, 0.0, 1.0)
            p.ring(-96.0, y, 30.0, 8.0, c, 0.55 + 0.45 * on, 0.0, max(0.02, part))
            p.bar(38.0, y, 178.0, 16.0, 8.0, W, 0.08)
            val w = max(16.0, 178 * part)
            p.bar(-51 + w / 2, y, w, 16.0, 8.0, c, 0.45 + 0.55 * on)
        }
    }

    // Sleep
    private fun sl1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val breath = ease(0.5 - 0.5 * cos(t * 1.1))
        stars(p, t, 0.8)
        p.glow(0.0, -34.0, 170.0, A, 0.45)
        for (i in 0 until 3) {
            val k = frac(t * 0.16 + num(i) / 3)
            p.ring(0.0, -34.0, 58 + 74 * k, 2.0, B, 0.5 * (1 - k), 0.0, 1.0)
        }
        moon(p, -5.0, -34 - 4 * breath, (46 + 3 * breath) * ease(a * 1.4), W, 0.97)
        for (k in 0 until 3) {
            for (i in 0 until 61) {
                val x = -160 + num(i) * 5.334
                val q87 = sin(x * 0.03 + t * 0.7 + num(k) * 1.4) * (15 - num(k) * 3)
                p.to(x, 104 + num(k) * 17 + q87)
            }
            p.stroke(pick(k == 0, 4.0, 2.4), pick2(k == 0, W, A), 0.9 - 0.28 * num(k))
        }
    }
    private fun sl2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        // Awake on top, then REM, light and deep; a light passes through the night.
        val head = frac(t * 0.13 + 0.55)
        p.glow(0.0, 0.0, 170.0, A, 0.25)
        for (k in 0 until 4) { p.line(-150.0, -72 + num(k) * 48, 150.0, -72 + num(k) * 48, 1.0, W, 0.1) }
        for (i in 0 until 18) {
            val n = num(i)
            // Awake, down to deep twice early on, more and longer REM toward the morning, awake once.
            val deep = pick(i >= 2 && i <= 4, 1.0, 0.0) + pick(i == 7 || i == 8, 1.0, 0.0)
            val rem = pick(i == 6, 1.0, 0.0) + pick(i == 10 || i == 11, 1.0, 0.0) + pick(i >= 14 && i <= 16, 1.0, 0.0)
            val up = pick(i == 0 || i == 12 || i == 17, 1.0, 0.0)
            val level = 2 + deep - rem - up * 2
            val x = -142 + n * 16.7
            val y = -72 + level * 48
            val c = pick2(level < 0.5, 0xE8ECF2, pick2(level < 1.5, 0xB08CFF, pick2(level < 2.5, 0x7FA6FF, 0x4A62F0)))
            val near = ease(1 - abs(head * 18 - 0.5 - n) / 2.2)
            val q89 = ease(a * 2.4 - n * 0.075)
            p.glow(x, y, 46.0, c, 0.7 * near)
            p.bar(x, y, 15.4 * q89, 20 + 6 * near, 6.0, c, 0.6 + 0.4 * near)
        }
        p.line(-150 + 300 * head, -98.0, -150 + 300 * head, 98.0, 1.6, W, 0.55)
        p.dot(-150 + 300 * head, -98.0, 4.0, W, 1.0)
    }
    private fun sl3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        // The base, a hard day and a short night on top, and a nap that takes some off.
        val k = frac(t * 0.13 + 0.5) * 4
        val day = ease((k - 0.2) * 2)
        val night = ease((k - 1.1) * 2)
        val nap = ease((k - 2.2) * 1.6)
        val gone = ease((k - 3.6) * 2.6)
        val h1 = 44 * day * (1 - gone)
        val h2 = 38 * night * (1 - nap * 0.6) * (1 - gone)
        val top = 24 - h1 - h2
        p.glow(0.0, 20.0, 170.0, A, 0.4)
        p.bar(0.0, 76.0, 128.0, 104 * ease(a), 16.0, A, 0.95)
        moon(p, -2.0, 76.0, 19 * ease(a), W, 0.95)
        if (h1 > 3) { p.bar(0.0, 21 - h1 / 2, 128.0, h1 - 2, min(14.0, h1 / 2), GOLD, 0.95) }
        if (h2 > 3) { p.bar(0.0, 18 - h1 - h2 / 2, 128.0, h2 - 2, min(14.0, h2 / 2), B, 0.95) }
        p.line(-112.0, top - 8, 112.0, top - 8, 2.4, W, 0.75)
        p.glow(112.0, top - 8, 36.0, W, 0.6)
        p.knob(112.0, top - 8, 9.0, A)
        for (i in 0 until 9) { p.line(-150.0, 128 - num(i) * 30, -140 + pick(i % 2 == 0, 8.0, 0.0), 128 - num(i) * 30, 2.0, W, 0.28) }
    }

    // Vitals
    private fun vi1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 180.0, A, 0.25)
        for (i in 0 until 4) {
            val c = pick2(i == 0, 0x4AD6FF, pick2(i == 1, RED, pick2(i == 2, GREEN, 0xFF9A4A)))
            val x = pick(i % 2 == 0, -72.0, 72.0) * ease(a * 1.4)
            val y = pick(i < 2, -72.0, 72.0) * ease(a * 1.4) + 4 * sin(t * 0.9 + num(i) * 1.5)
            p.glow(x, y, 84.0, c, 0.3)
            p.glass(x, y, 124.0, 124.0, 26.0, c, 0.42)
            if (i == 0) {
                for (j in 0 until 31) {
                    val u = -40 + num(j) * 2.667
                    p.to(x + u, y + sin(u * 0.13 + t * 1.6) * 16)
                }
                p.stroke(4.5, W, 0.95)
            }
            if (i == 1) {
                heart(p, x, y + 2, 27 + 4 * pulse(t, 0.25))
                p.fill(W, 0.95)
            }
            if (i == 2) { beat(p, x - 44, x + 44, y, 28.0, frac(t * 0.42), 4.0, W) }
            if (i == 3) {
                p.bar(x, y - 9, 16.0, 58.0, 8.0, W, 0.3)
                p.dot(x, y + 24, 15.0, W, 0.95)
                val h = 26 + 8 * sin(t * 0.9)
                p.bar(x, y + 20 - h / 2, 8.0, h, 4.0, W, 0.95)
            }
        }
    }
    private fun vi2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        for (i in 0 until 4) {
            val c = pick2(i == 0, 0x4AD6FF, pick2(i == 1, RED, pick2(i == 2, GREEN, 0xFF9A4A)))
            val x = -114 + num(i) * 76
            val mid = 10 * sin(num(i) * 2.2)
            val high = 96 * ease(a * 1.6 - num(i) * 0.18)
            val y = mid + sin(t * 0.8 + num(i) * 1.7) * 30
            p.bar(x, 0.0, 30.0, 260.0, 15.0, W, 0.07)
            p.bar(x, mid, 30.0, max(30.0, high), 15.0, c, 0.42)
            p.line(x - 15, mid - high / 2, x + 15, mid - high / 2, 1.6, c, 0.9)
            p.line(x - 15, mid + high / 2, x + 15, mid + high / 2, 1.6, c, 0.9)
            p.glow(x, y, 40.0, c, 0.75)
            p.knob(x, y, 11.0, c)
        }
    }
    private fun vi3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val e = ease(a)
        p.bar(0.0, 20.0, 310.0, 84 * e, 2.0, B, 0.16)
        p.line(-155.0, 20 - 42 * e, 155.0, 20 - 42 * e, 1.6, B, 0.7)
        p.line(-155.0, 20 + 42 * e, 155.0, 20 + 42 * e, 1.6, B, 0.7)
        for (i in 0 until 61) {
            val u = num(i) / 60
            val q90 = sin(u * 17 + t * 0.35) * 15
            val q91 = ease((u - 0.68) * 4.4) * 104
            p.to(-150 + 286 * u, 24 + q90 * (1 - ease((u - 0.6) * 3)) - q91)
        }
        p.stroke(4.5, W, 0.9)
        for (i in 0 until 2) {
            val k = frac(t * 0.55 + num(i) / 2)
            p.ring(136.0, -80.0, 14 + 34 * k, 2.4, 0xFF9A4A, 0.8 * (1 - k), 0.0, 1.0)
        }
        p.glow(136.0, -80.0, 70.0, 0xFF9A4A, 0.8)
        p.knob(136.0, -80.0, 12 * e, 0xFF9A4A)
    }

    // Trends
    private fun tr1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 10.0, 190.0, A, 0.3)
        for (i in 0 until 24) {
            val n = num(i)
            val q92 = 62 + n * 2.6 + 24 * sin(n * 0.9 + 1) + 12 * sin(n * 2.3)
            val h = q92 * ease(a * 2.2 - n * 0.05)
            val near = ease(1 - abs(frac(t * 0.14) * 28 - 2 - n) / 3)
            val x = -150 + n * 13.04
            p.beam(x, 110 - h / 2, 8.0, max(8.0, h), 4.0, pick2(i > 16, B, A), 0.5 + 0.5 * near)
            p.dot(x, 110 - h, 3 + 2 * near, W, 0.35 + 0.65 * near)
        }
        p.line(-156.0, 116.0, 156.0, 116.0, 1.6, W, 0.25)
    }
    private fun tr2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(40.0, -20.0, 180.0, B, 0.3)
        for (i in 0 until 30) {
            val n = num(i)
            val q93 = 78 - n * 4.6 + (rnd(i + 11) - 0.5) * 92
            p.dot(-145 + n * 10, q93, 4 * unit(a * 30 - n), A, 0.55 + 0.35 * sin(t * 1.4 + n))
        }
        val e = ease(a * 1.2)
        for (i in 0 until 41) {
            val u = num(i) / 40 * e
            p.to(-145 + 284 * u, 82 - 138 * u + 7 * sin(u * 6 + t * 0.5))
        }
        p.stroke(6.0, W, 0.95)
        val x = -145 + 284 * e
        val y = 82 - 138 * e + 7 * sin(e * 6 + t * 0.5)
        p.glow(x, y, 70.0, B, 0.9)
        p.knob(x, y, 12.0, B)
    }
    private fun tr3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        for (i in 0 until 3) {
            val h = pick(i == 1, 150.0, pick(i == 0, 104.0, 78.0)) * ease(a * 1.6 - num(i) * 0.15)
            val x = -96 + num(i) * 96
            val c = pick2(i == 1, GOLD, pick2(i == 0, A, B))
            val y = 118 - h
            val up = 5 * sin(t * 1.1 + num(i) * 1.3)
            p.glow(x, y - 30, 80.0, c, 0.4)
            p.beam(x, 118 - h / 2, 78.0, max(16.0, h), 14.0, c, 0.55)
            p.disc(x, y - 38 + up, 26.0, c, 0.8)
            for (j in 0 until 10) {
                val g = num(j) / 10 * TAU
                val r = pick(j % 2 == 0, 13.0, 5.6)
                p.to(x + sin(g) * r, y - 38 + up - cos(g) * r)
            }
            p.fill(W, 0.95)
        }
        dust(p, t, 26, 70.0, 160.0, GOLD, 0.6)
    }

    // Health
    private fun he1(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        p.glow(0.0, 0.0, 170.0, A, 0.4)
        p.ring(0.0, 0.0, 122.0, 1.6, W, 0.16, 0.0, 1.0)
        p.ring(0.0, 0.0, 80.0, 1.6, W, 0.12, 0.0, 1.0)
        for (i in 0 until 5) {
            val c = pick2(i == 0, 0x9DB2D6, pick2(i == 1, GREEN, pick2(i == 2, BLUE, pick2(i == 3, 0x35C8E0, RED))))
            val g = (num(i) / 5 + t * 0.02) * TAU
            val x = sin(g) * 122 * ease(a * 1.4)
            val y = -cos(g) * 122 * ease(a * 1.4)
            p.line(x * 0.44, y * 0.44, x * 0.8, y * 0.8, 1.8, c, 0.5)
            val k = frac(t * 0.5 + num(i) * 0.37)
            p.dot(x * (0.8 - 0.36 * k), y * (0.8 - 0.36 * k), 3.0, W, pulse(k - 0.5, 0.5))
            p.glow(x, y, 46.0, c, 0.6)
            p.ball(x, y, 20.0, c, 1.0)
        }
        p.disc(0.0, 0.0, 50.0, A, 0.55)
        heart(p, 0.0, 2.0, 25 + 3 * pulse(t, 0.25))
        p.fill(W, 0.95)
    }
    private fun he2(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val now = floor(frac(t * 0.16) * 4)
        val press = pulse(frac(t * 0.64) - 0.35, 0.3)
        p.glow(0.0, 0.0, 180.0, A, 0.28)
        for (i in 0 until 4) {
            val on = pick(now == num(i), press, 0.0)
            val c = pick2(i == 0, GREEN, pick2(i == 1, BLUE, pick2(i == 2, 0x35C8E0, RED)))
            val y = -105 + num(i) * 70
            val q94 = 60 * (1 - ease(a * 1.8 - num(i) * 0.2))
            p.glow(q94, y, 150.0, c, 0.5 * on)
            p.glass(q94, y, 290 - 8 * on, 58.0, 16.0, c, 0.25 + 0.4 * on)
            p.disc(q94 - 112, y, 17.0, c, 0.9)
            p.bar(q94 - 34, y - 7, 92.0, 8.0, 4.0, W, 0.9)
            p.bar(q94 - 48, y + 10, 64.0, 6.0, 3.0, W, 0.35)
            val q95 = q94 + 116 + 6 * on
            p.to(q95, y - 8)
            p.to(q95 + 8, y)
            p.to(q95, y + 8)
            p.stroke(3.4, W, 0.5 + 0.5 * on)
        }
    }
    private fun he3(p: Pen, t: Double, a: Double, A: Int, B: Int) {
        val s = (1 + 0.015 * sin(t * 1.1)) * ease(a * 1.5)
        p.glow(0.0, 0.0, 185.0, A, 0.4)
        for (i in 0 until 41) {
            val u = num(i) / 40
            val q96 = 96 * (1 - pow(u, 3.2))
            p.to(q96 * s, (-88 + 206 * u) * s)
        }
        for (i in 0 until 41) {
            val u = 1 - num(i) / 40
            val q97 = -96 * (1 - pow(u, 3.2))
            p.to(q97 * s, (-88 + 206 * u) * s)
        }
        p.to(0.0, -116 * s)
        p.fill(A, 0.34)
        for (i in 0 until 41) {
            val u = num(i) / 40
            val q98 = 96 * (1 - pow(u, 3.2))
            p.to(q98 * s, (-88 + 206 * u) * s)
        }
        for (i in 0 until 41) {
            val u = 1 - num(i) / 40
            val q99 = -96 * (1 - pow(u, 3.2))
            p.to(q99 * s, (-88 + 206 * u) * s)
        }
        p.to(0.0, -116 * s)
        p.to(96 * s, -88 * s)
        p.stroke(4.0, A, 0.95)
        beat(p, -70.0, 70.0, 0.0, 34.0, frac(t * 0.42), 5.0, W)
    }

    /** The picture for one card. */
    fun draw(id: String, p: Pen, t: Double, a: Double, A: Int, B: Int) = when (id) {
        "sp1" -> sp1(p, t, a, A, B)
        "sp2" -> sp2(p, t, a, A, B)
        "sp4" -> sp4(p, t, a, A, B)
        "sp5" -> sp5(p, t, a, A, B)
        "sp8" -> sp8(p, t, a, A, B)
        "j1" -> j1(p, t, a, A, B)
        "j2" -> j2(p, t, a, A, B)
        "j5" -> j5(p, t, a, A, B)
        "j6" -> j6(p, t, a, A, B)
        "st1" -> st1(p, t, a, A, B)
        "st2" -> st2(p, t, a, A, B)
        "st3" -> st3(p, t, a, A, B)
        "st4" -> st4(p, t, a, A, B)
        "st5" -> st5(p, t, a, A, B)
        "sm1" -> sm1(p, t, a, A, B)
        "sm2" -> sm2(p, t, a, A, B)
        "sm3" -> sm3(p, t, a, A, B)
        "sm4" -> sm4(p, t, a, A, B)
        "sm5" -> sm5(p, t, a, A, B)
        "co1" -> co1(p, t, a, A, B)
        "co2" -> co2(p, t, a, A, B)
        "co3" -> co3(p, t, a, A, B)
        "co4" -> co4(p, t, a, A, B)
        "co5" -> co5(p, t, a, A, B)
        "cm1" -> cm1(p, t, a, A, B)
        "cm2" -> cm2(p, t, a, A, B)
        "cm3" -> cm3(p, t, a, A, B)
        "hc1" -> hc1(p, t, a, A, B)
        "hc2" -> hc2(p, t, a, A, B)
        "hc3" -> hc3(p, t, a, A, B)
        "hc4" -> hc4(p, t, a, A, B)
        "sv1" -> sv1(p, t, a, A, B)
        "sv2" -> sv2(p, t, a, A, B)
        "sv3" -> sv3(p, t, a, A, B)
        "sv4" -> sv4(p, t, a, A, B)
        "lb1" -> lb1(p, t, a, A, B)
        "lb2" -> lb2(p, t, a, A, B)
        "lb3" -> lb3(p, t, a, A, B)
        "lb4" -> lb4(p, t, a, A, B)
        "nu1" -> nu1(p, t, a, A, B)
        "nu2" -> nu2(p, t, a, A, B)
        "nu3" -> nu3(p, t, a, A, B)
        "nu4" -> nu4(p, t, a, A, B)
        "ra1" -> ra1(p, t, a, A, B)
        "ra2" -> ra2(p, t, a, A, B)
        "ra3" -> ra3(p, t, a, A, B)
        "im1" -> im1(p, t, a, A, B)
        "im2" -> im2(p, t, a, A, B)
        "im3" -> im3(p, t, a, A, B)
        "wa1" -> wa1(p, t, a, A, B)
        "wa2" -> wa2(p, t, a, A, B)
        "td1" -> td1(p, t, a, A, B)
        "td2" -> td2(p, t, a, A, B)
        "td3" -> td3(p, t, a, A, B)
        "rc1" -> rc1(p, t, a, A, B)
        "rc2" -> rc2(p, t, a, A, B)
        "rc3" -> rc3(p, t, a, A, B)
        "sl1" -> sl1(p, t, a, A, B)
        "sl2" -> sl2(p, t, a, A, B)
        "sl3" -> sl3(p, t, a, A, B)
        "vi1" -> vi1(p, t, a, A, B)
        "vi2" -> vi2(p, t, a, A, B)
        "vi3" -> vi3(p, t, a, A, B)
        "tr1" -> tr1(p, t, a, A, B)
        "tr2" -> tr2(p, t, a, A, B)
        "tr3" -> tr3(p, t, a, A, B)
        "he1" -> he1(p, t, a, A, B)
        "he2" -> he2(p, t, a, A, B)
        "he3" -> he3(p, t, a, A, B)
        else -> Unit
    }
}
