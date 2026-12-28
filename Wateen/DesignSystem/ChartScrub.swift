import SwiftUI
import Charts
import UIKit

// WHOOP's way through a chart: press on the chart, then slide
// a finger along it. A dashed line and a dot follow the finger, the rest of the line dims,
// and the reading for that moment shows. Let go and it goes back to the latest.
// A short hold comes first, so a swipe that starts on a chart still scrolls the page.

extension View {
    /// Press, then slide: `x` follows the finger (in this view's space), nil once you let go.
    func scrubbing(_ x: Binding<CGFloat?>) -> some View { modifier(ScrubGesture(x: x)) }

    /// The same for a Swift Charts chart: `value` is the x value under the finger.
    func chartScrub<X: Plottable>(_ value: Binding<X?>) -> some View {
        chartOverlay { proxy in
            GeometryReader { g in
                let plot = proxy.plotFrame.map { g[$0] } ?? CGRect(origin: .zero, size: g.size)
                ScrubSurface { x in
                    value.wrappedValue = x.flatMap { proxy.value(atX: min(max($0, plot.minX), plot.maxX) - plot.minX, as: X.self) }
                }
            }
        }
    }
}

struct ScrubGesture: ViewModifier {
    @Binding var x: CGFloat?
    @State private var started = 0

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 18.0, *) {
                content.contentShape(Rectangle()).gesture(ScrubPress { moved($0) })
            } else {
                content.contentShape(Rectangle()).gesture(press)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: started)
    }

    private func moved(_ to: CGFloat?) {
        if x == nil, to != nil { started += 1 }
        x = to
    }

    /// Long enough that a finger resting a moment before a swipe still scrolls the page.
    static let hold = 0.3

    private var press: some Gesture {
        LongPressGesture(minimumDuration: Self.hold, maximumDistance: 10)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .onChanged { v in
                guard case .second(true, let drag?) = v else { return }
                moved(drag.location.x)
            }
            .onEnded { _ in moved(nil) }
    }
}

/// The same press as UIKit's own. From iOS 18 SwiftUI's long press followed by a drag keeps the
/// page from scrolling even for a quick swipe, so a finger landing on a chart couldn't move Home. This one gives up as soon as the finger moves.
@available(iOS 18.0, *)
private struct ScrubPress: UIGestureRecognizerRepresentable {
    let moved: (CGFloat?) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let g = UILongPressGestureRecognizer()
        g.minimumPressDuration = ScrubGesture.hold
        g.allowableMovement = 10
        return g
    }

    func handleUIGestureRecognizerAction(_ g: UILongPressGestureRecognizer, context: Context) {
        switch g.state {
        case .began, .changed: moved(context.converter.localLocation.x)
        case .ended, .cancelled, .failed: moved(nil)
        default: break
        }
    }
}

/// A clear surface that reports the finger's x while scrubbing.
private struct ScrubSurface: View {
    let changed: (CGFloat?) -> Void
    @State private var x: CGFloat?
    var body: some View {
        Color.clear.scrubbing($x).onChange(of: x) { _, v in changed(v) }
    }
}

/// Index of the item whose x is nearest `x` (items sorted by x).
func nearestIndex(_ count: Int, to x: CGFloat, at position: (Int) -> CGFloat) -> Int? {
    guard count > 0 else { return nil }
    var lo = 0, hi = count - 1
    while lo < hi {
        let mid = (lo + hi) / 2
        if position(mid) < x { lo = mid + 1 } else { hi = mid }
    }
    if lo > 0, abs(position(lo - 1) - x) <= abs(position(lo) - x) { return lo - 1 }
    return lo
}

/// The dashed line and dot at the scrubbed point, with an optional reading above it.
struct ScrubMarker: View {
    let x: CGFloat
    /// The dot's height; nil for a line without a dot (e.g. a bar chart).
    let y: CGFloat?
    let top: CGFloat
    let bottom: CGFloat
    var color: Color = Palette.textPrimary
    var value: String? = nil
    var detail: String? = nil
    /// The width the reading must stay inside.
    var width: CGFloat? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { p in p.move(to: CGPoint(x: x, y: top)); p.addLine(to: CGPoint(x: x, y: bottom)) }
                .stroke(Palette.textPrimary.opacity(0.75), style: StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            if let y {
                Circle().fill(color).frame(width: 11, height: 11)
                    .overlay(Circle().stroke(Palette.cardBottom, lineWidth: 2))
                    .shadow(color: .black.opacity(0.3), radius: 2)
                    .position(x: x, y: y)
            }
            if value != nil || detail != nil {
                ScrubReadout(value: value, detail: detail)
                    .fixedSize()
                    .modifier(ClampedX(x: x, width: width))
                    .offset(y: top - 44)
            }
        }
        .allowsHitTesting(false)
    }
}

/// A reading: the value in bold over its time, like WHOOP's chart labels.
struct ScrubReadout: View {
    let value: String?
    let detail: String?
    var body: some View {
        VStack(spacing: 1) {
            if let value { Text(value).font(.wNum(17, .bold)).monospacedDigit().foregroundStyle(Palette.textPrimary) }
            if let detail { Text(detail).font(.w(11.5, .medium)).monospacedDigit().foregroundStyle(Palette.textSecondary) }
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(Palette.cardBottom.opacity(0.92), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Palette.textPrimary.opacity(0.12), lineWidth: 1))
    }
}

/// Centres a view on `x`, kept inside 0...width.
private struct ClampedX: ViewModifier {
    let x: CGFloat
    let width: CGFloat?
    @State private var size: CGFloat = 0
    func body(content: Content) -> some View {
        let half = size / 2
        let cx = width.map { min(max(x, half), max(half, $0 - half)) } ?? x
        content
            .background(GeometryReader { g in Color.clear.onAppear { size = g.size.width }.onChange(of: g.size.width) { _, w in size = w } })
            .offset(x: cx - half)
    }
}

/// The marker for Swift Charts: a dashed rule at `x`, a dot at `y` (none for bars) and,
/// when given, the reading above the plot.
struct ScrubMark<X: Plottable>: ChartContent {
    let x: X
    var y: Double? = nil
    var color: Color = Palette.textPrimary
    var value: String? = nil
    var detail: String? = nil

    var body: some ChartContent {
        RuleMark(x: .value("Selected", x))
            .foregroundStyle(Palette.textPrimary.opacity(0.75))
            .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                if value != nil || detail != nil { ScrubReadout(value: value, detail: detail) }
            }
        if let y {
            PointMark(x: .value("Selected", x), y: .value("Selected value", y))
                .symbol {
                    Circle().fill(color).frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Palette.cardBottom, lineWidth: 2))
                        .shadow(color: .black.opacity(0.3), radius: 2)
                }
        }
    }
}

/// The item whose date is nearest `x`.
func nearest<T>(_ items: [T], to x: Date?, by key: (T) -> Date) -> T? {
    guard let x else { return nil }
    return items.min { abs(key($0).timeIntervalSince(x)) < abs(key($1).timeIntervalSince(x)) }
}

/// Press-and-slide for a hand-drawn chart: put it last in the chart's ZStack, over the plot.
/// It finds the item nearest the finger and draws the marker and reading there.
struct ScrubLayer: View {
    let count: Int
    /// Where item `i` sits; nil for an item with no value (skipped).
    let point: (Int) -> CGPoint?
    /// The reading for item `i`: value and time (or day).
    let readout: (Int) -> (value: String?, detail: String?)
    var color: (Int) -> Color = { _ in Palette.textPrimary }
    var top: CGFloat = 0
    let bottom: CGFloat
    let width: CGFloat
    /// Bars: a line without a dot.
    var dot = true
    /// A tick under the finger at each item (days, weeks); off for minute-by-minute lines.
    var ticks = true
    /// The picked item, for charts that dim the rest while you hold.
    var picked: Binding<Int?>? = nil
    @State private var x: CGFloat?
    @State private var index: Int?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.scrubbing($x)
            if let i = index, let p = point(i) {
                let r = readout(i)
                ScrubMarker(x: p.x, y: dot ? p.y : nil, top: top, bottom: bottom, color: color(i),
                            value: r.value, detail: r.detail, width: width)
            }
        }
        .sensoryFeedback(.selection, trigger: ticks ? index : nil)
        .onChange(of: x) { _, sx in
            var next: Int?
            if let sx {
                let valid = (0..<count).filter { point($0) != nil }
                next = nearestIndex(valid.count, to: sx) { point(valid[$0])!.x }.map { valid[$0] }
            }
            if next != index { index = next; picked?.wrappedValue = next }
        }
        .accessibilityHidden(true)
    }
}

/// `ScrubMark` for charts that place each day (or week) in its own column (`unit: .day`).
struct DayScrubMark: ChartContent {
    let day: Date
    var unit: Calendar.Component = .day
    var y: Double? = nil
    var color: Color = Palette.textPrimary
    var value: String? = nil
    var detail: String? = nil

    var body: some ChartContent {
        RuleMark(x: .value("Selected", day, unit: unit))
            .foregroundStyle(Palette.textPrimary.opacity(0.75))
            .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
            .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                if value != nil || detail != nil { ScrubReadout(value: value, detail: detail) }
            }
        if let y {
            PointMark(x: .value("Selected", day, unit: unit), y: .value("Selected value", y))
                .symbol {
                    Circle().fill(color).frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Palette.cardBottom, lineWidth: 2))
                        .shadow(color: .black.opacity(0.3), radius: 2)
                }
        }
    }
}

extension Date {
    var scrubDay: String { Fmt.format(self, .dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
}
