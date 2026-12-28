import SwiftData
import SwiftUI
import WateenCore

// The new design's Lab (Settings > App settings > New design). One page, no tabs: a target that
// shows how close Wateen is to Whoop, what affects you, your experiments and your trends.
// Everything else is one tap away. NewLab.kt is the same. Shapes only, no Swift Charts.

struct NewLabView: View {
    let entries: [IntakeEntry]
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage(BandStore.importStampKey) private var importStamp = 0.0
    @AppStorage("lab.experiments") private var experimentsJSON = "[]"
    @State private var close: [CloseNumber]?
    @State private var imported = true
    @State private var patterns: [PatternResult] = []
    @State private var nights: [SleepNight] = []
    @State private var showNew = false

    private var experiments: [Experiment] { LabPatterns.decode(experimentsJSON) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                NavigationLink {
                    if imported { ClosePage() } else { WhoopImportView() }
                } label: { TargetCard(all: close, imported: imported) }
                .buttonStyle(.plain)

                head("What affects you") { NavigationLink { ImpactsPage(entries: entries) } label: { HeadLink(title: "See all") } }
                affects
                head("Your experiment") { Button { showNew = true } label: { HeadLink(title: "New", symbol: "plus") } }
                trials
                head("Trends") { NavigationLink { TrendsView() } label: { HeadLink(title: "All") } }
                trends
                VStack(spacing: 0) {
                    NavigationLink { LearnPage() } label: { LabLine(title: "Learn") }
                    Divider().overlay(.wSeparator)
                    NavigationLink { LabDataPage(entries: entries) } label: { LabLine(title: "Your data") }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16).newCard(0)
                .padding(.top, 12)
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Text("Lab").homeCaps(15) }
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: CSVExport(entries: entries), preview: SharePreview("Wateen log.csv")) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(tr("Export your log as CSV"))
            }
        }
        .onAppear { insights.refresh() }
        .task(id: "\(importStamp) \(insights.updated.map { "\($0)" } ?? "")") {
            let c = await CloseNumbers.load()
            close = c.numbers; imported = c.imported
            (patterns, nights) = await LabPatterns.load(entries)
        }
        .sheet(isPresented: $showNew) {
            NewExperimentSheet { e in experimentsJSON = LabPatterns.encode(experiments + [e]) }
                .presentationDetents([.medium, .large])
        }
    }

    private func head(_ title: String, @ViewBuilder link: () -> some View) -> some View {
        HStack {
            Text(tr(title)).font(.w(21, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            link().buttonStyle(.plain)
        }
        .padding(.horizontal, 4).padding(.top, 12)
    }

    // MARK: What affects you

    private var affects: some View {
        VStack(alignment: .leading, spacing: 4) {
            if patterns.isEmpty {
                Text("No patterns yet").font(.w(15.5, .semibold)).foregroundStyle(.wText)
                Text(tr("Needs at least 4 nights with and 4 without each habit, from band data plus your logs."))
                    .font(.w(13)).foregroundStyle(.wText2)
            } else {
                ForEach(patterns.prefix(3)) { AffectRow(result: $0) }
                Text(tr("Likely related, not proven. The longer the bar, the stronger the link."))
                    .font(.w(12.5)).foregroundStyle(.wText2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .newCard(14)
    }

    // MARK: Your experiment

    @ViewBuilder private var trials: some View {
        if experiments.isEmpty {
            Text(tr("Try one change for two weeks, like no caffeine after 2 PM, and Wateen compares those nights with the two weeks before."))
                .font(.w(14)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
                .newCard()
        }
        ForEach(experiments.reversed()) { e in
            NavigationLink { ImpactsPage(entries: entries) } label: { TrialCard(experiment: e, nights: nights) }
                .buttonStyle(.plain)
        }
    }

    // MARK: Trends

    private var trends: some View {
        VStack(spacing: 0) {
            trend("HRV", "ms", insights.monthNights.compactMap(\.rmssd), Palette.hrv, .hrv)
            Divider().overlay(.wSeparator)
            trend("Resting HR", "bpm", insights.monthNights.compactMap(\.restingHR), Palette.heartRate, .restingHR)
            Divider().overlay(.wSeparator)
            trend("Recovery", "%", insights.recoveryHistory.map { Double($0.score) }, Palette.recoveryHigh, .recovery)
        }
        .padding(.horizontal, 16).newCard(0)
    }

    private func trend(_ title: String, _ unit: String, _ values: [Double], _ color: Color, _ metric: TrendMetric) -> some View {
        NavigationLink { TrendsView(metric: metric) } label: {
            HStack(spacing: 12) {
                Text(tr(title)).font(.w(15.5, .semibold)).foregroundStyle(.wText).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if values.count >= 2 { MiniLine(values: Array(values.suffix(9)), color: color).frame(width: 96, height: 34) }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(values.last.map { "\(Int($0.rounded()))".displayDigits } ?? "—").font(.wNum(22, .bold)).monospacedDigit()
                        .foregroundStyle(values.isEmpty ? Palette.textTertiary : Palette.textPrimary)
                    if !values.isEmpty { Text(tr(unit)).font(.w(13)).foregroundStyle(.wText2) }
                }
                .numberAndUnit(tr(unit))
                .lineLimit(1)
                .frame(minWidth: 74, alignment: .trailing)
                Image(systemName: "chevron.forward").font(.w(12, .semibold)).foregroundStyle(.wText2).accessibilityHidden(true)
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
}

private struct HeadLink: View {
    let title: String
    var symbol = "chevron.forward"
    var body: some View {
        HStack(spacing: 6) {
            Text(tr(title)).homeCaps(12)
            Image(systemName: symbol).font(.w(10, .heavy)).foregroundStyle(.wText).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

private struct LabLine: View {
    let title: String
    var body: some View {
        HStack(spacing: 12) {
            Text(tr(title)).font(.w(15.5, .semibold)).foregroundStyle(.wText)
            Spacer(minLength: 8)
            Image(systemName: "chevron.forward").font(.w(12, .semibold)).foregroundStyle(.wText2).accessibilityHidden(true)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

private struct MiniLine: View {
    let values: [Double]
    let color: Color
    var body: some View {
        Canvas { c, size in
            let lo = values.min() ?? 0, hi = values.max() ?? 1
            let at = values.enumerated().map { i, v in
                CGPoint(x: 5 + (size.width - 10) * CGFloat(i) / CGFloat(max(1, values.count - 1)),
                        y: hi > lo ? size.height - 5 - (size.height - 10) * CGFloat((v - lo) / (hi - lo)) : size.height / 2)
            }
            guard let end = at.last else { return }
            var line = Path()
            line.addLines(at)
            c.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            c.fill(Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)), with: .color(color))
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: - The numbers

/// The numbers the app showed next to Whoop's. Light work on saved files, read away from the main thread.
enum CloseNumbers {
    static func load() async -> (numbers: [CloseNumber], imported: Bool) {
        await Task.detached(priority: .utility) { () -> (numbers: [CloseNumber], imported: Bool) in
            let store = BandStore.shared
            guard let imp = store.savedImport() else { return ([], false) }
            let nights = store.nights().map { n -> SleepNight in
                guard !n.isImported, let r = n.respiratoryRate else { return n }
                var m = n
                m.respiratoryRate = RespStore.shown(r)
                return m
            }
            return (CloseRule.compare(whoop: imp.days, nights: nights, days: store.days(), today: .now, calendar: Fmt.calendar), true)
        }.value
    }
}

private extension Closeness {
    var color: Color {
        switch self { case .very, .near: Palette.recoveryHigh; case .apart: Palette.caution; case .waiting: Palette.textSecondary }
    }
}

private extension BakeoffMetric {
    /// The name on the target, where there is little room.
    var short: String {
        switch self { case .sleepTime: "Sleep"; case .strain: "Strain"; case .skinTemp: "Skin temp"; case .respiratoryRate: "Breathing rate"; default: title }
    }
    /// Its place around the target in degrees, and the side its name goes on.
    var spot: (angle: Double, side: CGFloat) {
        switch self {
        case .restingHR: (300, -1)
        case .hrv: (28, 1)
        case .skinTemp: (120, 1)
        case .recovery: (62, 1)
        case .respiratoryRate: (205, -1)
        case .sleepTime: (248, -1)
        case .strain: (318, -1)
        case .deepMin: (166, 1)
        default: (92, 1)
        }
    }
}

// MARK: - The target

private struct TargetCard: View {
    /// nil while it is worked out.
    let all: [CloseNumber]?
    let imported: Bool

    private var on: [CloseNumber] { (all ?? []).filter { CloseRule.limit($0.metric)?.target == true && $0.miss != nil } }

    var body: some View {
        let on = self.on
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tr("How close to WHOOP")).homeCaps(13)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward").font(.w(12, .semibold)).foregroundStyle(.wText2).accessibilityHidden(true)
            }
            Text(verbatim: headline)
                .font(.w(22, .semibold)).foregroundStyle(.wText)
            Target(numbers: on).frame(height: 292)
            Text(verbatim: note)
                .font(.w(13)).foregroundStyle(.wText2)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            if let first = on.min(by: { order($0) < order($1) }), let last = on.max(by: { order($0) < order($1) }) {
                Divider().overlay(.wSeparator).padding(.vertical, 6)
                HStack(alignment: .top, spacing: 8) {
                    stat(tr(first.metric.short), tr("Closest") + " · " + BoardFormat.plain(first.miss ?? 0, first.metric), first.closeness.color)
                    stat(tr(last.metric.short), tr("Furthest") + " · " + BoardFormat.plain(last.miss ?? 0, last.metric), last.closeness.color)
                    stat("\(on.map(\.days.count).max() ?? 0)".displayDigits, tr("Days compared"), Palette.textPrimary)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .newCard()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var headline: String {
        if !on.isEmpty { return tr("%lld of %lld numbers are close", on.filter { $0.closeness == .very || $0.closeness == .near }.count, on.count) }
        if !imported { return tr("Compare with your WHOOP") }
        return tr(all == nil ? "Comparing your nights…" : "Not enough nights yet")
    }

    private var note: String {
        if !on.isEmpty { return tr("The nearer to the middle, the closer Wateen is to WHOOP.") }
        if !imported { return tr("Bring in your WHOOP export, and Wateen shows how close each of its numbers is.") }
        return all == nil ? " " : tr("It fills in once Wateen and WHOOP have both measured %lld of the same days.", CloseRule.minDays)
    }

    /// The distance stops at the edge, so two numbers out there are told apart by their own limit.
    private func order(_ n: CloseNumber) -> Double {
        (n.distance ?? 0) + (n.miss ?? 0) / (CloseRule.limit(n.metric)?.near ?? 1) / 1000
    }

    private func stat(_ title: String, _ note: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.w(15, .bold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.7)
            Text(note).font(.w(12)).foregroundStyle(.wText2).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Three rings around WHOOP's number: very close, quite close, and the edge. Drawn once.
private struct Target: View {
    let numbers: [CloseNumber]

    var body: some View {
        Canvas { c, size in
            let mid = CGPoint(x: size.width / 2, y: size.height / 2), ink = Palette.textPrimary, glow = Palette.recoveryHigh
            func r(_ d: Double) -> CGFloat { CGFloat(d <= 1 ? 44 * d : 44 + (d - 1) * 40) }
            func disc(_ at: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)) }
            c.fill(disc(mid, 124), with: .radialGradient(Gradient(stops: [
                .init(color: glow.opacity(0.42), location: 0), .init(color: glow.opacity(0.12), location: 0.36), .init(color: glow.opacity(0), location: 1),
            ]), center: mid, startRadius: 0, endRadius: 124))
            let rings: [(Double, Double)] = [(1, 0.34), (2, 0.2), (3, 0.12)]
            for (k, alpha) in rings {
                c.stroke(disc(mid, r(k)), with: .color(ink.opacity(alpha)), style: StrokeStyle(lineWidth: 1.4, dash: k > 1 ? [2, 5] : []))
            }
            for i in 0..<60 {
                let a = Double(i) * .pi / 30, x = CGFloat(sin(a)), y = CGFloat(-cos(a)), far: CGFloat = i % 5 == 0 ? 138 : 134
                var tick = Path()
                tick.move(to: CGPoint(x: mid.x + x * 130, y: mid.y + y * 130))
                tick.addLine(to: CGPoint(x: mid.x + x * far, y: mid.y + y * far))
                c.stroke(tick, with: .color(ink.opacity(i % 5 == 0 ? 0.34 : 0.14)), lineWidth: 1.4)
            }
            c.fill(disc(mid, 3), with: .color(ink))
            for n in numbers {
                let d = n.distance ?? 3, spot = n.metric.spot, a = spot.angle * .pi / 180
                let at = CGPoint(x: mid.x + r(d) * CGFloat(sin(a)), y: mid.y - r(d) * CGFloat(cos(a)))
                c.fill(disc(at, 13), with: .color(n.metric.tint.opacity(0.2)))
                c.fill(disc(at, 5.5), with: .color(n.metric.tint))
                c.fill(disc(at, 2), with: .color(.white))
                // Near the middle the names would cover each other; the page behind lists every one.
                guard d > 1.1 else { continue }
                let name = Text(tr(n.metric.short)).font(.w(12.5, .semibold)).foregroundStyle(ink)
                if abs(at.x - mid.x) > 68 { c.draw(name, at: CGPoint(x: at.x, y: at.y + 20), anchor: .center) }
                else { c.draw(name, at: CGPoint(x: at.x + 12 * spot.side, y: at.y), anchor: spot.side > 0 ? .leading : .trailing) }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: - What affects you

/// Green to the end is better, red to the start is worse; the length is the link's strength, 1 to 5.
private struct AffectRow: View {
    let result: PatternResult

    var body: some View {
        let better = result.higherIsBetter ? result.delta > 0 : result.delta < 0
        let color = better ? Palette.recoveryHigh : Palette.alert
        let part = CGFloat(max(1, result.strength)) / 5
        let words = tr(result.outcome)
        let outcome: String = words.prefix(1).uppercased() + words.dropFirst()
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(tr(result.title)).font(.w(15, .semibold)).foregroundStyle(.wText).lineLimit(2)
                Text(verbatim: outcome).font(.w(12)).foregroundStyle(.wText2).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                Color.clear.overlay(alignment: .trailing) { if !better { Capsule().fill(color).frame(width: 50 * part) } }
                Color.clear.overlay(alignment: .leading) { if better { Capsule().fill(color).frame(width: 50 * part) } }
            }
            .frame(width: 100, height: 12)
            .background(Palette.textPrimary.opacity(0.07), in: Capsule())
            .overlay { Rectangle().fill(Palette.textSecondary).frame(width: 2, height: 20) }
            .accessibilityHidden(true)
            // The mark keeps the sign before the number in Arabic.
            Text((AppLanguage.isArabic ? "\u{200E}" : "") + (result.delta > 0 ? "+" : "−") + Fmt.amount(abs(result.delta), unit: result.unit))
                .font(.wNum(16, .bold)).monospacedDigit().foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 74, alignment: .trailing)
        }
        .frame(minHeight: 58)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Your experiment

private struct TrialCard: View {
    let experiment: Experiment
    let nights: [SleepNight]

    var body: some View {
        let e = experiment, tint = Palette.hrv
        let day = min(e.days, max(0, Fmt.calendar.dateComponents([.day], from: e.start, to: .now).day ?? 0))
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Palette.track, lineWidth: 7)
                    Circle().trim(from: 0, to: Double(day) / Double(max(1, e.days)))
                        .stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round)).rotationEffect(.degrees(-90))
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("\(day)".displayDigits).font(.wNum(23, .bold)).foregroundStyle(.wText)
                        Text("/\(e.days)".displayDigits).font(.wNum(14, .bold)).foregroundStyle(.wText2)
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
                .frame(width: 67, height: 67).padding(3.5)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: e.name).font(.w(17, .semibold)).foregroundStyle(.wText)
                    Text((day >= e.days ? tr("Finished") : tr("Day %lld of %lld", day + 1, e.days)) + " · " + tr(e.metric.title))
                        .font(.w(13)).foregroundStyle(.wText2)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 5) {
                ForEach(0..<e.days, id: \.self) { i in
                    Capsule().fill(i < day ? tint : i == day ? tint.opacity(0.4) : Palette.track).frame(height: 8)
                        .overlay { if i == day { Capsule().strokeBorder(tint, lineWidth: 1.5) } }
                }
            }
            .accessibilityHidden(true)
            if let r = e.result(nights: nights) {
                let better = r.higherIsBetter ? r.delta > 0 : r.delta < 0
                Divider().overlay(.wSeparator)
                HStack {
                    side("Before", r.meanControl, r.unit, Palette.textPrimary)
                    Image(systemName: "chevron.forward").font(.w(14, .semibold)).foregroundStyle(.wText2).accessibilityHidden(true)
                    side("So far", r.meanExposed, r.unit, better ? Palette.recoveryHigh : Palette.alert)
                }
            } else {
                Text(tr("Compares %@ during the experiment with the %lld days before. Needs 4+ nights on each side.",
                        AppLanguage.isArabic ? tr(e.metric.title) : (e.metric == .hrv ? "HRV" : e.metric.title.lowercased()), e.days))
                    .font(.w(13)).foregroundStyle(.wText2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .newCard()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func side(_ title: String, _ v: Double, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(tr(title)).homeCaps(11, color: Palette.textSecondary)
            Text(Fmt.amount(v, unit: unit)).font(.wNum(26, .bold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - How close to WHOOP

struct ClosePage: View {
    @State private var all: [CloseNumber] = []
    @State private var group = BakeoffMetric.Group.recovery
    @State private var picked: BakeoffMetric?
    @State private var reading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                tabs
                if group == .workouts {
                    ScoreboardSection(only: .workouts)
                } else {
                    let list = all.filter { $0.metric.group == group }, top = Self.top(list, picked: picked)
                    let rest = list.filter { $0.metric != top?.metric }
                    if let top { CloseCard(number: top) }
                    if !rest.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(rest) { n in
                                if n.metric != rest.first?.metric { Divider().overlay(.wSeparator) }
                                Button { picked = n.metric } label: { row(n) }
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16).newCard(0)
                    }
                }
                VStack(spacing: 0) {
                    NavigationLink { CloseRulePage() } label: { LabLine(title: "What counts as close") }
                    Divider().overlay(.wSeparator)
                    NavigationLink { ComparisonView() } label: { LabLine(title: "Day by day") }
                    Divider().overlay(.wSeparator)
                    NavigationLink { WhoopImportView() } label: { LabLine(title: "Update WHOOP's numbers") }
                    Divider().overlay(.wSeparator)
                    Button { reading = true } label: { LabLine(title: "Add a WHOOP screenshot") }
                    Divider().overlay(.wSeparator)
                    NavigationLink { MethodsPage() } label: { LabLine(title: "Methods and advanced") }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16).newCard(0)
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 40)
        }
        .labPage("How close to WHOOP")
        // Runs again on the way back from an import, so the new numbers are there.
        .onAppear { Task { all = await CloseNumbers.load().numbers } }
        .sheet(isPresented: $reading) { ScreenshotImportView() }
    }

    /// The one in the big card: yours if you picked one, else HRV, else the first with days to show.
    private static func top(_ list: [CloseNumber], picked: BakeoffMetric?) -> CloseNumber? {
        if let p = list.first(where: { $0.metric == picked }) { return p }
        let seen = list.filter { !$0.days.isEmpty }
        return seen.first { $0.metric == .hrv } ?? seen.first ?? list.first
    }

    private var tabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                ForEach(BakeoffMetric.Group.allCases, id: \.self) { g in
                    Button { group = g; picked = nil } label: {
                        VStack(spacing: 7) {
                            Text(tr(g.rawValue)).font(.w(15, .semibold)).foregroundStyle(g == group ? Palette.textPrimary : Palette.textSecondary)
                            Capsule().fill(g == group ? Palette.textPrimary : .clear).frame(height: 2.5)
                        }
                        .fixedSize()
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(g == group ? .isSelected : [])
                }
            }
        }
    }

    private func row(_ n: CloseNumber) -> some View {
        HStack(spacing: 10) {
            Text(tr(n.metric.title)).font(.w(15.5, .semibold)).foregroundStyle(.wText)
            Spacer(minLength: 4)
            CloseTag(closeness: n.closeness)
            if let miss = n.miss { Text(BoardFormat.plain(miss, n.metric)).font(.wNum(17, .bold)).monospacedDigit().foregroundStyle(.wText).lineLimit(1) }
            Image(systemName: "chevron.forward").font(.w(12, .semibold)).foregroundStyle(.wText2).accessibilityHidden(true)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct CloseTag: View {
    let closeness: Closeness
    var body: some View {
        Text(tr(closeness.title)).font(.w(12, .semibold)).foregroundStyle(closeness.color).lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(closeness.color.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Both numbers on the last day, how far apart they usually are, and the last ten days.
private struct CloseCard: View {
    let number: CloseNumber

    var body: some View {
        let m = number.metric
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(tr(m.title)).homeCaps(13)
                Spacer(minLength: 8)
                CloseTag(closeness: number.closeness)
            }
            if let last = number.days.last {
                HStack(alignment: .top) {
                    one(tr("Wateen"), BoardFormat.value(last.wateen, m), m.tint)
                    Spacer(minLength: 4)
                    one("WHOOP", BoardFormat.value(last.whoop, m), Palette.textPrimary)
                    Spacer(minLength: 4)
                    one(tr("Usually off by"), number.miss.map { BoardFormat.value($0, m) } ?? "—", Palette.textPrimary)
                }
                if number.days.count >= 2 { CloseChart(number: number).frame(height: 166) }
                HStack(spacing: 7) {
                    Circle().fill(m.tint).frame(width: 9, height: 9)
                    Text(tr("Wateen")).padding(.trailing, 8)
                    Circle().fill(Palette.textPrimary).frame(width: 9, height: 9)
                    Text(verbatim: "WHOOP")
                    Spacer(minLength: 4)
                    Text(tr(number.days.count == 1 ? "%lld day" : "%lld days", number.days.count))
                }
                .font(.w(13)).foregroundStyle(.wText2)
            } else {
                Text(tr("It fills in once Wateen and WHOOP have both measured %lld of the same days.", CloseRule.minDays))
                    .font(.w(14)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .newCard()
    }

    private func one(_ title: String, _ value: String, _ color: Color) -> some View {
        let unit = number.metric.unit
        return VStack(alignment: .leading, spacing: 2) {
            Text(title).homeCaps(11, color: Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.wNum(29, .bold)).monospacedDigit().foregroundStyle(color)
                if !unit.isEmpty && value != "—" { Text(tr(unit)).font(.w(12.5)).foregroundStyle(.wText2) }
            }
            .lineLimit(1)
            .numberAndUnit(unit.isEmpty ? nil : tr(unit))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct CloseChart: View {
    let number: CloseNumber

    var body: some View {
        let days = Array(number.days.suffix(10)), m = number.metric
        let values = days.flatMap { [$0.whoop, $0.wateen] }
        let lo = values.min() ?? 0, hi = max(values.max() ?? 1, lo + 0.1)
        let plot: CGFloat = 144
        GeometryReader { g in
            let wide = g.size.width - 34
            let x: (Int) -> CGFloat = { 5 + (wide - 10) * CGFloat($0) / CGFloat(max(1, days.count - 1)) }
            let y: (Double) -> CGFloat = { 8 + (plot - 16) * CGFloat(1 - ($0 - lo) / (hi - lo)) }
            ZStack(alignment: .topLeading) {
                Canvas { c, _ in
                    for k in 0...2 {
                        let v = lo + (hi - lo) * Double(k) / 2
                        var grid = Path()
                        grid.move(to: CGPoint(x: 0, y: y(v))); grid.addLine(to: CGPoint(x: wide, y: y(v)))
                        c.stroke(grid, with: .color(Palette.textPrimary.opacity(0.08)), lineWidth: 1)
                        c.draw(Text(BoardFormat.value(v, m)).font(.w(10)).foregroundStyle(Palette.textSecondary), at: CGPoint(x: wide + 5, y: y(v)), anchor: .leading)
                    }
                    let lines: [(Color, [Double])] = [(Palette.textPrimary.opacity(0.75), days.map(\.whoop)), (m.tint, days.map(\.wateen))]
                    for (color, v) in lines {
                        let at = v.enumerated().map { CGPoint(x: x($0.offset), y: y($0.element)) }
                        var line = Path()
                        line.addLines(at)
                        c.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                        for p in at { c.fill(Path(ellipseIn: CGRect(x: p.x - 3.6, y: p.y - 3.6, width: 7.2, height: 7.2)), with: .color(color)) }
                    }
                    if let a = days.first, let b = days.last {
                        let date: (Date) -> Text = { Text($0.wFormatted(.dateTime.day().month(.abbreviated))).font(.w(10)).foregroundStyle(Palette.textSecondary) }
                        c.draw(date(a.day), at: CGPoint(x: 0, y: plot + 13), anchor: .leading)
                        c.draw(date(b.day), at: CGPoint(x: wide, y: plot + 13), anchor: .trailing)
                    }
                }
                ScrubLayer(count: days.count, point: { CGPoint(x: x($0), y: y(days[$0].wateen)) },
                           readout: { (tr("Wateen") + " " + BoardFormat.value(days[$0].wateen, m) + " · WHOOP " + BoardFormat.value(days[$0].whoop, m), days[$0].day.scrubDay) },
                           color: { _ in m.tint }, bottom: plot, width: g.size.width)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: - The pages behind it

private extension View {
    func labPage(_ title: String) -> some View {
        whoopPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Text(tr(title)).homeCaps(15) } }
    }
}

/// The limits, in plain sight.
struct CloseRulePage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(tr("Each number is how far Wateen usually is from WHOOP: the average over every day that both measured. Bigger differences count in full."))
                    .font(.w(15)).foregroundStyle(.wBody)
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Spacer()
                        ForEach([Closeness.very, .near], id: \.self) {
                            Text(tr($0.title)).font(.w(12, .semibold)).foregroundStyle(Palette.recoveryHigh).frame(width: 92, alignment: .trailing)
                        }
                    }
                    .frame(minHeight: 48)
                    ForEach(CloseRule.limits, id: \.metric) { l in
                        Divider().overlay(.wSeparator)
                        HStack(spacing: 8) {
                            Text(tr(l.metric.title)).font(.w(15, .semibold)).foregroundStyle(.wText)
                            Spacer(minLength: 0)
                            ForEach([l.very, l.near], id: \.self) {
                                Text(BoardFormat.plain($0, l.metric)).font(.wNum(15, .bold)).monospacedDigit().foregroundStyle(.wText)
                                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 92, alignment: .trailing)
                            }
                        }
                        .frame(minHeight: 48)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 16).newCard(0)
                Text(tr("Anything further is not close. With fewer than %lld days, nothing is said yet.", CloseRule.minDays))
                    .font(.w(14)).foregroundStyle(.wText2)
                Text(tr("These limits are Wateen's own choice, not WHOOP's. Wateen also learns from your WHOOP export, so days in that export can look a little closer than new days will be."))
                    .font(.w(14)).foregroundStyle(.wText2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 40)
        }
        .labPage("What counts as close")
    }
}

private struct MethodsPage: View {
    var body: some View {
        ScrollView { ScoreboardSection().padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 40) }.labPage("Methods and advanced")
    }
}

private struct LearnPage: View {
    var body: some View {
        ScrollView { LearnSection().padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 40) }.labPage("Learn")
    }
}

private struct LabDataPage: View {
    let entries: [IntakeEntry]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s) { LabDataSection(entries: entries) }
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 40)
        }
        .labPage("Your data")
    }
}

/// Every pattern and experiment, as on the earlier Patterns tab.
private struct ImpactsPage: View {
    let entries: [IntakeEntry]
    var body: some View {
        ScrollView { PatternsSection(entries: entries).padding(16) }.labPage("Behavior insights")
    }
}
