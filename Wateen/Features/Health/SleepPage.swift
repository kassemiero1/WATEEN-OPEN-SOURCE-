import SwiftUI
import WateenCore

// MARK: - Sleep page, laid out like WHOOP's
//
// Top to bottom: TODAY bar with (i) to the sleep guide, the big sleep-score ring with
// its level bar, the four contributors with Poor / Sufficient / Optimal bars,
// Last Night's Sleep (hours with the night's heart rate, stages against your usual
// range, restorative sleep), Hours vs Needed, Sleep Consistency, Sleep Efficiency,
// Sleep Stress, then Weekly Trends. Wateen's own cards follow under "More from Wateen".
// Every number comes from Wateen's existing methods (SleepScore, SleepNeed, SleepDebt,
// StressMonitor); this file only lays them out. Explainer text is Wateen's own.

/// One sleep number everywhere: the ring on Home, the pinned strip and this page.
enum SleepNumbers {
    static var baseNeed: Double { UserDefaults.standard.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8 }

    /// Last night's need (what last night is scored against), else tonight's.
    @MainActor static func need(_ i: BandInsights) -> Double { i.lastNightNeed?.total ?? i.sleepNeedHours ?? baseNeed }

    /// Last night's sleep score (same inputs as the Sleep score card has always used).
    @MainActor static func score(_ i: BandInsights) -> SleepScore? {
        i.night.map { SleepScore(night: $0, previous: Array(i.recentNights.dropLast()), needHours: need(i), naps: i.nightNaps) }
    }

    /// Percent shown in the Sleep ring, 0-100.
    @MainActor static func percent(_ i: BandInsights) -> Int? { score(i)?.score.map { min(100, max(0, $0)) } }
}

// MARK: Levels

enum SleepLevel: Int { case poor, sufficient, optimal
    static func of(_ v: Double, optimal: Double, sufficient: Double) -> SleepLevel {
        v >= optimal ? .optimal : v >= sufficient ? .sufficient : .poor
    }
    /// Share of sleep in high stress: lower is better.
    static func stress(_ pct: Double) -> SleepLevel { pct < 1 ? .optimal : pct <= 5 ? .sufficient : .poor }

    var color: Color {
        switch self {
        case .poor: SleepColors.poor
        case .sufficient: SleepColors.sufficient
        case .optimal: SleepColors.optimal
        }
    }
}

enum SleepColors {
    static let poor = Color(light: 0xD9821E, dark: 0xF5A73B)
    static let sufficient = Color(light: 0x8C9196, dark: 0x8C9196)
    static let optimal = Color(light: 0x1E9E5A, dark: 0x6EEDA5)
    static let off = Palette.textPrimary.opacity(0.14)
    /// The darker box inside a card (legend, need breakdown).
    static let inset = Color(light: 0x000000, dark: 0x000000, lightAlpha: 0.05, darkAlpha: 0.32)
    static let needBlue = Color(hex: 0x3D8FE0)
    static let stressHigh = Color(light: 0xD9821E, dark: 0xF5A73B)
    static let stressMedium = Color(light: 0x1E9E5A, dark: 0x6EEDA5)
    static let stressLow = Color(light: 0x4F86C6, dark: 0x6FA8DC)
}

/// Three short bars, the one for the level lit (WHOOP's Poor / Sufficient / Optimal marker).
struct LevelBars: View {
    let level: SleepLevel?
    var width: CGFloat = 20
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Capsule().fill(level?.rawValue == i ? level!.color : SleepColors.off).frame(width: width, height: 3.5)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: - Data for the page (read from stored band records off the main thread)

struct HRPoint: Sendable, Hashable { let time: Date; let bpm: Double }

struct SleepWeekDay: Identifiable, Sendable {
    let day: Date
    let night: SleepNight?
    let score: Int?
    let hoursPct: Double?
    let need: Double?
    let consistency: Double?
    let debt: Double?
    var stress: (high: Double, medium: Double, low: Double)?
    var id: Date { day }
}

struct SleepDetail: Sendable {
    var hr: [HRPoint] = []
    var stress: [StressPoint] = []
    var week: [SleepWeekDay] = []
    var loaded = false

    /// Minutes in each stress level while asleep, from points inside the night.
    static func levels(_ points: [StressPoint], from: Date, to: Date) -> (high: Double, medium: Double, low: Double)? {
        // Same levels as StressDay: 2 or more high, 1 to 2 medium, under 1 low; a minute a point.
        let values = points.filter { $0.time >= from && $0.time < to }.compactMap(\.value)
        let step = StressMonitor.step / 60
        let high = Double(values.filter { $0 >= 2 }.count) * step
        let medium = Double(values.filter { $0 >= 1 && $0 < 2 }.count) * step
        let low = Double(values.filter { $0 < 1 }.count) * step
        return high + medium + low > 0 ? (high, medium, low) : nil
    }

    static func highPct(_ s: (high: Double, medium: Double, low: Double)) -> Double { s.high / max(1, s.high + s.medium + s.low) * 100 }

    static func load(night: SleepNight?, nights: [SleepNight], baseNeed: Double, todayNeed: Double,
                                 restingHR: Double?, lnRMSSD: Double?, now: Date) -> SleepDetail {
        let store = BandStore.shared
        let cal = Fmt.calendar
        var out = SleepDetail()

        func epochs(_ from: Date, _ to: Date) -> [Epoch] { Epoch.build(from: store.records(from: from, to: to)) }

        // Last night: heart rate in 2-minute steps and stress, from an hour either side.
        if let n = night, n.source == nil {
            let e = epochs(n.inBed.addingTimeInterval(-3600), n.outOfBed.addingTimeInterval(3600))
            let groups = Dictionary(grouping: e.filter { $0.bpm != nil }) {
                Date(timeIntervalSince1970: ($0.start.timeIntervalSince1970 / 120).rounded(.down) * 120)
            }
            out.hr = groups.keys.sorted().compactMap { t in
                Stats.mean(groups[t]!.compactMap(\.bpm)).map { HRPoint(time: t, bpm: $0) }
            }
            if let b = lnRMSSD {
                out.stress = StressMonitor.day(e, restingHR: restingHR ?? n.restingHR ?? 60, baselineLnRMSSD: b).points
            }
        }

        // The last 7 days, one night each (the night that ended that day).
        let all = nights.sorted { $0.outOfBed < $1.outOfBed }
        let today = cal.startOfDay(for: now)
        let lastNightStress = out.stress
        out.week = (0..<7).reversed().compactMap { back -> SleepWeekDay? in
            guard let day = cal.date(byAdding: .day, value: -back, to: today) else { return nil }
            guard let n = all.last(where: { cal.isDate($0.outOfBed, inSameDayAs: day) }) else {
                return SleepWeekDay(day: day, night: nil, score: nil, hoursPct: nil, need: nil, consistency: nil, debt: nil, stress: nil)
            }
            let before = all.filter { $0.outOfBed < n.outOfBed }
            let need = back == 0 ? todayNeed : NightNeed.of(n, nights: all, base: baseNeed, store: store, calendar: cal).total
            let s = SleepScore(night: n, previous: Array(before.suffix(8)), needHours: need, naps: NightNeed.recentNaps(before: n, nights: all, store: store))
            var row = SleepWeekDay(day: day, night: n, score: s.score, hoursPct: s.hours, need: need,
                                   consistency: s.regularity, debt: SleepDebt.hours(nights: [n], needHours: baseNeed, count: 1))
            if n.source == nil, let b = lnRMSSD {
                let pts = back == 0 && !lastNightStress.isEmpty ? lastNightStress
                    : StressMonitor.day(epochs(n.inBed, n.outOfBed), restingHR: restingHR ?? n.restingHR ?? 60, baselineLnRMSSD: b).points
                row.stress = levels(pts, from: n.inBed, to: n.outOfBed)
            }
            return row
        }
        out.loaded = true
        return out
    }
}

// MARK: - The page

struct SleepView: View {
    /// An earlier day (WHOOP: "SAT, DEC 12" from Home's past day); nil for today.
    var past: PastDay? = nil
    @ObservedObject private var insights = BandInsights.shared
    @State private var detail = SleepDetail()
    @State private var info: SleepInfo?
    @AppStorage(NewDesign.key) private var newDesign = true

    private var night: SleepNight? { past.map { $0.night } ?? insights.night }
    private var need: Double { past.map { $0.sleepNeed ?? SleepNumbers.baseNeed } ?? SleepNumbers.need(insights) }
    private var needParts: NightNeed? { past.map { $0.need } ?? insights.lastNightNeed }
    /// "Today", or the day's date for an earlier day.
    private var dayTitle: String {
        past.map { $0.label.wFormatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) } ?? tr("Today")
    }

    var body: some View {
        let night = self.night
        let score = past.map { $0.sleepScore } ?? SleepNumbers.score(insights)
        ScrollView {
            Group {
                if newDesign {
                    AnyView(NewSleep(insights: insights, past: past, night: night, score: score, need: need, parts: needParts,
                                     prior: prior, detail: detail, info: $info))
                } else { AnyView(earlier(night: night, score: score)) }
            }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Text(dayTitle).homeCaps(14).accessibilityAddTraits(.isHeader) }
        }
        .modifier(SleepGuideButton(share: past == nil))
        .sheet(item: $info) { SleepInfoSheet(info: $0) }
        .pageCoach(.sleep, past: past)
        .featureIntro(.sl)
        .onAppear { if past == nil { insights.refresh() } }
        .task(id: night?.outOfBed) { await load() }
    }

    /// The page before the new design (Settings > App settings > New design).
    private func earlier(night: SleepNight?, score: SleepScore?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink { TrendsView(metric: .sleepScore, period: .month) } label: {
                SleepRing(score: score?.score).frame(maxWidth: .infinity).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(tr("Trend view"))
            .padding(.top, 8)
            contributors(score: score, night: night).padding(.top, 30)

            VStack(alignment: .leading, spacing: 2) {
                Text("Last Night's Sleep").font(.w(26, .semibold)).foregroundStyle(.wText)
                    .accessibilityAddTraits(.isHeader)
                if past == nil {
                    Text("Today vs. prior 30 days").font(.w(15)).foregroundStyle(.wText)
                } else {
                    Text(tr("%@ vs. prior 30 days", dayTitle)).font(.w(15)).foregroundStyle(.wText)
                }
            }
            .padding(.top, 34).padding(.horizontal, 8)

            if let night {
                HoursOfSleepCard(night: night, prior: prior, hr: detail.hr, info: $info).padding(.top, 16)
                HoursNeededCard(night: night, need: need, parts: needParts, pct: score?.hours,
                                avgPct: avg(detail.week.dropLast().compactMap(\.hoursPct)), info: $info)
                    .padding(.top, 16)
                ConsistencyCard(week: detail.week, value: score?.regularity,
                                avg: avg(detail.week.dropLast().compactMap(\.consistency)), info: $info)
                    .padding(.top, 16)
                EfficiencyCard(night: night, avg: avg(prior.map { $0.efficiency * 100 }), info: $info).padding(.top, 16)
                SleepStressCard(night: night, points: detail.stress, ready: insights.baseline.lnRMSSD != nil,
                                avg: avg(detail.week.dropLast().compactMap { $0.stress.map { highPct($0) } }), info: $info)
                    .padding(.top, 16)
            } else {
                PendingNote(text: "Wear the band tonight. After the first night you'll see stages and time asleep. Patterns need about two weeks.")
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.top, 16)
            }

            if detail.week.contains(where: { $0.night != nil }) {
                WSectionTitle(title: "Weekly Trends") { EmptyView() }.padding(.top, 34).padding(.horizontal, 4)
                SleepWeeklyTrends(week: detail.week).padding(.top, 10)
            }

            if past == nil { moreFromWateen(night: night).padding(.top, 34) }
        }
    }

    /// The 30 nights before the one on show.
    private var prior: [SleepNight] {
        guard let n = night else { return insights.monthNights }
        if past != nil {
            return storedNights.filter { $0.outOfBed < n.outOfBed && $0.outOfBed > n.outOfBed.addingTimeInterval(-30 * 86400) }
        }
        return insights.monthNights.filter { !Fmt.calendar.isDate($0.outOfBed, inSameDayAs: n.outOfBed) }
    }
    @State private var storedNights: [SleepNight] = []

    private func avg(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }
    private func highPct(_ s: (high: Double, medium: Double, low: Double)) -> Double { SleepDetail.highPct(s) }

    private func load() async {
        let night = self.night
        let base = SleepNumbers.baseNeed, need = self.need
        let rhr = insights.baseline.restingHR?.mean, ln = insights.baseline.lnRMSSD?.mean
        if let past {
            // An earlier day: its night and the week that ended with it.
            let label = past.label
            let (d, stored) = await Task.detached(priority: .userInitiated) { () -> (SleepDetail, [SleepNight]) in
                let all = BandStore.shared.nights()
                let month = all.filter { $0.outOfBed <= label.addingTimeInterval(86400) && $0.outOfBed > label.addingTimeInterval(-31 * 86400) }
                return (SleepDetail.load(night: night, nights: month, baseNeed: base, todayNeed: need, restingHR: rhr, lnRMSSD: ln,
                                         now: label.addingTimeInterval(12 * 3600)), all)
            }.value
            storedNights = stored
            detail = d
            return
        }
        var nights = insights.monthNights
        if let night, !nights.contains(where: { $0.outOfBed == night.outOfBed }) { nights.append(night) }
        let d = await Task.detached(priority: .userInitiated) {
            SleepDetail.load(night: night, nights: nights, baseNeed: base, todayNeed: need, restingHR: rhr, lnRMSSD: ln, now: .now)
        }.value
        detail = d
    }

    // MARK: Contributors (WHOOP: four rows under the ring with a notch pointing at it)

    private func contributors(score: SleepScore?, night: SleepNight?) -> some View {
        let stress = night.flatMap { n in SleepDetail.levels(detail.stress, from: n.inBed, to: n.outOfBed) }.map(highPct)
        return VStack(spacing: 0) {
            contributorRow("Hours vs. needed", .hoursNeeded, symbol: "moon.zzz", value: score?.hours,
                           level: score.map { SleepLevel.of($0.hours, optimal: 85, sufficient: 70) })
            Divider().overlay(.wSeparator)
            contributorRow("Sleep consistency", .sleepConsistency, symbol: "moon.circle", value: score?.regularity,
                           level: score?.regularity.map { SleepLevel.of($0, optimal: 80, sufficient: 70) })
            Divider().overlay(.wSeparator)
            contributorRow("Sleep efficiency", .efficiency, symbol: "bed.double", value: score?.efficiency,
                           level: score.map { SleepLevel.of($0.efficiency, optimal: 85, sufficient: 70) })
            Divider().overlay(.wSeparator)
            contributorRow("High sleep stress", .sleepStress, symbol: "gauge.with.needle", value: stress, level: stress.map(SleepLevel.stress))
            HStack(spacing: 18) {
                legend(.poor, "Poor"); legend(.sufficient, "Sufficient"); legend(.optimal, "Optimal")
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 32)
            .background(SleepColors.inset, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.top, 8)
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
        .background { SpotlitCard().clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)) }
        .overlay(alignment: .top) {
            Triangle().fill(SpotlitCard.notch).frame(width: 22, height: 11).offset(y: -10).accessibilityHidden(true)
        }
    }

    /// Opens its Trend View, as in WHOOP.
    private func contributorRow(_ title: String, _ metric: TrendMetric, symbol: String, value: Double?, level: SleepLevel?) -> some View {
        NavigationLink { TrendsView(metric: metric, period: .month) } label: { HStack(spacing: 10) {
            Image(systemName: symbol).font(.w(16)).foregroundStyle(.wText2).frame(width: 24)
            Text(tr(title)).homeCaps(10.3).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 8)
            LevelBars(level: level)
            Text(value.map { Fmt.percent($0) } ?? "—").font(.wNum(22, .bold)).monospacedDigit()
                .foregroundStyle(.wText).frame(minWidth: 58, alignment: .trailing)
        }
        .frame(height: 66)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine) }
        .buttonStyle(.plain)
        .accessibilityHint(tr("Trend view"))
    }

    private func legend(_ level: SleepLevel, _ title: String) -> some View {
        HStack(spacing: 8) {
            Capsule().fill(level.color).frame(width: 12, height: 4)
            Text(tr(title)).font(.w(13)).foregroundStyle(.wText2)
        }
    }

    // MARK: Wateen's own cards

    @ViewBuilder private func moreFromWateen(night: SleepNight?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            WSectionTitle(title: "More from Wateen") { EmptyView() }.padding(.horizontal, 4)
            SleepCalibration(insights: insights)
            if let night {
                SleepQualityCard(night: night)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Stages through the night").homeCaps(11.3)
                    StagesChart(night: night)
                }
                .padding(16)
                .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                SleepBodyTiles(insights: insights, night: night)
            }
            SleepTonight(insights: insights)
        }
    }
}

struct SleepCalibration: View {
    @ObservedObject var insights: BandInsights
    var body: some View {
        CalibrationStrip(goal: 3, done: 3 - insights.calibrationNightsLeft,
                         text: "Wear the band to sleep for %lld more nights to learn your sleep need and regularity.")
    }
}

/// Where the night's numbers come from, and what to trust.
struct SleepQualityCard: View {
    let night: SleepNight
    var body: some View {
        AICard {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                ClaimChip(kind: .estimate)
                Text(night.qualityNote != nil ? night.localizedQualityNote! : tr(night.liveOnly == true
                        ? "Measured from live heart rate only (the band's history isn't available), so sleep times and stages are rougher than usual."
                        : night.source == "whoop" ? "Imported from Whoop: these are Whoop's numbers."
                        : night.source == "apple" ? "Imported from Apple Health: these are its sleep stages."
                        : "Stages are estimated from heart rate, HRV and stillness, not brain waves. Treat them as a guide, and watch the trend."))
            }
        }
    }
}

/// The night's stages with when it began and ended.
struct StagesChart: View {
    let night: SleepNight
    var height: CGFloat = 84
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Hypnogram(stages: night.stages, start: night.inBed).frame(height: height)
            HStack {
                Text(night.inBed.wTime)
                Spacer()
                Text(night.outOfBed.wTime)
            }
            .font(.w(.caption2, .medium)).monospacedDigit().foregroundStyle(.wText3)
        }
    }
}

struct SleepBodyTiles: View {
    @ObservedObject var insights: BandInsights
    let night: SleepNight

    var body: some View {
        HStack(spacing: Spacing.xs) {
            StatTile(value: insights.respiratoryRate.map { Fmt.decimal($0) }, label: "Breaths / min")
            StatTile(value: night.restingHR.map { Fmt.bpm($0) }, label: "Resting HR")
            StatTile(value: skinTempText, label: "Skin temp")
        }
    }

    /// Skin temperature against your normal, or the reading until there's a baseline.
    /// Live-only nights can't be trusted for temperature, so it's hidden there.
    private var skinTempText: String? {
        guard insights.night?.liveOnly != true, let t = insights.night?.skinTemp else { return nil }
        guard let base = insights.baseline.skinTemp else { return Fmt.decimal(t) + "°" }
        return Fmt.signed(t - base) + "°"
    }
}

/// Tonight's bedtime, tomorrow's goal, and today's nap.
struct SleepTonight: View {
    @ObservedObject var insights: BandInsights
    var spacing: CGFloat = 14

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            SleepPlanCard(now: .now)
            NavigationLink { SleepGoalView() } label: {
                HStack {
                    Label { Text(tr("Goal: %@", tr(SleepGoal.current.title))) } icon: { Image(systemName: "target").accessibilityHidden(true) }
                        .font(.w(15)).foregroundStyle(.wText)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.w(13, .semibold)).foregroundStyle(.wText2)
                }
                .padding(16).frame(minHeight: 54)
                .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            if let nap = insights.nap {
                HStack {
                    Label(tr("Nap today"), systemImage: "powersleep").font(.w(15)).foregroundStyle(.wText)
                    Spacer()
                    Text("\(nap.start.wTime) · \(Fmt.minutes(nap.minutes))".displayDigits).font(.wNum(15, .semibold)).monospacedDigit()
                }
                .padding(16)
                .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

/// WHOOP's plain outlined (i) at the top right, without iOS 26's glass capsule behind it.
private struct SleepGuideButton: ViewModifier {
    /// Today's page also has the share button (last night for Claude, see SleepShare).
    var share = false

    private var link: some View {
        NavigationLink { SleepGuideView() } label: {
            Image(systemName: "info").font(.w(15, .semibold)).foregroundStyle(.wText2)
                .frame(width: 30, height: 30)
                .overlay(Circle().stroke(Palette.textSecondary, lineWidth: 1.5))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(tr("About sleep"))
    }

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.toolbar {
                if share { ToolbarItem(placement: .topBarTrailing) { SleepShareButton(insights: .shared) }.sharedBackgroundVisibility(.hidden) }
                ToolbarItem(placement: .topBarTrailing) { link }.sharedBackgroundVisibility(.hidden)
            }
        } else {
            content.toolbar {
                if share { ToolbarItem(placement: .topBarTrailing) { SleepShareButton(insights: .shared) } }
                ToolbarItem(placement: .topBarTrailing) { link }
            }
        }
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath(); return p
    }
}

/// WHOOP's big ring: wordmark, the score with a small %, two-line caps label, level bars.
struct SleepRing: View {
    let score: Int?
    var body: some View {
        ZStack {
            WDial(progress: score.map { Double($0) / 100 }, color: Palette.sleep, size: 244, lineWidth: 16) {
                VStack(spacing: 0) {
                    WateenNameView(size: 16).foregroundStyle(.wText2)
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityHidden(true)
                    DialNumber(value: score.map(String.init), unit: "%", size: 66).padding(.top, 2)
                    Text("Sleep performance").homeCaps(12.5).multilineTextAlignment(.center)
                        .frame(maxWidth: 150).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                    LevelBars(level: score.map { SleepLevel.of(Double($0), optimal: 85, sufficient: 70) }).padding(.top, 14)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Sleep performance"))
        .accessibilityValue(score.map { Fmt.percent(Double($0)) } ?? tr("No night yet"))
    }
}

// MARK: - Shared card pieces

/// Card header: caps title with an (i) that opens the explainer sheet.
struct SleepCardHeader: View {
    let title: String
    let info: SleepInfo?
    @Binding var open: SleepInfo?
    var body: some View {
        HStack {
            Text(tr(title)).homeCaps(12)
            Spacer()
            if let info {
                Button { open = info } label: {
                    Image(systemName: "info.circle").font(.w(17)).foregroundStyle(.wText2)
                        .frame(width: 44, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("About %@", tr(title)))
            }
        }
    }
}

/// "7:00 ▼" over "7:30": tonight against the prior 30 days.
struct VersusValue: View {
    let value: String
    let average: String?
    /// true: better than usual, false: worse, nil: no arrow.
    let better: Bool?
    let higher: Bool?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: 8) {
                Text(value).font(.wNum(30, .bold)).monospacedDigit().foregroundStyle(.wText)
                if let higher, let better {
                    Image(systemName: higher ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                        .font(.w(10)).foregroundStyle(better ? SleepColors.optimal : SleepColors.poor)
                        .accessibilityHidden(true)
                } else if average != nil {
                    Circle().fill(Palette.textSecondary).frame(width: 8, height: 8).accessibilityHidden(true)
                }
            }
            if let average {
                Text(average).font(.wNum(14, .semibold)).monospacedDigit().foregroundStyle(.wText2)
                    .accessibilityLabel(tr("Usual: %@", average))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    static func make(_ v: Double, _ avg: Double?, higherIsBetter: Bool = true, step: Double = 0.5, fmt: (Double) -> String) -> VersusValue {
        let higher: Bool? = avg.flatMap { a -> Bool? in v > a + step ? true : v < a - step ? false : nil }
        return VersusValue(value: fmt(v), average: avg.map(fmt), better: higher.map { $0 == higherIsBetter }, higher: higher)
    }
}

/// Diagonal stripes for the empty part of a bar.
private struct Hatch: View {
    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            var x: CGFloat = -size.height
            while x < size.width { p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + size.height, y: 0)); x += 6 }
            ctx.stroke(p, with: .color(Palette.textPrimary.opacity(0.13)), lineWidth: 2)
        }
        .background(Palette.textPrimary.opacity(0.04))
    }
}

private struct SleepCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Hours of sleep, stages, restorative

private struct HoursOfSleepCard: View {
    let night: SleepNight
    let prior: [SleepNight]
    let hr: [HRPoint]
    @Binding var info: SleepInfo?

    var body: some View {
        let avgAsleep = prior.isEmpty ? nil : prior.map(\.asleepMinutes).reduce(0, +) / Double(prior.count)
        SleepCard {
            SleepCardHeader(title: "Hours of sleep", info: .hours, open: $info)
            VersusValue.make(night.asleepMinutes, avgAsleep, fmt: { Fmt.clock(minutes: $0) }).padding(.top, 4)
            NightHRChart(points: hr, inBed: night.inBed, outOfBed: night.outOfBed).frame(height: 160).padding(.top, 16)
            Divider().overlay(.wSeparator).padding(.top, 14)
            StageRows(night: night, prior: prior)
        }
    }
}

/// Each stage beside your usual share of it, then deep and REM together.
struct StageRows: View {
    let night: SleepNight
    let prior: [SleepNight]
    /// The stage's colour, as the key to the chart above.
    var dots = false

    private let order: [SleepStage] = [.awake, .light, .deep, .rem]

    var body: some View {
        let total = order.reduce(0) { $0 + (night.minutes[$1] ?? 0) }
        let restorative = (night.minutes[.deep] ?? 0) + (night.minutes[.rem] ?? 0)
        let avgRest = prior.isEmpty ? nil : prior.map { ($0.minutes[.deep] ?? 0) + ($0.minutes[.rem] ?? 0) }.reduce(0, +) / Double(prior.count)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2).stroke(Palette.textSecondary, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                    .frame(width: 11, height: 13).accessibilityHidden(true)
                Text("Typical range").homeCaps(11.3, color: Palette.textSecondary)
                Spacer()
                Text("Duration").homeCaps(11.3, color: Palette.textSecondary)
                Text(Fmt.clock(minutes: total)).font(.wNum(17, .bold)).monospacedDigit().foregroundStyle(.wText)
            }
            .padding(.top, 22)
            ForEach(order, id: \.self) { stage in
                StageRow(stage: stage, minutes: night.minutes[stage] ?? 0, total: total, range: range(stage), dot: dots)
                    .padding(.top, 18)
            }
            Divider().overlay(.wSeparator).padding(.top, 22)
            HStack(alignment: .center, spacing: 12) {
                LinearGradient(colors: [StageColor.deep, StageColor.rem], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(width: 12, height: 12).clipShape(RoundedRectangle(cornerRadius: 2)).accessibilityHidden(true)
                Text("Restorative sleep").homeCaps(11.3)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(Fmt.clock(minutes: restorative)).font(.wNum(20, .bold)).monospacedDigit().foregroundStyle(.wText)
                        if let avgRest, abs(restorative - avgRest) >= 1 {
                            Image(systemName: restorative > avgRest ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                                .font(.w(9)).foregroundStyle(restorative > avgRest ? SleepColors.optimal : SleepColors.poor)
                        }
                    }
                    if let avgRest { Text(Fmt.clock(minutes: avgRest)).font(.w(13, .semibold)).foregroundStyle(.wText2) }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .padding(.top, 22)
            .accessibilityElement(children: .combine)
        }
    }

    /// Your usual share of the night in this stage: mean ± 1 SD over the prior nights (3 or more).
    private func range(_ stage: SleepStage) -> ClosedRange<Double>? {
        let shares = prior.compactMap { n -> Double? in
            let t = [SleepStage.awake, .light, .deep, .rem].reduce(0) { $0 + (n.minutes[$1] ?? 0) }
            return t > 0 ? (n.minutes[stage] ?? 0) / t : nil
        }
        guard shares.count >= 3, let m = Stats.mean(shares), let sd = Stats.sd(shares) else { return nil }
        return max(0, m - sd)...min(1, m + max(sd, 0.01))
    }
}

private struct StageRow: View {
    let stage: SleepStage
    let minutes: Double
    let total: Double
    let range: ClosedRange<Double>?
    let dot: Bool

    var color: Color {
        switch stage {
        case .awake: Palette.textSecondary
        case .light: StageColor.light
        case .deep: StageColor.deep
        case .rem: StageColor.rem
        }
    }

    var name: String {
        switch stage {
        case .awake: "Awake"
        case .light: "Light"
        case .deep: "SWS (deep)"
        case .rem: "REM"
        }
    }

    var body: some View {
        let share = total > 0 ? minutes / total : 0
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if dot { Circle().fill(color).frame(width: 12, height: 12).accessibilityHidden(true) }
                else { Circle().stroke(Palette.textPrimary, lineWidth: 2).frame(width: 24, height: 24).accessibilityHidden(true) }
                Text(tr(name)).homeCaps(11.3)
                Text(Fmt.percent(share * 100)).font(.w(13, .semibold)).foregroundStyle(stage == .awake ? Palette.textSecondary : color)
                Spacer()
                Text(Fmt.clock(minutes: minutes)).font(.wNum(17, .bold)).monospacedDigit().foregroundStyle(.wText)
            }
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Hatch().clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(color)
                        .frame(width: share > 0 ? max(6, w * share) : 0)
                    if let range {
                        Rectangle().fill(Palette.textPrimary.opacity(0.1))
                            .overlay(Rectangle().stroke(Palette.textPrimary.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, dash: [3, 2])))
                            .frame(width: max(4, w * (range.upperBound - range.lowerBound)), height: 22)
                            .offset(x: w * range.lowerBound)
                    }
                }
            }
            .frame(height: 15)
            .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Heart rate across the night: line with a soft fill, dashed lines at bedtime and wake-up.
struct NightHRChart: View {
    let points: [HRPoint]
    let inBed: Date
    let outOfBed: Date

    var body: some View {
        let start = min(points.first?.time ?? inBed, inBed.addingTimeInterval(-600))
        let end = max(points.last?.time ?? outOfBed, outOfBed.addingTimeInterval(600))
        let top = max(90, ((points.map(\.bpm).max() ?? 90) / 20).rounded(.up) * 20)
        let ticks = stride(from: 30.0, through: top, by: 20).map { $0 }
        VStack(spacing: 6) {
            GeometryReader { g in
                let left: CGFloat = 30, w = g.size.width - left, h = g.size.height
                let x = { (t: Date) -> CGFloat in left + w * CGFloat(t.timeIntervalSince(start) / max(1, end.timeIntervalSince(start))) }
                let y = { (v: Double) -> CGFloat in h * CGFloat(1 - (v - 30) / (top - 30)) }
                ZStack(alignment: .topLeading) {
                    ForEach(ticks, id: \.self) { t in
                        Text("\(Int(t))".displayDigits).font(.w(11, .semibold)).foregroundStyle(.wText2)
                            .position(x: 10, y: y(t))
                    }
                    if points.count > 1 {
                        Path { p in
                            p.move(to: CGPoint(x: x(points[0].time), y: h))
                            points.forEach { p.addLine(to: CGPoint(x: x($0.time), y: y($0.bpm))) }
                            p.addLine(to: CGPoint(x: x(points.last!.time), y: h)); p.closeSubpath()
                        }
                        .fill(LinearGradient(colors: [Palette.sleep.opacity(0.28), Palette.sleep.opacity(0)], startPoint: .top, endPoint: .bottom))
                        Path { p in p.addLines(points.map { CGPoint(x: x($0.time), y: y($0.bpm)) }) }
                            .stroke(Palette.sleep, style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
                    }
                    ForEach([inBed, outOfBed], id: \.self) { t in
                        Path { p in p.move(to: CGPoint(x: x(t), y: 0)); p.addLine(to: CGPoint(x: x(t), y: h)) }
                            .stroke(Palette.textPrimary.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        Circle().fill(Palette.textPrimary).frame(width: 6, height: 6).position(x: x(t), y: h)
                    }
                    ScrubLayer(count: points.count, point: { CGPoint(x: x(points[$0].time), y: y(points[$0].bpm)) },
                               readout: { (Fmt.bpm(points[$0].bpm), points[$0].time.wTime) },
                               color: { _ in Palette.sleep }, bottom: h, width: g.size.width, ticks: false)
                }
            }
            GeometryReader { g in
                let left: CGFloat = 30, w = g.size.width - left
                let x = { (t: Date) -> CGFloat in left + w * CGFloat(t.timeIntervalSince(start) / max(1, end.timeIntervalSince(start))) }
                ZStack {
                    Text(inBed.wTime).position(x: min(max(x(inBed), 40), g.size.width - 40), y: 8)
                    Text(outOfBed.wTime).position(x: min(max(x(outOfBed), 40), g.size.width - 40), y: 8)
                }
                .font(.wNum(12, .semibold)).monospacedDigit().foregroundStyle(.wText)
            }
            .frame(height: 16)
            if points.count < 2 {
                Text("The night's heart rate shows here when the band's history for the night is stored.")
                    .font(.w(12)).foregroundStyle(.wText3)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Heart rate through the night"))
        .accessibilityValue(points.isEmpty ? "" : tr("Lowest %@, highest %@", Fmt.bpm(points.map(\.bpm).min()!), Fmt.bpm(points.map(\.bpm).max()!)))
    }
}

// MARK: - Hours vs needed

private struct HoursNeededCard: View {
    let night: SleepNight
    let need: Double
    /// The parts of this night's need (nil: the baseline alone).
    let parts: NightNeed?
    let pct: Double?
    let avgPct: Double?
    @Binding var info: SleepInfo?

    var body: some View {
        SleepCard {
            SleepCardHeader(title: "Hours vs. needed", info: .needed, open: $info)
            if let pct { VersusValue.make(pct, avgPct, fmt: { Fmt.percent($0) }).padding(.top, 4) }
            NeedParts(night: night, need: need, parts: parts)
        }
    }
}

/// What you slept over what you needed, and where the need came from.
struct NeedParts: View {
    let night: SleepNight
    let need: Double
    let parts: NightNeed?

    var body: some View {
        let hours = night.asleepMinutes / 60
        let base = parts?.base ?? SleepNumbers.baseNeed
        // The breakdown adds up to the need shown: a nap is whatever it took off
        // (naps come off in full).
        let strainPart = parts?.strain ?? 0
        let debtPart = parts?.debt ?? 0
        let nap = max(0, base + strainPart + debtPart - need)
        let scale = max(hours, need, 0.1)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 18) {
                    Text("Hours of sleep").homeCaps(11.3, color: Palette.textSecondary)
                    Text(Fmt.clock(minutes: hours * 60)).font(.wNum(17, .bold)).monospacedDigit().foregroundStyle(.wText)
                }
                GeometryReader { g in
                    LinearGradient(colors: [Palette.sleep.opacity(0.05), Palette.sleep], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * hours / scale)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .frame(height: 15)
                GeometryReader { g in
                    let full = g.size.width * need / scale
                    let added = max(0, need - base) / scale * g.size.width
                    HStack(spacing: 0) {
                        LinearGradient(colors: [Palette.textPrimary.opacity(0.03), Palette.textPrimary.opacity(0.25)], startPoint: .leading, endPoint: .trailing)
                        SleepColors.needBlue.frame(width: added)
                    }
                    .frame(width: full)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .frame(height: 15).padding(.top, 14)
                HStack {
                    Text("Sleep needed").homeCaps(11.3, color: Palette.textSecondary)
                    Spacer()
                    Text(Fmt.clock(minutes: need * 60)).font(.wNum(17, .bold)).monospacedDigit().foregroundStyle(.wText)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 8).padding(.top, 14)

            VStack(spacing: 12) {
                needRow(Palette.textPrimary.opacity(0.25), "Your baseline", Fmt.clock(minutes: base * 60))
                if strainPart >= 1.0 / 60 { needRow(SleepColors.needBlue, "Recent strain", "+" + Fmt.clock(minutes: strainPart * 60)) }
                if debtPart >= 1.0 / 60 { needRow(SleepColors.needBlue, "Sleep debt", "+" + Fmt.clock(minutes: debtPart * 60)) }
                if nap >= 1.0 / 60 { needRow(Palette.sleep, "Recent nap", "−" + Fmt.clock(minutes: nap * 60)) }
            }
            .padding(16)
            .background(SleepColors.inset, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.top, 18)
        }
    }

    private func needRow(_ color: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 14, height: 14).accessibilityHidden(true)
            Text(tr(title)).font(.w(15)).foregroundStyle(.wText)
            Spacer()
            Text(value.displayDigits).font(.wNum(15, .semibold)).monospacedDigit().foregroundStyle(.wText)
                .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Consistency

struct ConsistencyCard: View {
    let week: [SleepWeekDay]
    let value: Double?
    let avg: Double?
    @Binding var info: SleepInfo?
    /// The new page has the number in a tile of its own.
    var number = true

    /// Minutes after 9 PM, so a night reads top (evening) to bottom (morning).
    private func pos(_ d: Date) -> Double {
        let c = Fmt.calendar.dateComponents([.hour, .minute], from: d)
        let m = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
        return (m - 21 * 60 + 24 * 60).truncatingRemainder(dividingBy: 24 * 60)
    }

    var body: some View {
        let days = Array(week.suffix(5))
        let earlier = days.dropLast().compactMap(\.night)
        let usualBed = earlier.isEmpty ? nil : earlier.map { pos($0.inBed) }.reduce(0, +) / Double(earlier.count)
        let usualWake = earlier.isEmpty ? nil : earlier.map { pos($0.outOfBed) }.reduce(0, +) / Double(earlier.count)
        SleepCard {
            SleepCardHeader(title: "Sleep consistency", info: .consistency, open: $info)
            HStack(alignment: .bottom) {
                if let value { if number { VersusValue.make(value, avg, fmt: { Fmt.percent($0) }) } } else {
                    Text("Needs two earlier nights").font(.w(15)).foregroundStyle(.wText2)
                }
                Spacer()
                HStack(spacing: 8) {
                    Line().stroke(Palette.textPrimary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).frame(width: 22, height: 1)
                    Text("Usual bed/wake time").homeCaps(10.5)
                }
                .padding(.bottom, 4)
            }
            .padding(.top, 4)
            GeometryReader { g in
                let left: CGFloat = 40, w = g.size.width - left, h = g.size.height - 26
                let span = 16.0 * 60
                let y = { (m: Double) -> CGFloat in h * CGFloat(min(max(m, 0), span) / span) }
                let colW = w / CGFloat(max(days.count, 1))
                ZStack(alignment: .topLeading) {
                    ForEach(0..<5, id: \.self) { i in
                        let yy = h * CGFloat(i) / 4
                        Path { p in p.move(to: CGPoint(x: left, y: yy)); p.addLine(to: CGPoint(x: g.size.width, y: yy)) }
                            .stroke(Palette.textPrimary.opacity(0.1), lineWidth: 1)
                        Text(Fmt.format(Fmt.calendar.date(bySettingHour: (21 + i * 4) % 24, minute: 0, second: 0, of: .now) ?? .now,
                                        .dateTime.hour()))
                            .font(.w(11, .semibold)).foregroundStyle(.wText2).position(x: 18, y: yy)
                    }
                    ForEach(Array([usualBed, usualWake].compactMap { $0 }.enumerated()), id: \.offset) { _, m in
                        Path { p in p.move(to: CGPoint(x: left, y: y(m))); p.addLine(to: CGPoint(x: g.size.width, y: y(m))) }
                            .stroke(Palette.textPrimary.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                    ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                        let cx = left + colW * (CGFloat(i) + 0.5)
                        let today = i == days.count - 1
                        if let n = d.night {
                            let top = y(pos(n.inBed)), bottom = y(pos(n.outOfBed))
                            RoundedRectangle(cornerRadius: 3).fill(today ? Palette.sleep : Palette.textPrimary.opacity(0.3))
                                .frame(width: 15, height: max(4, bottom - top)).position(x: cx, y: (top + bottom) / 2)
                            if today {
                                timeChip(n.inBed.wTime).position(x: max(left + 40, cx - 6), y: top - 14)
                                timeChip(n.outOfBed.wTime).position(x: max(left + 40, cx - 6), y: bottom + 14)
                            }
                        }
                        Text(Fmt.format(d.day, .dateTime.weekday(.abbreviated)))
                            .font(.w(13)).foregroundStyle(today ? Palette.textPrimary : Palette.textSecondary)
                            .position(x: cx, y: h + 16)
                    }
                }
            }
            .frame(height: 230).padding(.top, 18)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("Bed and wake times, last 5 nights"))
        }
    }

    private func timeChip(_ s: String) -> some View {
        Text(s).font(.wNum(13, .bold)).monospacedDigit().foregroundStyle(Palette.sleep)
            .padding(.horizontal, 4).background(Palette.cardTop, in: RoundedRectangle(cornerRadius: 4))
    }
}

private struct Line: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}

// MARK: - Efficiency

private struct EfficiencyCard: View {
    let night: SleepNight
    let avg: Double?
    @Binding var info: SleepInfo?

    var body: some View {
        SleepCard {
            SleepCardHeader(title: "Sleep efficiency", info: .efficiency, open: $info)
            VersusValue.make(night.efficiency * 100, avg, fmt: { Fmt.percent($0) }).padding(.top, 4)
            WakeBars(night: night)
        }
    }
}

/// The night with each time you woke marked on it.
struct WakeBars: View {
    let night: SleepNight

    /// Where each wake bout of 2 minutes or more starts, as a share of the night.
    private var wakeMarks: [Double] {
        let s = night.stages
        guard let first = s.firstIndex(where: { $0 != .awake }) else { return [] }
        var marks: [Double] = [], i = first
        while i < s.count {
            if s[i] == .awake {
                var j = i
                while j < s.count && s[j] == .awake { j += 1 }
                if j - i >= 4 && j < s.count { marks.append(Double(i) / Double(s.count)) }
                i = j
            } else { i += 1 }
        }
        return marks
    }

    var body: some View {
        let marks = wakeMarks
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 10) {
                HStack {
                    Text("Asleep").homeCaps(11.3, color: Palette.textSecondary)
                    Spacer()
                    Text(Fmt.clock(minutes: night.asleepMinutes)).font(.wNum(17, .bold)).monospacedDigit().foregroundStyle(.wText)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.sleep)
                        ForEach(marks, id: \.self) { m in Rectangle().fill(Palette.cardTop).frame(width: 2).offset(x: g.size.width * m) }
                    }
                }
                .frame(height: 15)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Hatch().clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        ForEach(marks, id: \.self) { m in Rectangle().fill(Palette.textPrimary).frame(width: 2).offset(x: g.size.width * m) }
                    }
                }
                .frame(height: 15).padding(.top, 14)
                HStack {
                    Text("Awake").homeCaps(11.3, color: Palette.textSecondary)
                    Spacer()
                    Text(Fmt.clock(minutes: night.minutes[.awake] ?? 0)).font(.wNum(17, .bold)).monospacedDigit().foregroundStyle(.wText)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 8).padding(.top, 14)
            Divider().overlay(.wSeparator).padding(.top, 20)
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 3).fill(Palette.textSecondary).frame(width: 14, height: 14).accessibilityHidden(true)
                Text("Wake events").homeCaps(11.3)
                Spacer()
                Text("\(night.wakeups)".displayDigits).font(.wNum(20, .bold)).monospacedDigit().foregroundStyle(.wText)
            }
            .padding(.top, 20)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Sleep stress

private struct SleepStressCard: View {
    let night: SleepNight
    let points: [StressPoint]
    let ready: Bool
    let avg: Double?
    @Binding var info: SleepInfo?

    var body: some View {
        let levels = SleepDetail.levels(points, from: night.inBed, to: night.outOfBed)
        SleepCard {
            SleepCardHeader(title: "Sleep stress", info: .stress, open: $info)
            if let levels {
                VersusValue.make(SleepDetail.highPct(levels), avg, higherIsBetter: false, fmt: { Fmt.percent($0) }).padding(.top, 4)
            }
            NightStressLevels(night: night, points: points, ready: ready)
        }
    }
}

/// The night's stress, and how long each level lasted.
struct NightStressLevels: View {
    let night: SleepNight
    let points: [StressPoint]
    let ready: Bool

    var body: some View {
        let levels = SleepDetail.levels(points, from: night.inBed, to: night.outOfBed)
        let total = levels.map { $0.high + $0.medium + $0.low } ?? 0
        VStack(alignment: .leading, spacing: 0) {
            if let levels {
                StressNightChart(points: points, inBed: night.inBed, outOfBed: night.outOfBed).frame(height: 230).padding(.top, 14)
                levelRow("High", levels.high, total, SleepColors.stressHigh).padding(.top, 24)
                levelRow("Medium", levels.medium, total, SleepColors.stressMedium).padding(.top, 18)
                levelRow("Low", levels.low, total, SleepColors.stressLow).padding(.top, 18)
            } else {
                PendingNote(text: ready ? "No still readings were stored for last night yet."
                                        : "Sleep stress needs your HRV baseline, which takes a few nights with the band.")
                    .padding(.top, 8)
            }
        }
    }

    private func levelRow(_ title: String, _ minutes: Double, _ total: Double, _ color: Color) -> some View {
        let share = total > 0 ? minutes / total : 0
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(tr(title)).homeCaps(11.3)
                Text(Fmt.percent(share * 100)).font(.w(13, .semibold)).foregroundStyle(color)
                Spacer()
                Text(Fmt.clock(minutes: minutes)).font(.wNum(17, .bold)).monospacedDigit().foregroundStyle(.wText)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Hatch().clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(color).frame(width: share > 0 ? max(6, g.size.width * share) : 0)
                }
            }
            .frame(height: 15)
            .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Stress 0-3 through the night, the sleep window shaded with a moon over it.
struct StressNightChart: View {
    let points: [StressPoint]
    let inBed: Date
    let outOfBed: Date
    @State private var picked: Int?

    var body: some View {
        let start = points.first?.time ?? inBed, end = max(points.last?.time ?? outOfBed, start.addingTimeInterval(60))
        VStack(spacing: 6) {
            GeometryReader { g in
                let left: CGFloat = 34, w = g.size.width - left, h = g.size.height - 30
                let x = { (t: Date) -> CGFloat in left + w * CGFloat(t.timeIntervalSince(start) / end.timeIntervalSince(start)) }
                let y = { (v: Double) -> CGFloat in 30 + h * CGFloat(1 - v / 3) }
                ZStack(alignment: .topLeading) {
                    Rectangle().fill(Palette.textPrimary.opacity(0.05))
                        .frame(width: max(0, x(outOfBed) - x(inBed)), height: h).position(x: (x(inBed) + x(outOfBed)) / 2, y: 30 + h / 2)
                    Path { p in p.move(to: CGPoint(x: x(inBed), y: 30)); p.addLine(to: CGPoint(x: x(outOfBed), y: 30)) }
                        .stroke(Palette.sleep, lineWidth: 2.5)
                    Image(systemName: "moon.fill").font(.w(16)).foregroundStyle(.wText).position(x: (x(inBed) + x(outOfBed)) / 2, y: 10)
                    ForEach(0..<4, id: \.self) { i in
                        Path { p in p.move(to: CGPoint(x: left, y: y(Double(i)))); p.addLine(to: CGPoint(x: g.size.width, y: y(Double(i)))) }
                            .stroke(Palette.textPrimary.opacity(0.1), lineWidth: 1)
                        Text("\(i)".displayDigits).font(.w(11, .semibold)).foregroundStyle(.wText2).position(x: 12, y: y(Double(i)))
                    }
                    Path { p in
                        var drawing = false
                        for pt in points {
                            guard let v = pt.value else { drawing = false; continue }
                            let c = CGPoint(x: x(pt.time), y: y(v))
                            if drawing { p.addLine(to: c) } else { p.move(to: c); drawing = true }
                        }
                    }
                    .stroke(LinearGradient(colors: [SleepColors.stressHigh, SleepColors.stressMedium, SleepColors.stressLow],
                                           startPoint: .top, endPoint: .bottom), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                    .opacity(picked == nil ? 1 : 0.35)
                    ScrubLayer(count: points.count, point: { i in points[i].value.map { CGPoint(x: x(points[i].time), y: y($0)) } },
                               readout: { i in (points[i].value.map { Fmt.decimal($0) }, points[i].readAt().wTime) },
                               color: { i in
                                   let v = points[i].value ?? 0
                                   return v >= 2 ? SleepColors.stressHigh : v >= 1 ? SleepColors.stressMedium : SleepColors.stressLow
                               },
                               top: 30, bottom: 30 + h, width: g.size.width, ticks: false, picked: $picked)
                }
            }
            HStack {
                Text(start.wTime)
                Spacer()
                Text(end.wTime).fontWeight(.bold).foregroundStyle(.wText)
            }
            .font(.wNum(12, .semibold)).monospacedDigit().foregroundStyle(.wText2)
            .padding(.leading, 34)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Stress through the night"))
    }
}

// MARK: - Weekly trends

private struct SleepWeeklyTrends: View {
    let week: [SleepWeekDay]

    var body: some View {
        VStack(spacing: 16) { ForEach(SleepWeek.charts(week)) { c in card(c.title, c.place) { c.content } } }
    }

    @ViewBuilder private func card<C: View>(_ title: String, _ place: TrendPlace, @ViewBuilder content: () -> C) -> some View {
        let box = VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(tr(title)).homeCaps(12)
                Spacer()
                Image(systemName: "chevron.forward").font(.w(15, .medium)).foregroundStyle(.wText2)
            }
            content()
        }
        .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        NavigationLink { place.page() } label: { box }.buttonStyle(.plain)
    }
}

/// The week's charts of the Sleep page.
enum SleepWeek {
    static func charts(_ week: [SleepWeekDay]) -> [WeekChart] {
        [
            WeekChart("Sleep performance", "Sleep", .sleepScore) {
                WeekBars(days: week.map(\.day), max: 100, values: week.map { $0.score.map(Double.init) }, label: { Fmt.percent($0) })
            },
            WeekChart("Hours vs. needed (hours)", "Hours of sleep", .sleepHours) {
                VStack(alignment: .trailing, spacing: 10) {
                    HStack(spacing: 18) {
                        key(Palette.sleep, "Hours of sleep", ring: true)
                        key(SleepColors.optimal, "Sleep needed", ring: true)
                    }
                    WeekLines(days: week.map(\.day), series: [
                        (week.map { $0.night.map { $0.asleepMinutes } }, Palette.sleep),
                        (week.map { $0.need.map { $0 * 60 } }, SleepColors.optimal),
                    ], label: { Fmt.clock(minutes: $0) })
                }
            },
            WeekChart("Hours vs. needed (%)", "Hours vs. needed", .hoursNeeded) {
                WeekBars(days: week.map(\.day), max: 100, values: week.map(\.hoursPct), label: { Fmt.percent($0) })
            },
            WeekChart("Restorative sleep (hours)", "Restorative sleep", .restorative) {
                VStack(alignment: .trailing, spacing: 10) {
                    HStack(spacing: 18) { key(StageColor.deep, "Deep sleep"); key(StageColor.rem, "REM sleep") }
                    WeekStacks(days: week.map(\.day), stacks: week.map { d in
                        d.night.map { [((($0.minutes[.rem] ?? 0)), StageColor.rem), ((($0.minutes[.deep] ?? 0)), StageColor.deep)] }
                    }, label: { s in Fmt.clock(minutes: s.reduce(0) { $0 + $1.0 }) }, fill: false)
                }
            },
            WeekChart("Sleep consistency", "Consistency", .sleepConsistency) {
                WeekBars(days: week.map(\.day), max: 100, values: week.map(\.consistency), label: { Fmt.percent($0) })
            },
            WeekChart("Time in bed", "Time in bed", .timeInBed) { WeekFloat(week: week) },
            WeekChart("Sleep efficiency", "Efficiency", .efficiency) {
                WeekLines(days: week.map(\.day), series: [(week.map { $0.night.map { $0.efficiency * 100 } }, Palette.sleep)], label: { Fmt.percent($0) })
            },
            WeekChart("Sleep debt", "Sleep debt", .sleepDebt) {
                WeekBars(days: week.map(\.day), max: nil, values: week.map { $0.debt.map { $0 * 60 } }, label: { Fmt.clock(minutes: $0) })
            },
            WeekChart("Sleep stress", "Stress", .sleepStress) {
                VStack(alignment: .trailing, spacing: 10) {
                    HStack(spacing: 14) {
                        key(SleepColors.stressHigh, "High"); key(SleepColors.stressMedium, "Medium"); key(SleepColors.stressLow, "Low")
                    }
                    WeekStacks(days: week.map(\.day), stacks: week.map { d in
                        d.stress.map { [($0.low, SleepColors.stressLow), ($0.medium, SleepColors.stressMedium), ($0.high, SleepColors.stressHigh)] }
                    }, label: { s in Fmt.clock(minutes: s.last?.0 ?? 0) }, fill: true, labelColor: SleepColors.stressHigh)
                }
            },
        ]
    }

    private static func key(_ color: Color, _ title: String, ring: Bool = false) -> some View {
        HStack(spacing: 8) {
            if ring { Circle().stroke(color, lineWidth: 2.5).frame(width: 11, height: 11) }
            else { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 12, height: 12) }
            Text(tr(title)).homeCaps(10.5)
        }
    }
}

/// Grid, day labels and today's highlighted column; `plot` draws inside.
struct WeekFrame<Plot: View>: View {
    let days: [Date]
    var height: CGFloat = 200
    /// What day i reads while you press and slide; nil for a day without a value.
    var readout: ((Int) -> String?)? = nil
    @ViewBuilder let plot: (CGSize) -> Plot

    var body: some View {
        GeometryReader { g in
            let colW = g.size.width / 7
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6).fill(Palette.textPrimary.opacity(0.09))
                    .frame(width: 30, height: g.size.height).position(x: colW * 6.5, y: g.size.height / 2)
                ForEach(0..<5, id: \.self) { i in
                    let y = height * CGFloat(i) / 4
                    Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y)) }
                        .stroke(Palette.textPrimary.opacity(0.1), lineWidth: 1)
                }
                plot(CGSize(width: g.size.width, height: height))
                ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                    VStack(spacing: 4) {
                        Text(Fmt.format(d, .dateTime.weekday(.abbreviated))).font(.w(13))
                        Text(Fmt.format(d, .dateTime.day())).font(.w(12, .semibold))
                    }
                    .foregroundStyle(i == 6 ? Palette.textPrimary : Palette.textSecondary)
                    .position(x: colW * (CGFloat(i) + 0.5), y: height + 26)
                }
                if let readout {
                    ScrubLayer(count: days.count, point: { i in readout(i) == nil ? nil : CGPoint(x: colW * (CGFloat(i) + 0.5), y: 0) },
                               readout: { i in (readout(i), Fmt.format(days[i], .dateTime.weekday(.abbreviated).day().month(.abbreviated))) },
                               bottom: height, width: g.size.width, dot: false)
                }
            }
        }
        .frame(height: height + 50)
        .environment(\.layoutDirection, .leftToRight)
    }
}

struct WeekBars: View {
    let days: [Date]
    let max: Double?
    let values: [Double?]
    let label: (Double) -> String
    /// Bar and label colour for day i with value v.
    var tint: (Int, Double) -> Color = { _, _ in Palette.sleep }

    var body: some View {
        let top = max ?? Swift.max(60, (values.compactMap { $0 }.max() ?? 60) * 1.25)
        WeekFrame(days: days, readout: { i in values[i].map(label) }) { size in
            let colW = size.width / 7
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                if let v {
                    let h = size.height * CGFloat(Swift.min(v, top) / top)
                    let cx = colW * (CGFloat(i) + 0.5)
                    RoundedRectangle(cornerRadius: 2).fill(tint(i, v)).frame(width: 15, height: Swift.max(1, h))
                        .position(x: cx, y: size.height - h / 2)
                    Text(label(v)).font(.wNum(13, .semibold)).monospacedDigit().foregroundStyle(tint(i, v))
                        .fixedSize().position(x: cx, y: size.height - h - 12)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(values.enumerated().compactMap { i, v in v.map { Fmt.format(days[i], .dateTime.weekday(.wide)) + " " + label($0) } }.joined(separator: ", "))
    }
}

struct WeekLines: View {
    let days: [Date]
    let series: [([Double?], Color)]
    let label: (Double) -> String
    /// WHOOP's Recovery-page lines: labels over the points and a soft fill under the first line.
    var above = false

    var body: some View {
        let all = series.flatMap { $0.0.compactMap { $0 } }
        let lo = (all.min() ?? 0) * 0.85, hi = (all.max() ?? 1) * 1.08
        WeekFrame(days: days, readout: { i in
            let vs = series.compactMap { $0.0.indices.contains(i) ? $0.0[i].map(label) : nil }
            return vs.isEmpty ? nil : vs.joined(separator: " · ")
        }) { size in
            let colW = size.width / 7
            let y = { (v: Double) -> CGFloat in size.height * CGFloat(1 - (v - lo) / Swift.max(1, hi - lo)) }
            ForEach(Array(series.enumerated()), id: \.offset) { s, line in
                let pts = line.0.enumerated().compactMap { i, v in v.map { (CGPoint(x: colW * (CGFloat(i) + 0.5), y: y($0)), $0) } }
                if above, s == 0, let first = pts.first, let last = pts.last {
                    Path { p in
                        // Not addLines: it starts a new shape, which left out the first corner.
                        p.move(to: CGPoint(x: first.0.x, y: size.height)); for q in pts { p.addLine(to: q.0) }
                        p.addLine(to: CGPoint(x: last.0.x, y: size.height)); p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [line.1.opacity(0.16), line.1.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                }
                Path { p in p.addLines(pts.map(\.0)) }.stroke(line.1.opacity(0.7), lineWidth: 2)
                ForEach(Array(pts.enumerated()), id: \.offset) { _, pt in
                    Circle().fill(Palette.cardBottom).overlay(Circle().stroke(line.1, lineWidth: 2.5)).frame(width: 11, height: 11).position(pt.0)
                    Text(label(pt.1)).font(.wNum(13, .semibold)).monospacedDigit().foregroundStyle(line.1)
                        .fixedSize().position(x: pt.0.x, y: pt.0.y + (s == 0 && !above ? 18 : -18))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(series.first.map { line in line.0.enumerated().compactMap { i, v in v.map { Fmt.format(days[i], .dateTime.weekday(.wide)) + " " + label($0) } }.joined(separator: ", ") } ?? "")
    }
}

/// Stacked bars; `fill` stretches every bar to full height (shares), else heights are amounts.
struct WeekStacks: View {
    let days: [Date]
    let stacks: [[(Double, Color)]?]
    let label: ([(Double, Color)]) -> String
    let fill: Bool
    var labelColor: Color = Palette.textPrimary

    var body: some View {
        let top = Swift.max(60, (stacks.compactMap { $0?.reduce(0) { $0 + $1.0 } }.max() ?? 60) * 1.2)
        WeekFrame(days: days, readout: { i in stacks[i].map(label) }) { size in
            let colW = size.width / 7
            ForEach(Array(stacks.enumerated()), id: \.offset) { i, stack in
                if let stack {
                    let sum = stack.reduce(0) { $0 + $1.0 }
                    // Room above a full bar for its number, clear of the legend.
                    let total = fill ? size.height * 0.9 : size.height * CGFloat(sum / top)
                    let cx = colW * (CGFloat(i) + 0.5)
                    VStack(spacing: 1.5) {
                        ForEach(Array(stack.reversed().enumerated()), id: \.offset) { _, seg in
                            Rectangle().fill(seg.1).frame(width: 15, height: Swift.max(0, total * CGFloat(seg.0 / Swift.max(sum, 1)) - 1.5))
                        }
                    }
                    .position(x: cx, y: size.height - total / 2)
                    Text(label(stack)).font(.wNum(13, .bold)).monospacedDigit().foregroundStyle(labelColor)
                        .fixedSize().position(x: cx, y: size.height - total - 12)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stacks.enumerated().compactMap { i, s in s.map { Fmt.format(days[i], .dateTime.weekday(.wide)) + " " + label($0) } }.joined(separator: ", "))
    }
}

/// Bed-to-wake bars on a clock axis, bedtime over the bar and wake-up under it.
private struct WeekFloat: View {
    let week: [SleepWeekDay]

    private func minutes(_ d: Date) -> Double {
        let c = Fmt.calendar.dateComponents([.hour, .minute], from: d)
        let m = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
        return (m - 18 * 60 + 24 * 60).truncatingRemainder(dividingBy: 24 * 60)   // minutes after 6 PM
    }

    var body: some View {
        let nights = week.compactMap(\.night)
        let lo = (nights.map { minutes($0.inBed) }.min() ?? 240) - 60
        let hi = (nights.map { minutes($0.outOfBed) }.max() ?? 780) + 60
        WeekFrame(days: week.map(\.day), readout: { i in week[i].night.map { Fmt.shortTime($0.inBed) + " – " + Fmt.shortTime($0.outOfBed) } }) { size in
            let colW = size.width / 7
            let y = { (m: Double) -> CGFloat in size.height * CGFloat((m - lo) / Swift.max(1, hi - lo)) }
            ForEach(Array(week.enumerated()), id: \.offset) { i, d in
                if let n = d.night {
                    let top = y(minutes(n.inBed)), bottom = y(minutes(n.outOfBed))
                    let cx = colW * (CGFloat(i) + 0.5)
                    RoundedRectangle(cornerRadius: 2).fill(Palette.sleep).frame(width: 15, height: Swift.max(2, bottom - top))
                        .position(x: cx, y: (top + bottom) / 2)
                    Text(Fmt.shortTime(n.inBed)).font(.w(12.5, .semibold)).foregroundStyle(Palette.sleep).fixedSize()
                        .position(x: cx, y: top - 12)
                    Text(Fmt.shortTime(n.outOfBed)).font(.w(12.5, .semibold)).foregroundStyle(Palette.sleep).fixedSize()
                        .position(x: cx, y: bottom + 12)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(week.compactMap { d in d.night.map { Fmt.format(d.day, .dateTime.weekday(.wide)) + " " + $0.inBed.wTime + " – " + $0.outOfBed.wTime } }.joined(separator: ", "))
    }
}

// MARK: - Explainers (Wateen's own words)

enum SleepInfo: String, Identifiable {
    case hours, needed, consistency, efficiency, stress
    var id: String { rawValue }

    var title: String {
        switch self {
        case .hours: "What is Hours of Sleep?"
        case .needed: "What is Hours vs. Needed?"
        case .consistency: "What is Sleep Consistency?"
        case .efficiency: "What is Sleep Efficiency?"
        case .stress: "What is Sleep Stress?"
        }
    }

    var paragraphs: [String] {
        switch self {
        case .hours: [
            "The time you were actually asleep between going to bed and getting up. Wateen splits the night into four stages from your heart rate, HRV and stillness: awake, light, deep (slow-wave) and REM.",
            "The dashed box on each stage is your usual share from the last 30 nights, so you can see at a glance which stage was short or long.",
        ]
        case .needed: [
            "How much of tonight's sleep need you actually slept, as a percentage.",
            "85% or more is optimal, 70 to 85% is enough to get by, and under 70% leaves your body less time to recover.",
            "Your need starts from your own baseline and goes up after a hard day or a short night before. A nap that day brings it down.",
        ]
        case .consistency: [
            "How alike your days are: minute by minute, whether you were asleep or awake at the same times as on the four days before, from 0 to 100%. Naps count, and recent days count more.",
            "80% or more is optimal, 70 to 80% is enough to get by, and under 70% means your body clock keeps shifting, which tends to leave you more tired.",
            "Going to bed and waking at about the same times, weekends included, is one of the simplest ways to sleep better.",
        ]
        case .efficiency: [
            "The share of your time in bed that you spent asleep.",
            "85% or more is optimal. If yours is lower, a darker, quieter and cooler room, and less screen time in bed, usually help.",
        ]
        case .stress: [
            "How much of the night your body spent in high stress (2 to 3 on Wateen's 0-3 scale).",
            "Wateen reads it every 5 minutes while you're still, from how far your heart rate sits above your resting rate and your HRV below your sleeping baseline. Under 1% of the night is optimal; over 5% often goes with lighter, broken sleep.",
        ]
        }
    }
}

private struct SleepInfoSheet: View {
    let info: SleepInfo
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(tr(info.title)).font(.w(24, .semibold)).foregroundStyle(.wText)
                ForEach(info.paragraphs, id: \.self) { p in
                    Text(tr(p)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 20).padding(.top, 36).padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(WCardFill())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// The (i) page at the top of Sleep: what the score is, the ranges, stages, need and the plan.
struct SleepGuideView: View {
    @State private var method = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                heading("What is your sleep score?")
                para("One number for how well last night set you up, built from how long you slept against your need, how regular your timing was, and how much of your time in bed you were asleep. High sleep stress is shown beside it.")
                sub("Hours vs. needed", "The share of tonight's sleep need you actually slept.")
                sub("Sleep consistency", "How alike your sleep times are over the last few days, naps included.")
                sub("Sleep efficiency", "The share of your time in bed spent asleep.")
                sub("High sleep stress", "How much of the night your body sat in high stress.")

                heading("How do I sleep better?").padding(.top, 14)
                para("Look at which part of the score is lowest and start there. Each one has its own ranges:")
                ranges("Hours vs. needed", "85%+", "70–85%", "under 70%")
                ranges("Sleep consistency", "80%+", "70–80%", "under 70%")
                ranges("Sleep efficiency", "85%+", "70–85%", "under 70%")
                ranges("High sleep stress", "under 1%", "1–5%", "over 5%")

                heading("What are the sleep stages?").padding(.top, 14)
                para("Wateen estimates four stages from your heart rate, HRV and stillness. They are a guide, not a sleep lab.")
                stage("Awake", "Short wake-ups during the night. A few are normal.", Palette.textSecondary)
                stage("Light", "The bridge between waking and the deeper stages, and most of the night.", StageColor.light)
                stage("Deep (slow-wave)", "When the body does most of its physical repair.", StageColor.deep)
                stage("REM", "When the brain sorts memories and learning; most of it comes late in the night.", StageColor.rem)

                heading("What is sleep need?").padding(.top, 14)
                para("Your own baseline, plus a little more after a hard day and part of any sleep you're short from the last three nights, minus a nap you took today.")

                heading("How does tonight's plan work?").padding(.top, 14)
                para("Wateen counts back from your usual wake-up time and your need to suggest a bedtime, and can wake you with the band's alarm. You'll find it further down the Sleep page.")

                Button { method = true } label: {
                    Text("How Wateen works it out").homeCaps(12).frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.textPrimary.opacity(0.35), lineWidth: 1.5))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 20)
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Sleep").homeCaps(14).accessibilityAddTraits(.isHeader) } }
        .sheet(isPresented: $method) {
            MetricInfoSheet(id: .sleepScore, personal: nil).presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
    }

    private func heading(_ s: String) -> some View {
        Text(tr(s)).font(.w(26, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
    }
    private func para(_ s: String) -> some View {
        Text(tr(s)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
    }
    private func sub(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr(title)).font(.w(17, .medium)).foregroundStyle(.wText)
            para(text)
        }
    }
    private func ranges(_ title: String, _ optimal: String, _ sufficient: String, _ poor: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr(title)).font(.w(17, .medium)).foregroundStyle(.wText)
            Text(tr("Optimal: %@", tr(optimal).displayDigits)).foregroundStyle(SleepColors.optimal)
            Text(tr("Sufficient: %@", tr(sufficient).displayDigits)).foregroundStyle(.wText2)
            Text(tr("Poor: %@", tr(poor).displayDigits)).foregroundStyle(SleepColors.poor)
        }
        .font(.w(16))
    }
    private func stage(_ title: String, _ text: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr(title)).font(.w(17, .medium)).foregroundStyle(color)
            para(text)
        }
    }
}
