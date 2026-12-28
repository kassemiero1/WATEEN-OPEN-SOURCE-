import SwiftUI

/// A feature's introduction, laid out like WHOOP's Healthspan one: one big moving picture, a few words, and a round arrow whose ring fills
/// page by page. Pages slide sideways and follow the finger.
struct IntroView: View {
    let set: IntroSet
    /// Set when the intro lies over a screen instead of being presented.
    var done: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var drag: CGFloat = 0

    /// Which way the next page lies.
    private var side: CGFloat { AppLanguage.isArabic ? -1 : 1 }

    /// The page a finger is pulling in: it moves as soon as it shows, not only once let go.
    private var coming: Int? { drag == 0 ? nil : index + (drag * side < 0 ? 1 : -1) }

    init(set: IntroSet, done: (() -> Void)? = nil) {
        self.set = set; self.done = done
        #if DEBUG
        if let page = UITestHook.arg("introPage").flatMap(Int.init), set.cards.indices.contains(page) { _index = State(initialValue: page) }
        #endif
    }

    var body: some View {
        let cards = set.cards
        let last = index == cards.count - 1
        VStack(spacing: 0) {
            top
            GeometryReader { g in
                ZStack {
                    ForEach(cards.indices, id: \.self) { i in
                        // The pages either side are ready before they slide in.
                        if abs(i - index) <= 1 {
                            IntroPage(card: cards[i], colors: set.colors, current: i == index || i == coming)
                                .frame(width: g.size.width, height: g.size.height)
                                .offset(x: CGFloat(i - index) * g.size.width * side + drag)
                                .accessibilityHidden(i != index)
                        }
                    }
                }
                .frame(width: g.size.width, height: g.size.height)
                .contentShape(Rectangle())
                .gesture(swipe(width: g.size.width, count: cards.count))
            }
            bottom(cards.count, last: last)
        }
        .background { background }
        .environment(\.colorScheme, .dark)
        // White clock and battery too, when it has the screen to itself.
        .preferredColorScheme(done == nil ? .dark : nil)
        .sensoryFeedback(.selection, trigger: index)
    }

    private var background: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x20272C), Color(hex: 0x12171A), Color(hex: 0x0B0E10)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: UInt32(set.colors.0)).opacity(0.16), .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: 330)
        }
        .ignoresSafeArea()
    }

    private var top: some View {
        HStack {
            Button { if index == 0 { close() } else { go(-1) } } label: {
                Image(systemName: index == 0 ? "xmark" : "chevron.backward")
                    .font(.w(18, .semibold)).foregroundStyle(.white)
                    .frame(width: 48, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr(index == 0 ? "Close" : "Back"))
            Spacer()
            Button(action: close) {
                Text(tr("Skip")).homeCaps(13, color: .white.opacity(0.75)).frame(minWidth: 48, minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12).padding(.top, 4)
    }

    private func bottom(_ count: Int, last: Bool) -> some View {
        let label = last ? set.lastLabel : index == 0 ? IntroSet.getStarted : IntroSet.next
        return Button { if last { close() } else { go(1) } } label: {
            HStack(spacing: 16) {
                Spacer(minLength: 0)
                Text(tr(label)).homeCaps(14, color: .white)
                ZStack {
                    let warm = AngularGradient(colors: [Color(hex: 0xC23BE0), Color(hex: 0xFF8FA0)], center: .center, startAngle: .degrees(-90), endAngle: .degrees(270))
                    Circle().stroke(.white.opacity(0.16), lineWidth: 3)
                    Circle().trim(from: 0, to: CGFloat(index + 1) / CGFloat(count))
                        .stroke(warm, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                    Circle().fill(LinearGradient(colors: [Color(hex: 0xFF8FA0), Color(hex: 0xC23BE0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .opacity(index == 0 ? 1 : 0)
                    Circle().fill(Color(hex: 0x19EC8A)).opacity(last ? 1 : 0)
                    Image(systemName: last ? "checkmark" : "arrow.forward").font(.w(21, .semibold))
                        .foregroundStyle(last ? .black : .white).contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 62, height: 62)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr(label))
        .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 14)
    }

    private func swipe(width: CGFloat, count: Int) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { v in
                guard abs(v.translation.width) > abs(v.translation.height) || drag != 0 else { return }
                let x = v.translation.width, next = x * side < 0
                // Nothing further that way: it gives a little and springs back.
                let stuck = next ? index == count - 1 : index == 0
                drag = stuck ? x * 0.25 : x
            }
            .onEnded { v in
                let x = v.translation.width, flung = v.predictedEndTranslation.width
                let far = drag != 0 && (abs(x) > width * 0.3 || abs(flung) > width * 0.55) && x * flung > 0
                let step = x * side < 0 ? 1 : -1
                if far, index + step >= 0, index + step < count { go(step) } else { withAnimation(.spring(duration: 0.35)) { drag = 0 } }
            }
    }

    private func go(_ step: Int) {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.45, bounce: 0.05)) { index += step; drag = 0 }
    }
    private func close() { if let done { done() } else { dismiss() } }
}

private struct IntroPage: View {
    let card: IntroCard
    let colors: (Int, Int)
    let current: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { g in
                let side = min(g.size.width - 24, g.size.height, 400)
                art(side).frame(width: g.size.width, height: g.size.height)
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(tr(card.title)).font(.w(card.body == nil ? 24 : 26, .semibold)).foregroundStyle(.white)
                    .minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let body = card.body {
                    Text(tr(body)).font(.w(16)).foregroundStyle(.white.opacity(0.7)).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // One height for all pages, so the words don't jump as they slide.
            .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
            .padding(.horizontal, 24).padding(.top, 12)
        }
    }

    @ViewBuilder private func art(_ side: CGFloat) -> some View {
        switch card.art {
        case .scene(let id): LiveScene(id: id, colors: colors, running: current).frame(width: side, height: side)
        case .orb(let look, let scale):
            VStack(spacing: 26) {
                AgeOrb(size: min(300, side * 0.82), look: look, pace: pace(scale), interactive: true)
                switch scale {
                case .none: EmptyView()
                case .gap(let v): GapLine(place: v)
                case .pace(let v): PaceLine(pace: v)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    private func pace(_ s: IntroCard.Scale) -> Double { if case .pace(let v) = s { v } else { 1.1 } }
}

/// A card's picture on its own, for small places.
struct IntroArt: View {
    let card: IntroCard
    let colors: (Int, Int)
    let side: CGFloat
    var body: some View {
        switch card.art {
        case .scene(let id): LiveScene(id: id, colors: colors, running: true).frame(width: side, height: side)
        case .orb(let look, _): AgeOrb(size: side * 0.9, look: look)
        }
    }
}

/// Plays one scene from the moment its page arrives.
private struct LiveScene: View {
    let id: String
    let colors: (Int, Int)
    let running: Bool
    @State private var began: Date?
    /// Every scene opens this far in. The first moments of most barely stir, which read as a
    /// picture standing still.
    private static let headStart = 0.25
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var still: Bool {
        #if DEBUG
        if UITestHook.screen != nil { return true }   // screenshots wait for the page to settle
        #endif
        return reduceMotion
    }

    var body: some View {
        Moving(paused: still || !running) { now in
            let t = still ? 2.6 : Self.headStart + (began.map { max(0, now.timeIntervalSince($0)) } ?? 0)
            Canvas { c, size in
                IntroScenes.draw(id, Pen(c, size), t, still ? 1 : min(1, t / 1.1), colors.0, colors.1)
            }
        }
        // The scenes read left to right in both languages, as the app's charts do.
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { if running, began == nil { began = .now } }
        .onChange(of: running) { _, on in if on, began == nil { began = .now } }
    }
}

/// Green to orange: younger, on track, older.
private struct GapLine: View {
    let place: Double
    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { g in
                Capsule().fill(LinearGradient(colors: [Color(hex: 0x19EC8A), Color(hex: 0x4AA8FF), Color(hex: 0xFFDE4A), Color(hex: 0xFF9250)], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 5).position(x: g.size.width / 2, y: 9)
                Circle().fill(.white).frame(width: 18, height: 18).overlay(Circle().stroke(.black.opacity(0.35), lineWidth: 1))
                    .position(x: g.size.width * place, y: 9)
            }
            .frame(height: 18)
            HStack { Text(tr("Younger")); Spacer(); Text(tr("Older")) }.font(.w(13, .medium)).foregroundStyle(.white.opacity(0.6))
        }
        .frame(width: 260)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The Pace of Aging ticks, with this page's pace lit.
private struct PaceLine: View {
    let pace: Double
    var body: some View {
        VStack(spacing: 8) {
            Canvas { c, size in
                let at = Int(((pace + 1) * 10).rounded())
                for i in 0...40 {
                    let near = abs(i - at)
                    let h: CGFloat = near == 0 ? 30 : near == 1 ? 24 : near == 2 ? 20 : 16
                    let x = 2 + (size.width - 4) * CGFloat(i) / 40
                    c.fill(Path(roundedRect: CGRect(x: x - 1.2, y: (size.height - h) / 2, width: 2.4, height: h), cornerRadius: 1.2),
                           with: .color(.white.opacity(near == 0 ? 1 : near < 3 ? 0.6 : 0.25)))
                }
            }
            .frame(height: 32)
            Text(verbatim: Fmt.decimal(pace, 1) + "x").font(.wNum(20, .bold)).foregroundStyle(.white)
        }
        .frame(width: 260)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// False for the dock tabs that are kept alive but hidden. Their pages still
/// get onAppear at launch, so intros wait until the tab is really on screen.
private struct TabVisibleKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    var tabVisible: Bool {
        get { self[TabVisibleKey.self] }
        set { self[TabVisibleKey.self] = newValue }
    }
}

/// Shows a feature's intro the first time its screen opens.
struct FeatureIntro: ViewModifier {
    let set: IntroSet
    @AppStorage private var seen: Bool
    @State private var show = false
    @Environment(\.tabVisible) private var visible
    /// Setup and the opening logo lie over Home: the introduction waits until they are gone.
    @AppStorage(SettingsKey.onboarded) private var onboarded = false
    @ObservedObject private var launch = LaunchState.shared
    init(set: IntroSet) {
        self.set = set
        _seen = AppStorage(wrappedValue: false, set.seenKey)
    }
    func body(content: Content) -> some View {
        content
            .onAppear { showIfDue() }
            .onChange(of: visible) { showIfDue() }
            .onChange(of: onboarded) { showIfDue(after: 0.7) }
            .onChange(of: launch.covered) { showIfDue(after: 0.4) }
            .fullScreenCover(isPresented: $show, onDismiss: { seen = true }) { IntroView(set: set) }
    }

    private var due: Bool {
        // A notification can open a page over Home before Home was ever seen.
        visible && !seen && onboarded && !launch.covered && !(set == .td && DockState.shared.deep.contains(.today)) && UserDefaults.standard.string(forKey: "wateen.ui.screen") == nil
    }

    private func showIfDue(after wait: Double = 0) {
        guard due else { return }
        guard wait > 0 else { show = true; return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            if due { show = true }
        }
    }
}

extension View {
    func featureIntro(_ set: IntroSet) -> some View { modifier(FeatureIntro(set: set)) }
}

/// The (i) that replays a feature's intro.
struct IntroReplayButton: View {
    let set: IntroSet
    @State private var show = false
    var body: some View {
        Button { show = true } label: { Image(systemName: "info.circle") }
            .accessibilityLabel(tr("About %@", tr(set.title)))
            .fullScreenCover(isPresented: $show) { IntroView(set: set) }
    }
}

#if DEBUG
/// Every card's picture and words, small, for the screenshot check.
struct IntroGallery: View {
    var body: some View {
        let all = IntroSet.allCases.flatMap { s in s.cards.map { (s, $0) } }
        ScrollView {
            // Not lazy: the check scrolls faster than lazy rows appear.
            VStack(spacing: 8) {
                ForEach(0..<(all.count + 3) / 4, id: \.self) { row in
                    HStack(alignment: .top, spacing: 6) {
                        ForEach(0..<4, id: \.self) { k in
                            let i = row * 4 + k
                            VStack(alignment: .leading, spacing: 2) {
                                if i < all.count {
                                    IntroArt(card: all[i].1, colors: all[i].0.colors, side: 88).frame(maxWidth: .infinity)
                                    Text(tr(all[i].1.title)).font(.system(size: 7, weight: .semibold)).foregroundStyle(.white)
                                    if let body = all[i].1.body { Text(tr(body)).font(.system(size: 6)).foregroundStyle(.white.opacity(0.7)) }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                    }
                }
            }
            .padding(10)
        }
        .background(Color(hex: 0x12171A).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }
}
#endif
