import SwiftUI

// MARK: - The moving pictures on the introduction cards
//
// Each card has one scene, drawn live by the app: no photos, no picture files.
// Space: (0, 0) is the middle, x and y run to about ±160. t = seconds, a = 0...1 as the
// card comes in, A and B = the feature's two colours. Angles are turns, clockwise from the top.
//
// Keep to plain arithmetic, `let`, `for i in 0..<n`, `if` and Pen calls: Tools/intro-art
// turns this file into JavaScript to preview it, and Android draws the same scenes.

private let TAU = 6.283185307179586
private func frac(_ x: Double) -> Double { x - floor(x) }
private func rnd(_ i: Int) -> Double { frac(sin(Double(i) * 12.9898 + 4.1) * 43758.5453) }
private func mix(_ x: Double, _ y: Double, _ k: Double) -> Double { x + (y - x) * k }
private func unit(_ x: Double) -> Double { min(1, max(0, x)) }
private func ease(_ x: Double) -> Double { let u = unit(x); return u * u * (3 - 2 * u) }
/// 1 near k = 0, fading to 0 at `w` either side, on a loop of length 1.
private func pulse(_ k: Double, _ w: Double) -> Double { let d = min(frac(k), 1 - frac(k)); return ease(1 - d / w) }
private func pick(_ c: Bool, _ x: Double, _ y: Double) -> Double { c ? x : y }

private let W = 0xFFFFFF, K = 0x0B0E11, GREEN = 0x19EC8A, YELLOW = 0xFFDE4A, RED = 0xFF4B5C, BLUE = 0x4AA8FF, GOLD = 0xFFC45A

enum IntroScenes {
    // SCENES
    static func dust(_ p: Pen, _ t: Double, _ n: Int, _ r0: Double, _ r1: Double, _ c: Int, _ o: Double) {
        for i in 0..<n {
            let g = (rnd(i) + t * 0.012 * (0.4 + rnd(i + 50))) * TAU
            let r = mix(r0, r1, rnd(i + 100)) + 5 * sin(t * 0.7 + Double(i))
            let z = rnd(i + 200)
            let q1: Double = 0.7 + 2.6 * z * z * z
            let q2: Double = o * (0.35 + 0.65 * (0.5 + 0.5 * sin(t * 1.4 + Double(i) * 1.7)))
            p.dot(sin(g) * r, -cos(g) * r, q1, c, q2)
        }
    }
    static func moon(_ p: Pen, _ x: Double, _ y: Double, _ r: Double, _ c: Int, _ o: Double) {
        for i in 0..<41 {
            let g = 0.98 + (50 + 260 * Double(i) / 40) / 360 * TAU - 1.6
            p.to(x + cos(g) * r, y + sin(g) * r)
        }
        for i in 0..<31 {
            let g = 0.98 - 1.6 + (287 - 214 * Double(i) / 30) / 360 * TAU
            let q3: Double = x + cos(0.98 - 1.6) * r * 0.413 + cos(g) * r * 0.8
            let q4: Double = y + sin(0.98 - 1.6) * r * 0.413 + sin(g) * r * 0.8
            p.to(q3, q4)
        }
        p.fill(c, o)
    }
    static func heart(_ p: Pen, _ x: Double, _ y: Double, _ s: Double) {
        for i in 0..<61 {
            let g = Double(i) / 60 * TAU
            let h = sin(g)
            let q5: Double = x + h * h * h * 0.95 * s
            let h1: Double = 13 * cos(g) - 5 * cos(2 * g)
            let h2: Double = 2 * cos(3 * g) + cos(4 * g)
            let q6: Double = (h1 - h2) / 17 * s
            let q7: Double = y - q6
            p.to(q5, q7)
        }
    }
    static func drop(_ p: Pen, _ x: Double, _ y: Double, _ s: Double) {
        for i in 0..<41 {
            let g = Double(i) / 40 * TAU
            let q8: Double = x + sin(g) * pow(abs(sin(g / 2)), 1.5) * s * 0.85
            p.to(q8, y - cos(g) * s)
        }
    }
    static func check(_ p: Pen, _ x: Double, _ y: Double, _ s: Double, _ k: Double, _ c: Int, _ o: Double) {
        p.to(x - s, y)
        let q9: Double = x - s + s * 0.7 * unit(k * 3)
        let q10: Double = y + s * 0.7 * unit(k * 3)
        p.to(q9, q10)
        let far: Double = unit((k - 0.33) * 1.5)
        let fx: Double = x - s * 0.3 + s * 1.3 * far
        let fy: Double = y + s * 0.7 - s * 1.5 * far
        if k > 0.33 { p.to(fx, fy) }
        p.stroke(s * 0.32, c, o)
    }
    static func hills(_ p: Pen, _ t: Double, _ y: Double, _ c: Int) {
        for k in 0..<3 {
            p.to(-230, 210)
            for i in 0..<47 {
                let x = -230 + Double(i) * 10
                let q11: Double = sin(x * 0.016 + Double(k) * 1.9 + t * 0.05 * Double(k + 1)) * 15
                let q12: Double = sin(x * 0.037 + Double(k)) * 5
                let q13: Double = y + Double(k) * 26 + q11 + q12
                p.to(x, q13)
            }
            p.to(230, 210)
            p.fade(c, 0.34 - 0.09 * Double(k), y + Double(k) * 26 - 20, 200)
        }
    }
    static func stars(_ p: Pen, _ t: Double, _ o: Double) {
        for i in 0..<34 {
            let q14: Double = -165 + 210 * rnd(i + 40)
            let q15: Double = 0.6 + 1.3 * rnd(i + 80)
            let q16: Double = o * (0.25 + 0.6 * (0.5 + 0.5 * sin(t * (0.6 + rnd(i)) + Double(i))))
            p.dot(-170 + 340 * rnd(i), q14, q15, W, q16)
        }
    }
    static func beat(_ p: Pen, _ x0: Double, _ x1: Double, _ y: Double, _ h: Double, _ head: Double, _ w: Double, _ c: Int) {
        // A heartbeat line, bright where the beat is passing.
        for s in 0..<24 {
            for i in 0..<9 {
                let u = (Double(s) + Double(i) / 8) / 24
                let q = frac(u * 2) * 10
                let spike: Double = sin((q - 3.6) / 2.8 * TAU * 1.5)
                let v = pick(q > 3.6 && q < 6.4, spike * (1 - abs(q - 5) / 1.5), 0)
                p.to(mix(x0, x1, u), y - v * h)
            }
            let d = frac(head - Double(s) / 24)
            p.stroke(w, c, 0.14 + 0.86 * pow(1 - d, 4))
        }
    }
    static func barbell(_ p: Pen, _ y: Double, _ tilt: Double, _ A: Int, _ B: Int) {
        p.line(-150, y + tilt * 150, 150, y - tilt * 150, 7, 0xC9CED4, 0.9)
        for s in 0..<2 {
            let d = pick(s == 0, -1, 1)
            for i in 0..<3 {
                let x = d * (78 + Double(i) * 21)
                p.glow(x, y - x * tilt, 46, A, 0.22)
                p.glass(x, y - x * tilt, 15, 122 - Double(i) * 26, 7, A, 0.95)
            }
            p.bar(d * 140, y - d * 140 * tilt, 8, 20, 3, B, 0.9)
        }
    }

    // Sleep planner
    static func sp1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 170, A, 0.35)
        for i in 0..<60 {
            let g = Double(i) / 60 * TAU
            let lit = pick(frac(Double(i) / 60 + 0.08) < 0.41 * ease(a), 1, 0)
            let r = pick(i % 5 == 0, 104, 110)
            p.line(sin(g) * r, -cos(g) * r, sin(g) * 118, -cos(g) * 118, 2.4, W, 0.18 + 0.6 * lit)
        }
        p.ring(0, 0, 136, 11, W, 0.07, 0, 1)
        p.ring(0, 0, 136, 11, A, 1, -0.08, -0.08 + 0.41 * ease(a))
        p.knob(sin(-0.08 * TAU) * 136, -cos(-0.08 * TAU) * 136, 11, A)
        let e = (-0.08 + 0.41 * ease(a)) * TAU
        p.knob(sin(e) * 136, -cos(e) * 136, 11, GOLD)
        p.glow(0, 0, 80, A, 0.5)
        moon(p, -4, 2 + 3 * sin(t), 44, W, 0.95)
        dust(p, t, 30, 30, 95, W, 0.7)
    }
    static func sp2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 190, A, 0.28)
        for i in 0..<7 {
            let x = -126 + Double(i) * 42
            let late = pick(i > 4, 34, 0)
            let sway = 5 * sin(t * 0.9 + Double(i) * 0.8)
            let h = 128 * ease(a * 1.8 - Double(i) * 0.12)
            p.bar(x, 0, 22, 250, 11, W, 0.05)
            p.beam(x, late - 10 + sway, 22, max(22, h), 11, pick2(i > 4, B, A), 0.95)
            p.dot(x, late - 10 + sway - h / 2 + 11, 5, W, 0.95)
            p.dot(x, late - 10 + sway + h / 2 - 11, 5, W, 0.55)
        }
    }
    static func sp4(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        stars(p, t, 0.8)
        let k = ease(a) * (0.86 + 0.05 * sin(t * 0.8))
        p.arc(0, 60, 130, 3, W, 0.16, -0.25, 0.25)
        p.arc(0, 60, 130, 5, A, 1, -0.25, -0.25 + 0.5 * k)
        moon(p, -130, 62, 17, W, 0.95)
        let g = (-0.25 + 0.5 * k) * TAU
        p.glow(sin(g) * 130, 60 - cos(g) * 130, 95, GOLD, 0.75)
        for i in 0..<12 {
            let h = Double(i) / 12 * TAU + t * 0.25
            let q17: Double = sin(g) * 130 + sin(h) * 25
            let q18: Double = 60 - cos(g) * 130 - cos(h) * 25
            let q19: Double = sin(g) * 130 + sin(h) * 32
            let q20: Double = 60 - cos(g) * 130 - cos(h) * 32
            p.line(q17, q18, q19, q20, 3, GOLD, 0.9)
        }
        p.dot(sin(g) * 130, 60 - cos(g) * 130, 18, 0xFFE2A0, 1)
        hills(p, t, 78, A)
    }
    static func sp5(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.32)
        let c = frac(t / 2.8)
        for i in 0..<4 {
            let k = unit((c - 0.05 - pick(i % 2 == 0, 0, 0.12) - Double(i / 2) * 0.1) * 1.7)
            p.ring(0, 0, 52 + 105 * k, 3, W, 0.75 * (1 - k) * pick(k > 0, 1, 0), 0, 1)
        }
        let hit = max(pulse(c - 0.05, 0.05), pulse(c - 0.17, 0.05))
        p.band(0, 0, 1 - 0.035 * hit, A)
        p.glow(0, 0, 60, W, 0.55 * hit)
        let q21: Double = unit((c - 0.28) * 5) * pick(c < 0.9, 1, 0)
        let q22: Double = pick(c > 0.28 && c < 0.9, 1, 0)
        check(p, 0, -1, 14, q21, W, q22)
    }
    static func sp8(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        // Scattered nights settle into one steady rhythm.
        p.glow(0, 10, 190, A, 0.3)
        let calm = ease(0.5 - 0.5 * cos(t * 0.55))
        for k in 0..<7 {
            for i in 0..<61 {
                let x = -160 + Double(i) * 5.334
                let off = (rnd(k) - 0.5) * 95 * (1 - calm)
                let ph: Double = (rnd(k + 9) - 0.5) * 3.4 * (1 - calm)
                let am: Double = 24 * (rnd(k + 5) - 0.5) * (1 - calm)
                let q23: Double = sin(x * 0.036 + t * 0.6 + ph) * (32 + am)
                let q24: Double = 10 + off + q23
                p.to(x, q24)
            }
            p.stroke(pick(k == 3, 4.5, 2), pick2(k == 3, W, A), pick(k == 3, 1, 0.45))
        }
        dust(p, t, 26, 60, 160, B, 0.8)
    }

    // Journal
    static func sheets(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ rows: Int) {
        p.glow(0, 0, 180, A, 0.35)
        for k in 0..<5 {
            let d = 4 - k
            let q25: Double = Double(4 - d) * 0
            let q26: Double = Double(d) * 21 * ease(a)
            let q27: Double = 4 * sin(t * 0.9 - Double(d) * 0.35)
            let y: Double = 46 - q25 + q26 - 66 + q27
            p.slab(0, y, 122, 0.42, pick2(d == 0, W, 0x8B9299), pick(d == 0, 0.34, 0.2))
            if d == 0 {
                for i in 0..<rows {
                    let v = -0.62 + 1.24 * Double(i) / Double(rows - 1)
                    let lit = i == Int(frac(t * 0.28) * Double(rows))
                    p.slabLine(0, y, 122, 0.42, v, -0.72, mix(0.2, 0.72, rnd(i + 3)), pick(lit, 6, 4), pick2(lit, A, W), pick(lit, 1, 0.3))
                }
            }
        }
    }
    static func j1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) { sheets(p, t, a, A, 5) }
    static func j2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.3)
        p.ring(0, 0, 116, 1.5, W, 0.16, 0, 1)
        for i in 0..<5 {
            let g = (Double(i) / 5 + t * 0.018) * TAU
            let r = 116 * ease(a * 1.6)
            let x = sin(g) * r
            let y = -cos(g) * r
            let on = pulse(t * 0.16 - Double(i) / 5, 0.12)
            p.line(0, 0, x, y, 2, A, 0.15 + 0.8 * on)
            p.dot(x * frac(1 - t * 0.5), y * frac(1 - t * 0.5), 3, W, on)
            p.glow(x, y, 56, A, 0.6 * on)
            p.disc(x, y, 29, A, 0.25 + 0.75 * on)
            if i == 0 { moon(p, x, y, 13, W, 0.95) }
            if i == 1 { drop(p, x, y, 13); p.fill(W, 0.95) }
            if i == 2 { p.line(x - 12, y, x + 12, y, 4, W, 0.95); p.line(x - 9, y - 8, x - 9, y + 8, 5, W, 0.95); p.line(x + 9, y - 8, x + 9, y + 8, 5, W, 0.95) }
            if i == 3 { heart(p, x, y, 13); p.fill(W, 0.95) }
            if i == 4 { p.bar(x - 2, y + 2, 17, 15, 4, W, 0.95); p.ring(x + 8, y + 1, 4.5, 2.5, W, 0.95, 0, 0.5); p.line(x - 5, y - 9, x - 5, y - 13, 2, W, 0.7); p.line(x + 1, y - 9, x + 1, y - 13, 2, W, 0.7) }
        }
        p.glow(0, 0, 70, A, 0.6)
        p.disc(0, 0, 38, A, 1)
        check(p, 0, 0, 14, 1, W, 1)
    }
    static func j5(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.3)
        let k = frac(t / 6)
        for i in 0..<9 {
            for j in 0..<7 {
                let x = -132 + Double(i) * 33
                let y = -99 + Double(j) * 33
                let line = 70 - 17 * Double(i) + 22 * sin(Double(i) * 1.3)
                let close: Double = ease(1 - abs(y - line) / 34)
                let come: Double = ease((k * 1.9 - Double(i) / 9) * 6)
                let near = close * come * ease((1 - k) * 8)
                let q29: Double = 4 + 7 * near + 2 * rnd(i * 7 + j)
                let q30: Double = 0.22 + 0.25 * rnd(i * 7 + j) + 0.5 * near
                p.dot(x, y, q29, pick2(near > 0.4, W, A), q30)
                if near > 0.4 { p.glow(x, y, 26, A, near) }
            }
        }
    }
    static func j6(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        for i in 0..<4 {
            let k = frac(t * 0.28 + Double(i) / 4)
            p.ring(0, 0, 58 + 100 * k, 2.5, A, 0.7 * (1 - k), 0, 1)
        }
        p.glow(0, 0, 150, A, 0.55)
        let r = 58 + 3 * sin(t * 1.8)
        p.ball(0, 0, r, A, 1)
        p.line(-21, 0, 21, 0, 7, W, 1)
        p.line(0, -21, 0, 21, 7, W, 1)
        dust(p, t, 40, 70, 160, W, 0.7)
    }

    // Strength trainer
    static func st1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 190, A, 0.3)
        let lift = ease(0.5 - 0.5 * cos(t * 1.5))
        for i in 0..<3 {
            p.line(-60 + Double(i) * 60, 110, -60 + Double(i) * 60, 110 - 60 * lift, 2, W, 0.12 * lift)
        }
        barbell(p, 40 - 80 * lift, 0.05 * sin(t * 1.5), A, B)
        p.line(-120, 118, 120, 118, 3, W, 0.18)
        dust(p, t, 26, 60, 165, W, 0.55)
    }
    static func st2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let b = pulse(t * 0.95, 0.22)
        p.glow(0, 0, 180, RED, 0.22 + 0.25 * b)
        heart(p, 0, 8, 92 + 6 * b)
        p.fade(RED, 0.5, -100, 110)
        heart(p, 0, 8, 92 + 6 * b)
        p.stroke(3, 0xFF9AA5, 0.9)
        beat(p, -165, 165, 8, 46, frac(t * 0.48), 4, W)
        dust(p, t, 26, 100, 165, 0xFF9AA5, 0.7)
    }
    static func rows(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.3)
        let step = frac(t / 7) * 5.4
        for i in 0..<4 {
            let y = -93 + Double(i) * 62
            let x = 40 * (1 - ease(a * 1.8 - Double(i) * 0.2))
            let k = unit((step - Double(i)) * 2)
            p.glass(x, y, 270, 50, 14, pick2(k > 0, A, W), 0.35 + 0.65 * k)
            p.disc(x - 107, y, 13, A, 0.15 + 0.85 * k)
            check(p, x - 107, y, 6, k, W, pick(k > 0, 1, 0))
            p.bar(x - 38, y - 7, 78, 6, 3, W, 0.75)
            p.bar(x - 50, y + 8, 54, 5, 2.5, W, 0.3)
            p.bar(x + 90, y, 46, 18, 9, A, 0.25 + 0.6 * k)
        }
    }
    static func st3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) { rows(p, t, a, A, B) }
    static func st4(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 20, 190, A, 0.3)
        for i in 0..<7 {
            let h = (58 + Double(i) * 23 + 14 * sin(Double(i) * 2.2)) * ease(a * 1.9 - Double(i) * 0.13)
            let x = -120 + Double(i) * 40
            p.bar(x, 0, 24, 220, 12, W, 0.05)
            p.beam(x, 110 - h / 2, 24, max(24, h), 12, pick2(i == 6, GOLD, A), pick(i == 6, 1, 0.5 + 0.07 * Double(i)))
        }
        p.glow(120, -92, 60, GOLD, 0.6 * ease(a * 2 - 1))
        for i in 0..<8 {
            let g = Double(i) / 8 * TAU + t * 0.4
            p.line(120 + sin(g) * 13, -112 - cos(g) * 13, 120 + sin(g) * 20, -112 - cos(g) * 20, 3, GOLD, ease(a * 2 - 1))
        }
        p.dot(120, -112, 8, GOLD, ease(a * 2 - 1))
    }
    static func st5(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        for i in 0..<3 {
            let k = frac(t * 0.35 + Double(i) / 3)
            p.ring(0, 0, 60 + 110 * k, 3, B, 0.6 * (1 - k), 0, 1)
        }
        p.glow(0, 0, 190, A, 0.5)
        dust(p, t * 6, 60, 30, 165, W, 0.9)
        barbell(p, 0, 0.12 + 0.05 * sin(t * 2.2), A, B)
    }

    // Stress monitor
    static func sm1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        for i in 0..<4 {
            let k = frac(t * 0.22 + Double(i) / 4)
            p.ring(0, 0, 40 + 125 * k, 2, A, 0.6 * (1 - k), 0, 1)
        }
        p.glow(0, 0, 150, A, 0.45)
        p.disc(0, 0, 76, A, 0.35)
        beat(p, -165, 165, 0, 52, frac(t * 0.42), 4.5, W)
    }
    static func sm2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 20, 180, A, 0.3)
        let v = ease(a) * (0.5 + 0.34 * sin(t * 0.7) + 0.08 * sin(t * 2.1))
        for i in 0..<41 {
            let k = Double(i) / 40
            let g = (-0.33 + 0.66 * k) * TAU
            let near = ease(1 - abs(k - v) * 7)
            let c = pick2(k < 0.34, BLUE, pick2(k < 0.67, GREEN, 0xFF9A4A))
            let q31: Double = sin(g) * (104 - 9 * near)
            let q32: Double = 24 - cos(g) * (104 - 9 * near)
            let q33: Double = sin(g) * (128 + 12 * near)
            let q34: Double = 24 - cos(g) * (128 + 12 * near)
            p.line(q31, q32, q33, q34, 4.5, c, 0.35 + 0.65 * near)
        }
        let g = (-0.33 + 0.66 * v) * TAU
        p.line(0, 24, sin(g) * 82, 24 - cos(g) * 82, 6, W, 1)
        p.glow(0, 24, 46, W, 0.35)
        p.dot(0, 24, 12, W, 1)
        p.dot(0, 24, 5, K, 1)
    }
    static func sm3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 190, A, 0.28)
        for i in 0..<5 { p.line(-160, -80 + Double(i) * 40, 160, -80 + Double(i) * 40, 1, W, 0.08) }
        for i in 0..<81 { let x = -160 + Double(i) * 4; p.to(x, wave(x, t)) }
        p.to(160, 130)
        p.to(-160, 130)
        p.fade(A, 0.42, -70, 120)
        for i in 0..<81 { let x = -160 + Double(i) * 4; p.to(x, wave(x, t)) }
        p.stroke(4, A, 1)
        let hot = ease((-wave(70, t) - 12) / 34)
        p.line(70, wave(70, t), 70, 130, 1.5, W, 0.35)
        p.glow(70, wave(70, t), 62, pick2(hot > 0.5, 0xFF9A4A, W), 0.75)
        p.dot(70, wave(70, t), 11, pick2(hot > 0.5, 0xFF9A4A, W), 1)
        p.dot(70, wave(70, t), 4.5, K, 1)
    }
    static func wave(_ x: Double, _ t: Double) -> Double {
        let one: Double = sin(x * 0.028 + t * 0.9) * 32
        let two: Double = sin(x * 0.061 + t * 1.3) * 16
        return one + two - 6
    }
    static func sm4(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let k = ease(0.5 - 0.5 * cos(t * 0.9))
        p.glow(0, 0, 110 + 80 * k, A, 0.55)
        for i in 0..<8 {
            let g = Double(i) / 8 * TAU + t * 0.08
            let r = (18 + 48 * k) * ease(a * 1.5)
            p.petal(sin(g) * r, -cos(g) * r, 40 + 24 * k, A, 0.3)
        }
        p.glow(0, 0, 40 + 20 * k, W, 0.8)
        p.dot(0, 0, 9 + 5 * k, W, 1)
        p.ring(0, 0, 150, 3, W, 0.1, 0, 1)
        p.ring(0, 0, 150, 3, W, 0.85, 0, frac(t * 0.9 / TAU))
    }
    static func sm5(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        stars(p, t, 0.8)
        p.glow(0, 20, 180, A, 0.25)
        for i in 0..<13 {
            let bell: Double = pow(sin((Double(i) + 1.4) / 14 * 3.14), 2)
            let tall: Double = 22 + 105 * bell * (0.6 + 0.4 * rnd(i + 4))
            let h = (tall + 5 * sin(t * 1.6 + Double(i))) * ease(a * 2 - Double(i) * 0.08)
            let c = pick2(h > 88, 0xFF9A4A, pick2(h > 48, GREEN, BLUE))
            p.beam(-132 + Double(i) * 22, 62 - h / 2, 12, max(12, h), 6, c, 0.95)
        }
        moon(p, 112, -112, 20, W, 0.95)
        hills(p, t, 92, A)
    }

    // Coach
    static func voice(_ p: Pen, _ t: Double, _ y: Double, _ s: Double) {
        p.glow(-18 * sin(t * 0.7), y - 10, 120 * s, 0x7B5CFF, 0.65)
        p.glow(26 * cos(t * 0.6), y + 16, 105 * s, 0x3FA9FF, 0.55)
        p.glow(14 * sin(t * 0.9 + 1), y + 4, 85 * s, 0xFF5ED0, 0.45)
        for k in 0..<4 {
            for i in 0..<49 {
                let g = Double(i) / 48 * TAU
                let r1: Double = 6 * sin(g * 3 + t * 1.1 + Double(k))
                let r2: Double = 4 * sin(g * 5 - t * 0.9 + Double(k) * 2)
                let r = s * (62 + Double(k) * 7 + r1 + r2)
                p.to(sin(g) * r, y - cos(g) * r)
            }
            p.stroke(pick(k == 0, 3, 1.5), pick2(k == 0, W, 0xB9A6FF), pick(k == 0, 0.95, 0.45 - 0.09 * Double(k)))
        }
    }
    static func co1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        voice(p, t, 0, 1 + 0.03 * sin(t * 1.5))
        dust(p, t, 46, 20, 155, W, 0.85)
    }
    static func co2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        voice(p, t, -62, 0.6)
        p.glass(0, 88, 290, 62, 31, A, 0.8)
        p.bar(36, 88, 150, 7, 3.5, W, 0.25)
        let k = pulse(t * 0.36, 0.2)
        p.ring(-112, 88, 22 + 24 * frac(t * 0.36), 2.5, W, 0.8 * (1 - frac(t * 0.36)), 0, 1)
        p.glow(-112, 88, 50, A, 0.7)
        p.ball(-112, 88, 21 + 2 * k, A, 1)
        p.line(-121, 88, -103, 88, 4, W, 1)
        p.line(-112, 79, -112, 97, 4, W, 1)
    }
    static func co3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        voice(p, t, -72, 0.55)
        p.glass(0, 78, 290, 62, 31, A, 0.8)
        let n = frac(t / 4) * 1.35
        for i in 0..<5 {
            let q35: Double = -100 + Double(i) * 42 + 4
            let q36: Double = 0.9 * ease((n * 5 - Double(i)) * 2)
            p.bar(q35, 78, 32, 8, 4, W, q36)
        }
        p.bar(-118 + 212 * unit(n), 78, 3, 28, 1.5, A, pick(frac(t * 1.6) < 0.6, 1, 0.15))
    }
    static func co4(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.4)
        for i in 0..<29 {
            let e = pow(cos(Double(i - 14) / 14 * 1.45), 2)
            let m1: Double = sin(t * 2.3 + Double(i) * 0.7)
            let m2: Double = sin(t * 1.1 + Double(i) * 0.31)
            let q37: Double = 118 * e * (0.35 + 0.65 * abs(m1 * m2))
            let h: Double = 12 + q37
            p.beam(-154 + Double(i) * 11, 0, 5, h, 2.5, pick2(i % 3 == 0, 0x3FA9FF, pick2(i % 3 == 1, A, 0xFF5ED0)), 0.95)
        }
    }
    static func bubbles(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.32)
        let k = frac(t / 7) * 5
        for i in 0..<4 {
            let side = pick(i % 2 == 0, -1, 1)
            let on = ease((k - Double(i) * 0.7) * 2.5)
            let y = -102 + Double(i) * 68 + 14 * (1 - on)
            let w = 168 - 34 * rnd(i + 2)
            p.glass(side * (140 - w / 2), y, w, 52, 20, pick2(i % 2 == 0, W, A), on * pick(i % 2 == 0, 0.6, 1))
            let q39: Double = side * (140 - w / 2) - 8
            p.bar(q39, y - 8, w - 56, 6, 3, W, 0.8 * on)
            let q40: Double = side * (140 - w / 2) - 26
            p.bar(q40, y + 8, w - 92, 6, 3, W, 0.4 * on)
        }
    }
    static func co5(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) { bubbles(p, t, a, A, B) }

    // Coach memory
    static func cm1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.3)
        for i in 0..<61 { let k = Double(i) / 60 * ease(a); p.to(-140 + 280 * k, road(k)) }
        p.stroke(4, A, 0.9)
        for i in 0..<5 {
            let k = Double(i) / 4
            let on = pulse(t * 0.22 - k * 0.8, 0.13)
            p.glow(-140 + 280 * k, road(k), 50, A, on * ease(a * 3 - k * 2))
            let q41: Double = (0.4 + 0.6 * on) * ease(a * 3 - k * 2)
            p.disc(-140 + 280 * k, road(k), 13 + 8 * on, A, q41)
            p.dot(-140 + 280 * k, road(k), 5, W, ease(a * 3 - k * 2))
        }
        let k = ease(frac(t * 0.22))
        p.glow(-140 + 280 * k, road(k), 34, W, 0.8)
        p.dot(-140 + 280 * k, road(k), 7, W, 1)
    }
    static func road(_ k: Double) -> Double { 86 - 172 * k + 34 * sin(k * TAU * 1.1) }
    static func cm2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) { bubbles(p, t, a, A, B) }
    static func cm3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.3)
        for i in 0..<3 {
            let y = -76 + Double(i) * 76
            let on = ease((sin(t * 0.9 - Double(i) * 1.6) + 0.35) * 5)
            let q42: Double = 40 * (1 - ease(a * 1.8 - Double(i) * 0.25))
            p.glass(q42, y, 280, 60, 16, pick2(on > 0.5, A, W), 0.4 + 0.6 * on)
            p.bar(-68, y - 7, 88, 7, 3.5, W, 0.8)
            p.bar(-80, y + 9, 62, 5, 2.5, W, 0.35)
            p.bar(94, y, 56, 30, 15, W, 0.14)
            p.bar(94, y, 56, 30, 15, A, on)
            p.dot(81 + 26 * on, y, 12, W, 1)
        }
    }

    // Cycle insights
    static func hc1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.35)
        for i in 0..<28 {
            let g = Double(i) / 28 * TAU
            let k = pulse(t * 0.07 - Double(i) / 28, 0.16)
            let r = 126.0
            p.glow(sin(g) * r, -cos(g) * r, 26, A, 0.8 * k)
            let q43: Double = 4 + 6 * k + 3 * pulse(Double(i) / 28 - 0.5, 0.15)
            let q44: Double = (0.35 + 0.65 * k) * ease(a * 3 - Double(i) / 14)
            p.dot(sin(g) * r, -cos(g) * r, q43, pick2(i < 5, A, pick2(i > 11 && i < 17, B, W)), q44)
        }
        p.ball(0, 0, 58 + 3 * sin(t), A, 1)
        moon(p, 0, 0, 30, W, 0.95)
    }
    static func hc2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.35)
        dust(p, t, 50, 90, 160, A, 0.9)
        let k = ease(a * 1.6 - 0.5)
        p.ring(0, -34 - 16 * (1 - k), 36, 11, 0xE6E9EC, 0.95, -0.25, 0.25)
        p.line(-36, -36 - 16 * (1 - k), -36, -8, 11, 0xE6E9EC, 0.95)
        p.line(36, -36 - 16 * (1 - k), 36, -20 - 16 * (1 - k), 11, 0xE6E9EC, 0.95)
        p.glass(0, 34, 124, 100, 22, A, 1)
        p.glow(0, 32, 44, A, 0.5 + 0.4 * sin(t * 2))
        p.dot(0, 26, 10, W, 1)
        p.line(0, 28, 0, 50, 7, W, 1)
    }
    static func hc3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 190, A, 0.3)
        for k in 0..<3 {
            for i in 0..<81 { let x = -160 + Double(i) * 4; p.to(x, hormone(x, k, t)) }
            p.to(160, 110)
            p.to(-160, 110)
            p.fade(pick2(k == 1, B, A), 0.22, -60, 105)
            for i in 0..<81 { let x = -160 + Double(i) * 4; p.to(x, hormone(x, k, t)) }
            p.stroke(pick(k == 2, 2, 4), pick2(k == 0, A, pick2(k == 1, B, W)), pick(k == 2, 0.45, 1))
        }
        let x = -160 + 320 * frac(t * 0.1)
        p.line(x, -110, x, 110, 1.5, W, 0.3)
        p.dot(x, hormone(x, 0, t), 8, A, 1)
        p.dot(x, hormone(x, 1, t), 8, B, 1)
    }
    static func hormone(_ x: Double, _ k: Int, _ t: Double) -> Double {
        let c = pick(k == 0, -30, pick(k == 1, 62, 10))
        let w = pick(k == 0, 40, pick(k == 1, 52, 90))
        let top: Double = pick(k == 0, 135, pick(k == 1, 100, 46))
        let bump: Double = exp(-(x - c) * (x - c) / (2 * w * w))
        return 70 - top * bump + 4 * sin(x * 0.05 + t)
    }
    static func hc4(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 190, A, 0.45)
        for k in 0..<2 {
            for i in 0..<8 {
                let g = (Double(i) + 0.5 * Double(k)) / 8 * TAU + 0.05 * sin(t * 0.6)
                let open = ease(a * 1.4) * (1 + 0.04 * sin(t + Double(k)))
                let l = pick(k == 0, 128, 84) * open
                for j in 0..<25 {
                    let u = Double(j) / 24
                    let v = pick(u < 0.5, u * 2, 2 - u * 2)
                    let side = pick(u < 0.5, 1, -1) * sin(v * 3.1416) * l * 0.21
                    let q45: Double = sin(g) * v * l + cos(g) * side
                    let q46: Double = -cos(g) * v * l + sin(g) * side
                    p.to(q45, q46)
                }
                p.fill(pick2(k == 0, A, 0xFFB3CF), pick(k == 0, 0.42, 0.55))
            }
        }
        p.glow(0, 0, 50, GOLD, 0.9)
        p.dot(0, 0, 14, 0xFFE2A0, 1)
        dust(p, t, 36, 40, 160, 0xFFE2A0, 0.9)
    }

    // Strain & recovery
    static func dial(_ p: Pen, _ t: Double, _ k: Double, _ c: Int) {
        p.glow(0, 0, 185, c, 0.32)
        p.disc(0, 0, 100, c, 0.2)
        p.ring(0, 0, 122, 17, W, 0.08, 0, 1)
        p.ring(0, 0, 122, 17, c, 1, 0, k)
        p.glow(sin(k * TAU) * 122, -cos(k * TAU) * 122, 42, c, 0.9)
        p.dot(sin(k * TAU) * 122, -cos(k * TAU) * 122, 5, W, 1)
        dust(p, t, 40, 30, 104, c, 0.85)
    }
    static func sv1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let v = 0.5 - 0.46 * cos(t * 0.62)
        dial(p, t, max(0.03, v * ease(a * 1.5)), pick2(v < 0.34, RED, pick2(v < 0.67, YELLOW, GREEN)))
        heart(p, 0, 2, 27 + 3 * pulse(t, 0.25))
        p.fill(W, 0.95)
    }
    static func sv2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        dial(p, t, ease(a) * (0.7 + 0.05 * sin(t)), BLUE)
        beat(p, -84, 84, 0, 34, frac(t * 0.6), 4.5, W)
    }
    static func sv3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let s = 12 * sin(t * 0.8)
        p.glow(-52, 0, 130, GREEN, 0.35)
        p.glow(52, 0, 130, BLUE, 0.35)
        p.petal(-46 * ease(a * 1.5), s, 78, GREEN, 0.4)
        p.petal(46 * ease(a * 1.5), -s, 78, BLUE, 0.4)
        p.glow(0, 0, 56, W, 0.6)
        p.dot(0, 0, 9, W, 1)
        p.line(-130, 118 + s * 0.6, 130, 118 - s * 0.6, 4, W, 0.7)
        p.to(0, 122)
        p.to(-13, 146)
        p.to(13, 146)
        p.fill(W, 0.7)
    }
    static func sv4(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, BLUE, 0.3)
        p.ring(0, 0, 122, 17, W, 0.08, 0, 1)
        p.ring(0, 0, 122, 25, W, 0.22, 0.56, 0.7)
        let k = ease(a) * (0.62 + 0.035 * sin(t * 1.1))
        p.ring(0, 0, 122, 17, BLUE, 1, 0, k)
        p.glow(sin(k * TAU) * 122, -cos(k * TAU) * 122, 48, W, 0.8)
        for i in 0..<3 { p.ring(0, 0, 20 + Double(i) * 24, 4, W, 0.9 - 0.28 * Double(i), 0, 1) }
        p.dot(0, 0, 8, W, 1)
        dust(p, t, 24, 84, 110, BLUE, 0.8)
    }

    // Lab
    static func lb1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 20, 180, A, 0.35)
        for i in 0..<15 {
            let k = frac(t * (0.16 + 0.12 * rnd(i)) + rnd(i + 20))
            let y = 92 - 245 * k
            let q47: Double = (rnd(i + 5) - 0.5) * pick(y > 0, 100, 24)
            let q48: Double = 5 * sin(t * 2 + Double(i))
            let q49: Double = q47 + q48
            let q50: Double = 3 + 7 * rnd(i + 9)
            p.bubble(q49, y, q50, A, ease((1 - k) * 4))
        }
        for i in 0..<21 {
            let x = -72 + Double(i) * 7.2
            p.to(x, 30 + 4 * sin(x * 0.07 + t * 2))
        }
        p.to(94, 88)
        p.to(80, 110)
        p.to(-80, 110)
        p.to(-94, 88)
        p.fade(A, 0.95, 20, 125)
        p.to(-24, -120)
        p.to(-24, -46)
        p.to(-98, 88)
        p.to(-82, 114)
        p.to(82, 114)
        p.to(98, 88)
        p.to(24, -46)
        p.to(24, -120)
        p.stroke(5, W, 0.8)
        p.line(-34, -122, 34, -122, 7, W, 0.9)
        p.line(-52, 40, -74, 80, 4, W, 0.5)
    }
    static func lb2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 190, A, 0.28)
        for k in 0..<9 {
            let best = k == 4
            for i in 0..<41 {
                let u = Double(i) / 40
                let q51: Double = 18 * sin(u * 9)
                let sway: Double = 0.8 + 0.3 * sin(t * 0.7 + Double(k))
                let q52: Double = (Double(k) - 4) * 21 * u * sway
                let q53: Double = 60 - 115 * u + q51 + q52
                p.to(-155 + 310 * u, q53)
            }
            p.stroke(pick(best, 5, 1.8), pick2(best, A, W), pick(best, 1, 0.22))
        }
        let u = 0.5 - 0.5 * cos(t * 0.6)
        let q54: Double = 60 - 115 * u + 18 * sin(u * 9)
        p.glow(-155 + 310 * u, q54, 50, A, 1)
        let q55: Double = 60 - 115 * u + 18 * sin(u * 9)
        p.dot(-155 + 310 * u, q55, 9, W, 1)
    }
    static func lb3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 190, A, 0.28)
        let gap = 34 * (0.5 + 0.5 * cos(t * 0.6))
        for i in 0..<17 {
            let x = -152 + Double(i) * 19
            p.line(x, wave(x, t * 0.4) - gap / 2, x, wave(x, t * 0.4) + gap / 2, 2, W, 0.2)
        }
        for i in 0..<81 { let x = -160 + Double(i) * 4; p.to(x, wave(x, t * 0.4) - gap / 2) }
        p.stroke(5, A, 1)
        for i in 0..<81 { let x = -160 + Double(i) * 4; p.to(x, wave(x, t * 0.4) + gap / 2) }
        p.stroke(4, W, 0.75)
        for i in 0..<4 { let x = -114 + Double(i) * 76; p.dot(x, wave(x, t * 0.4) - gap / 2, 7, W, 1) }
    }
    static func box(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ down: Double) {
        p.glow(0, 30, 180, A, 0.38)
        for i in 0..<3 {
            let k = frac(t * 0.3 + Double(i) / 3)
            let y = mix(-150, 20, pick(down > 0, k, 1 - k))
            p.glass(Double(i - 1) * 20, y, 84, 56, 10, A, 0.9 * ease(min(k, 1 - k) * 4))
            p.bar(Double(i - 1) * 20, y - 8, 50, 5, 2.5, W, 0.7 * ease(min(k, 1 - k) * 4))
            let q56: Double = Double(i - 1) * 20 - 8
            let q57: Double = 0.4 * ease(min(k, 1 - k) * 4)
            p.bar(q56, y + 6, 34, 5, 2.5, W, q57)
        }
        p.glass(0, 80, 220, 100, 24, A, 1)
        p.line(-34, 36, 34, 36, 6, W, 0.85)
        check(p, 0, 82, 17, unit(frac(t * 0.3) * 3), W, ease((1 - frac(t * 0.3)) * 5))
    }
    static func lb4(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) { box(p, t, a, A, 1) }

    // Nutrition
    static func nu1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.32)
        p.disc(0, 0, 118, W, 0.5)
        p.ring(0, 0, 84, 2, W, 0.2, 0, 1)
        let s = t * 0.02
        p.ring(0, 0, 118, 9, GREEN, 1, s, s + 0.42 * ease(a * 1.6))
        p.ring(0, 0, 118, 9, A, 1, s + 0.46, s + 0.46 + 0.24 * ease(a * 1.6 - 0.2))
        p.ring(0, 0, 118, 9, GOLD, 1, s + 0.74, s + 0.74 + 0.22 * ease(a * 1.6 - 0.4))
        p.ball(-26, 14, 30, RED, 1)
        p.ball(28, 20, 26, GOLD, 1)
        p.ball(4, -24, 28, 0x4FCB6A, 1)
        for i in 0..<3 {
            for j in 0..<13 {
                let k = Double(j) / 12
                let q58: Double = 6 * sin(k * 6 + t * 1.6 + Double(i))
                let q59: Double = -22 + Double(i) * 22 + q58
                p.to(q59, -62 - 52 * k)
            }
            p.stroke(3, W, 0.3 + 0.15 * sin(t + Double(i) * 2))
        }
    }
    static func nu2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.3)
        let k = 0.5 - 0.5 * cos(t * 1.4)
        for i in 0..<23 {
            let w = 2 + 6 * rnd(i + 3)
            let x = -88 + Double(i) * 8
            p.bar(x, 0, w, 112, 1, W, 0.5 + 0.5 * ease(1 - abs(k - Double(i) / 22) * 5))
        }
        for i in 0..<4 {
            let x = pick(i % 2 == 0, -1, 1) * (122 + 4 * sin(t * 2))
            let y = pick(i < 2, -1, 1) * (92 + 4 * sin(t * 2))
            p.to(x, y * 0.62)
            p.to(x, y)
            p.to(x * 0.72, y)
            p.stroke(7, A, 1)
        }
        let x = -100 + 200 * k
        p.glow(x, 0, 60, A, 0.8)
        p.line(x, -76, x, 76, 4, A, 1)
    }
    static func nu3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 185, A, 0.35)
        for i in 0..<3 {
            let r = 128 - Double(i) * 32
            let c = pick2(i == 0, A, pick2(i == 1, GOLD, GREEN))
            let k = ease(a * 1.5 - Double(i) * 0.15) * (0.82 - 0.14 * Double(i) + 0.03 * sin(t + Double(i)))
            p.ring(0, 0, r, 20, c, 0.16, 0, 1)
            p.ring(0, 0, r, 20, c, 1, 0, k)
            p.glow(sin(k * TAU) * r, -cos(k * TAU) * r, 32, c, 0.9)
        }
        p.glow(0, 0, 40, W, 0.4)
        drop(p, 0, 0, 16)
        p.fill(W, 0.95)
    }
    static func nu4(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(-94, 0, 120, A, 0.4)
        p.glow(94, 0, 120, 0x6F8BFF, 0.4)
        for k in 0..<3 {
            for i in 0..<31 {
                let u = Double(i) / 30
                let q60: Double = sin(u * 3.1416) * (Double(k) - 1) * 52
                let q61: Double = 5 * sin(u * 7 + t * 1.5)
                let q62: Double = q60 + q61
                p.to(-94 + 188 * u, q62)
            }
            p.stroke(2, W, 0.25)
            for j in 0..<3 {
                let u = frac(t * 0.24 + Double(j) / 3 + Double(k) * 0.13)
                let q63: Double = sin(u * 3.1416) * (Double(k) - 1) * 52
                let q64: Double = 5 * sin(u * 7 + t * 1.5)
                let q65: Double = q63 + q64
                p.dot(-94 + 188 * u, q65, 4.5, pick2(u < 0.5, A, 0x9DB1FF), sin(u * 3.1416))
            }
        }
        p.disc(-94, 0, 50, A, 1)
        p.line(-107, -22, -107, 24, 5, W, 1)
        p.line(-114, -22, -114, -8, 3, W, 1)
        p.line(-100, -22, -100, -8, 3, W, 1)
        p.line(-114, -7, -100, -7, 3, W, 1)
        p.line(-80, -22, -80, 24, 5, W, 1)
        p.line(-76, -20, -76, 0, 6, W, 1)
        p.disc(94, 0, 50, 0x6F8BFF, 1)
        moon(p, 94, 0, 24, W, 1)
    }

    // Ramadan
    static func ra1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        stars(p, t, 0.9)
        p.glow(-20, -30, 170, A, 0.4)
        moon(p, -28, -28, 82, 0xFFD98A, 1)
        let g = 0.09 * sin(t * 1.1)
        let x = 82 + sin(g) * 90
        p.line(82, -165, x, -62, 1.5, 0xFFD98A, 0.8)
        p.glow(x, -30, 74, GOLD, 0.65 + 0.12 * sin(t * 5))
        p.to(x - 10, -62)
        p.to(x + 10, -62)
        p.to(x + 19, -44)
        p.to(x + 19, -14)
        p.to(x + 10, 2)
        p.to(x - 10, 2)
        p.to(x - 19, -14)
        p.to(x - 19, -44)
        p.to(x - 10, -62)
        p.stroke(3, 0xFFD98A, 1)
        p.dot(x, -28, 8, 0xFFF2CF, 1)
        hills(p, t, 70, A)
    }
    static func ra2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        stars(p, t, 0.6)
        p.arc(0, 60, 130, 3, W, 0.18, -0.25, 0.25)
        let k = frac(t * 0.16)
        p.arc(0, 60, 130, 5, A, 1, -0.25, -0.25 + 0.5 * k)
        let g = (-0.25 + 0.5 * k) * TAU
        p.glow(sin(g) * 130, 60 - cos(g) * 130, 90, GOLD, 0.8)
        p.dot(sin(g) * 130, 60 - cos(g) * 130, 17, 0xFFE2A0, 1)
        moon(p, -130, 60, 15, W, 0.95)
        moon(p, 130, 60, 15, 0xFFD98A, 0.95)
        hills(p, t, 80, A)
    }
    static func ra3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        dial(p, t, ease(a) * (0.76 + 0.03 * sin(t)), GOLD)
        moon(p, 0, 0, 44, 0xFFE2A0, 1)
    }

    // Import
    static func im1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        // A stream of days pouring in.
        p.glow(0, 0, 180, A, 0.35)
        for i in 0..<90 {
            let k = frac(t * (0.1 + 0.08 * rnd(i)) + rnd(i + 90))
            let g = (rnd(i + 30) + k * 0.6) * TAU
            let r = 165 * (1 - k) + 44
            let q66: Double = 1 + 3 * rnd(i + 60)
            let q67: Double = ease(k * 4) * ease((1 - k) * 6)
            p.dot(sin(g) * r, -cos(g) * r, q66, pick2(i % 4 == 0, W, A), q67)
        }
        p.ball(0, 0, 50 + 2 * sin(t * 2), A, 1)
        let d = 4 * sin(t * 2.4)
        p.line(0, -22 + d, 0, 18 + d, 6, W, 1)
        p.to(-15, 4 + d)
        p.to(0, 19 + d)
        p.to(15, 4 + d)
        p.stroke(6, W, 1)
    }
    static func im2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.35)
        let y = 5 * sin(t * 1.2)
        p.glass(0, 8 + y, 230, 156, 22, A, 1)
        p.to(-108, -58 + y)
        p.to(0, 26 + y)
        p.to(108, -58 + y)
        p.stroke(5, W, 0.75)
        let k = pulse(t * 0.4, 0.2)
        let q68: Double = 20 + 24 * frac(t * 0.4)
        let q69: Double = 0.8 * (1 - frac(t * 0.4))
        p.ring(112, -66 + y, q68, 2.5, GREEN, q69, 0, 1)
        p.ball(112, -66 + y, 20 + 2 * k, 0x12B96A, ease(a * 2 - 0.8))
        check(p, 112, -66 + y, 8, ease(a * 2 - 1), W, ease(a * 2 - 1))
        dust(p, t, 26, 130, 165, W, 0.6)
    }
    static func im3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) { box(p, t, a, A, 1) }

    // Wateen Age
    static func wa1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) { sheets(p, t, a, A, 6) }
    static func wa2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        // A speedometer of ticks, bent round a drum.
        p.glow(0, 0, 180, A, 0.35)
        let v = 0.22 * sin(t * 0.7)
        for i in 0..<25 {
            let g = (Double(i) - 12) / 12 * 1.45
            let x = sin(g) * 150
            let near = ease(1 - abs(g - v * 3) * 3.4)
            let h = 62 * cos(g) + 26
            let q70: Double = -h * (0.72 + 0.5 * near)
            let q71: Double = h * (0.72 + 0.5 * near)
            let q72: Double = 3 + 6 * cos(g) + 3 * near
            let q73: Double = 0.1 + 0.35 * cos(g) + 0.6 * near
            p.line(x, q70, x, q71, q72, pick2(near > 0.5, A, W), q73)
        }
        let x = sin(v * 3) * 150
        p.to(x, 118)
        p.to(x - 10, 134)
        p.to(x + 10, 134)
        p.fill(A, 1)
        p.glow(x, 0, 80, A, 0.7)
    }

    // Home
    static func td1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        for i in 0..<3 {
            let c = pick2(i == 0, 0x9DB2D6, pick2(i == 1, GREEN, BLUE))
            let x = -106 + Double(i) * 106
            let y = 10 * sin(t * 0.8 + Double(i) * 1.1)
            let r = pick(i == 1, 52, 40)
            let part = pick(i == 0, 0.84, pick(i == 1, 0.72, 0.56)) + 0.03 * sin(t * 0.9 + Double(i))
            let q80: Double = ease(a * 1.6 - Double(i) * 0.2)
            p.glow(x, y, r * 2, c, 0.35)
            p.ring(x, y, r, 11, W, 0.09, 0, 1)
            p.ring(x, y, r, 11, c, 1, 0, max(0.02, part * q80))
            if i == 0 { moon(p, x, y, 13, W, 0.95) }
            if i == 1 {
                heart(p, x, y + 1, 17 + 2 * pulse(t, 0.25))
                p.fill(W, 0.95)
            }
            if i == 2 {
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
    static func td2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let k = frac(t * 0.3)
        let go = ease(k * 2.6 - 1.4)
        p.glow(0, 0, 180, A, 0.35)
        for i in 0..<4 {
            let d = 3 - i
            let deep = Double(d) - pick(d > 0, go, 0)
            let x = pick(d == 0, -330 * go, 0)
            let q81: Double = deep * 26 * ease(a)
            let y = 26 - q81
            let w = 250 - deep * 24
            let q82: Double = pick(d == 3, go, 1)
            let c = pick2(d % 2 == 0, A, B)
            p.bar(x, y, w, 118, 20, K, 0.9 * q82)
            p.glass(x, y, w, 118, 20, c, 0.5 * q82)
            if d < 2 {
                let o = pick(d == 0, 1, go)
                p.disc(x - w / 2 + 38, y - 22, 17, c, 0.9 * o)
                p.bar(x + 12, y - 28, 120, 9, 4.5, W, 0.9 * o)
                p.bar(x - 8, y - 10, 80, 7, 3.5, W, 0.4 * o)
                p.bar(x, y + 24, w - 44, 10, 5, W, 0.12 * o)
                let q83: Double = (w - 44) * 0.62
                p.bar(x - (w - 44 - q83) / 2, y + 24, q83, 10, 5, c, o)
            }
        }
    }
    static func td3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let step = floor(t * 0.5) + ease(frac(t * 0.5) * 2.4 - 1.4)
        p.glow(0, 0, 170, B, 0.3)
        for i in 0..<7 {
            let at = Double(i) - 3 + frac(step)
            let near = ease(1 - abs(at))
            let x = at * 66
            let id = Double(i) - floor(step)
            let part = 0.35 + 0.55 * frac(sin(id * 7.3 + 2) * 91.7)
            let r = 23 + 27 * near
            let c = pick2(part < 0.5, YELLOW, GREEN)
            let q84: Double = ease(a) * (1 - 0.24 * abs(at))
            p.glow(x, 0, r * 2, c, 0.5 * near)
            p.ring(x, 0, r, 6 + 6 * near, W, 0.1 * q84, 0, 1)
            p.ring(x, 0, r, 6 + 6 * near, c, q84, 0, part)
        }
        let nudge = 5 * pulse(t * 0.5 - 0.6, 0.3)
        p.to(-92 - nudge, 88)
        p.to(-104 - nudge, 100)
        p.to(-92 - nudge, 112)
        p.stroke(5, W, 0.95)
        p.to(92, 88)
        p.to(104, 100)
        p.to(92, 112)
        p.stroke(5, W, 0.35)
        p.bar(0, 100, 92, 11, 5.5, W, 0.5)
    }

    // Recovery
    static func rc1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let e = ease(a)
        p.glow(0, 0, 150, GREEN, 0.3)
        p.ring(0, 0, 62, 13, W, 0.08, 0, 1)
        p.ring(0, 0, 62, 13, GREEN, 1, 0, max(0.02, 0.78 * e))
        for i in 0..<3 {
            let g = (Double(i) / 3 + t * 0.018) * TAU
            let x = sin(g) * 116 * e
            let y = -cos(g) * 116 * e
            for j in 0..<3 {
                let k = frac(t * 0.45 + Double(j) / 3 + Double(i) * 0.21)
                let q85: Double = 0.72 - 0.16 * k
                p.dot(x * q85, y * q85, 2.6, W, 0.8 * pulse(k - 0.5, 0.5))
            }
            p.disc(x, y, 34, pick2(i == 0, A, pick2(i == 1, RED, BLUE)), 0.5)
            if i == 0 {
                p.to(x - 21, y)
                p.to(x - 9, y)
                p.to(x - 4, y - 14)
                p.to(x + 4, y + 11)
                p.to(x + 8, y)
                p.to(x + 21, y)
                p.stroke(3.2, W, 0.75 + 0.25 * pulse(t, 0.25))
            }
            if i == 1 {
                heart(p, x, y + 1, 13 + 1.6 * pulse(t, 0.25))
                p.fill(W, 0.95)
            }
            if i == 2 { moon(p, x - 1, y, 15, W, 0.95) }
        }
        p.dot(0, 0, 7 + 1.5 * pulse(t * 0.5, 0.4), W, 1)
    }
    static func rc2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let e = ease(a)
        p.glow(0, 0, 158, GREEN, 0.16)
        p.bar(0, 0, 300, 86 * e, 2, GREEN, 0.16)
        p.line(-150, -43 * e, 150, -43 * e, 1.6, GREEN, 0.7)
        p.line(-150, 43 * e, 150, 43 * e, 1.6, GREEN, 0.7)
        for i in 0..<8 {
            let q86: Double = 26 * sin(Double(i) * 1.9 + 0.6) - 8 * cos(Double(i) * 3.1)
            p.dot(-136 + Double(i) * 34, q86, 5.5 * unit(a * 9 - Double(i)), W, 0.45)
        }
        let z = -72 + 5 * sin(t * 1.6)
        p.line(136, z + 16, 136, -46, 2, W, 0.35)
        p.glow(136, z, 46, GREEN, 0.8)
        p.knob(136, z, 12 * unit(a * 9 - 8), GREEN)
    }
    static func rc3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let now = floor(frac(t / 6.6 + 0.34) * 3)
        for i in 0..<3 {
            let c = pick2(i == 0, RED, pick2(i == 1, YELLOW, GREEN))
            let y = 92 - Double(i) * 92
            let on = pick(now == Double(i), 1, 0)
            let part = pick(i == 0, 0.24, pick(i == 1, 0.52, 0.86)) * ease(a * 1.4)
            p.glow(-96, y, 80, c, 0.15 + 0.45 * on)
            p.ring(-96, y, 30, 8, W, 0.1, 0, 1)
            p.ring(-96, y, 30, 8, c, 0.55 + 0.45 * on, 0, max(0.02, part))
            p.bar(38, y, 178, 16, 8, W, 0.08)
            let w = max(16, 178 * part)
            p.bar(-51 + w / 2, y, w, 16, 8, c, 0.45 + 0.55 * on)
        }
    }

    // Sleep
    static func sl1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let breath = ease(0.5 - 0.5 * cos(t * 1.1))
        stars(p, t, 0.8)
        p.glow(0, -34, 170, A, 0.45)
        for i in 0..<3 {
            let k = frac(t * 0.16 + Double(i) / 3)
            p.ring(0, -34, 58 + 74 * k, 2, B, 0.5 * (1 - k), 0, 1)
        }
        moon(p, -5, -34 - 4 * breath, (46 + 3 * breath) * ease(a * 1.4), W, 0.97)
        for k in 0..<3 {
            for i in 0..<61 {
                let x = -160 + Double(i) * 5.334
                let q87: Double = sin(x * 0.03 + t * 0.7 + Double(k) * 1.4) * (15 - Double(k) * 3)
                p.to(x, 104 + Double(k) * 17 + q87)
            }
            p.stroke(pick(k == 0, 4, 2.4), pick2(k == 0, W, A), 0.9 - 0.28 * Double(k))
        }
    }
    static func sl2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        // Awake on top, then REM, light and deep; a light passes through the night.
        let head = frac(t * 0.13 + 0.55)
        p.glow(0, 0, 170, A, 0.25)
        for k in 0..<4 { p.line(-150, -72 + Double(k) * 48, 150, -72 + Double(k) * 48, 1, W, 0.1) }
        for i in 0..<18 {
            let n = Double(i)
            // Awake, down to deep twice early on, more and longer REM toward the morning, awake once.
            let deep = pick(i >= 2 && i <= 4, 1, 0) + pick(i == 7 || i == 8, 1, 0)
            let rem = pick(i == 6, 1, 0) + pick(i == 10 || i == 11, 1, 0) + pick(i >= 14 && i <= 16, 1, 0)
            let up = pick(i == 0 || i == 12 || i == 17, 1, 0)
            let level = 2 + deep - rem - up * 2
            let x = -142 + n * 16.7
            let y = -72 + level * 48
            let c = pick2(level < 0.5, 0xE8ECF2, pick2(level < 1.5, 0xB08CFF, pick2(level < 2.5, 0x7FA6FF, 0x4A62F0)))
            let near = ease(1 - abs(head * 18 - 0.5 - n) / 2.2)
            let q89: Double = ease(a * 2.4 - n * 0.075)
            p.glow(x, y, 46, c, 0.7 * near)
            p.bar(x, y, 15.4 * q89, 20 + 6 * near, 6, c, 0.6 + 0.4 * near)
        }
        p.line(-150 + 300 * head, -98, -150 + 300 * head, 98, 1.6, W, 0.55)
        p.dot(-150 + 300 * head, -98, 4, W, 1)
    }
    static func sl3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        // The base, a hard day and a short night on top, and a nap that takes some off.
        let k = frac(t * 0.13 + 0.5) * 4
        let day = ease((k - 0.2) * 2)
        let night = ease((k - 1.1) * 2)
        let nap = ease((k - 2.2) * 1.6)
        let gone = ease((k - 3.6) * 2.6)
        let h1 = 44 * day * (1 - gone)
        let h2 = 38 * night * (1 - nap * 0.6) * (1 - gone)
        let top = 24 - h1 - h2
        p.glow(0, 20, 170, A, 0.4)
        p.bar(0, 76, 128, 104 * ease(a), 16, A, 0.95)
        moon(p, -2, 76, 19 * ease(a), W, 0.95)
        if h1 > 3 { p.bar(0, 21 - h1 / 2, 128, h1 - 2, min(14, h1 / 2), GOLD, 0.95) }
        if h2 > 3 { p.bar(0, 18 - h1 - h2 / 2, 128, h2 - 2, min(14, h2 / 2), B, 0.95) }
        p.line(-112, top - 8, 112, top - 8, 2.4, W, 0.75)
        p.glow(112, top - 8, 36, W, 0.6)
        p.knob(112, top - 8, 9, A)
        for i in 0..<9 { p.line(-150, 128 - Double(i) * 30, -140 + pick(i % 2 == 0, 8, 0), 128 - Double(i) * 30, 2, W, 0.28) }
    }

    // Vitals
    static func vi1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 180, A, 0.25)
        for i in 0..<4 {
            let c = pick2(i == 0, 0x4AD6FF, pick2(i == 1, RED, pick2(i == 2, GREEN, 0xFF9A4A)))
            let x = pick(i % 2 == 0, -72, 72) * ease(a * 1.4)
            let y = pick(i < 2, -72, 72) * ease(a * 1.4) + 4 * sin(t * 0.9 + Double(i) * 1.5)
            p.glow(x, y, 84, c, 0.3)
            p.glass(x, y, 124, 124, 26, c, 0.42)
            if i == 0 {
                for j in 0..<31 {
                    let u = -40 + Double(j) * 2.667
                    p.to(x + u, y + sin(u * 0.13 + t * 1.6) * 16)
                }
                p.stroke(4.5, W, 0.95)
            }
            if i == 1 {
                heart(p, x, y + 2, 27 + 4 * pulse(t, 0.25))
                p.fill(W, 0.95)
            }
            if i == 2 { beat(p, x - 44, x + 44, y, 28, frac(t * 0.42), 4, W) }
            if i == 3 {
                p.bar(x, y - 9, 16, 58, 8, W, 0.3)
                p.dot(x, y + 24, 15, W, 0.95)
                let h = 26 + 8 * sin(t * 0.9)
                p.bar(x, y + 20 - h / 2, 8, h, 4, W, 0.95)
            }
        }
    }
    static func vi2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        for i in 0..<4 {
            let c = pick2(i == 0, 0x4AD6FF, pick2(i == 1, RED, pick2(i == 2, GREEN, 0xFF9A4A)))
            let x = -114 + Double(i) * 76
            let mid = 10 * sin(Double(i) * 2.2)
            let high = 96 * ease(a * 1.6 - Double(i) * 0.18)
            let y = mid + sin(t * 0.8 + Double(i) * 1.7) * 30
            p.bar(x, 0, 30, 260, 15, W, 0.07)
            p.bar(x, mid, 30, max(30, high), 15, c, 0.42)
            p.line(x - 15, mid - high / 2, x + 15, mid - high / 2, 1.6, c, 0.9)
            p.line(x - 15, mid + high / 2, x + 15, mid + high / 2, 1.6, c, 0.9)
            p.glow(x, y, 40, c, 0.75)
            p.knob(x, y, 11, c)
        }
    }
    static func vi3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let e = ease(a)
        p.bar(0, 20, 310, 84 * e, 2, B, 0.16)
        p.line(-155, 20 - 42 * e, 155, 20 - 42 * e, 1.6, B, 0.7)
        p.line(-155, 20 + 42 * e, 155, 20 + 42 * e, 1.6, B, 0.7)
        for i in 0..<61 {
            let u = Double(i) / 60
            let q90: Double = sin(u * 17 + t * 0.35) * 15
            let q91: Double = ease((u - 0.68) * 4.4) * 104
            p.to(-150 + 286 * u, 24 + q90 * (1 - ease((u - 0.6) * 3)) - q91)
        }
        p.stroke(4.5, W, 0.9)
        for i in 0..<2 {
            let k = frac(t * 0.55 + Double(i) / 2)
            p.ring(136, -80, 14 + 34 * k, 2.4, 0xFF9A4A, 0.8 * (1 - k), 0, 1)
        }
        p.glow(136, -80, 70, 0xFF9A4A, 0.8)
        p.knob(136, -80, 12 * e, 0xFF9A4A)
    }

    // Trends
    static func tr1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 10, 190, A, 0.3)
        for i in 0..<24 {
            let n = Double(i)
            let q92: Double = 62 + n * 2.6 + 24 * sin(n * 0.9 + 1) + 12 * sin(n * 2.3)
            let h = q92 * ease(a * 2.2 - n * 0.05)
            let near = ease(1 - abs(frac(t * 0.14) * 28 - 2 - n) / 3)
            let x = -150 + n * 13.04
            p.beam(x, 110 - h / 2, 8, max(8, h), 4, pick2(i > 16, B, A), 0.5 + 0.5 * near)
            p.dot(x, 110 - h, 3 + 2 * near, W, 0.35 + 0.65 * near)
        }
        p.line(-156, 116, 156, 116, 1.6, W, 0.25)
    }
    static func tr2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(40, -20, 180, B, 0.3)
        for i in 0..<30 {
            let n = Double(i)
            let q93: Double = 78 - n * 4.6 + (rnd(i + 11) - 0.5) * 92
            p.dot(-145 + n * 10, q93, 4 * unit(a * 30 - n), A, 0.55 + 0.35 * sin(t * 1.4 + n))
        }
        let e = ease(a * 1.2)
        for i in 0..<41 {
            let u = Double(i) / 40 * e
            p.to(-145 + 284 * u, 82 - 138 * u + 7 * sin(u * 6 + t * 0.5))
        }
        p.stroke(6, W, 0.95)
        let x = -145 + 284 * e
        let y = 82 - 138 * e + 7 * sin(e * 6 + t * 0.5)
        p.glow(x, y, 70, B, 0.9)
        p.knob(x, y, 12, B)
    }
    static func tr3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        for i in 0..<3 {
            let h = pick(i == 1, 150, pick(i == 0, 104, 78)) * ease(a * 1.6 - Double(i) * 0.15)
            let x = -96 + Double(i) * 96
            let c = pick2(i == 1, GOLD, pick2(i == 0, A, B))
            let y = 118 - h
            let up = 5 * sin(t * 1.1 + Double(i) * 1.3)
            p.glow(x, y - 30, 80, c, 0.4)
            p.beam(x, 118 - h / 2, 78, max(16, h), 14, c, 0.55)
            p.disc(x, y - 38 + up, 26, c, 0.8)
            for j in 0..<10 {
                let g = Double(j) / 10 * TAU
                let r = pick(j % 2 == 0, 13, 5.6)
                p.to(x + sin(g) * r, y - 38 + up - cos(g) * r)
            }
            p.fill(W, 0.95)
        }
        dust(p, t, 26, 70, 160, GOLD, 0.6)
    }

    // Health
    static func he1(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        p.glow(0, 0, 170, A, 0.4)
        p.ring(0, 0, 122, 1.6, W, 0.16, 0, 1)
        p.ring(0, 0, 80, 1.6, W, 0.12, 0, 1)
        for i in 0..<5 {
            let c = pick2(i == 0, 0x9DB2D6, pick2(i == 1, GREEN, pick2(i == 2, BLUE, pick2(i == 3, 0x35C8E0, RED))))
            let g = (Double(i) / 5 + t * 0.02) * TAU
            let x = sin(g) * 122 * ease(a * 1.4)
            let y = -cos(g) * 122 * ease(a * 1.4)
            p.line(x * 0.44, y * 0.44, x * 0.8, y * 0.8, 1.8, c, 0.5)
            let k = frac(t * 0.5 + Double(i) * 0.37)
            p.dot(x * (0.8 - 0.36 * k), y * (0.8 - 0.36 * k), 3, W, pulse(k - 0.5, 0.5))
            p.glow(x, y, 46, c, 0.6)
            p.ball(x, y, 20, c, 1)
        }
        p.disc(0, 0, 50, A, 0.55)
        heart(p, 0, 2, 25 + 3 * pulse(t, 0.25))
        p.fill(W, 0.95)
    }
    static func he2(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let now = floor(frac(t * 0.16) * 4)
        let press = pulse(frac(t * 0.64) - 0.35, 0.3)
        p.glow(0, 0, 180, A, 0.28)
        for i in 0..<4 {
            let on = pick(now == Double(i), press, 0)
            let c = pick2(i == 0, GREEN, pick2(i == 1, BLUE, pick2(i == 2, 0x35C8E0, RED)))
            let y = -105 + Double(i) * 70
            let q94: Double = 60 * (1 - ease(a * 1.8 - Double(i) * 0.2))
            p.glow(q94, y, 150, c, 0.5 * on)
            p.glass(q94, y, 290 - 8 * on, 58, 16, c, 0.25 + 0.4 * on)
            p.disc(q94 - 112, y, 17, c, 0.9)
            p.bar(q94 - 34, y - 7, 92, 8, 4, W, 0.9)
            p.bar(q94 - 48, y + 10, 64, 6, 3, W, 0.35)
            let q95: Double = q94 + 116 + 6 * on
            p.to(q95, y - 8)
            p.to(q95 + 8, y)
            p.to(q95, y + 8)
            p.stroke(3.4, W, 0.5 + 0.5 * on)
        }
    }
    static func he3(_ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) {
        let s = (1 + 0.015 * sin(t * 1.1)) * ease(a * 1.5)
        p.glow(0, 0, 185, A, 0.4)
        for i in 0..<41 {
            let u = Double(i) / 40
            let q96: Double = 96 * (1 - pow(u, 3.2))
            p.to(q96 * s, (-88 + 206 * u) * s)
        }
        for i in 0..<41 {
            let u = 1 - Double(i) / 40
            let q97: Double = -96 * (1 - pow(u, 3.2))
            p.to(q97 * s, (-88 + 206 * u) * s)
        }
        p.to(0, -116 * s)
        p.fill(A, 0.34)
        for i in 0..<41 {
            let u = Double(i) / 40
            let q98: Double = 96 * (1 - pow(u, 3.2))
            p.to(q98 * s, (-88 + 206 * u) * s)
        }
        for i in 0..<41 {
            let u = 1 - Double(i) / 40
            let q99: Double = -96 * (1 - pow(u, 3.2))
            p.to(q99 * s, (-88 + 206 * u) * s)
        }
        p.to(0, -116 * s)
        p.to(96 * s, -88 * s)
        p.stroke(4, A, 0.95)
        beat(p, -70, 70, 0, 34, frac(t * 0.42), 5, W)
    }
    // END

    private static let all: [String: (Pen, Double, Double, Int, Int) -> Void] = [
        "sp1": sp1, "sp2": sp2, "sp4": sp4, "sp5": sp5, "sp8": sp8, "j1": j1, "j2": j2, "j5": j5, "j6": j6,
        "st1": st1, "st2": st2, "st3": st3, "st4": st4, "st5": st5, "sm1": sm1, "sm2": sm2, "sm3": sm3, "sm4": sm4, "sm5": sm5,
        "co1": co1, "co2": co2, "co3": co3, "co4": co4, "co5": co5, "cm1": cm1, "cm2": cm2, "cm3": cm3,
        "hc1": hc1, "hc2": hc2, "hc3": hc3, "hc4": hc4, "sv1": sv1, "sv2": sv2, "sv3": sv3, "sv4": sv4,
        "lb1": lb1, "lb2": lb2, "lb3": lb3, "lb4": lb4, "nu1": nu1, "nu2": nu2, "nu3": nu3, "nu4": nu4,
        "ra1": ra1, "ra2": ra2, "ra3": ra3, "im1": im1, "im2": im2, "im3": im3, "wa1": wa1, "wa2": wa2,
        "td1": td1, "td2": td2, "td3": td3, "rc1": rc1, "rc2": rc2, "rc3": rc3, "sl1": sl1, "sl2": sl2, "sl3": sl3,
        "vi1": vi1, "vi2": vi2, "vi3": vi3, "tr1": tr1, "tr2": tr2, "tr3": tr3, "he1": he1, "he2": he2, "he3": he3,
    ]
    /// The picture for one card.
    static func draw(_ id: String, _ p: Pen, _ t: Double, _ a: Double, _ A: Int, _ B: Int) { all[id]?(p, t, a, A, B) }
}

private func pick2(_ c: Bool, _ x: Int, _ y: Int) -> Int { c ? x : y }
