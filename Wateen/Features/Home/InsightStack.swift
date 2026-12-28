import SwiftUI
import WateenCore

// MARK: - The cards under the rings
//
// Moves as WHOOP's: the top card slides away with the
// finger while the next, already waiting under it, grows into its place; the check stays
// put and counts down; after the last card "You're all set." draws itself, then the tiles
// below move up.

struct InsightStack: View {
    let cards: [(DailyInsight, String)]
    /// Pull to refresh in progress: the check spins (WHOOP's W with a turning arc).
    var refreshing = false
    let dismiss: (String) -> Void

    @State private var dx: CGFloat = 0
    /// Cards on their way out and where they're going. Each keeps its own place until it's
    /// removed: one shared offset snapped the old card back to the middle for a moment.
    @State private var leaving: [String: CGFloat] = [:]
    @State private var finished = false
    @AppStorage(DailyInsights.readKey) private var readCount = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Row: Identifiable {
        let insight: DailyInsight, arg: String
        let order: Int
        /// 0 is on top; nil is leaving.
        let depth: Int?
        var id: String { insight.id }
    }

    /// The cards still here, the first three drawn, plus any on their way out.
    private var rows: [Row] {
        var depth = 0, out: [Row] = []
        for (i, c) in cards.enumerated() {
            if leaving[c.0.id] != nil {
                out.append(Row(insight: c.0, arg: c.1, order: i, depth: nil))
            } else {
                if depth < 3 { out.append(Row(insight: c.0, arg: c.1, order: i, depth: depth)) }
                depth += 1
            }
        }
        return out
    }
    private var left: Int { cards.filter { leaving[$0.0.id] == nil }.count }
    private var top: String? { cards.first { leaving[$0.0.id] == nil }?.0.id }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if finished {
                AllSet().frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
            }
            ForEach(rows) { row in
                let depth = CGFloat(row.depth ?? 0)
                InsightCard(insight: row.insight, arg: row.arg, dimmed: depth > 0, linked: row.depth == 0 && abs(dx) < 4)
                    .scaleEffect(1 - 0.06 * depth, anchor: .bottom)
                    .offset(x: leaving[row.id] ?? (row.depth == 0 ? dx : 0), y: depth * 8)
                    .zIndex(-Double(row.order))
                    .allowsHitTesting(row.depth == 0)
                    .simultaneousGesture(swipe(row.id))
                    .accessibilityHidden(row.depth != 0)
                    .accessibilityAction(named: Text("Dismiss")) { fly(row.id, direction: -1) }
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
            check.zIndex(2)
        }
        .fixedSize(horizontal: false, vertical: true)   // every card as tall as the tallest
        .padding(.bottom, CGFloat(min(2, max(0, left - 1))) * 8)
        .accessibilityElement(children: .contain)
        .accessibilityHint(left > 1 ? tr("%lld more insights after this one", left - 1) : "")
        .sensoryFeedback(.success, trigger: readCount)
        .onChange(of: cards.map(\.0.id)) { _, ids in
            leaving = leaving.filter { ids.contains($0.key) }
            if left > 0 { finished = false }
        }
    }

    private func swipe(_ id: String) -> some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { v in
                guard id == top, abs(v.translation.width) > abs(v.translation.height) else { return }
                dx = v.translation.width
            }
            .onEnded { v in
                guard id == top else { return }
                let far = abs(v.translation.width) > 100 || abs(v.predictedEndTranslation.width) > 260
                if far && abs(v.translation.width) > abs(v.translation.height) {
                    fly(id, direction: v.translation.width > 0 ? 1 : -1)
                } else {
                    withAnimation(.spring(duration: 0.3)) { dx = 0 }
                }
            }
    }

    /// Sends the top card off. The next one is on top from this moment; the card itself is
    /// removed once it's out of sight.
    private func fly(_ id: String, direction: CGFloat) {
        guard leaving[id] == nil else { return }
        let last = left == 1
        withAnimation(.smooth(duration: reduceMotion ? 0.01 : 0.38)) {
            leaving[id] = direction * 520
            dx = 0
            if last { finished = true }
        }
        Task {
            try? await Task.sleep(for: .milliseconds(last ? 1500 : 450))
            dismiss(id)
        }
    }

    private var check: some View {
        Button {
            guard let top else { return }
            readCount += 1
            fly(top, direction: -1)
        } label: {
            VStack(spacing: 6) {
                if refreshing && !finished {
                    ZStack {
                        WateenMarkView(size: 13)
                        RefreshArc()
                    }
                    .frame(width: 22, height: 22)
                } else {
                    Image(systemName: "checkmark").font(.w(finished ? 18 : 16, .bold))
                }
                if !finished {
                    Text("\(left)".displayDigits).font(.w(13, .semibold)).contentTransition(.numericText())
                }
            }
            .foregroundStyle(finished ? .white : Palette.textPrimary)
            .frame(width: finished ? 46 : 36, height: finished ? 46 : 56)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(finished ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x8A5CFF), Color(hex: 0x5AB8F5)], startPoint: .topLeading, endPoint: .bottomTrailing))
                          : AnyShapeStyle(Palette.textPrimary.opacity(0.09)))
            }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!finished)
        .padding(10)
        .accessibilityLabel(tr("Mark as read"))
        .accessibilityIdentifier("insight.check")
        .accessibilityValue(tr("%lld left", left))
    }
}

/// "You're all set.": a circle and a check that draw themselves.
struct AllSet: View {
    @State private var drawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().trim(from: 0, to: drawn ? 1 : 0)
                    .stroke(Palette.textSecondary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.75), value: drawn)
                Tick().trim(from: 0, to: drawn ? 1 : 0)
                    .stroke(Palette.textSecondary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .frame(width: 18, height: 13)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.3).delay(0.5), value: drawn)
            }
            .frame(width: 46, height: 46)
            Text(tr("You're all set.")).font(.w(18, .medium)).foregroundStyle(.wText3)
        }
        .onAppear { drawn = true }
        .accessibilityElement(children: .combine)
    }

    private struct Tick: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: r.minX, y: r.midY))
                p.addLine(to: CGPoint(x: r.width * 0.36, y: r.maxY))
                p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            }
        }
    }
}

/// One insight: title, body, a link to the page it's about, and a small picture.
struct InsightCard: View {
    let insight: DailyInsight
    let arg: String
    var dimmed = false
    var linked = true
    @State private var journal = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        let (title, text) = insight.text(arg)
        let look = InsightLook.of(insight.id)
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.w(17, .semibold)).foregroundStyle(.wText)
                Text(text).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                if let link = look.link { self.link(link).padding(.top, 6) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            InsightPicture(art: look.art)
                .frame(width: 74, height: 58)
                .accessibilityHidden(true)
        }
        .padding(16)
        .padding(.trailing, 38)   // the check's place
        .opacity(dimmed ? 0.4 : 1)
        .frame(maxHeight: .infinity)
        // A waiting card is a shade off, so its edge shows. Solid: WCardFill is see-through in dark mode and the card below would show.
        .background(dimmed ? Color(light: 0xEFF1F3, dark: 0x222629) : Color(light: 0xFFFFFF, dark: 0x2A2E31), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
        .sheet(isPresented: $journal) { JournalView() }
    }

    @ViewBuilder private func link(_ l: InsightLook.Link) -> some View {
        Group {
            switch l {
            case .page(let route, _): NavigationLink(value: route) { label(l) }
            case .trend(let m): NavigationLink { TrendsView(metric: m) } label: { label(l) }
            case .age: NavigationLink { WateenAgeDetailView() } label: { label(l) }
            case .journal: Button { journal = true } label: { label(l) }
            case .article: Button { if let a = DailyInsights.todaysArticle { openURL(a.url) } } label: { label(l) }
            }
        }
        .buttonStyle(.plain)
        .allowsHitTesting(linked)
    }

    private func label(_ l: InsightLook.Link) -> some View {
        HStack(spacing: 6) {
            Text(tr(l.title)).homeCaps(12, color: Palette.brand).multilineTextAlignment(.leading)
            Image(systemName: "arrow.forward").font(.w(12, .semibold)).foregroundStyle(Palette.brand).accessibilityHidden(true)
        }
        .frame(minHeight: 24)
        .contentShape(Rectangle())
    }
}

/// What each card shows beside its words, and the page it opens.
struct InsightLook {
    enum Art { case recovery, sleep, strain, pulse, stress, age, article, icon(String, Color) }
    enum Link {
        case page(HealthRoute, String), trend(TrendMetric), age, journal, article
        var title: String {
            switch self {
            case .page(_, let t): t
            case .trend: "See your trend"
            case .age: "See your Wateen Age"
            case .journal: "Open Journal"
            case .article: "Read more"
            }
        }
    }
    let art: Art
    var link: Link?

    static func of(_ id: String) -> InsightLook {
        switch id {
        case "first-green", "green-twice", "red", "bounce", "three-red", "trend-up", "hard-on-red":
            .init(art: .recovery, link: .page(.recovery, "See recovery"))
        case "first-night", "need-met", "debt-cleared", "debt-down", "short-night", "deep-up", "rem-up", "on-schedule",
             "efficient", "restless", "ramadan-sleep":
            .init(art: .sleep, link: .page(.sleep, "See sleep"))
        case "late-night", "plan-tonight":
            .init(art: .icon("moon.stars.fill", Palette.sleep), link: .page(.alarm, "Open Sleep planner"))
        case "nap": .init(art: .icon("sofa.fill", Palette.sleep), link: .page(.sleep, "See sleep"))
        case "first-big-day", "optimal-strain", "over-target", "quiet-days", "zones-hard", "zones-150", "strain-record", "strain-target":
            .init(art: .strain, link: .page(.strain, "See strain"))
        case "first-workout": .init(art: .icon("figure.run", Palette.activity), link: .page(.strain, "See strain"))
        case "10k", "walk": .init(art: .icon("figure.walk", Palette.activity), link: .trend(.steps))
        case "hrv-high", "hrv-low": .init(art: .pulse, link: .trend(.hrv))
        case "rhr-up", "rhr-down": .init(art: .pulse, link: .trend(.restingHR))
        case "resp-up": .init(art: .icon("lungs.fill", Palette.water), link: .trend(.respiratoryRate))
        case "vitals-normal": .init(art: .icon("checkmark.seal.fill", Palette.mint), link: .page(.vitals, "See your vitals"))
        case "calm-day", "stress-long": .init(art: .stress, link: .page(.stress, "See stress"))
        case "age-update": .init(art: .age, link: .age)
        case "water-5": .init(art: .icon("drop.fill", Palette.water))
        case "protein": .init(art: .icon("fork.knife", Palette.nutrition))
        case "journal": .init(art: .icon("checklist", Palette.mint), link: .journal)
        case "charge": .init(art: .icon("battery.25percent", Palette.alert), link: .page(.band, "See your band"))
        case "streak", "streak-risk", "streak-near": .init(art: .icon("flame.fill", Palette.streak), link: .page(.profile, "See your progress"))
        case "one-week": .init(art: .icon("chart.bar.fill", Palette.brand), link: .page(.trends, "See your trend"))
        case "article": .init(art: .article, link: .article)
        default: .init(art: .icon("sparkles", Palette.ai), link: .page(.calibration, "See your progress"))
        }
    }
}

/// The small picture on a card, drawn from your own numbers where there are any.
private struct InsightPicture: View {
    let art: InsightLook.Art
    @AppStorage(AgeReveal.key) private var ageRevealed = false

    var body: some View {
        let ins = BandInsights.shared
        switch art {
        case .recovery:
            let score = ins.recovery?.score
            let color = (score ?? 100) >= 67 ? Palette.recoveryHigh : (score ?? 100) >= 34 ? Palette.recoveryMid : Palette.recoveryLow
            ring(Double(score ?? 100) / 100, color, score.map { "\($0)%" })
        case .strain:
            ring((ins.strain?.strain ?? 0) / 21, Palette.activity, ins.strain.map { Fmt.decimal($0.strain) })
        case .sleep: bars(ins.monthNights.suffix(7).map { $0.asleepMinutes / 60 })
        case .pulse: Pulse().stroke(Palette.heartRate, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)).frame(height: 40)
        case .stress: stress
        case .age:
            let gap = HealthspanModel.shared.age?.gap
            AgeOrb(size: 66, look: ageRevealed ? gap.map(OrbLook.of(gap:)) ?? .hidden : .hidden)
        case .article:
            if let a = DailyInsights.todaysArticle {
                Image(decorative: a.art).resizable().scaledToFill().frame(width: 74, height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        case .icon(let name, let color):
            ZStack {
                Circle().fill(RadialGradient(colors: [color.opacity(0.28), color.opacity(0.06)], center: .center, startRadius: 4, endRadius: 29))
                Image(systemName: name).font(.system(size: 24, weight: .medium)).foregroundStyle(color)
            }
            .frame(width: 58, height: 58)
        }
    }

    private func ring(_ share: Double, _ color: Color, _ text: String?) -> some View {
        ZStack {
            Circle().stroke(Palette.track, lineWidth: 5)
            Circle().trim(from: 0, to: min(1, max(0.01, share)))
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
            if let text { Text(text.displayDigits).font(.wNum(15, .bold)).foregroundStyle(.wText) }
        }
        .frame(width: 52, height: 52)
    }

    /// The last seven nights, last night bright.
    private func bars(_ hours: [Double]) -> some View {
        let shown = hours.isEmpty ? [6, 7, 5.5, 7.5, 6.5, 7, 8] : hours
        let top = max(8, shown.max() ?? 8)
        return HStack(alignment: .bottom, spacing: 4) {
            ForEach(shown.indices, id: \.self) { i in
                Capsule().fill(i == shown.count - 1 && !hours.isEmpty ? Palette.sleep : Palette.sleep.opacity(0.35))
                    .frame(width: 6, height: max(6, 48 * shown[i] / top))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private var stress: some View {
        HStack(alignment: .center, spacing: 4) {
            ForEach(0..<9, id: \.self) { i in
                Capsule().fill([Palette.water, Palette.caution, Palette.heartRate][[0, 0, 1, 1, 2, 1, 0, 1, 0][i]])
                    .frame(width: 4, height: [10, 16, 26, 34, 46, 30, 18, 24, 12][i])
            }
        }
    }

    private struct Pulse: Shape {
        func path(in r: CGRect) -> Path {
            let pts: [(CGFloat, CGFloat)] = [(0, 0.55), (0.25, 0.55), (0.33, 0.4), (0.42, 0.65), (0.52, 0.02), (0.62, 0.98), (0.7, 0.55), (0.8, 0.42), (0.88, 0.55), (1, 0.55)]
            return Path { p in
                p.addLines(pts.map { CGPoint(x: r.minX + $0.0 * r.width, y: r.minY + $0.1 * r.height) })
            }
        }
    }
}

#if DEBUG
/// Every kind of card on one page, for the screen check.
struct InsightGallery: View {
    static let samples = [("age-update", ""), ("debt-down", "1:23"), ("strain-target", "12.5–15.5"), ("green-twice", ""), ("hrv-high", "72"),
                          ("vitals-normal", ""), ("stress-long", "1:10"), ("charge", "18"), ("walk", "2,140"), ("journal", ""), ("streak-near", "2")]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(Self.samples, id: \.0) { id, arg in
                        if let c = DailyInsights.all.first(where: { $0.id == id }) { InsightCard(insight: c, arg: arg).fixedSize(horizontal: false, vertical: true) }
                    }
                    if let c = DailyInsights.all.first(where: { $0.id == "article" }), let a = DailyInsights.todaysArticle {
                        InsightCard(insight: c, arg: tr(a.title)).fixedSize(horizontal: false, vertical: true)
                    }
                    AllSet().frame(height: 120)
                }
                .padding(16)
            }
            .whoopPage()
        }
    }
}
#endif
