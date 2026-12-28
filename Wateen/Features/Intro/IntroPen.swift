import SwiftUI

/// Draws the introduction scenes: light, glass and glow in a space where (0, 0) is the
/// middle and x, y run to ±175. Colours are plain hex numbers so Android can share the scenes.
final class Pen {
    private var g: GraphicsContext
    private var points: [CGPoint] = []

    init(_ context: GraphicsContext, _ size: CGSize) {
        g = context
        let k = min(size.width, size.height) / 350
        g.translateBy(x: size.width / 2, y: size.height / 2)
        g.scaleBy(x: k, y: k)
    }

    // MARK: Colour

    private func color(_ c: Int, _ o: Double) -> Color {
        Color(.sRGB, red: Double(c >> 16 & 255) / 255, green: Double(c >> 8 & 255) / 255, blue: Double(c & 255) / 255, opacity: min(1, max(0, o)))
    }
    private func toward(_ c: Int, _ end: Int, _ k: Double) -> Int {
        func part(_ shift: Int) -> Int {
            let v = Double(c >> shift & 255)
            return Int((v + (Double(end) - v) * k).rounded()) << shift
        }
        return part(16) | part(8) | part(0)
    }
    private func lighter(_ c: Int, _ k: Double) -> Int { toward(c, 255, k) }
    private func darker(_ c: Int, _ k: Double) -> Int { toward(c, 0, k) }
    private func down(_ y0: Double, _ y1: Double, _ a: Color, _ b: Color) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: [a, b]), startPoint: CGPoint(x: 0, y: y0), endPoint: CGPoint(x: 0, y: y1))
    }
    private func circle(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
    private func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> Path {
        Path(roundedRect: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), cornerRadius: min(r, w / 2, h / 2), style: .continuous)
    }
    private func radial(_ x: Double, _ y: Double, _ r: Double, _ stops: [(Double, Color)], focus: CGPoint = .zero) {
        let gradient = Gradient(stops: stops.map { Gradient.Stop(color: $0.1, location: $0.0) })
        let reach = r + Double(hypot(focus.x, focus.y))
        g.fill(circle(x, y, r), with: .radialGradient(gradient, center: CGPoint(x: x + Double(focus.x), y: y + Double(focus.y)), startRadius: 0, endRadius: reach))
    }

    // MARK: Lines and shapes

    func to(_ x: Double, _ y: Double) { points.append(CGPoint(x: x, y: y)) }
    private func path(closed: Bool = false) -> Path {
        defer { points.removeAll(keepingCapacity: true) }
        var p = Path()
        p.addLines(points)
        if closed { p.closeSubpath() }
        return p
    }
    func stroke(_ w: Double, _ c: Int, _ o: Double) {
        g.stroke(path(), with: .color(color(c, o)), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
    }
    func fill(_ c: Int, _ o: Double) { g.fill(path(closed: true), with: .color(color(c, o))) }
    /// Filled, fading out from y0 to y1.
    func fade(_ c: Int, _ o: Double, _ y0: Double, _ y1: Double) { g.fill(path(closed: true), with: down(y0, y1, color(c, o), color(c, 0))) }
    func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ w: Double, _ c: Int, _ o: Double) {
        to(x0, y0); to(x1, y1); stroke(w, c, o)
    }
    func dot(_ x: Double, _ y: Double, _ r: Double, _ c: Int, _ o: Double) {
        if r > 0, o > 0 { g.fill(circle(x, y, r), with: .color(color(c, o))) }
    }
    func glow(_ x: Double, _ y: Double, _ r: Double, _ c: Int, _ o: Double) {
        if o > 0 { radial(x, y, r, [(0, color(c, o * 0.75)), (0.35, color(c, o * 0.36)), (0.7, color(c, o * 0.08)), (1, color(c, 0))]) }
    }
    /// Part of a circle, from `a` to `b` turns.
    func arc(_ x: Double, _ y: Double, _ r: Double, _ w: Double, _ c: Int, _ o: Double, _ a: Double, _ b: Double) {
        guard b > a, o > 0, r > 0 else { return }
        var p = Path()
        p.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .degrees(a * 360 - 90), endAngle: .degrees(b * 360 - 90), clockwise: false)
        g.stroke(p, with: .color(color(c, o)), style: StrokeStyle(lineWidth: w, lineCap: .round))
    }
    func ring(_ x: Double, _ y: Double, _ r: Double, _ w: Double, _ c: Int, _ o: Double, _ a: Double, _ b: Double) { arc(x, y, r, w, c, o, a, b) }

    // MARK: Objects

    func bar(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ c: Int, _ o: Double) {
        if w > 0, h > 0, o > 0 { g.fill(box(x, y, w, h, r), with: .color(color(c, o))) }
    }
    /// A lit bar: bright at the top, with light round it.
    func beam(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ c: Int, _ o: Double) {
        glow(x, y - h / 2 + r, w * 1.7, c, o * 0.5)
        g.fill(box(x, y, w, h, r), with: down(y - h / 2, y + h / 2, color(lighter(c, 0.35), o), color(darker(c, 0.35), o * 0.75)))
    }
    func glass(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ c: Int, _ o: Double) {
        guard o > 0 else { return }
        let shape = box(x, y, w, h, r)
        g.fill(shape, with: .color(color(0x15191D, o * 0.72)))
        g.fill(shape, with: down(y - h / 2, y + h / 2, color(lighter(c, 0.3), o * 0.42), color(c, o * 0.1)))
        g.stroke(shape, with: down(y - h / 2, y + h / 2, color(0xFFFFFF, o * 0.6), color(c, o * 0.25)), lineWidth: 1.5)
    }
    /// Black glass with a coloured rim.
    func disc(_ x: Double, _ y: Double, _ r: Double, _ c: Int, _ o: Double) {
        radial(x, y, r, [(0, color(0x0B0E11, 0.9)), (0.55, color(0x0B0E11, 0.88)), (1, color(darker(c, 0.35), 0.25 + 0.6 * o))])
        g.stroke(circle(x, y, r), with: .color(color(lighter(c, 0.2), 0.25 + 0.7 * o)), lineWidth: 1.8)
    }
    func ball(_ x: Double, _ y: Double, _ r: Double, _ c: Int, _ o: Double) {
        guard o > 0 else { return }
        radial(x, y, r, [(0, color(lighter(c, 0.55), o)), (0.45, color(c, o)), (1, color(darker(c, 0.45), o))], focus: CGPoint(x: -r * 0.32, y: -r * 0.38))
    }
    func bubble(_ x: Double, _ y: Double, _ r: Double, _ c: Int, _ o: Double) {
        dot(x, y, r, c, o * 0.25)
        ring(x, y, r, 1.4, lighter(c, 0.5), o * 0.9, 0, 1)
        dot(x - r * 0.35, y - r * 0.35, r * 0.18, 0xFFFFFF, o)
    }
    func petal(_ x: Double, _ y: Double, _ r: Double, _ c: Int, _ o: Double) {
        radial(x, y, r, [(0, color(c, o * 0.25)), (0.7, color(c, o * 0.55)), (1, color(lighter(c, 0.2), o))])
        g.stroke(circle(x, y, r), with: .color(color(lighter(c, 0.5), min(1, o * 1.6))), lineWidth: 1.5)
    }
    func knob(_ x: Double, _ y: Double, _ r: Double, _ c: Int) {
        glow(x, y, r * 2.6, c, 0.7)
        dot(x, y, r, 0xFFFFFF, 1)
        dot(x, y, r * 0.5, c, 1)
    }

    /// A sheet lying in space: u runs along it, v towards you.
    private func onSlab(_ x: Double, _ y: Double, _ s: Double, _ k: Double, _ u: Double, _ v: Double) -> CGPoint {
        CGPoint(x: x + (u * 0.95 + v * 0.32) * s, y: y + (v * k - u * 0.13) * s)
    }
    func slab(_ x: Double, _ y: Double, _ s: Double, _ k: Double, _ c: Int, _ o: Double) {
        let corners = [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)].map { onSlab(x, y, s, k, $0.0, $0.1) }
        points = corners.map { CGPoint(x: $0.x, y: $0.y + 7) }
        fill(0x2A2F34, 0.95)
        points = corners
        fill(darker(c, 0.55), 0.96)
        points = corners + [corners[0]]
        stroke(1.5, c, min(1, o * 2))
    }
    func slabLine(_ x: Double, _ y: Double, _ s: Double, _ k: Double, _ v: Double, _ u0: Double, _ u1: Double, _ w: Double, _ c: Int, _ o: Double) {
        points = [onSlab(x, y, s, k, u0, v), onSlab(x, y, s, k, u1, v)]
        stroke(w, c, o)
    }

    /// The band: a woven strap and the screenless sensor on it.
    func band(_ x: Double, _ y: Double, _ s: Double, _ c: Int) {
        let saved = g
        g.translateBy(x: x, y: y)
        g.scaleBy(x: s, y: s)
        let cloth = color(darker(c, 0.45), 1)
        let strap = Gradient(stops: [.init(color: color(c, 0), location: 0), .init(color: cloth, location: 0.32), .init(color: cloth, location: 0.68), .init(color: color(c, 0), location: 1)])
        g.fill(box(0, 0, 84, 330, 6), with: .linearGradient(strap, startPoint: CGPoint(x: 0, y: -165), endPoint: CGPoint(x: 0, y: 165)))
        for i in 0..<33 {
            let q = -160 + Double(i) * 10
            line(-37, q, 37, q, 1.6, 0xFFFFFF, 0.13 * (1 - abs(q) / 165))
        }
        let sensor = box(0, 0, 96, 118, 24)
        g.fill(sensor, with: down(-59, 59, color(0x3A4148, 1), color(0x0E1114, 1)))
        g.stroke(sensor, with: down(-59, 59, color(0xFFFFFF, 0.75), color(c, 0.35)), lineWidth: 2)
        bar(0, -49, 58, 3, 1.5, 0xFFFFFF, 0.35)
        bar(0, 50, 30, 3, 1.5, c, 0.9)
        g = saved
    }
}
