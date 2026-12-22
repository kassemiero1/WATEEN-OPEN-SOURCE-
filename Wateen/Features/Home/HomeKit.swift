import SwiftUI
import WateenCore

// MARK: - Whoop-style building blocks
//
// Thin solid rings with a bold number, tracked capital labels, charcoal
// gradient cards and dashboard rows (today's value over your 30-day normal).

/// A thin ring with a value inside. `progress == nil` draws only the track.
/// `band` draws a lighter arc (e.g. today's strain target range) under the
/// value arc, and `tick` a small white mark (the target itself).
struct WDial<Center: View>: View {
    let progress: Double?
    let color: Color
    var size: CGFloat = 96
    var lineWidth: CGFloat = 8
    var band: ClosedRange<Double>? = nil
    var tick: Double? = nil
    @ViewBuilder var center: Center
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(Palette.track, lineWidth: lineWidth)
            if let band {
                Circle()
                    .trim(from: max(0, band.lowerBound), to: min(1, band.upperBound))
                    .stroke(Palette.textPrimary.opacity(0.22), style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            if let progress {
                Circle()
                    .trim(from: 0, to: max(0.006, min(shown, 1)))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .onAppear {
                        if reduceMotion { shown = progress } else {
                            withAnimation(.spring(response: 1.0, dampingFraction: 0.9).delay(0.1)) { shown = progress }
                        }
                    }
                    .onChange(of: progress) { _, new in shown = new }
            }
            if let tick {
                Capsule().fill(Palette.textPrimary)
                    .frame(width: 2.5, height: lineWidth + 2)
                    .offset(y: -size / 2 + lineWidth / 2)
                    .rotationEffect(.degrees(360 * min(max(tick, 0), 1)))
            }
            center
        }
        .frame(width: size, height: size)
        // Rings fill clockwise like a clock face in both languages.
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Number inside a dial: "80%" with a smaller percent sign.
struct DialNumber: View {
    let value: String?
    var unit: String? = nil
    var size: CGFloat = 25

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text((value ?? "—").displayDigits)
                .font(.wNum(size, .bold))
                .monospacedDigit()
            if let unit, value != nil {
                Text(unit).font(.wNum(size * 0.62, .bold))
            }
        }
        .foregroundStyle(value == nil ? Palette.textTertiary : Palette.textPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// A charcoal gradient card with Whoop's 14 pt corners.
struct WCard<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// "STRESS MONITOR  >" card header.
struct WCardHeader: View {
    let title: String
    var chevron = true
    var trailing: AnyView? = nil
    var body: some View {
        HStack(spacing: 6) {
            Text(tr(title)).trackedCaps(12)
            Spacer(minLength: 4)
            if let trailing { trailing }
            if chevron {
                Image(systemName: "chevron.forward").font(.w(13, .semibold)).foregroundStyle(.wText2)
            }
        }
    }
}

/// Big section title on Home: "My day", "My dashboard".
struct WSectionTitle<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        // WHOOP "My Day" / "My Dashboard": about 21 pt semibold on a 36 pt row.
        HStack(alignment: .center) {
            Text(tr(title)).font(.w(21, .semibold)).foregroundStyle(.wText)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            trailing
        }
        .frame(minHeight: 36)
    }
}

/// Neutral well button: "ADD ACTIVITY", "EDIT ALARM".
struct WellButtonStyle: ButtonStyle {
    var filled = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // Whoop size: 44 pt tall (Apple's minimum touch target), 12 pt tracked caps, radius 10.
            .font(.w(AppLanguage.isArabic ? 13 : 12, .bold))
            .tracking(AppLanguage.isArabic ? 0 : 1.0)
            .textCase(.uppercase)
            .foregroundStyle(filled ? Palette.onInk : Palette.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 12)
            .background(filled ? AnyShapeStyle(Palette.ink) : AnyShapeStyle(Palette.textPrimary.opacity(0.08)),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .modifier(PressSquash(isPressed: configuration.isPressed))
    }
}

extension ButtonStyle where Self == WellButtonStyle {
    static var wWell: WellButtonStyle { .init() }
    static var wSolid: WellButtonStyle { .init(filled: true) }
}

/// Up or down arrow against your normal. Green when the change is good.
struct TrendArrow: View {
    enum Dir { case up, down, flat }
    let dir: Dir
    let good: Bool?
    var body: some View {
        Group {
            switch dir {
            case .up: Image(systemName: "arrowtriangle.up.fill")
            case .down: Image(systemName: "arrowtriangle.down.fill")
            case .flat: Image(systemName: "circle.fill").font(.w(5))
            }
        }
        .font(.w(9))
        .foregroundStyle(dir == .flat || good == nil ? Palette.textTertiary : (good! ? Palette.recoveryHigh : Palette.heartRate))
        .accessibilityHidden(true)
    }
}

/// The streak flame, drawn (not an emoji).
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

/// WHOOP's flame: orange (#EC7840), with a peach inner flame; grey when the streak is out.
struct Flame: View {
    var size: CGFloat = 18
    var lit = true
    var body: some View {
        ZStack(alignment: .bottom) {
            FlameShape().fill(LinearGradient(colors: lit ? [Color(hex: 0xEE8450), Color(hex: 0xE9733C)] : [Color(hex: 0xB9BEC3), Color(hex: 0x6B7076)],
                                             startPoint: .top, endPoint: .bottom))
            InnerFlameShape().fill(LinearGradient(colors: lit ? [Color(hex: 0xEFA86E), Color(hex: 0xF3BC84)] : [Color(hex: 0xD5D8DB), Color(hex: 0xA9AEB3)],
                                                  startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.56 * 0.46, height: size * 0.45)
                .padding(.bottom, size * 0.03)
        }
        .frame(width: size * 0.56, height: size)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Whoop's page ground behind a whole screen.
    func whoopPage() -> some View { background { PageBackground() } }
}

/// Opens the Coach sheet from anywhere (Home's ask bar, insight cards).
struct OpenCoachAction {
    var run: () -> Void = {}
    func callAsFunction() { run() }
}

private struct OpenCoachKey: EnvironmentKey { static let defaultValue = OpenCoachAction() }

extension EnvironmentValues {
    var openCoach: OpenCoachAction {
        get { self[OpenCoachKey.self] }
        set { self[OpenCoachKey.self] = newValue }
    }
}
