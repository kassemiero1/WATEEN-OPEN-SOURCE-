import SwiftUI

/// What covers the app while it opens, as WHOOP's does: on black,
/// the ring runs round and closes while the و writes itself, the ring fades, the و slides aside
/// and becomes the first letter of وتين. In English the W writes itself, fades, and WATEEN
/// is written in its place. Then Home is there with the last numbers already on it.
///
/// Drawn from the clock, so a busy moment while the pages load skips frames and never slows it.
struct LaunchCover: View {
    let start: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Seconds, measured from the recording.
    enum M {
        static let written = 1.75
        static let shown = 2.1
        /// The first time, before anything was ever saved, Home has nothing to open on: the
        /// word waits for the first numbers, up to this long.
        static let longest = 8.0
        /// The ring's size and the و's box inside it, as in WateenMarkView.
        static let ring: CGFloat = 90
        static let box: CGFloat = ring * 0.62
    }

    var body: some View {
        ZStack {
            Color.black
            if reduceMotion {
                LaunchMark(at: 10)
            } else {
                TimelineView(.animation) { c in LaunchMark(at: c.date.timeIntervalSince(start)) }
            }
        }
        .ignoresSafeArea()
        // The logo is a letter, not a direction: never mirror it in Arabic.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wateen")
    }
}

/// One moment of the opening, in the middle of the screen.
struct LaunchMark: View {
    let at: Double

    private func ease(_ x: Double) -> Double { let c = min(1, max(0, x)); return c * c * (3 - 2 * c) }
    private func part(_ from: Double, _ to: Double) -> Double { ease((at - from) / (to - from)) }

    var body: some View {
        Canvas { ctx, size in
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            let d = LaunchCover.M.ring, box = LaunchCover.M.box
            let arabic = Logo.arabic
            let aside = arabic ? part(1.15, 1.45) : 0

            func mark(_ to: Double, _ opacity: Double) {
                let c = CGPoint(x: mid.x + d * 0.01 + 41 * aside, y: mid.y + d * 0.03)
                let p = WateenMark().path(in: CGRect(x: c.x - box / 2, y: c.y - box / 2, width: box, height: box))
                ctx.stroke(p.trimmedPath(from: 0, to: to), with: .color(.white.opacity(opacity)),
                           style: StrokeStyle(lineWidth: d * 0.068, lineCap: .round, lineJoin: .round))
            }
            func ring(_ from: Double, _ to: Double, _ opacity: Double) {
                guard to > from else { return }
                var p = Path()
                p.addArc(center: mid, radius: d * 0.44, startAngle: .degrees(from * 360 - 90), endAngle: .degrees(to * 360 - 90), clockwise: false)
                ctx.stroke(p, with: .color(.white.opacity(opacity)), style: StrokeStyle(lineWidth: d * 0.045, lineCap: .round))
            }

            // The launch screen's faint ring (the same in both languages) gives way to the one being drawn.
            let faint = 0.16 * (1 - part(0, 0.3))
            if faint > 0.001 { ring(0, 1, faint) }
            // The head runs twice round while the tail runs once, so the ring closes at the top.
            let run = part(0.05, 1.05)
            if run > 0 { ring(run, run * 2, 1 - part(1.1, 1.3)) }
            let written = part(0.3, 1.0)
            let kept = arabic ? 1 : 1 - part(1.2, 1.45)
            if written > 0, kept > 0 { mark(written, kept) }

            let shown = part(1.4, LaunchCover.M.written)
            guard shown > 0 else { return }
            guard arabic else {
                let h: CGFloat = 28, r = CGRect(x: mid.x - h * WateenName.aspect / 2, y: mid.y - h / 2, width: h * WateenName.aspect, height: h)
                let edge = r.minX - 40 + (r.width + 40) * shown
                ctx.fill(WateenName().path(in: r), with: .linearGradient(Gradient(colors: [.white, .white.opacity(0)]),
                                                                         startPoint: CGPoint(x: edge, y: 0), endPoint: CGPoint(x: edge + 40, y: 0)))
                return
            }
            let word = ctx.resolve(Text(verbatim: "تين").font(.custom("ElMessiri-Bold", fixedSize: 62)).foregroundColor(.white))
            let w = word.measure(in: size)
            let left = mid.x - 15 - w.width / 2, base = mid.y + d * 0.03 - box / 2 + 32
            let r = CGRect(x: left, y: base - word.firstBaseline(in: w), width: w.width, height: w.height)
            // Written from right to left.
            ctx.drawLayer { l in
                l.draw(word, in: r)
                l.blendMode = .destinationIn
                let edge = r.maxX - (w.width + 40) * shown
                l.fill(Path(r.insetBy(dx: -4, dy: -20)), with: .linearGradient(
                    Gradient(colors: [.white.opacity(0), .white]),
                    startPoint: CGPoint(x: edge, y: 0), endPoint: CGPoint(x: edge + 40, y: 0)))
            }
        }
    }
}

/// Lays the cover over the app until it is written and there is something to show.
struct LaunchCovered: ViewModifier {
    /// Off while setup is open, or when a tapped notification or alarm opened the app.
    let wanted: Bool
    @ObservedObject private var insights = BandInsights.shared
    @State private var start = Date.now
    @State private var done = false
    /// Once each time the app is started, not each time the language or theme redraws it.
    private static var over = false

    func body(content: Content) -> some View {
        content.overlay {
            if wanted && !done && !Self.over {
                LaunchCover(start: start)
                    .transition(.opacity)
                    .onAppear { start = .now }
                    .task {
                        try? await Task.sleep(nanoseconds: UInt64(LaunchCover.M.shown * 1_000_000_000))
                        while !Task.isCancelled, insights.updated == nil, Date.now.timeIntervalSince(start) < LaunchCover.M.longest {
                            try? await Task.sleep(nanoseconds: 100_000_000)
                        }
                        guard !Task.isCancelled else { return }
                        Self.over = true
                        withAnimation(.easeOut(duration: 0.25)) { done = true }
                        LaunchState.shared.covered = false
                    }
            }
        }
        .onAppear { if !wanted { uncover() } }
        .onChange(of: wanted) { if !wanted { uncover() } }
    }

    private func uncover() {
        Self.over = true
        LaunchState.shared.covered = false
    }
}

/// Whether the opening still covers the app: introductions and celebrations wait for it.
@MainActor
final class LaunchState: ObservableObject {
    static let shared = LaunchState()
    /// Screen checks open one page without it.
    @Published var covered = UserDefaults.standard.string(forKey: "wateen.ui.screen") == nil
}
