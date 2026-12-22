import SwiftUI

// MARK: - Shared screen skeleton pieces
//
// Every screen: large title + subtitle, a ring-led summary, Wateen's AI card,
// then solid cards. These are the building blocks.

/// The Wateen waw mark, drawn from the logo geometry (100-unit box).
struct WateenMark: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 100
        let ox = rect.midX - 50 * s, oy = rect.midY - 50 * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        var path = Path()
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

/// The approved mark: a thin ring with the و inside, black and white.
/// `ring: false` draws the bare و (inside dials, where a circle is already around it).
struct WateenMarkView: View {
    var size: CGFloat = 20
    var gradient = false
    var ring = true

    var body: some View {
        ZStack {
            if ring {
                Circle().stroke(.foreground, lineWidth: max(1, size * 0.045))
                    .padding(size * 0.06)
            }
            WateenMark()
                .stroke(gradient ? AnyShapeStyle(CategoryGradient.diagonal(CategoryGradient.ai)) : AnyShapeStyle(.foreground),
                        style: StrokeStyle(lineWidth: ring ? size * 0.068 : size / 10, lineCap: .round))
                .frame(width: ring ? size * 0.62 : size, height: ring ? size * 0.62 : size)
                .offset(x: ring ? size * 0.01 : 0, y: ring ? size * 0.03 : 0)
        }
        .frame(width: size, height: size)
        // The logo is a letter, not a direction: never mirror it in Arabic.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// Loading indicator: the waw mark turning around itself.
struct WateenSpinner: View {
    var size: CGFloat = 22
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turning = false

    var body: some View {
        WateenMarkView(size: size, ring: false)
            .rotationEffect(.degrees(reduceMotion ? 0 : (turning ? 360 : 0)))
            .opacity(reduceMotion ? (turning ? 1 : 0.4) : 1)
            .animation(reduceMotion ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true)
                                    : .linear(duration: 1.1).repeatForever(autoreverses: false), value: turning)
            .onAppear { turning = true }
    }
}

/// Large title and subtitle at the top of a screen.
struct ScreenHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(title))
                    .font(.w(.largeTitle, .bold))
                    .foregroundStyle(.wText)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(tr(subtitle)).font(.w(.footnote, .semibold)).foregroundStyle(.wText2)
                }
            }
            Spacer()
            trailing
        }
        .padding(.top, Spacing.xs)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// Category ring. `progress == nil` draws only the track: no fake zeros.
struct GradientRing<Center: View>: View {
    let progress: Double?
    let stops: [Color]
    var size: CGFloat = 136
    var lineWidth: CGFloat = 12
    @ViewBuilder var center: Center
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(.wTrack, lineWidth: lineWidth)
            if let progress {
                Circle()
                    .trim(from: 0, to: max(0.001, min(shown, 1)))
                    .stroke(AngularGradient(colors: stops + [stops[0]], center: .center),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .onAppear {
                        if reduceMotion { shown = progress } else {
                            withAnimation(.spring(response: 1.1, dampingFraction: 0.85).delay(0.15)) { shown = progress }
                        }
                    }
                    .onChange(of: progress) { _, new in shown = new }
            }
            center
        }
        .frame(width: size, height: size)
    }
}

/// Ring on the left, a headline and key–value rows on the right.
struct RingSummary<Center: View>: View {
    let progress: Double?
    let stops: [Color]
    let headline: String
    let rows: [(label: String, value: String)]
    @ViewBuilder var center: Center

    /// Whoop layout: one big thin ring in the middle,
    /// the headline under it, and the key numbers in a row card.
    var body: some View {
        VStack(spacing: 16) {
            WDial(progress: progress, color: stops.last ?? Palette.brand, size: 196, lineWidth: 11) { center }
                .padding(.top, 6)
            Text(tr(headline)).font(.w(17, .semibold)).foregroundStyle(.wText)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if !rows.isEmpty {
                HStack(spacing: 0) {
                    ForEach(rows.indices, id: \.self) { i in
                        if i > 0 { Rectangle().fill(Palette.separator).frame(width: 1, height: 34) }
                        VStack(spacing: 4) {
                            Text(rows[i].value.displayDigits).font(.wNum(19, .bold)).monospacedDigit().foregroundStyle(.wText)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Text(tr(rows[i].label)).trackedCaps(10, color: Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 14)
                .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Center text for a ring: a value, or a dash when there's no data.
struct RingCenter: View {
    let value: String?
    let label: String
    var body: some View {
        VStack(spacing: 3) {
            Text(value?.displayDigits ?? "—")
                .font(.wNum((value?.count ?? 1) > 5 ? 25 : (value?.count ?? 1) > 3 ? 36 : 46, .bold))
                .tracking(-1)
                .monospacedDigit()
                .foregroundStyle(value == nil ? Palette.textTertiary : Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(tr(label)).trackedCaps(11, color: Palette.textSecondary)
        }
        .padding(.horizontal, 16)
    }
}

/// How much to trust a statement.
struct ClaimChip: View {
    enum Kind: String { case measured = "Measured", estimate = "Estimate", pattern = "Pattern" }
    let kind: Kind

    var body: some View {
        Text(tr(kind.rawValue))
            .font(.w(.caption2, .bold))
            .foregroundStyle(kind == .pattern ? Palette.ai : kind == .estimate ? Palette.textSecondary : Palette.textPrimary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background {
                switch kind {
                case .measured: RoundedRectangle(cornerRadius: 6).fill(.wRaised)
                case .estimate: RoundedRectangle(cornerRadius: 6).strokeBorder(.wText3, lineWidth: 1)
                case .pattern: RoundedRectangle(cornerRadius: 6).fill(CategoryGradient.ai[1].opacity(0.16))
                }
            }
            .accessibilityLabel(tr(kind.rawValue))
    }
}

/// Wateen's voice: AI-gradient top edge, the waw mark, then content.
struct AICard<Content: View>: View {
    var title = "Wateen noticed"
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            // WHOOP's AI card: the round mark, a caps title, plain text on the card fill.
            HStack(spacing: 10) {
                WateenMarkView(size: 22)
                Text(tr(title)).trackedCaps(12)
            }
            content
                .font(.w(16))
                .foregroundStyle(.wText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20).padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Card title row: a category-colored icon and label.
struct CardTitle: View {
    let title: String
    let symbol: String
    let color: Color
    var body: some View {
        // Whoop-style card header: small coloured icon, tracked capitals.
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.w(12, .semibold)).foregroundStyle(color)
                .accessibilityHidden(true)
            Text(tr(title)).trackedCaps(12)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A section heading with an optional trailing action.
struct SectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(tr(title)).font(.w(21, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
            Spacer()
            trailing
        }
        .padding(.top, Spacing.xs)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String) { self.init(title: title) { EmptyView() } }
}

/// An honest empty state inside a card: what will appear here, and when.
struct PendingNote: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: Spacing.xs) {
            Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.wText3).accessibilityHidden(true)
            Text(tr(text)).font(.w(.footnote)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, Spacing.xs)
    }
}

/// Small stat tile used in rows of three.
struct StatTile: View {
    let value: String?
    let label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value?.displayDigits ?? "—").font(.wNum(19, .bold)).monospacedDigit()
                .foregroundStyle(value == nil ? Palette.textTertiary : Palette.textPrimary)
            Text(tr(label)).trackedCaps(10.5, color: Palette.textSecondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Five-dot strength meter for patterns.
struct StrengthDots: View {
    let value: Int
    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...5, id: \.self) { i in
                Circle().fill(i <= value ? Palette.ai : Palette.track).frame(width: 6, height: 6)
            }
        }
        .accessibilityLabel(tr("Strength %lld of 5", value))
    }
}
