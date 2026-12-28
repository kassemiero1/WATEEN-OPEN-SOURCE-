import SwiftUI
import WateenCore

// MARK: - Trend View for heart-rate zones and strength time
//
// Laid out like WHOOP's: the total beside W / M and the date range, one sentence that
// compares it with the period before, stacked bars, the zone breakdown, Add activity,
// then what the zones are (with a pyramid) and why intensity matters, in Wateen's own
// words. Zone minutes are Wateen's own (StrainScore, from the band's heart rate all
// day); strength time is detected strength workouts plus ones you added.

struct ZoneTrendView: View {
    enum Kind: Hashable {
        case low, high, strength

        var title: String {
            switch self {
            case .low: "HR zones 1-3"
            case .high: "HR zones 4-5"
            case .strength: "Strength activity time"
            }
        }
        var symbol: String {
            switch self {
            case .low: "heart"
            case .high: "heart.fill"
            case .strength: "dumbbell"
            }
        }
        /// Zone indexes stacked in a bar, bottom first.
        var zones: [Int] {
            switch self {
            case .low: [0, 1, 2]
            case .high: [3, 4]
            case .strength: []
            }
        }
    }

    enum Period: Int, CaseIterable, Identifiable {
        case week = 7, month = 30
        var id: Self { self }
        var short: String { self == .week ? "W" : "M" }
        var title: String { self == .week ? "Week" : "Month" }
    }

    /// One day: the stacked minutes (bottom first), or nil with no band data.
    typealias Day = (day: Date, parts: [Double]?)

    /// Inside the Trend view of the new design, which has the period, the dates and the other numbers.
    struct Part {
        let period: Period
        let back: Int
        let controls: AnyView
    }

    let kind: Kind
    @State var period: Period = .week
    var part: Part? = nil
    @State private var back = 0
    @State private var days: [Day] = []
    @State private var previous: [Day] = []
    @State private var loading = true
    @State private var adding = false
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage(NewDesign.key) private var newDesign = true

    private var shown: Period { part?.period ?? period }
    private var steps: Int { part?.back ?? back }

    private var window: (start: Date, end: Date) {
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: .now)
        let end = cal.date(byAdding: .day, value: -steps * shown.rawValue, to: today)!
        return (cal.date(byAdding: .day, value: -(shown.rawValue - 1), to: end)!, end)
    }

    private func sum(_ ds: [Day]) -> Double? {
        let v = ds.compactMap(\.parts)
        return v.isEmpty ? nil : v.reduce(0) { $0 + $1.reduce(0, +) }
    }

    private var colors: [Color] { kind == .strength ? [Palette.activity] : kind.zones.map { ZoneColor.all[$0] } }

    var body: some View {
        if let part {
            loaded(newer(part))
        } else if newDesign {
            TrendsView(period: period == .week ? .week : .month, zone: kind)
        } else {
            loaded(earlier)
        }
    }

    /// The new design's cards, without a page of their own.
    private func newer(_ part: Part) -> some View {
        let total = sum(days)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                part.controls
                VStack(alignment: .leading, spacing: 4) {
                    Text("Total").homeCaps(12, color: Palette.textSecondary)
                    Text(total.map { Fmt.clock(minutes: $0) } ?? "—").font(.wNum(46, .bold)).monospacedDigit()
                        .foregroundStyle(total == nil ? Palette.textTertiary : Palette.textPrimary)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .accessibilityElement(children: .combine)
                .padding(.top, 14)
                Text(summary(total: total)).font(.w(15.5)).foregroundStyle(.wBody)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                MinutesChart(period: shown, days: days, colors: colors, plotH: 230).padding(.top, 26)
                source.padding(.top, 8)
            }
            .newCard()
            if kind != .strength { breakdown.newCard() }
            addRow(WCardFill(), corner: 18)
            if kind == .strength { StrengthInfo() } else { ZoneInfo(zones: insights.zones) }
            LearnMoreRow(items: ReadMore.of(kind == .strength ? .activities : .zones)).padding(.top, 14)
        }
    }

    private var source: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info").font(.w(15, .bold)).foregroundStyle(.wText2).accessibilityHidden(true)
            Text(kind == .strength
                 ? tr("Strength time comes from strength workouts Wateen found and ones you added")
                 : tr("Zone time comes from your band's heart rate across the whole day"))
                .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func addRow<S: ShapeStyle>(_ fill: S, corner: CGFloat) -> some View {
        Button { adding = true } label: {
            HStack(spacing: 18) {
                Image(systemName: "plus").font(.w(20, .light)).foregroundStyle(.wText2)
                Text("Add activity").homeCaps(13.5)
                Spacer()
                Image(systemName: "chevron.forward").font(.w(17, .semibold)).foregroundStyle(.wText)
            }
            .padding(.horizontal, 18).frame(height: 58)
            .background(fill, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func loaded<V: View>(_ content: V) -> some View {
        content
            .sheet(isPresented: $adding) {
                AddActivitySheet { m in
                    var all = ActivityStore.manual
                    all.append(m)
                    ActivityStore.manual = all
                    Task { await load() }
                }
            }
            .task(id: "\(shown.rawValue)-\(steps)-\(insights.updated)") { await load() }
    }

    private var earlier: some View {
        let total = sum(days)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 18) {
                    Image(systemName: kind.symbol).font(.w(20)).foregroundStyle(.wText2).frame(width: 30)
                    Text(tr(kind.title)).homeCaps(13.5).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                }
                .padding(.horizontal, 18).frame(height: 64)
                .background(Palette.textPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Total").homeCaps(12.5, color: Palette.textSecondary)
                        Text(total.map { Fmt.clock(minutes: $0) } ?? "—").font(.wNum(46, .bold)).monospacedDigit()
                            .foregroundStyle(total == nil ? Palette.textTertiary : Palette.textPrimary)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 16) {
                        periodPicker
                        rangeNav
                    }
                }
                .padding(.top, 28).padding(.horizontal, 4)

                Text(summary(total: total)).font(.w(17)).foregroundStyle(.wText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 30).padding(.horizontal, 8)

                MinutesChart(period: period, days: days, colors: colors).padding(.top, 30)

                source.padding(.top, 8).padding(.horizontal, 4)

                if kind != .strength { breakdown.padding(.top, 30).padding(.horizontal, 4) }

                addRow(Palette.textPrimary.opacity(0.08), corner: 14).padding(.top, 24)

                LearnMoreRow(items: ReadMore.of(kind == .strength ? .activities : .zones)).padding(.top, 30)

                if kind == .strength {
                    StrengthInfo().padding(.top, 24)
                } else {
                    ZoneInfo(zones: insights.zones).padding(.top, 24)
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Trend view").homeCaps(14).accessibilityAddTraits(.isHeader) } }
    }

    // MARK: Header controls

    private var periodPicker: some View {
        HStack(spacing: 0) {
            ForEach(Period.allCases) { p in
                Button { period = p; back = 0 } label: {
                    Text(tr(p.short)).homeCaps(12.5, color: p == period ? Palette.textPrimary : Palette.textSecondary)
                        .frame(width: 66, height: 38)
                        .background(p == period ? Palette.textPrimary.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr(p.title))
                .accessibilityAddTraits(p == period ? .isSelected : [])
            }
        }
        .padding(4)
        .background(SleepColors.inset, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private var rangeNav: some View {
        let w = window
        let cal = Fmt.calendar
        let sameYear = cal.component(.year, from: w.start) == cal.component(.year, from: w.end)
        let from = Fmt.format(w.start, sameYear ? .dateTime.month(.abbreviated).day() : .dateTime.month(.abbreviated).day().year(.twoDigits))
        let to = Fmt.format(w.end, .dateTime.month(.abbreviated).day().year(.twoDigits))
        return HStack(spacing: 14) {
            Button { back += 1 } label: {
                Image(systemName: "chevron.backward").font(.w(18, .bold)).frame(width: 32, height: 40)
            }
            .accessibilityLabel(tr("Earlier"))
            Text(from + " - " + to).homeCaps(11.5).lineLimit(1).fixedSize()
            Button { back -= 1 } label: {
                Image(systemName: "chevron.forward").font(.w(18, .bold)).frame(width: 32, height: 40)
            }
            .disabled(back == 0)
            .accessibilityLabel(tr("Later"))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.wText)
    }

    // MARK: Data

    private func load() async {
        let n = shown.rawValue
        let w = window
        let cal = Fmt.calendar
        let after = cal.date(byAdding: .day, value: 1, to: w.end)!
        let x = StrainLoader.inputs()
        // This period and the one before, read off the main thread.
        let raw = await Task.detached(priority: .userInitiated) { StrainLoader.days(2 * n, now: after, x) }.value
        let k = kind
        let mapped: [Day] = raw.map { d -> Day in
            var zones = d.zones
            var workouts = d.workouts
            if cal.isDateInToday(d.day), let s = insights.strain {   // today as the Strain page shows it
                zones = s.zoneMinutes
                workouts = insights.workouts
            }
            switch k {
            case .strength:
                let m = StrainLoader.strengthMinutes(workouts, on: d.day)
                return (d.day, zones == nil && m == 0 ? nil : [m])
            default:
                return (d.day, zones.map { z in k.zones.map { z[$0] } })
            }
        }
        previous = Array(mapped.prefix(n))
        days = Array(mapped.suffix(n))
        loading = false
    }

    // MARK: Words

    private func summary(total: Double?) -> String {
        if loading { return " " }
        let span = shown == .week ? tr("these 7 days") : tr("these 30 days")
        let before = shown == .week ? tr("the 7 days before") : tr("the 30 days before")
        guard let total else { return tr("No band data in these days yet.") }
        let what = tr(kind == .strength ? "Your strength activity time" : kind == .low ? "Your time in HR zones 1-3" : "Your time in HR zones 4-5")
        let now = Fmt.clock(minutes: total)
        guard let prev = sum(previous) else { return tr("%@ over %@ was %@.", what, span, now) }
        let p = Fmt.clock(minutes: prev)
        if now == p { return tr("%@ over %@ (%@) matched %@ (%@).", what, span, now, before, p) }
        return total > prev
            ? tr("%@ over %@ (%@) was above %@ (%@).", what, span, now, before, p)
            : tr("%@ over %@ (%@) was below %@ (%@).", what, span, now, before, p)
    }

    // MARK: Breakdown (WHOOP: one stacked bar, then a row per zone)

    private var breakdown: some View {
        let totals = kind.zones.indices.map { i in days.compactMap(\.parts).reduce(0) { $0 + $1[i] } }
        let all = max(totals.reduce(0, +), 0.0001)
        return VStack(alignment: .leading, spacing: 14) {
            (Text("HR zones breakdown").foregroundColor(Palette.textPrimary) + Text(verbatim: "  ")
             + Text(tr(shown == .week ? "(Weekly total)" : "(30-day total)")).foregroundColor(Palette.textSecondary))
                .font(.w(12.5, .bold)).textCase(.uppercase).kerning(AppLanguage.isArabic ? 0 : 0.6)
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(Array(totals.enumerated()), id: \.offset) { i, t in
                        if t > 0 { Rectangle().fill(colors[i]).frame(width: max(2, (g.size.width - 4) * CGFloat(t / all))) }
                    }
                    if totals.reduce(0, +) == 0 { Rectangle().fill(Palette.textPrimary.opacity(0.1)) }
                }
            }
            .frame(height: 12)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
            ForEach(Array(totals.enumerated()), id: \.offset) { i, t in
                HStack(spacing: 12) {
                    Rectangle().fill(colors[i]).frame(width: 10, height: 10)
                    Text(Fmt.clock(minutes: t)).font(.wNum(16, .bold)).monospacedDigit().foregroundStyle(.wText)
                    Text(tr("Zone %lld", kind.zones[i] + 1)).font(.w(16)).foregroundStyle(.wText)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Stacked minute bars with a clock axis on the left

private struct MinutesChart: View {
    let period: ZoneTrendView.Period
    let days: [ZoneTrendView.Day]
    let colors: [Color]
    var plotH: CGFloat = 300

    /// A round top, so the ticks read 0:00, 0:07, 0:15, 0:22, 0:30 and the like.
    private var top: Double {
        let m = days.compactMap { $0.parts?.reduce(0, +) }.max() ?? 0
        return [4, 8, 12, 20, 30, 40, 60, 80, 120, 180, 240, 360, 480, 720, 960, 1440].first { $0 >= m * 1.05 } ?? max(m, 1)
    }

    var body: some View {
        let hi = top
        let axisW: CGFloat = 46
        GeometryReader { g in
            let w = g.size.width - axisW
            let colW = w / CGFloat(max(1, days.count))
            let y = { (v: Double) -> CGFloat in plotH * CGFloat(1 - min(v, hi) / hi) }
            ZStack(alignment: .topLeading) {
                ForEach(0..<5, id: \.self) { i in
                    let t = hi * Double(i) / 4
                    Path { p in p.move(to: CGPoint(x: axisW, y: y(t))); p.addLine(to: CGPoint(x: g.size.width, y: y(t))) }
                        .stroke(Palette.textPrimary.opacity(0.1), lineWidth: 1)
                    Text(Fmt.clock(minutes: floor(t))).font(.wNum(12.5, .semibold)).monospacedDigit().foregroundStyle(.wText2)
                        .fixedSize().position(x: axisW / 2 - 4, y: y(t))
                }
                ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                    if let parts = d.parts {
                        let cx = axisW + colW * (CGFloat(i) + 0.5)
                        let sum = parts.reduce(0, +)
                        let h = plotH - y(sum)
                        let barW = min(22, max(3, colW * 0.42))
                        VStack(spacing: 1.5) {
                            ForEach(Array(parts.enumerated().reversed()), id: \.offset) { j, v in
                                if v > 0 { Rectangle().fill(colors[j]).frame(width: barW, height: max(1, h * CGFloat(v / max(sum, 0.0001)) - 1.5)) }
                            }
                        }
                        .position(x: cx, y: plotH - h / 2)
                        if period == .week {
                            Text(Fmt.clock(minutes: sum)).font(.wNum(13.5, .semibold)).monospacedDigit().foregroundStyle(.wText)
                                .fixedSize().position(x: cx, y: plotH - h - 12)
                        }
                    }
                }
                ForEach(Array(days.indices), id: \.self) { i in
                    let d = days[i].day
                    if period == .week || i % 7 == 0 {
                        VStack(spacing: 4) {
                            Text(period == .week ? Fmt.format(d, .dateTime.weekday(.abbreviated)) : Fmt.format(d, .dateTime.month(.abbreviated)))
                                .font(.w(13))
                            Text(Fmt.format(d, .dateTime.day())).font(.w(12, .semibold))
                        }
                        .foregroundStyle(.wText2)
                        .fixedSize()
                        .position(x: axisW + colW * (CGFloat(i) + 0.5), y: plotH + 26)
                    }
                }
                ScrubLayer(count: days.count,
                           point: { i in days[i].parts == nil ? nil : CGPoint(x: axisW + colW * (CGFloat(i) + 0.5), y: 0) },
                           readout: { i in (days[i].parts.map { Fmt.clock(minutes: $0.reduce(0, +)) }, days[i].day.scrubDay) },
                           bottom: plotH, width: g.size.width, dot: false)
            }
        }
        .frame(height: plotH + 50)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(days.compactMap { d in
            d.parts.map { Fmt.format(d.day, .dateTime.weekday(.wide).day()) + " " + Fmt.clock(minutes: $0.reduce(0, +)) }
        }.joined(separator: ", "))
    }
}

// MARK: - Wateen's own explainers

private struct InfoCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(tr(title)).font(.w(21, .semibold)).foregroundStyle(.wText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(.horizontal, 18).padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private func para(_ s: String) -> some View {
    Text(tr(s)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
}

private struct ZoneInfo: View {
    let zones: HeartZones?
    private let words = ["Very light", "Easy", "Moderate", "Hard", "All out"]
    private let shares = ["50–59%", "60–69%", "70–79%", "80–89%", "90–100%"]

    var body: some View {
        VStack(spacing: 16) {
            InfoCard(title: "What is heart rate zone training?") {
                para("Wateen splits your heart rate into five zones, from an easy walk to an all-out sprint. Each zone is a share of your heart rate reserve: the gap between your resting heart rate and your max.")
                para("As your fitness changes, your resting heart rate moves, so your zones move with it.")
                VStack(alignment: .leading, spacing: 6) {
                    ForEach((0..<5).reversed(), id: \.self) { i in
                        Text(verbatim: "• " + line(i)).font(.w(17)).foregroundStyle(.wText2)
                    }
                }
                ZonePyramid().frame(height: 170).frame(maxWidth: .infinity).padding(.top, 8)
            }
            InfoCard(title: "Why does exercise intensity matter?") {
                para("Most of your weekly time in zones 1-3 builds your aerobic base: a heart and muscles that keep going for longer with less effort. It's the base everything else stands on.")
                para("Short spells in zones 4-5 push your heart to pump harder and teach your body to handle hard efforts. They also cost more recovery, so space them out.")
                para("A week that mixes both, with easy days between the hard ones, tends to raise fitness without running you down.")
            }
        }
    }

    /// "Zone 5 (90–100%): All out", with your own bpm once Wateen knows your zones.
    private func line(_ i: Int) -> String {
        let range: String
        if let z = zones {
            range = tr("%lld–%lld bpm", Int(z.lowerBounds[i]), Int(z.upperBounds[i]))
        } else {
            range = shares[i].displayDigits
        }
        return tr("Zone %lld (%@): %@", i + 1, range, tr(words[i]))
    }
}

/// Five stacked bands, zone 1 at the wide base and zone 5 at the tip.
private struct ZonePyramid: View {
    var body: some View {
        GeometryReader { g in
            let h = g.size.height, w = min(g.size.width, h * 1.15)
            let x0 = (g.size.width - w) / 2
            let band = h / 5
            ZStack {
                ForEach(0..<5, id: \.self) { i in
                    // Band i counts up from the base.
                    let yBottom = h - band * CGFloat(i), yTop = yBottom - band + 2
                    let half = { (y: CGFloat) -> CGFloat in w / 2 * y / h }
                    Path { p in
                        p.move(to: CGPoint(x: x0 + w / 2 - half(yBottom), y: yBottom))
                        p.addLine(to: CGPoint(x: x0 + w / 2 + half(yBottom), y: yBottom))
                        p.addLine(to: CGPoint(x: x0 + w / 2 + half(yTop), y: yTop))
                        p.addLine(to: CGPoint(x: x0 + w / 2 - half(yTop), y: yTop))
                        p.closeSubpath()
                    }
                    .fill(i == 0 ? Palette.textPrimary.opacity(0.12) : ZoneColor.all[i].opacity(0.35))
                    Text(Fmt.number(Double(i + 1))).font(.w(15, .bold))
                        .foregroundStyle(i == 0 ? Palette.textPrimary : ZoneColor.all[i])
                        .position(x: x0 + w / 2, y: (yBottom + yTop) / 2 + 2)
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

private struct StrengthInfo: View {
    private var types: [ActivityType] {
        ActivityType.all.filter { $0.group == .strength || $0.id == "gym" }
    }

    var body: some View {
        VStack(spacing: 16) {
            InfoCard(title: "What is strength activity time?") {
                para("Time spent working your muscles against resistance: weights, machines, your own body weight or bands.")
                para("Wateen reads heart rate only, so it counts the time rather than the load on your muscles.")
            }
            InfoCard(title: "The full-body benefits of strength training") {
                para("Regular strength work keeps muscle and bone strong as you age, helps your body handle blood sugar, and makes everyday jobs like carrying, climbing stairs and getting up easier.")
            }
            InfoCard(title: "Which activities count towards strength activity time?") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(types) { t in
                        Text(verbatim: "• " + tr(t.name)).font(.w(17)).foregroundStyle(.wText2)
                    }
                }
            }
        }
    }
}
