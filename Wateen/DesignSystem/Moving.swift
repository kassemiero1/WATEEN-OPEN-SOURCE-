import SwiftUI
import UIKit

/// Draws `content` again on every screen frame while it runs.
///
/// In place of `TimelineView(.animation)`: inside a page that slides up over another one, that
/// clock could start before the page was on screen and then never tick, so an introduction's
/// first picture stood still until it was touched.
struct Moving<Content: View>: View {
    /// Frames a second at most; nil for the screen's own rate.
    var fps: Float?
    let paused: Bool
    @ViewBuilder let content: (Date) -> Content
    @StateObject private var clock = MovingClock()
    @State private var shown = false

    var body: some View {
        content(clock.date)
            .onAppear { shown = true; clock.run(!paused, fps: fps) }
            .onDisappear { shown = false; clock.run(false, fps: fps) }
            .onChange(of: paused) { clock.run(shown && !paused, fps: fps) }
    }
}

@MainActor
private final class MovingClock: ObservableObject {
    @Published var date = Date.now
    private var link: CADisplayLink?

    func run(_ on: Bool, fps: Float?) {
        guard on != (link != nil) else { return }
        guard on else { link?.invalidate(); link = nil; return }
        date = .now
        // The link keeps its target alive, so it holds a go-between and not this clock.
        let l = CADisplayLink(target: Tick { [weak self] in self?.date = .now }, selector: #selector(Tick.fire))
        if let fps { l.preferredFrameRateRange = CAFrameRateRange(minimum: min(15, fps), maximum: fps, preferred: fps) }
        l.add(to: .main, forMode: .common)
        link = l
    }

    deinit { link?.invalidate() }

    private final class Tick: NSObject {
        let action: @MainActor () -> Void
        init(_ action: @escaping @MainActor () -> Void) { self.action = action }
        @MainActor @objc func fire() { action() }
    }
}
