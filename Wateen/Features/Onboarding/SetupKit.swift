import SwiftUI
import UIKit

// MARK: - Setup's building blocks
//
// Setup in Home's look: the page gradient, plain cards, tracked capitals, ink
// buttons, and a small ring at the top that fills with each step.

enum SetupLook {
    /// Home's grey button and field fill.
    static let well = Color(light: 0xE4E7E9, dark: 0x3E4143)
    /// The chosen half of the language switch.
    static let chosen = Color(light: 0xD5D9DC, dark: 0x5A6065)
}

/// The name with its mark.
struct SetupWordmark: View {
    var body: some View {
        HStack(spacing: 8) {
            WateenMarkView(size: 14)
            WateenNameView(size: 14).foregroundStyle(.wText)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tr("Wateen")))
    }
}

/// Back, the wordmark, and the ring with the step's number.
struct SetupTop: View {
    let step: Int
    var steps = 8
    let onBack: () -> Void

    var body: some View {
        HStack {
            Button(action: onBack) {
                Image(systemName: "chevron.backward")
                    .font(.w(13, .bold)).foregroundStyle(.wText)
                    .frame(width: 34, height: 34)
                    .background(SetupLook.well, in: Circle())
                    // 44 pt to touch, 34 pt to see.
                    .padding(5).contentShape(Circle()).padding(-5)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: tr("Back")))
            Spacer()
            SetupWordmark()
            Spacer()
            ZStack {
                Circle().stroke(Palette.track, lineWidth: 3)
                Circle().trim(from: 0, to: Double(step) / Double(steps))
                    .stroke(Palette.textPrimary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(verbatim: String(step).displayDigits).font(.wNum(13, .bold)).foregroundStyle(.wText)
            }
            .padding(1.5)
            .frame(width: 34, height: 34)
            .environment(\.layoutDirection, .leftToRight)
            .animation(.spring(response: 0.5, dampingFraction: 0.88), value: step)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: tr("Step %lld of %lld", step, steps)))
        }
        .padding(.horizontal, Spacing.gutter)
    }
}

/// Title, one line on why, then the step's cards. Scrolls only when it must.
struct SetupPage<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(tr(title)).font(.w(27, .semibold)).foregroundStyle(.wText)
                    .accessibilityAddTraits(.isHeader)
                Text(tr(subtitle)).font(.w(15)).lineSpacing(3).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 7)
                VStack(spacing: 12) { content }
                    .padding(.top, 22)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.gutter)
            .padding(.top, 30)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }
}

/// Ink for the way forward, grey for everything else.
struct SetupButtonStyle: ButtonStyle {
    var filled = true
    var height: CGFloat = 52
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .homeCaps(12, color: filled ? Palette.onInk : Palette.textPrimary)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(filled ? Palette.ink : SetupLook.well, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4)
            .modifier(PressSquash(isPressed: configuration.isPressed))
    }
}

extension View {
    func setupCard(_ horizontal: CGFloat = 16, _ vertical: CGFloat = 17) -> some View {
        padding(.horizontal, horizontal).padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
    func setupNote() -> some View {
        font(.w(12.5)).lineSpacing(2).foregroundStyle(.wText3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}

/// An icon on its tinted square, a capital title and a line under it.
struct SetupRow: View {
    let symbol: String
    var color: Color? = nil
    let title: String
    let detail: String
    /// A band's own name is shown as it is, never looked up.
    var ownTitle = false

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.w(17, .medium)).foregroundStyle(color ?? Palette.textSecondary)
                .frame(width: 36, height: 36)
                .background(color?.opacity(0.15) ?? SetupLook.well, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: ownTitle ? title : tr(title)).homeCaps(12)
                Text(verbatim: tr(detail)).font(.w(13)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
    }
}

/// Every choice in sight, the picked one in ink. Several rows when there are many.
struct SetupChoices<T: Hashable>: View {
    let options: [T]
    let selected: T
    var perRow = 4
    let title: (T) -> String
    let pick: (T) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(stride(from: 0, to: options.count, by: perRow)), id: \.self) { start in
                HStack(spacing: 0) {
                    ForEach(options[start..<min(start + perRow, options.count)], id: \.self) { o in
                        Button { pick(o) } label: {
                            Text(verbatim: title(o))
                                .font(.w(13, o == selected ? .semibold : .medium))
                                .foregroundStyle(o == selected ? Palette.onInk : Palette.textSecondary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2).minimumScaleFactor(0.75)
                                .padding(.horizontal, 3)
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .background(o == selected ? Palette.ink : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(o == selected ? .isSelected : [])
                    }
                }
            }
        }
        .padding(3)
        .background(SetupLook.well, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// A daily goal: its name, then minus, the value, plus. Holding repeats.
struct SetupGoal: View {
    let symbol: String
    let title: String
    let value: String
    let canLower: Bool
    let canRaise: Bool
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.w(17)).foregroundStyle(.wText2).frame(width: 22)
            Text(verbatim: tr(title)).homeCaps(12)
            Spacer(minLength: 4)
            key("minus", -1).disabled(!canLower).opacity(canLower ? 1 : 0.4)
            Text(verbatim: value.displayDigits).font(.wNum(19, .bold)).monospacedDigit().foregroundStyle(.wText)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(minWidth: 84)
                .contentTransition(.numericText())
            key("plus", 1).disabled(!canRaise).opacity(canRaise ? 1 : 0.4)
        }
        .setupCard(16, 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tr(title)))
        .accessibilityValue(Text(verbatim: value.displayDigits))
        .accessibilityAdjustableAction { d in
            if d == .increment, canRaise { change(1) } else if d == .decrement, canLower { change(-1) }
        }
    }

    private func key(_ symbol: String, _ by: Int) -> some View {
        Button { withAnimation(.snappy) { change(by) } } label: {
            Image(systemName: symbol).font(.w(13, .semibold)).foregroundStyle(.wText)
                .frame(width: 30, height: 30)
                .background(SetupLook.well, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(7).contentShape(Rectangle()).padding(-7)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
    }
}

/// A big number over a ruler that slides under a fixed needle. The value changes only
/// when a finger moves the ruler: showing the page never rewrites what was saved.
struct SetupRuler: View {
    let title: String
    var unit: String? = nil
    let range: ClosedRange<Int>
    let value: Int
    let change: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: tr(title)).homeCaps(12).frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: String(value).displayDigits).font(.wNum(44, .bold)).monospacedDigit().foregroundStyle(.wText)
                if let unit { Text(verbatim: tr(unit)).font(.wNum(20, .medium)).foregroundStyle(.wText2) }
            }
            .frame(height: 44)
            .padding(.top, -6)
            .numberAndUnit(unit.map { tr($0) })
            RulerStrip(range: range, value: value, change: change)
                .frame(height: 44)
                .mask {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22),
                                           .init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                }
                .overlay(alignment: .top) {
                    Capsule().fill(Palette.activity).frame(width: 3, height: 24).allowsHitTesting(false)
                }
                .padding(.horizontal, -16)
                .padding(.top, 12)
                .padding(.bottom, -5)
        }
        .setupCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: tr(title)))
        .accessibilityValue(Text(verbatim: String(value).displayDigits + (unit.map { " " + tr($0) } ?? "")))
        .accessibilityAdjustableAction { d in
            let new = value + (d == .increment ? 1 : -1)
            if range.contains(new) { change(new) }
        }
    }
}

private struct RulerStrip: UIViewRepresentable {
    let range: ClosedRange<Int>
    let value: Int
    let change: (Int) -> Void

    func makeUIView(context: Context) -> RulerScroll { RulerScroll(range: range, value: value) }
    func updateUIView(_ v: RulerScroll, context: Context) {
        v.change = change
        v.show(value)
    }
}

private final class RulerScroll: UIScrollView, UIScrollViewDelegate {
    static let gap: CGFloat = 9
    var change: ((Int) -> Void)?
    private let range: ClosedRange<Int>
    private var value: Int
    private var laidOut: CGFloat = 0
    private let feedback = UISelectionFeedbackGenerator()

    init(range: ClosedRange<Int>, value: Int) {
        self.range = range
        self.value = min(max(value, range.lowerBound), range.upperBound)
        super.init(frame: .zero)
        // Numbers grow to the right in both languages, like a real ruler.
        semanticContentAttribute = .forceLeftToRight
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        backgroundColor = .clear
        delegate = self
        let width = CGFloat(range.count - 1) * Self.gap
        contentSize = CGSize(width: width, height: 44)
        addSubview(RulerTicks(range: range, frame: CGRect(x: -RulerTicks.edge, y: 0, width: width + 2 * RulerTicks.edge, height: 44)))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width != laidOut, bounds.width > 0 else { return }
        laidOut = bounds.width
        contentInset = UIEdgeInsets(top: 0, left: laidOut / 2, bottom: 0, right: laidOut / 2)
        contentOffset = CGPoint(x: offset(of: value), y: 0)
    }

    private func offset(of v: Int) -> CGFloat { CGFloat(v - range.lowerBound) * Self.gap - laidOut / 2 }
    private func nearest(_ x: CGFloat) -> Int {
        min(max(range.lowerBound + Int(((x + laidOut / 2) / Self.gap).rounded()), range.lowerBound), range.upperBound)
    }

    /// The value changed elsewhere (Health filled it in, VoiceOver): move there.
    func show(_ new: Int) {
        let v = min(max(new, range.lowerBound), range.upperBound)
        guard !isTracking, !isDragging, !isDecelerating, v != value else { return }
        value = v
        if laidOut > 0 { setContentOffset(CGPoint(x: offset(of: v), y: 0), animated: false) }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { feedback.prepare() }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard laidOut > 0, isTracking || isDragging || isDecelerating else { return }
        let v = nearest(contentOffset.x)
        guard v != value else { return }
        value = v
        feedback.selectionChanged()
        change?(v)
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        targetContentOffset.pointee.x = offset(of: nearest(targetContentOffset.pointee.x))
    }
}

private final class RulerTicks: UIView {
    /// Room for the first and last numbers, which are wider than their tick.
    static let edge: CGFloat = 24
    private let range: ClosedRange<Int>

    init(range: ClosedRange<Int>, frame: CGRect) {
        self.range = range
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: RulerTicks, _: UITraitCollection) in view.setNeedsDisplay() }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func draw(_ rect: CGRect) {
        let color = UIColor(Palette.textTertiary).resolvedColor(with: traitCollection)
        let font = AppLanguage.isArabic ? UIFont.systemFont(ofSize: 12, weight: .medium)
            : UIFont(name: "Barlow-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        for v in range {
            let x = Self.edge + CGFloat(v - range.lowerBound) * RulerScroll.gap
            let big = v % 5 == 0
            color.withAlphaComponent(big ? 1 : 0.6).setFill()
            UIBezierPath(roundedRect: CGRect(x: x - 0.75, y: 4, width: 1.5, height: big ? 18 : 11), cornerRadius: 0.75).fill()
            if big {
                let s = NSAttributedString(string: String(v).displayDigits, attributes: [.font: font, .foregroundColor: color])
                s.draw(at: CGPoint(x: x - s.size().width / 2, y: 27))
            }
        }
    }
}

/// The three scores, as Home shows them. `nil` draws the empty rings of a first day.
struct SetupRings: View {
    let sleep: Double?, recovery: Double?, strain: Double?

    var body: some View {
        HStack(alignment: .top) {
            ring("Sleep", sleep, Palette.sleep)
            Spacer()
            ring("Recovery", recovery, Palette.recovery)
            Spacer()
            ring("Strain", strain, Palette.strain)
        }
        .padding(.horizontal, 18)
        .accessibilityHidden(true)
    }

    private func ring(_ title: String, _ value: Double?, _ color: Color) -> some View {
        VStack(spacing: 13) {
            WDial(progress: value, color: color, size: 76, lineWidth: 6) {
                if value == nil { Text(verbatim: "—").font(.wNum(27, .bold)).foregroundStyle(.wText3) }
            }
            .padding(3)
            Text(verbatim: tr(title)).homeCaps(11.4)
        }
    }
}

/// Welcome: the ring and its mark draw themselves, then the name is inked in the way
/// it is written: وتين from the right, WATEEN from the left.
struct SetupLockup: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var ink: CGFloat = 0
    @State private var tagline = false
    private let size: CGFloat = 74

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().trim(from: 0, to: drawn)
                    .stroke(Palette.textPrimary, style: StrokeStyle(lineWidth: size * 0.045, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(size * 0.06)
                WateenMark().trim(from: 0, to: drawn)
                    .stroke(Palette.textPrimary, style: StrokeStyle(lineWidth: size * 0.068, lineCap: .round, lineJoin: .round))
                    .frame(width: size * 0.62, height: size * 0.62)
                    .offset(x: size * 0.01, y: size * 0.03)
            }
            .frame(width: size, height: size)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
            WateenNameView(size: Logo.arabic ? 46 : 36, fixed: true).foregroundStyle(.wText)
                .mask { InkWipe(progress: ink).environment(\.layoutDirection, .leftToRight)
                    // WATEEN is written the other way.
                    .scaleEffect(x: Logo.arabic ? 1 : -1) }
                .padding(.top, Logo.arabic ? 8 : 20).padding(.bottom, Logo.arabic ? 0 : 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: tr("Wateen")))
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: tr("Understand your body. Own your day."))
                .font(.w(16, .medium)).foregroundStyle(.wText2)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
                .opacity(tagline ? 1 : 0)
        }
        .onAppear {
            if reduceMotion { drawn = 1; ink = 1; tagline = true; return }
            withAnimation(.easeInOut(duration: 1.1)) { drawn = 1 }
            withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: 1.0).delay(0.7)) { ink = 1 }
            withAnimation(.easeOut(duration: 0.5).delay(1.4)) { tagline = true }
        }
    }
}

/// Mask strip [clear | 10 % soft edge | black] sliding left, so ink appears
/// from the right edge and runs leftwards.
private struct InkWipe: View, Animatable {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            HStack(spacing: 0) {
                Color.clear.frame(width: w)
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: w * 0.1)
                Color.black.frame(width: w)
            }
            .offset(x: -w * 1.1 * progress)
        }
    }
}
