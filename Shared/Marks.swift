import SwiftUI

// Shapes drawn by both the app and its home-screen widgets.

/// Which logo to draw: و and وتين in Arabic, the W and WATEEN in English.
enum Logo {
    /// The app answers with its own language; the widgets with the one the app saved for them.
    static var appIsArabic: (() -> Bool)?
    static var arabic: Bool { appIsArabic?() ?? WL.arabic }
}

/// The mark (100-unit box), one continuous stroke: the و in Arabic; in English a W whose
/// last stroke bends over like the aorta, which is what wateen means.
struct WateenMark: Shape {
    var arabic = Logo.arabic

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 100
        let ox = rect.midX - 50 * s, oy = rect.midY - 50 * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        var path = Path()
        guard arabic else {
            path.move(to: p(9, 23))
            for (x, y) in [(26, 67), (42, 31), (57, 67), (68, 34)] as [(CGFloat, CGFloat)] { path.addLine(to: p(x, y)) }
            path.addCurve(to: p(88, 36), control1: p(73, 18), control2: p(88, 20))
            path.addLine(to: p(88, 51))
            return path
        }
        // One continuous stroke, the way و is handwritten: start where the head
        // meets the tail, circle the head anticlockwise (up, left, down, back),
        // then sweep down into the tail. Explicit cubics keep the direction fixed.
        path.move(to: p(71, 38))
        path.addCurve(to: p(57, 24), control1: p(71, 30.27), control2: p(64.73, 24))
        path.addCurve(to: p(43, 38), control1: p(49.27, 24), control2: p(43, 30.27))
        path.addCurve(to: p(57, 52), control1: p(43, 45.73), control2: p(49.27, 52))
        path.addCurve(to: p(71, 38), control1: p(64.73, 52), control2: p(71, 45.73))
        path.addCurve(to: p(29, 84), control1: p(71, 66), control2: p(55, 82))
        return path
    }
}

/// WATEEN in the English logo's letters: 616 wide for 100 high, filled.
struct WateenName: Shape {
    static let aspect: CGFloat = 6.16
    /// Each piece as its own closed outline (x, y, x, y, …). Drawn out rather than stroked and
    /// clipped: on the iPhone, clipping the strokes filled the whole box.
    private static let letters: Path = {
        let pieces: [[CGFloat]] = [
            [39.2, 98.1, 61, 34.1, 82.8, 98.1, 84, 100, 94.1, 100, 95.2, 97.8, 123.3, 0, 109.8, 0, 88.5, 74.3, 67.2, 11.9, 65.8, 9.6, 63.6, 8, 61, 7.5, 58.4, 8, 56.2, 9.6, 54.8, 11.9, 33.5, 74.3, 12.2, 0, 0, 0, 0, 4.6, 26.8, 97.8, 27.9, 100, 38, 100],
            [132.1, 100, 146.2, 100, 182, 16.5, 217.8, 100, 231.9, 100, 189.1, 0, 174.9, 0],
            [274.5, 13, 274.5, 100, 287.5, 100, 287.5, 13, 322, 13, 322, 0, 240, 0, 240, 13],
            [414, 13, 414, 0, 348, 0, 348, 13],
            [414, 43.5, 348, 43.5, 348, 56.5, 414, 56.5],
            [414, 87, 348, 87, 348, 100, 414, 100],
            [506, 0, 440, 0, 440, 13, 506, 13],
            [506, 43.5, 440, 43.5, 440, 56.5, 506, 56.5],
            [506, 87, 440, 87, 440, 100, 506, 100],
            [615.5, 98.6, 616, 96, 616, 0, 603, 0, 603, 76.9, 543.6, 0, 533.5, 0, 532.5, 1.4, 532, 4, 532, 100, 545, 100, 545, 23.1, 604.4, 100, 614.5, 100],
        ]
        var p = Path()
        for piece in pieces {
            p.addLines(stride(from: 0, to: piece.count, by: 2).map { CGPoint(x: piece[$0], y: piece[$0 + 1]) })
            p.closeSubpath()
        }
        return p
    }()

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width / 616, rect.height / 100)
        return Self.letters.applying(CGAffineTransform(translationX: rect.midX - 308 * s, y: rect.midY - 50 * s).scaledBy(x: s, y: s))
    }
}

/// The name in the logo's letters, in the foreground colour: وتين or WATEEN.
struct WateenNameView: View {
    let size: CGFloat
    /// Stays this size whatever the iPhone's text size (widgets and the welcome page).
    var fixed = false
    @ScaledMetric private var unit: CGFloat = 1

    var body: some View {
        if Logo.arabic {
            Text(verbatim: "وتين").font(fixed ? .custom("ElMessiri-Bold", fixedSize: size) : .custom("ElMessiri-Bold", size: size))
        } else {
            let h = size * 0.85 * (fixed ? 1 : unit)
            WateenName().fill(.foreground).frame(width: h * WateenName.aspect, height: h)
        }
    }
}

/// WHOOP's streak flame: tall and narrow, the tip at the
/// top, waves down both sides, widest near the round bottom.
struct FlameShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * w, y: r.minY + y * h) }
        var path = Path()
        path.move(to: p(0.48, 0))
        path.addCurve(to: p(0.66, 0.2), control1: p(0.52, 0.06), control2: p(0.6, 0.12))
        path.addCurve(to: p(0.71, 0.38), control1: p(0.72, 0.27), control2: p(0.74, 0.33))
        path.addCurve(to: p(1, 0.75), control1: p(0.86, 0.46), control2: p(1, 0.58))
        path.addCurve(to: p(0.5, 1), control1: p(1, 0.9), control2: p(0.78, 1))
        path.addCurve(to: p(0, 0.75), control1: p(0.22, 1), control2: p(0, 0.9))
        path.addCurve(to: p(0.22, 0.42), control1: p(0, 0.6), control2: p(0.1, 0.5))
        path.addCurve(to: p(0.32, 0.22), control1: p(0.28, 0.38), control2: p(0.26, 0.3))
        path.addCurve(to: p(0.48, 0), control1: p(0.38, 0.14), control2: p(0.44, 0.08))
        path.closeSubpath()
        return path
    }
}

/// The inner flame: a teardrop sitting on the bottom of the outer one.
struct InnerFlameShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * w, y: r.minY + y * h) }
        var path = Path()
        path.move(to: p(0.5, 0))
        path.addCurve(to: p(1, 0.72), control1: p(0.62, 0.22), control2: p(1, 0.42))
        path.addCurve(to: p(0.5, 1), control1: p(1, 0.9), control2: p(0.78, 1))
        path.addCurve(to: p(0, 0.72), control1: p(0.22, 1), control2: p(0, 0.9))
        path.addCurve(to: p(0.5, 0), control1: p(0, 0.42), control2: p(0.38, 0.22))
        path.closeSubpath()
        return path
    }
}
