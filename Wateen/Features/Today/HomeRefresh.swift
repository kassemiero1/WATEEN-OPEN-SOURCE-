import SwiftUI
import UIKit

/// Home's pull to refresh, as WHOOP's: the top bar stays put
/// while the page comes down; a thin arrow shows under it, then the logo's ring draws itself
/// as you pull further and the logo writes itself while the data loads; then a black
/// "Data caught up / Synced to" banner opens under the top bar for a moment.
///
/// The pull lives in its own object: only the arrow, the logo and the pinned top bar redraw
/// on each scroll frame, never the whole page.
@MainActor
final class HomePull: ObservableObject {
    /// How far the page is pulled past its top, in points.
    @Published var pull: CGFloat = 0
    @Published var refreshing = false
    /// Screen checks: the page is drawn this far down without a finger on it.
    let simulated: CGFloat

    init() {
        #if DEBUG
        let shown = UITestHook.arg("pull").flatMap(Double.init).map { CGFloat($0) } ?? 0
        simulated = shown
        pull = shown
        refreshing = UITestHook.arg("refreshing") == "1"
        #else
        simulated = 0
        #endif
    }

    enum M {
        /// The arrow's centre under the top bar's bottom edge.
        static let arrowBelowBar: CGFloat = 38.5
        static let arrowSize = CGSize(width: 15.7, height: 17)
        /// The logo's centre above the wordmark's centre, its diameter and line.
        static let logoAboveWordmark: CGFloat = 37.7
        static let logoSize: CGFloat = 31.7
        static let grey = Color(light: 0x7E8387, dark: 0x868B8E)
    }

    /// The arrow shows over the first stretch of the pull and gives way to the logo.
    func arrowOpacity(_ p: CGFloat) -> Double {
        guard !refreshing else { return 0 }
        let fadeIn = min(1, max(0, (p - 15) / 25))
        let fadeOut = 1 - min(1, max(0, (p - 55) / 20))
        return Double(fadeIn * fadeOut)
    }

    /// How much of the ring is drawn before the refresh starts.
    func ring(_ p: CGFloat) -> CGFloat { refreshing ? 1 : min(1, max(0, (p - 55) / 45)) }
}

/// Keeps the top bar where it is while the page is pulled down, with the arrow under it.
struct PinnedTopBar<Content: View>: View {
    @ObservedObject var model: HomePull
    @ViewBuilder var content: Content

    var body: some View {
        content
            .overlay(alignment: .top) {
                GeometryReader { g in
                    PullArrow(opacity: model.arrowOpacity(model.pull))
                        .position(x: g.size.width / 2, y: g.size.height + HomePull.M.arrowBelowBar)
                }
                .allowsHitTesting(false)
            }
            // The page moves down by the pull; the bar moves back up by as much, so it stays put.
            .offset(y: -model.pull)
            .zIndex(1)
    }
}

/// WHOOP's thin down arrow.
private struct PullArrow: View {
    let opacity: Double

    var body: some View {
        Path { p in
            let w = HomePull.M.arrowSize.width, h = HomePull.M.arrowSize.height
            p.move(to: CGPoint(x: w / 2, y: 0))
            p.addLine(to: CGPoint(x: w / 2, y: h))
            p.move(to: CGPoint(x: 0, y: h - w / 2))
            p.addLine(to: CGPoint(x: w / 2, y: h))
            p.addLine(to: CGPoint(x: w, y: h - w / 2))
        }
        .stroke(HomePull.M.grey, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        .frame(width: HomePull.M.arrowSize.width, height: HomePull.M.arrowSize.height)
        .opacity(opacity)
        .accessibilityHidden(true)
    }
}

/// The ring and the و over the wordmark: drawn by the pull, then turning and writing itself
/// while the data loads.
struct PullLogo: View {
    @ObservedObject var model: HomePull
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let p = model.pull
        let shown = model.refreshing ? 1 : min(1, max(0, (p - 50) / 15))
        Group {
            // Screen checks draw one still frame (a running animation keeps the app from going idle).
            if model.refreshing && model.simulated > 0 {
                logo(ring: 0.8, turn: 0.15, mark: 0.65)
            } else if model.refreshing && !reduceMotion {
                TimelineView(.animation) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    logo(ring: 0.8, turn: t.truncatingRemainder(dividingBy: 1.1) / 1.1,
                         mark: CGFloat(t.truncatingRemainder(dividingBy: 1.4) / 1.4))
                }
            } else {
                let r = model.ring(p)
                logo(ring: r, turn: 0, mark: model.refreshing ? 1 : min(1, max(0, (r - 0.5) / 0.5)))
            }
        }
        .opacity(shown)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func logo(ring: CGFloat, turn: Double, mark: CGFloat) -> some View {
        DrawnMark(size: HomePull.M.logoSize, ring: ring, turn: turn, mark: mark)
    }
}

/// The logo, partly drawn.
struct DrawnMark: View {
    let size: CGFloat
    let ring: CGFloat
    let turn: Double
    let mark: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: ring)
                .stroke(HomePull.M.grey, style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
                .rotationEffect(.degrees(-90 + turn * 360))
            WateenMark()
                .trim(from: 0, to: mark)
                .stroke(HomePull.M.grey, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.6, height: size * 0.6)
                .offset(x: size * 0.01, y: size * 0.03)
        }
        .frame(width: size, height: size)
        // The logo is a letter, not a direction: never mirror it in Arabic.
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The logo turning and writing itself while Home works today out.
struct TurningMark: View {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                DrawnMark(size: size, ring: 0.8, turn: 0.15, mark: 1)
            } else {
                TimelineView(.animation) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    DrawnMark(size: size, ring: 0.8, turn: t.truncatingRemainder(dividingBy: 1.1) / 1.1,
                              mark: CGFloat(t.truncatingRemainder(dividingBy: 1.4) / 1.4))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Updating"))
    }
}

/// WHOOP's "DATA CAUGHT UP · SYNCED TO 3:00 PM ✓" banner (55.7 pt, black, under the top bar).
struct CaughtUpBanner: View {
    let time: Date

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "cloud")
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(Color(hex: 0x737275))
                .frame(width: 19.7)
                .padding(.trailing, 9)
            Text("Data caught up").homeCaps(10.5, color: .white)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text("Synced to").homeCaps(10.5, color: .white).lineLimit(1)
                Text(verbatim: time.wTime)
                    .font(.wNum(11.5, .semibold))
                    .foregroundStyle(Self.green)
            }
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Self.green)
                .padding(.leading, 11.3)
        }
        .padding(.leading, 12)
        .padding(.trailing, 13.3)
        .frame(height: 55.7)
        .background(Color(light: 0x14171A, dark: 0x000000), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// WHOOP's sync green.
    static let green = Color(hex: 0x00E893)
}

/// Hides iOS's own refresh spinner on Home: WHOOP's arrow and logo stand in for it. The pull
/// itself stays iOS's, so the page holds and springs back as any other.
struct SystemRefreshSpinnerHider: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) { view.hide() }

    final class Probe: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isHidden = true
        }
        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            hide()
            // The control can be added a moment after the page appears.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.hide() }
        }

        func hide() {
            DispatchQueue.main.async { [weak self] in
                var v = self?.superview
                while let s = v, !(s is UIScrollView) { v = s.superview }
                (v as? UIScrollView)?.refreshControl?.tintColor = .clear
            }
        }
    }
}

extension View {
    /// Feeds Home's pull distance (past the top of the page) to `model`. iOS 17 keeps the
    /// system spinner's distance only through the pull itself, so it shows no arrow.
    @ViewBuilder func trackHomePull(_ model: HomePull) -> some View {
        if #available(iOS 18.0, *) {
            onScrollGeometryChange(for: CGFloat.self) { g in
                max(0, -(g.contentOffset.y + g.contentInsets.top))
            } action: { _, p in
                let v = p + model.simulated
                if model.pull != v { model.pull = v }
            }
        } else {
            self
        }
    }
}
