import SwiftUI

// MARK: - The lab pages' drawings, drawn here (no picture files)

/// A ring of ticks with a colour for each share of them; the rest stay faint.
struct TickDial: View {
    var parts: [(count: Int, color: Color)] = []
    var ticks = 72

    var body: some View {
        let total = parts.reduce(0) { $0 + $1.count }
        Canvas { c, size in
            let r = min(size.width, size.height) / 2, long = r * 0.1, wide = r * 0.036
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<ticks {
                // The share of the ring this tick falls in.
                var left = Double(total) * (Double(i) + 0.5) / Double(ticks), color: Color?
                for p in parts where color == nil { if left < Double(p.count) { color = p.color } else { left -= Double(p.count) } }
                var t = c
                t.translateBy(x: mid.x, y: mid.y)
                t.rotate(by: .degrees(Double(i) * 360 / Double(ticks)))
                t.fill(Path(roundedRect: CGRect(x: -wide / 2, y: -r, width: wide, height: long), cornerRadius: wide * 0.3), with: .color(color ?? Palette.textPrimary.opacity(0.1)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A test tube with drops around it, inside a tilted ring of results.
struct TubeRing: View {
    /// x, y from the middle in tenths of the width, size, and whether it's pale.
    private static let drops: [(CGFloat, CGFloat, CGFloat, Bool)] = [(-2.0, -1.5, 3.4, false), (-2.6, -0.2, 5.4, true), (-1.5, -0.9, 4, false), (-1.9, 0.6, 2.6, false), (0.4, -2.4, 2.4, true), (2.1, -1.9, 3, true), (1.9, -1.0, 3.4, false), (1.7, 0.9, 5.4, false), (0.9, 1.9, 4.6, true), (0.6, 2.7, 2.8, false)]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let green = Color(light: 0x12B56C, dark: 0x19EC8A), teal = Color(light: 0x6FA9B5, dark: 0x6FA3AE), amber = Color(hex: 0xF09A2A)
        let glass = scheme == .dark ? Color.white : Color(hex: 0x2B3036)
        Canvas { c, size in
            let w = min(size.width / 0.9, size.height), mid = CGPoint(x: size.width / 2, y: size.height / 2)
            // The ring lies back: narrower across, and turned.
            func on(_ a: Double, _ r: CGFloat, _ dy: CGFloat) -> CGPoint {
                let x = CGFloat(cos(a)) * r * 0.76, y = CGFloat(sin(a)) * r
                // Turned half a radian.
                return CGPoint(x: mid.x + x * 0.878 - y * 0.479, y: mid.y + x * 0.479 + y * 0.878 + dy)
            }
            let n = 60
            for dim in [true, false] {
                let dy: CGFloat = dim ? w * 0.018 : 0
                for i in 0..<n {
                    let a = Double(i) / Double(n) * 2 * .pi - .pi / 2, b = a + 2 * .pi / Double(n) * 0.78
                    var p = Path()
                    p.addLines([on(a, w * 0.5, dy), on(b, w * 0.5, dy), on(b, w * 0.455, dy), on(a, w * 0.455, dy)]); p.closeSubpath()
                    let color = i >= n - 9 ? teal : i >= n - 13 ? amber : green
                    c.fill(p, with: .color(dim ? .black.opacity(0.35) : color))
                }
            }
            for (x, y, s, pale) in Self.drops {
                let d = s * w / 112
                c.fill(Path(ellipseIn: CGRect(x: mid.x + x * w / 10 - d / 2, y: mid.y + y * w / 10 - d * 0.4, width: d, height: d * 0.8)), with: .color(pale ? glass.opacity(0.75) : green))
            }
            var t = c
            t.translateBy(x: mid.x, y: mid.y); t.rotate(by: .degrees(26))
            let tube = CGRect(x: -w * 0.05, y: -w * 0.2, width: w * 0.1, height: w * 0.46)
            t.fill(Path(roundedRect: tube, cornerRadius: w * 0.05), with: .linearGradient(Gradient(colors: [glass.opacity(0.38), glass.opacity(0.14)]), startPoint: CGPoint(x: tube.minX, y: 0), endPoint: CGPoint(x: tube.maxX, y: 0)))
            t.fill(Path(roundedRect: CGRect(x: tube.minX + w * 0.012, y: -w * 0.05, width: w * 0.076, height: w * 0.298), cornerRadius: w * 0.038), with: .color(glass.opacity(0.22)))
            t.stroke(Path(roundedRect: tube, cornerRadius: w * 0.05), with: .color(glass.opacity(0.55)), lineWidth: 1)
            t.fill(Path(roundedRect: CGRect(x: -w * 0.066, y: -w * 0.27, width: w * 0.132, height: w * 0.1), cornerRadius: w * 0.025), with: .color(scheme == .dark ? Color(hex: 0x3E4348) : Color(hex: 0x5A6168)))
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// A clipboard with two results ticked off.
struct ReportBoard: View {
    var body: some View {
        let green = Color(light: 0x12B56C, dark: 0x19EC8A)
        Canvas { c, size in
            let w = min(size.width, size.height * 0.82)
            var b = c
            b.translateBy(x: size.width / 2, y: size.height / 2); b.rotate(by: .degrees(9))
            let board = CGRect(x: -w * 0.42, y: -w * 0.5, width: w * 0.84, height: w * 1.06)
            b.fill(Path(roundedRect: board.offsetBy(dx: w * 0.03, dy: w * 0.03), cornerRadius: w * 0.06), with: .color(.black.opacity(0.3)))
            b.fill(Path(roundedRect: board, cornerRadius: w * 0.06), with: .linearGradient(Gradient(colors: [Color(hex: 0x6A7075), Color(hex: 0x4A4F54)]), startPoint: CGPoint(x: 0, y: board.minY), endPoint: CGPoint(x: 0, y: board.maxY)))
            b.fill(Path(roundedRect: board.insetBy(dx: w * 0.07, dy: w * 0.09), cornerRadius: w * 0.03), with: .color(Color(hex: 0x3A3F44)))
            b.fill(Path(roundedRect: CGRect(x: -w * 0.16, y: -w * 0.57, width: w * 0.32, height: w * 0.13), cornerRadius: w * 0.04), with: .color(Color(hex: 0x2B2F33)))
            for i in 0..<4 {
                let y = -w * 0.27 + CGFloat(i) * w * 0.17, ink = i < 2 ? green : Color(hex: 0x767C82)
                b.stroke(Path(ellipseIn: CGRect(x: -w * 0.27, y: y - w * 0.035, width: w * 0.07, height: w * 0.07)), with: .color(ink), lineWidth: w * 0.022)
                b.fill(Path(roundedRect: CGRect(x: -w * 0.13, y: y - w * 0.018, width: w * (i % 2 == 0 ? 0.36 : 0.28), height: w * 0.036), cornerRadius: w * 0.018), with: .color(ink))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
