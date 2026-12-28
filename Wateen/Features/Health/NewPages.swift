import SwiftUI
import WateenCore

// MARK: - What the new design's pages share, and its Recovery and Sleep pages
//
// Settings > App settings > New design. The same numbers as the earlier pages, from the
// same readings; only the layout differs. Drawn by hand like the new Home, no Swift Charts.

/// What the ring means: a title and a line.
struct PageSentence: Equatable {
    let title: String
    let detail: String?

    /// `today`: an earlier day has a score but no parts of its own.
    static func recovery(_ score: Int?, _ parts: RecoveryScore?, ready: Bool, today: Bool) -> PageSentence {
        guard let r = score else {
            return ready ? .init(title: tr("No night yet"), detail: today ? tr("Sleep with the band on to see your Recovery.") : nil)
                : .init(title: tr("Getting to know you"), detail: tr("Your scores appear after a few nights with the band."))
        }
        let title = tr(r >= 67 ? "You're recovered." : r >= 34 ? "You're partly recovered." : "Your body needs rest.")
        guard today, let parts else { return .init(title: title, detail: nil) }
        // The part that added most and the one that took most away, of a point or more.
        var lines: [String] = []
        if let up = parts.drivers.filter({ $0.points >= 1 }).max(by: { $0.points < $1.points }) {
            switch up.kind {
            case .hrv: lines.append(tr("Your HRV helped most."))
            case .restingHR: lines.append(tr("Your resting heart rate helped most."))
            case .sleep: lines.append(tr("Your sleep helped most."))
            }
        }
        if let down = parts.drivers.filter({ $0.points <= -1 }).min(by: { $0.points < $1.points }) {
            switch down.kind {
            case .hrv: lines.append(tr("Your HRV held it back most."))
            case .restingHR: lines.append(tr("Your resting heart rate held it back most."))
            case .sleep: lines.append(tr("Short sleep held it back most."))
            }
        }
        return .init(title: title, detail: lines.isEmpty ? nil : lines.joined(separator: " "))
    }

    static func sleep(_ night: SleepNight?, score: Int?, need: Double, today: Bool) -> PageSentence {
        guard let n = night else {
            return .init(title: tr("No night yet"), detail: today ? tr("Sleep with the band on to see your night.") : nil)
        }
        let title: String
        switch score.map({ SleepLevel.of(Double($0), optimal: 85, sufficient: 70) }) {
        case .optimal: title = tr("You slept well.")
        case .sufficient: title = tr("A decent night.")
        case .poor: title = tr("Not your best night.")
        case nil: title = tr("This night isn't scored.")
        }
        return .init(title: title, detail: tr("You slept %@ and needed %@.", Fmt.duration(minutes: n.asleepMinutes), Fmt.duration(hours: need)))
    }

    /// What the day's Strain means, and the target.
    static func strain(_ strain: Double?, target: ClosedRange<Double>?, today: Bool) -> PageSentence {
        guard let s = strain else { return .init(title: tr("No band data yet"), detail: today ? tr("Wear the band to see today's Strain.") : nil) }
        let title: String
        if today {
            title = tr(s >= 18 ? "An all-out day so far." : s >= 14 ? "A strenuous day so far." : s >= 10 ? "A moderate day so far." : "A light day so far.")
        } else {
            title = tr(s >= 18 ? "An all-out day." : s >= 14 ? "A strenuous day." : s >= 10 ? "A moderate day." : "A light day.")
        }
        guard let t = target else { return .init(title: title, detail: nil) }
        let key = !today ? "The target that day was %@ to %@." : s < t.lowerBound ? "Aim for a Strain of %@ to %@ today."
            : s <= t.upperBound ? "You reached today's Strain target, %@ to %@." : "You passed today's Strain target, %@ to %@."
        return .init(title: title, detail: tr(key, Fmt.decimal(t.lowerBound), Fmt.decimal(t.upperBound)))
    }

    /// `out`: the readings outside their range on the side that matters.
    static func vitals(out: [String], any: Bool, learning: Bool) -> PageSentence {
        if !any { return .init(title: tr("No night yet"), detail: tr("Sleep with the band on to see your readings.")) }
        if !out.isEmpty { return .init(title: tr("Outside your usual range"), detail: out.joined(separator: AppLanguage.isArabic ? "، " : ", ")) }
        if learning { return .init(title: tr("Getting to know you"), detail: tr("Wateen is learning what's usual for you.")) }
        return .init(title: tr("Nothing stands out"), detail: tr("Last night's readings, each against your own nights."))
    }

    static func stress(_ v: Double, detail: String?, today: Bool) -> PageSentence {
        let title: String
        switch StressMonitor.level(v) {
        case .low: title = tr(today ? "Your body is calm." : "A calm day.")
        case .medium: title = tr(today ? "Your body is alert." : "An alert day.")
        case .high: title = tr(today ? "Your body is under stress." : "A stressful day.")
        }
        return .init(title: title, detail: detail)
    }
}

struct PageSays: View {
    let sentence: PageSentence
    var body: some View {
        VStack(spacing: 6) {
            Text(verbatim: sentence.title).font(.w(22, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
            if let d = sentence.detail { Text(verbatim: d).font(.w(15.5)).foregroundStyle(.wBody) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.top, 22)
    }
}

struct PageHead: View {
    let title: String
    var body: some View {
        WSectionTitle(title: title) { EmptyView() }.padding(.top, 26).padding(.bottom, 6).padding(.horizontal, 4)
    }
}

extension View {
    /// The soft light behind a page's ring, in its colour. It scrolls away with it.
    @ViewBuilder func ringGlow(_ color: Color?) -> some View {
        background(alignment: .top) {
            // Behind the ring's middle; wider than the page so its edge never shows.
            if let color { HomeGlow(color: color).padding(.horizontal, -60).offset(y: 130 - 255) }
        }
    }
}

/// Last night's value, its level and your usual under it, and the last seven days as a small line. Opens the month's trend.
struct PageTile: View {
    let title: String
    let place: TrendPlace
    let tint: Color
    let value: Double?
    let usual: Double?
    let week: [Double?]
    var unit: String? = nil
    var higherIsBetter = true
    var step = 0.5
    var level: SleepLevel? = nil
    let format: (Double) -> String

    private var points: [DashWeek.Point] {
        week.enumerated().compactMap { i, v in v.map { DashWeek.Point(back: week.count - 1 - i, value: $0) } }
    }
    private var higher: Bool? {
        // No arrow between two numbers that read the same.
        guard let value, let usual, format(value) != format(usual) else { return nil }
        return value > usual + step ? true : value < usual - step ? false : nil
    }
    private func word(_ l: SleepLevel) -> String { l == .poor ? "Poor" : l == .sufficient ? "Sufficient" : "Optimal" }

    var body: some View {
        NavigationLink { place.page(month: true) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(tr(title)).font(.w(14, .semibold)).foregroundStyle(.wText2).lineLimit(1).minimumScaleFactor(0.7)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text((value.map(format) ?? "—").displayDigits).font(.wNum(31, .bold)).monospacedDigit()
                        .foregroundStyle(value == nil ? Palette.textTertiary : Palette.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if let unit, value != nil { Text(tr(unit)).font(.w(13)).foregroundStyle(.wText2) }
                    if let higher {
                        Image(systemName: higher ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill").font(.w(9))
                            .foregroundStyle(higher == higherIsBetter ? SleepColors.optimal : SleepColors.poor)
                            .padding(.leading, 3).accessibilityHidden(true)
                    }
                }
                .numberAndUnit(unit.map { tr($0) })
                .padding(.top, 3)
                if let level {
                    HStack(spacing: 6) {
                        Circle().fill(level.color).frame(width: 8, height: 8).accessibilityHidden(true)
                        Text(tr(word(level))).font(.w(13, .semibold)).lineLimit(1)
                            .foregroundStyle(level == .sufficient ? Palette.textSecondary : level.color)
                    }
                    .padding(.top, 2)
                }
                if let usual { Text(tr("Usually %@", format(usual).displayDigits)).font(.w(12.5)).foregroundStyle(.wText2).lineLimit(1).padding(.top, 1) }
                Spacer(minLength: 0)
                if points.count >= 2 { DashSpark(points: points, color: tint).frame(height: 30).padding(.top, 10) }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .newCard(15)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .accessibilityHint(tr("Trend view"))
    }
}

/// Two tiles of the same height side by side.
struct TilePair<A: View, B: View>: View {
    @ViewBuilder let a: A
    @ViewBuilder let b: B
    var body: some View { HStack(alignment: .top, spacing: 12) { a; b }.fixedSize(horizontal: false, vertical: true) }
}

/// One choice in a row of them.
struct PickChip: View {
    let title: String
    let on: Bool
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            Text(tr(title)).font(.w(13.5, .semibold)).lineLimit(1)
                .foregroundStyle(on ? Palette.onInk : Palette.textPrimary)
                .padding(.horizontal, 14).frame(minHeight: 34)
                .background(on ? Palette.ink : Palette.textPrimary.opacity(0.08), in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// What a tile or a weekly chart opens: one number's trend, or time in the heart rate zones and strength.
enum TrendPlace: Hashable {
    case trend(TrendMetric), zones(ZoneTrendView.Kind)

    var title: String {
        switch self {
        case .trend(let m): m.title
        case .zones(let k): k.title
        }
    }

    @ViewBuilder func page(month: Bool = false) -> some View {
        switch self {
        case .trend(let m): TrendsView(metric: m, period: month ? .month : .week)
        case .zones(let k): ZoneTrendView(kind: k, period: month ? .month : .week)
        }
    }
}

/// The week one number at a time, instead of a card for each.
struct WeekCard: View {
    let charts: [WeekChart]
    @State private var picked: TrendPlace?

    var body: some View {
        if let chart = charts.first(where: { $0.place == picked }) ?? charts.first {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(charts) { c in
                            PickChip(title: c.short, on: c.place == chart.place) { picked = c.place }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                NavigationLink { chart.place.page() } label: {
                    HStack(spacing: 6) {
                        Text(tr(chart.title)).homeCaps(12)
                        Spacer(minLength: 8)
                        Text(tr("Trend view")).font(.w(13)).foregroundStyle(.wText2).lineLimit(1)
                        Image(systemName: "chevron.forward").font(.w(12, .medium)).foregroundStyle(.wText2).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44).padding(.horizontal, 16).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
                chart.content.padding(.horizontal, 16).padding(.top, 8).id(chart.place)
            }
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

// MARK: - Recovery

struct NewRecovery: View {
    @ObservedObject var insights: BandInsights
    let past: PastDay?
    let week: RecoveryWeek
    let behaviors: [String]

    private var night: SleepNight? { past.map { $0.night } ?? insights.night }
    private var score: Int? { past.map { $0.recoveryValue } ?? insights.recovery?.score }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink { TrendsView(metric: .recovery, period: .month) } label: {
                RecoveryRing(score: score).frame(maxWidth: .infinity).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(tr("Trend view"))
            .padding(.top, 8)
            PageSays(sentence: .recovery(score, insights.recovery, ready: past != nil || insights.calibrationNightsLeft == 0, today: past == nil))
            VStack(spacing: 12) {
                tiles
                if past == nil {
                    RecoveryCalibration(insights: insights)
                    MovedCard(insights: insights, corner: 18)
                }
                if !behaviors.isEmpty { BehaviorInsightsCard(chips: behaviors) }
            }
            .padding(.top, 24)
            if week.recovery.contains(where: { $0 != nil }) || week.hrv.contains(where: { $0 != nil }) {
                PageHead(title: "Weekly Trends")
                WeekCard(charts: week.charts)
            }
            if past == nil {
                PageHead(title: "Your usual")
                VStack(spacing: 12) { UsualTiles(insights: insights); StrainRecoveryGuideLink() }
            }
        }
        .ringGlow(score.map { Palette.recovery(score: $0) })
    }

    @ViewBuilder private var tiles: some View {
        TilePair {
            PageTile(title: "HRV", place: .trend(.hrv), tint: Palette.hrv, value: night?.rmssd, usual: week.avgHRV, week: week.hrv, unit: "ms") { Fmt.decimal($0, 0) }
        } b: {
            PageTile(title: "Resting HR", place: .trend(.restingHR), tint: Palette.heartRate, value: night?.restingHR, usual: week.avgRHR, week: week.rhr,
                     unit: "bpm", higherIsBetter: false) { Fmt.decimal($0, 0) }
        }
        TilePair {
            PageTile(title: "Respiratory rate", place: .trend(.respiratoryRate), tint: Palette.water,
                     value: past.map { $0.respiratoryRate } ?? insights.respiratoryRate, usual: week.avgResp, week: week.resp,
                     higherIsBetter: false, step: 0.05) { Fmt.decimal($0, 1) }
        } b: {
            PageTile(title: "Sleep performance", place: .trend(.sleepScore), tint: Palette.sleep,
                     value: (past.map { $0.sleepPercent } ?? SleepNumbers.percent(insights)).map(Double.init), usual: week.avgSleep, week: week.sleep) { Fmt.percent($0) }
        }
    }
}

// MARK: - Sleep

struct NewSleep: View {
    @ObservedObject var insights: BandInsights
    let past: PastDay?
    let night: SleepNight?
    let score: SleepScore?
    let need: Double
    let parts: NightNeed?
    /// The 30 nights before this one.
    let prior: [SleepNight]
    let detail: SleepDetail
    @Binding var info: SleepInfo?

    private var before: [SleepWeekDay] { Array(detail.week.dropLast()) }
    private func mean(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink { TrendsView(metric: .sleepScore, period: .month) } label: {
                SleepRing(score: score?.score).frame(maxWidth: .infinity).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(tr("Trend view"))
            .padding(.top, 8)
            PageSays(sentence: .sleep(night, score: score?.score, need: need, today: past == nil))
            VStack(spacing: 12) {
                tiles
                if past == nil { SleepCalibration(insights: insights) }
            }
            .padding(.top, 24)

            PageHead(title: "Last Night's Sleep")
            if let night {
                VStack(spacing: 12) {
                    NightCard(night: night, prior: prior, detail: detail, ready: insights.baseline.lnRMSSD != nil, info: $info)
                    VStack(alignment: .leading, spacing: 0) {
                        SleepCardHeader(title: "Hours vs. needed", info: .needed, open: $info)
                        NeedParts(night: night, need: need, parts: parts)
                    }
                    .newCard()
                    ConsistencyCard(week: detail.week, value: score?.regularity, avg: nil, info: $info, number: false)
                    VStack(alignment: .leading, spacing: 0) {
                        SleepCardHeader(title: "Sleep efficiency", info: .efficiency, open: $info)
                        WakeBars(night: night)
                    }
                    .newCard()
                    if past == nil {
                        SleepBodyTiles(insights: insights, night: night)
                        SleepQualityCard(night: night)
                    }
                }
            } else {
                PendingNote(text: "Wear the band tonight. After the first night you'll see stages and time asleep. Patterns need about two weeks.").newCard()
            }

            if detail.week.contains(where: { $0.night != nil }) {
                PageHead(title: "Weekly Trends")
                WeekCard(charts: SleepWeek.charts(detail.week))
            }
            if past == nil {
                PageHead(title: "Tonight")
                SleepTonight(insights: insights, spacing: 12)
            }
        }
        .ringGlow(score?.score == nil ? nil : Palette.sleep)
    }

    @ViewBuilder private var tiles: some View {
        let stress = night.flatMap { SleepDetail.levels(detail.stress, from: $0.inBed, to: $0.outOfBed) }.map(SleepDetail.highPct)
        TilePair {
            tile("Hours vs. needed", .hoursNeeded, score?.hours, mean(before.compactMap(\.hoursPct)), detail.week.map(\.hoursPct),
                 score.map { SleepLevel.of($0.hours, optimal: 85, sufficient: 70) })
        } b: {
            tile("Sleep consistency", .sleepConsistency, score?.regularity, mean(before.compactMap(\.consistency)), detail.week.map(\.consistency),
                 score?.regularity.map { SleepLevel.of($0, optimal: 80, sufficient: 70) })
        }
        TilePair {
            tile("Sleep efficiency", .efficiency, score?.efficiency, mean(prior.map { $0.efficiency * 100 }), detail.week.map { $0.night.map { $0.efficiency * 100 } },
                 score.map { SleepLevel.of($0.efficiency, optimal: 85, sufficient: 70) })
        } b: {
            tile("High sleep stress", .sleepStress, stress, mean(before.compactMap { $0.stress.map(SleepDetail.highPct) }),
                 detail.week.map { $0.stress.map(SleepDetail.highPct) }, stress.map(SleepLevel.stress), higherIsBetter: false)
        }
    }

    private func tile(_ title: String, _ metric: TrendMetric, _ value: Double?, _ usual: Double?, _ week: [Double?], _ level: SleepLevel?,
                      higherIsBetter: Bool = true) -> PageTile {
        PageTile(title: title, place: .trend(metric), tint: Palette.sleep, value: value, usual: usual, week: week,
                 higherIsBetter: higherIsBetter, level: level) { Fmt.percent($0) }
    }
}

/// The night, seen one way at a time: its stages, your heart rate or your stress.
private struct NightCard: View {
    enum Look: String, CaseIterable { case stages = "Stages", heart = "Heart rate", stress = "Stress" }
    let night: SleepNight
    let prior: [SleepNight]
    let detail: SleepDetail
    let ready: Bool
    @Binding var info: SleepInfo?
    @State private var look = Look.stages

    var body: some View {
        let usual = prior.isEmpty ? nil : prior.map(\.asleepMinutes).reduce(0, +) / Double(prior.count)
        VStack(alignment: .leading, spacing: 0) {
            SleepCardHeader(title: "Hours of sleep", info: look == .stress ? .stress : .hours, open: $info)
            HStack(alignment: .bottom) {
                VersusValue.make(night.asleepMinutes, usual, fmt: { Fmt.clock(minutes: $0) })
                Spacer(minLength: 8)
                Text(tr("%@ to %@", night.inBed.wTime, night.outOfBed.wTime)).font(.w(14)).monospacedDigit().foregroundStyle(.wText2).lineLimit(1)
            }
            .padding(.top, 2).padding(.bottom, 14)
            Picker("", selection: $look) { ForEach(Look.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) } }
                .pickerStyle(.segmented).labelsHidden()
                .padding(.bottom, 18)
            switch look {
            case .stages:
                StagesChart(night: night, height: 110)
                StageRows(night: night, prior: prior, dots: true)
            case .heart:
                NightHRChart(points: detail.hr, inBed: night.inBed, outOfBed: night.outOfBed).frame(height: 160)
                if detail.hr.count > 1, let lo = detail.hr.map(\.bpm).min(), let hi = detail.hr.map(\.bpm).max() {
                    Text(tr("Lowest %@, highest %@", Fmt.bpm(lo), Fmt.bpm(hi))).font(.w(14)).foregroundStyle(.wText2).padding(.top, 12)
                }
            case .stress:
                NightStressLevels(night: night, points: detail.stress, ready: ready)
            }
        }
        .newCard()
    }
}
