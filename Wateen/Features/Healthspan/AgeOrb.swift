import SwiftUI
import UIKit


struct OrbLook: Equatable {
    /// Top and bottom of the rim line, of the glow inside it, and of the dust.
    let rim: (SIMD3<Double>, SIMD3<Double>), glow: (SIMD3<Double>, SIMD3<Double>), dust: (SIMD3<Double>, SIMD3<Double>)

    private init(_ r0: UInt32, _ r1: UInt32, _ g0: UInt32, _ g1: UInt32, _ d0: UInt32, _ d1: UInt32) {
        func c(_ h: UInt32) -> SIMD3<Double> { SIMD3(Double(h >> 16 & 255), Double(h >> 8 & 255), Double(h & 255)) / 255 }
        rim = (c(r0), c(r1)); glow = (c(g0), c(g1)); dust = (c(d0), c(d1))
    }
    private init(_ a: OrbLook, _ b: OrbLook, _ k: Double) {
        func m(_ x: SIMD3<Double>, _ y: SIMD3<Double>) -> SIMD3<Double> { x + (y - x) * k }
        rim = (m(a.rim.0, b.rim.0), m(a.rim.1, b.rim.1)); glow = (m(a.glow.0, b.glow.0), m(a.glow.1, b.glow.1))
        dust = (m(a.dust.0, b.dust.0), m(a.dust.1, b.dust.1))
    }
    func toward(_ other: OrbLook, _ k: Double) -> OrbLook { OrbLook(self, other, k) }
    static func == (a: OrbLook, b: OrbLook) -> Bool { a.rim == b.rim && a.glow == b.glow && a.dust == b.dust }

    static let older = OrbLook(0xB8701F, 0xE0AE34, 0x74420F, 0x8E6F1D, 0xEDBB62, 0xFFE07A)
    static let younger = OrbLook(0x1FA86C, 0x35E69A, 0x0C5638, 0x178055, 0x4FE3A0, 0x8CFFC9)
    static let onTrack = OrbLook(0x4A8FCB, 0x3FD0BC, 0x224E78, 0x1F7A6E, 0x86C6FF, 0x7DF0DC)
    static let locked = OrbLook(0xB53BE0, 0xD85BFF, 0x4C1766, 0x6A2488, 0xD98CFF, 0xF0B4FF)
    static let hidden = OrbLook(0x74787E, 0xA9ADB3, 0x3A3D42, 0x484C51, 0xC4C8CD, 0xE8EAEC)

    /// Under a quarter of a year either way reads as the same age, as the words beside it do.
    static func of(gap: Double) -> OrbLook { gap <= -0.25 ? younger : gap < 0.25 ? onTrack : older }
}

private func rnd(_ i: Int) -> Double { let x = sin(Double(i) * 12.9898 + 4.1) * 43758.5453; return x - floor(x) }
private func ease(_ x: Double) -> Double { let u = min(1, max(0, x)); return u * u * (3 - 2 * u) }

/// The dust and the moving edge. The orb is a circle of radius 1 round (0, 0).
/// Between the marks: plain arithmetic only, previewed by Tools/intro-art/orb.js.
final class OrbField {
    let n: Int
    var px: [Double] = [], py: [Double] = [], vx: [Double] = [], vy: [Double] = []
    /// Where each speck rests, how far it floats in, how lit it is.
    var home: [Double] = [], pull: [Double] = [], lit: [Double] = []
    var wobble = 0.0
    var touching = false
    var fx = 0.0, fy = 0.0, fvx = 0.0, fvy = 0.0

    private var last: Double?
    private(set) var time = 0.0
    private var look: OrbLook?

    init(count: Int) {
        n = count
        for i in 0..<count {
            let g = rnd(i) * 6.28319, inner = rnd(i + 900) < 0.2
            home.append(inner ? 0.45 + 0.4 * rnd(i + 300) : 0.97 - 0.27 * rnd(i + 300) * rnd(i + 500))
            pull.append(rnd(i + 700) < 0.35 ? 0.25 + 0.6 * rnd(i + 800) : 0)
            let r = 0.15 + 0.5 * rnd(i + 100)
            px.append(sin(g) * r); py.append(-cos(g) * r)
            vx.append(0); vy.append(0); lit.append(0)
        }
    }

    // FIELD
    func edge(_ g: Double, _ t: Double) -> Double {
        let a: Double = 0.40 * sin(3 * g + 0.35 * t) + 0.34 * sin(5 * g - 0.28 * t + 1.3)
        let b: Double = 0.34 * sin(8 * g + 0.2 * t + 2.1) + 0.18 * sin(2 * g - 0.15 * t)
        return 1 + wobble * (a + b)
    }
    func step(_ dt: Double, _ t: Double) {
        let inward: Double = pow(max(0, sin(t * 0.62)), 3)
        let damp: Double = 1 - min(0.9, 2.6 * dt)
        for i in 0..<n {
            let x: Double = px[i]
            let y: Double = py[i]
            let r: Double = max(0.001, sqrt(x * x + y * y))
            let ux: Double = x / r
            let uy: Double = y / r
            let seed: Double = rnd(i + 40)
            var ax: Double = 0.25 * sin(t * 0.9 + seed * 40 + y * 5)
            var ay: Double = 0.25 * cos(t * 0.8 + seed * 70 + x * 5)
            var held: Double = 0
            if touching {
                let dx: Double = x - fx
                let dy: Double = y - fy
                let l: Double = max(0.02, sqrt(dx * dx + dy * dy))
                held = ease(1.15 - l / 1.1)
                let out: Double = (0.17 + 0.36 * rnd(i + 60) - l) * 20 * held
                ax += dx / l * out - dy / l * 4.5 * held + fvx * 2.2 * held
                ay += dy / l * out + dx / l * 4.5 * held + fvy * 2.2 * held
            }
            lit[i] += (held - lit[i]) * min(1, dt * pick(touching, 3, 0.8))
            let rest: Double = home[i] * (1 - inward * pull[i])
            let hold: Double = (rest - r) * 5 * (1 - 0.88 * held)
            let spin: Double = 0.12 * sin(t * 0.21 + seed * 6.28) + 0.05
            // Each speck keeps to its own part of the rim, so they spread out evenly again.
            let own: Double = sin(rnd(i) * 6.28319 + t * 0.03 - atan2(x, -y)) * 1.7 * (1 - held)
            let turn: Double = spin + own
            ax += ux * hold - uy * turn
            ay += uy * hold + ux * turn
            vx[i] = (vx[i] + ax * dt) * damp
            vy[i] = (vy[i] + ay * dt) * damp
            px[i] = x + vx[i] * dt
            py[i] = y + vy[i] * dt
            let now: Double = sqrt(px[i] * px[i] + py[i] * py[i])
            let most: Double = 0.975 * edge(atan2(px[i], -py[i]), t)
            if now > most {
                px[i] = px[i] / now * most
                py[i] = py[i] / now * most
                vx[i] = vx[i] * 0.6
                vy[i] = vy[i] * 0.6
            }
        }
        fvx = fvx * damp
        fvy = fvy * damp
    }
    // END

    func touch(_ p: CGPoint?) {
        guard let p else { touching = false; return }
        let x = Double(p.x), y = Double(p.y)
        if touching {
            fvx = min(6, max(-6, (x - fx) * 40)); fvy = min(6, max(-6, (y - fy) * 40))
        }
        fx = x; fy = y; touching = true
    }

    /// Moves everything on to `now` and draws it. `still` shows it settled, without motion.
    func draw(_ c: inout GraphicsContext, _ size: CGSize, now: Double, look target: OrbLook, wobble most: Double, still: Bool) {
        if still {
            if time == 0 {
                wobble = most
                for k in 0..<240 { step(1.0 / 60, Double(k) / 60 + 5.4) }
                time = 9.4
            }
            wobble = most; look = target
        } else {
            var dt = min(0.05, max(0, now - (last ?? now)))
            last = now
            time += dt
            // A true circle at first, then the edge comes alive.
            wobble += (most * ease((time - 0.6) / 2.4) - wobble) * min(1, dt * 2)
            look = look.map { $0.toward(target, min(1, dt * 2.2)) } ?? target
            while dt > 0.0001 { let d = min(dt, 1.0 / 60); step(d, time); dt -= d }
        }
        let l = look ?? target
        paint(&c, size, l)
    }

    private func paint(_ c: inout GraphicsContext, _ size: CGSize, _ l: OrbLook) {
        let half = Double(min(size.width, size.height)) / 2, R = half * 0.92
        let mid = CGPoint(x: size.width / 2, y: size.height / 2)
        func color(_ v: SIMD3<Double>, _ o: Double = 1) -> Color { Color(.sRGB, red: v.x, green: v.y, blue: v.z, opacity: o) }
        func down(_ pair: (SIMD3<Double>, SIMD3<Double>)) -> GraphicsContext.Shading {
            .linearGradient(Gradient(colors: [color(pair.0), color(pair.1)]), startPoint: CGPoint(x: mid.x, y: mid.y - R), endPoint: CGPoint(x: mid.x, y: mid.y + R))
        }
        var shape = Path()
        let steps = R > 60 ? 144 : 72
        shape.addLines((0..<steps).map { i in
            let g = Double(i) / Double(steps) * 6.28319, r = edge(g, time) * R
            return CGPoint(x: mid.x + sin(g) * r, y: mid.y - cos(g) * r)
        })
        shape.closeSubpath()
        c.fill(shape, with: down(l.glow))
        // Black glass in the middle, clearing towards the rim.
        let dark = Gradient(stops: [.init(color: .black, location: 0.44), .init(color: .black.opacity(0.86), location: 0.6),
                                    .init(color: .black.opacity(0.36), location: 0.82), .init(color: .black.opacity(0), location: 1)])
        c.fill(shape, with: .radialGradient(dark, center: mid, startRadius: 0, endRadius: R))
        let scale = max(0.42, R / 170)
        for i in 0..<n {
            let z = rnd(i + 600), soft = i % 9 == 0
            let grow = 1 + 1.1 * lit[i]
            let r = (soft ? 2.6 + 2.6 * z : 0.55 + 2.7 * z * z * z) * grow * scale
            let p = CGPoint(x: mid.x + px[i] * R, y: mid.y + py[i] * R)
            let tone = l.dust.0 + (l.dust.1 - l.dust.0) * min(1, max(0, (py[i] + 1) / 2))
            let o = soft ? 0.3 + 0.25 * lit[i] : 0.65 + 0.35 * lit[i]
            c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color(tone, o)))
        }
        c.stroke(shape, with: down(l.rim), lineWidth: max(1, 1.8 * scale))
    }
}

private func pick(_ c: Bool, _ x: Double, _ y: Double) -> Double { c ? x : y }

struct AgeOrb: View {
    var size: CGFloat = 200
    var look: OrbLook = .locked
    /// Pace of aging, -1 to 3: how uneven the edge gets. 1 while it isn't known.
    var pace: Double = 1
    /// Follows a finger on it.
    var interactive = false

    @State private var field: OrbField
    /// Only moves where it can be seen: not on a hidden tab, scrolled away, or under another page.
    @State private var inSight = true
    @Environment(\.tabVisible) private var tabVisible
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(size: CGFloat = 200, look: OrbLook = .locked, pace: Double = 1, interactive: Bool = false) {
        self.size = size; self.look = look; self.pace = pace; self.interactive = interactive
        _field = State(initialValue: OrbField(count: size > 150 ? 190 : 80))
    }

    private var still: Bool {
        #if DEBUG
        if UITestHook.screen != nil { return true }   // screenshots wait for the page to settle
        #endif
        return reduceMotion
    }

    var body: some View {
        let uneven = 0.008 + 0.085 * pow(min(1, max(0, (pace + 1) / 4)), 1.6)
        Moving(fps: size > 150 ? nil : 30, paused: still || !inSight || !tabVisible || scenePhase == .background) { now in
            Canvas { c, sz in
                field.draw(&c, sz, now: now.timeIntervalSinceReferenceDate, look: look, wobble: uneven, still: still)
            }
        }
        .frame(width: size, height: size)
        .background { Circle().fill(.black.opacity(scheme == .dark ? 0.75 : 0.22)).padding(size * 0.03).blur(radius: size * 0.09).offset(y: size * 0.02) }
        .onGeometryChange(for: Bool.self) { g in
            g.frame(in: .global).intersects(UIScreen.main.bounds)
        } action: { inSight = $0 }
        .overlay { if interactive { OrbTouch { p in field.touch(p) } } }
        .accessibilityHidden(true)
    }
}

/// The finger on the orb, in the orb's own space. A quick swipe still scrolls the page;
/// resting a finger for a moment holds the page still while it moves the dust.
private struct OrbTouch: UIViewRepresentable {
    let moved: (CGPoint?) -> Void

    func makeUIView(context: Context) -> Pad { let v = Pad(); v.moved = moved; return v }
    func updateUIView(_ v: Pad, context: Context) { v.moved = moved }

    final class Pad: UIView {
        var moved: ((CGPoint?) -> Void)?
        private let tick = UIImpactFeedbackGenerator(style: .soft)

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isAccessibilityElement = false
            let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
            hold.minimumPressDuration = 0.25   // a finger resting a moment before a swipe still scrolls
            hold.cancelsTouchesInView = false
            addGestureRecognizer(hold)
        }
        required init?(coder: NSCoder) { nil }

        /// Holding is what stops the page scrolling; the touches below do the moving.
        @objc private func held(_ g: UILongPressGestureRecognizer) { if g.state == .began { tick.impactOccurred(intensity: 0.6) } }

        private func place(_ touches: Set<UITouch>) {
            guard let t = touches.first else { return }
            let p = t.location(in: self), r = min(bounds.width, bounds.height) / 2 * 0.92
            guard r > 0 else { return }
            moved?(CGPoint(x: (p.x - bounds.midX) / r, y: (p.y - bounds.midY) / r))
        }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { place(touches) }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { place(touches) }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { moved?(nil) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { moved?(nil) }
    }
}
