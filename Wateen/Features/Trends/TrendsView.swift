import SwiftUI
import WateenCore

// MARK: - Trend View, laid out like WHOOP's
//
// Metric picker, the period average beside W / M / 6M and the date range with arrows,
// one sentence about the period, the chart (with your usual range where Wateen has
// one), the colour breakdown for recovery and sleep, then "What is ...?" in Wateen's
// own words. Highlights and the imported-data note follow under "More from Wateen".

struct TrendsView: View {
    @State var metric: TrendMetric = .recovery
    /// A page's ring and the rows under it open on the month, as in WHOOP; its weekly cards on the week.
    @State var period: Period = .week
    /// Time in the heart rate zones or strength, which the new design shows on this same page.
    @State var zone: ZoneTrendView.Kind? = nil
    @State private var back = 0
    @State private var loading = false
    @State private var points: [TrendPoint] = []
    @State private var typical: ClosedRange<Double>?
    @State private var picked: TrendPick?
    @State private var listOpen = false
    @AppStorage(NewDesign.key) private var newDesign = true
    @ObservedObject private var insights = BandInsights.shared

    enum Period: Int, CaseIterable, Identifiable {
        case week = 7, month = 30, sixMonths = 182
        var id: Self { self }
        var short: String {
            switch self {
            case .week: "W"
            case .month: "M"
            case .sixMonths: "6M"
            }
        }
        var title: String {
            switch self {
            case .week: "Week"
            case .month: "Month"
            case .sixMonths: "6 months"
            }
        }
    }

    private var window: (start: Date, end: Date) {
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: .now)
        let end = cal.date(byAdding: .day, value: -back * period.rawValue, to: today)!
        return (cal.date(byAdding: .day, value: -(period.rawValue - 1), to: end)!, end)
    }

    var body: some View {
        // Strain, steps and calories, like WHOOP: the average leaves out today, which isn't finished yet.
        let avgPoints = [.strain, .steps, .calories].contains(metric) ? points.filter { !Fmt.calendar.isDateInToday($0.day) } : points
        let avg = Stats.mean(avgPoints.map(\.value))
        ScrollView {
            Group { if newDesign { AnyView(newer(avgPoints, avg: avg)) } else { AnyView(earlier(avgPoints, avg: avg)) } }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Trend view").homeCaps(14).accessibilityAddTraits(.isHeader) } }
        .pageCoach(.trends)
        .featureIntro(.tr)
        .task(id: "\(metric.rawValue)-\(period.rawValue)-\(back)-\(zone == nil)") {
            picked = nil
            if zone == nil { await load() }
        }
        .onChange(of: metric) { _, _ in back = 0 }
    }

    private func earlier(_ avgPoints: [TrendPoint], avg: Double?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            metricMenu
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    // A tapped bar shows its own day and value in place of the average.
                    let shown = picked?.value ?? avg
                    Text(picked.map { p in p.week ? tr("Week of %@", Fmt.format(p.day, .dateTime.month(.abbreviated).day()))
                                                  : Fmt.format(p.day, .dateTime.weekday(.abbreviated).month(.abbreviated).day()) } ?? tr("Average"))
                        .homeCaps(12.5, color: Palette.textSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(shown.map(number) ?? "—").font(.wNum(46, .bold)).monospacedDigit()
                            .foregroundStyle(shown == nil ? Palette.textTertiary : Palette.textPrimary)
                        if shown != nil, let u = unit { Text(tr(u)).font(.w(22, .medium)).foregroundStyle(.wText) }
                    }
                    .numberAndUnit(unit.map { tr($0) })
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 16) {
                    periodPicker
                    rangeNav
                }
            }
            .padding(.top, 28).padding(.horizontal, 4)

            Text(loading ? " " : summary(avg: avg)).font(.w(17)).foregroundStyle(.wText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 30).padding(.horizontal, 8)

            if typical != nil {
                HStack(spacing: 10) {
                    Spacer()
                    RoundedRectangle(cornerRadius: 2).fill(Palette.textPrimary.opacity(0.16)).frame(width: 16, height: 16)
                    Text("Usual range").homeCaps(11.5)
                }
                .padding(.top, 24)
            }

            TrendChart(metric: metric, period: period, window: window, points: points, typical: typical, format: number, picked: $picked)
                .padding(.top, typical == nil ? 30 : 16)
                .overlay { if loading { ProgressView() } }

            if avgPoints.count < points.count {
                HStack(spacing: 10) {
                    Image(systemName: "info").font(.w(15, .bold)).foregroundStyle(.wText2).accessibilityHidden(true)
                    Text(tr("Average doesn't include today (%@)", Fmt.format(.now, .dateTime.month(.abbreviated).day())))
                        .font(.w(15)).foregroundStyle(.wText2)
                }
                .padding(.top, 8).padding(.horizontal, 4)
            }

            if metric == .recovery || metric == .sleepScore || metric == .strain {
                TrendBreakdown(metric: metric, values: avgPoints.map(\.value)).padding(.top, 30).padding(.horizontal, 4)
            }

            LearnMoreRow(items: ReadMore.of(metric.info)).padding(.top, 34)

            WhatIsCard(id: metric.info, sleep: metric.sleepInfo).padding(.top, 24)

            VStack(alignment: .leading, spacing: 12) {
                WSectionTitle(title: "More from Wateen") { EmptyView() }
                if points.contains(where: \.imported) {
                    Text("Faded points are from your Whoop export.").font(.w(.caption)).foregroundStyle(.wText3)
                }
                HighlightsSection()
            }
            .padding(.top, 34)
        }
    }

    // MARK: The new design: one page for every number, zones and strength among them

    private var place: TrendPlace { zone.map { .zones($0) } ?? .trend(metric) }

    private func places(_ g: TrendMetric.ListGroup) -> [TrendPlace] {
        var out = TrendMetric.allCases.filter { $0.group == g }.map { TrendPlace.trend($0) }
        if g == .strain { out.insert(contentsOf: [.zones(.low), .zones(.high), .zones(.strength)], at: 1) }
        return out
    }

    private func open(_ p: TrendPlace) {
        back = 0
        switch p {
        case .trend(let m): metric = m; zone = nil
        case .zones(let k):
            zone = k
            if period == .sixMonths { period = .month }
        }
    }

    private func newer(_ counted: [TrendPoint], avg: Double?) -> some View {
        let family = zone == nil ? metric.group : .strain
        return VStack(alignment: .leading, spacing: 0) {
            Picker(tr("Trend view"), selection: Binding(get: { family }, set: { g in if g != family { open(places(g)[0]) } })) {
                ForEach(TrendMetric.ListGroup.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented).padding(.top, 12)
            // Opens with the shown one in sight, however far along the row it is.
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(places(family), id: \.self) { p in PickChip(title: p.title, on: p == place) { open(p) }.id(p) }
                    }
                    .padding(.horizontal, 16)
                }
                .onAppear { reader.scrollTo(place, anchor: .center) }
            }
            .id(family)
            .padding(.horizontal, -16).padding(.top, 10)
            VStack(alignment: .leading, spacing: 12) {
                if let zone {
                    ZoneTrendView(kind: zone, part: .init(period: period == .week ? .week : .month, back: back, controls: AnyView(controls))).id(zone)
                } else {
                    trend(counted, avg: avg)
                }
            }
            .padding(.top, 10)
        }
    }

    /// Week, month or six months, and the dates with arrows.
    private var controls: some View {
        VStack(spacing: 6) {
            Picker(tr("Period"), selection: Binding(get: { period }, set: { period = $0; back = 0 })) {
                ForEach(Period.allCases.filter { zone == nil || $0 != .sixMonths }) { Text(tr($0.title)).tag($0) }
            }
            .pickerStyle(.segmented)
            rangeNav
        }
        .frame(maxWidth: .infinity)
    }

    private var caption: String {
        guard let p = picked else { return tr("Average") }
        return p.week ? tr("Week of %@", Fmt.format(p.day, .dateTime.month(.abbreviated).day())) : dayTitle(p.day)
    }

    private func dayTitle(_ d: Date) -> String { Fmt.format(d, .dateTime.weekday(.abbreviated).month(.abbreviated).day()) }

    private func figure(_ v: Double?, _ size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(v.map(number) ?? "—").font(.wNum(size, .bold)).monospacedDigit()
                .foregroundStyle(v == nil ? Palette.textTertiary : Palette.textPrimary)
            if v != nil, let u = unit { Text(tr(u)).font(.w(size * 0.48, .medium)).foregroundStyle(.wText) }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .numberAndUnit(unit.map { tr($0) })
    }

    @ViewBuilder private func trend(_ counted: [TrendPoint], avg: Double?) -> some View {
        // An unfinished today is neither in the average nor the lowest day.
        let high = counted.max { $0.value < $1.value }, low = counted.min { $0.value < $1.value }
        let differ = high.map { metric.format($0.value) } != low.map { metric.format($0.value) }
        VStack(alignment: .leading, spacing: 0) {
            controls
            VStack(alignment: .leading, spacing: 4) {
                Text(caption).homeCaps(12, color: Palette.textSecondary)
                figure(picked?.value ?? avg, 46)
            }
            .accessibilityElement(children: .combine)
            .padding(.top, 14)
            // The highest and the lowest have tiles of their own, so a sentence that only repeats them is left out.
            if !differ || typical != nil || [.strain, .recovery, .sleepScore].contains(metric) {
                Text(loading ? " " : summary(avg: avg)).font(.w(15.5)).foregroundStyle(.wBody)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
            if typical != nil {
                HStack(spacing: 10) {
                    Spacer()
                    RoundedRectangle(cornerRadius: 2).fill(Palette.textPrimary.opacity(0.16)).frame(width: 16, height: 16)
                    Text("Usual range").homeCaps(11.5)
                }
                .padding(.top, 16)
            }
            TrendChart(metric: metric, period: period, window: window, points: points, typical: typical, format: number, picked: $picked, plotH: 240)
                .padding(.top, typical == nil ? 26 : 14)
                .overlay { if loading { ProgressView() } }
            if counted.count < points.count {
                HStack(spacing: 10) {
                    Image(systemName: "info").font(.w(15, .bold)).accessibilityHidden(true)
                    Text(tr("Average doesn't include today (%@)", Fmt.format(.now, .dateTime.month(.abbreviated).day()))).font(.w(15))
                }
                .foregroundStyle(.wText2).padding(.top, 8)
            }
            if points.contains(where: \.imported) {
                Text("Faded points are from your Whoop export.").font(.w(.caption)).foregroundStyle(.wText3).padding(.top, 8)
            }
        }
        .newCard()
        if differ, let high, let low {
            TilePair { extreme("Highest", high) } b: { extreme("Lowest", low) }
        }
        if metric == .recovery || metric == .sleepScore || metric == .strain {
            TrendBreakdown(metric: metric, values: counted.map(\.value), small: true).newCard()
        }
        WhatIsCard(id: metric.info, sleep: metric.sleepInfo)
        LearnMoreRow(items: ReadMore.of(metric.info)).padding(.top, 14)
        HighlightsSection()
    }

    private func extreme(_ title: String, _ p: TrendPoint) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tr(title)).font(.w(14, .semibold)).foregroundStyle(.wText2)
            figure(p.value, 27)
            Text(dayTitle(p.day)).font(.w(12.5)).foregroundStyle(.wText2).lineLimit(1)
        }
        .newCard(15)
        .accessibilityElement(children: .combine)
    }

    // MARK: Header controls

    /// WHOOP's metric list: the header card opens a list right under it,
    /// grouped STRAIN, RECOVERY, SLEEP, with the chosen metric highlighted.
    private var metricMenu: some View {
        VStack(spacing: 0) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { listOpen.toggle() } } label: {
                HStack(spacing: 18) {
                    Image(systemName: metric.symbol).font(.w(20)).foregroundStyle(.wText2).frame(width: 30)
                        .accessibilityHidden(true)
                    Text(tr(metric.title)).homeCaps(13.5).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Image(systemName: listOpen ? "chevron.up" : "chevron.down").font(.w(17, .bold)).foregroundStyle(.wText)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 18).frame(height: 64)
                .background(Palette.textPrimary.opacity(0.08), in: UnevenRoundedRectangle(
                    topLeadingRadius: 16, bottomLeadingRadius: listOpen ? 0 : 16, bottomTrailingRadius: listOpen ? 0 : 16, topTrailingRadius: 16, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Metric: %@", tr(metric.title)))
            .accessibilityHint(tr(listOpen ? "Closes the list of metrics" : "Opens the list of metrics"))

            if listOpen {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(TrendMetric.ListGroup.allCases, id: \.self) { g in
                            Text(tr(g.rawValue)).homeCaps(11, color: Palette.textSecondary)
                                .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 6)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(TrendMetric.allCases.filter { $0.group == g }) { m in
                                Button {
                                    metric = m
                                    withAnimation(.easeInOut(duration: 0.2)) { listOpen = false }
                                } label: {
                                    HStack(spacing: 18) {
                                        Image(systemName: m.symbol).font(.w(17)).foregroundStyle(.wText2).frame(width: 30)
                                            .accessibilityHidden(true)
                                        Text(tr(m.title)).homeCaps(12.5).lineLimit(1).minimumScaleFactor(0.7)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 12).frame(height: 50)
                                    .background(m == metric ? Palette.textPrimary.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 6)
                                .accessibilityAddTraits(m == metric ? .isSelected : [])
                            }
                        }
                    }
                    .padding(.bottom, 10)
                }
                .frame(maxHeight: 300)
                .background(Color(light: 0xFFFFFF, dark: 0x0B0C0D), in: UnevenRoundedRectangle(
                    topLeadingRadius: 0, bottomLeadingRadius: 16, bottomTrailingRadius: 16, topTrailingRadius: 0, style: .continuous))
                .transition(.opacity)
            }
        }
        .padding(.top, 12)
    }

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
        let w = window, m = metric, days = period.rawValue
        typical = usualRange(before: w.start)
        guard m.slow else {
            points = TrendData.series(m, days: days, now: w.end).filter { $0.day <= w.end }
            loading = false
            return
        }
        points = []
        loading = true
        let usual = insights.baseline.lnRMSSD.map { (restingHR: insights.baseline.restingHR?.mean, lnRMSSD: $0.mean) }
        let job = Task.detached(priority: .userInitiated) {
            TrendData.series(m, days: days, now: w.end, ownNeed: true, usual: usual).filter { $0.day <= w.end }
        }
        let found = await withTaskCancellationHandler { await job.value } onCancel: { job.cancel() }
        guard !Task.isCancelled else { return }
        points = lastNight(m, in: found, from: w.start, to: w.end)
        loading = false
    }

    /// Last night exactly as the Sleep page's ring and rows show it.
    private func lastNight(_ m: TrendMetric, in found: [TrendPoint], from: Date, to: Date) -> [TrendPoint] {
        guard let n = insights.night, let s = SleepNumbers.score(insights) else { return found }
        let day = Fmt.calendar.startOfDay(for: n.outOfBed)
        let shown: Double? = switch m {
        case .sleepScore: SleepNumbers.percent(insights).map(Double.init)
        case .hoursNeeded: s.hours
        case .sleepConsistency: s.regularity
        default: nil
        }
        guard let shown, day >= from, day <= to else { return found }
        return (found.filter { $0.day != day } + [TrendPoint(day: day, value: shown, imported: false)]).sorted { $0.day < $1.day }
    }

    /// Your usual range: the same "usual" Wateen shows elsewhere (baseline ± 1 SD).
    private func usualRange(before start: Date) -> ClosedRange<Double>? {
        switch metric {
        case .hrv:
            return insights.baseline.lnRMSSD.map { exp($0.mean - $0.sd)...exp($0.mean + $0.sd) }
        case .restingHR:
            return insights.baseline.restingHR.map { ($0.mean - $0.sd)...($0.mean + $0.sd) }
        case .respiratoryRate:
            let prior = TrendData.series(.respiratoryRate, days: 60, now: .now).map(\.value)
            guard prior.count >= 5, let m = Stats.mean(prior), let sd = Stats.sd(prior) else { return nil }
            return (m - sd)...(m + sd)
        default:
            return nil
        }
    }

    // MARK: Words

    private var unit: String? {
        switch metric {
        case .recovery, .sleepScore, .efficiency, .hoursNeeded, .sleepConsistency, .sleepStress: "%"
        case .hrv: "ms"
        case .restingHR: "bpm"
        case .respiratoryRate: "/min"
        case .calories: "kcal"
        case .skinTemp: "°"
        case .vo2max: "ml/kg/min"
        case .sleepHours, .strain, .steps, .sleepDebt, .timeInBed, .restorative: nil
        }
    }

    /// The number without its unit (the unit sits beside it in smaller type).
    private func number(_ v: Double) -> String {
        switch metric {
        case .recovery, .sleepScore, .efficiency, .hoursNeeded, .sleepConsistency, .sleepStress, .hrv, .restingHR, .vo2max: Fmt.decimal(v, 0)
        case .respiratoryRate, .strain: Fmt.decimal(v, 1)
        case .sleepHours, .sleepDebt, .timeInBed, .restorative: Fmt.clock(minutes: v * 60)
        case .steps, .calories: Fmt.number(v)
        case .skinTemp: Fmt.signed(v)
        }
    }

    private func summary(avg: Double?) -> String {
        guard let avg else {
            switch metric {
            case .recovery, .hrv, .restingHR, .respiratoryRate, .sleepHours, .sleepScore, .efficiency, .skinTemp, .sleepDebt,
                 .hoursNeeded, .sleepConsistency, .timeInBed, .restorative, .sleepStress:
                return tr("Wear the band to sleep so Wateen can measure your nights for this.")
            case .vo2max:
                return tr("Wateen keeps one VO₂ max estimate a day, starting from when you updated. Wateen Age shows today's.")
            default:
                return tr("No days with this yet in this period.")
            }
        }
        if let t = typical {
            let range = tr("%@–%@", number(t.lowerBound), number(t.upperBound))
            if avg > t.upperBound { return tr("Your average %@ in this period was above your usual range (%@).", tr(metric.title), range) }
            if avg < t.lowerBound { return tr("Your average %@ in this period was below your usual range (%@).", tr(metric.title), range) }
            return tr("Your average %@ in this period was inside your usual range (%@).", tr(metric.title), range)
        }
        switch metric {
        case .strain:
            return tr("Your strain averaged %@ (%@) in this period.", tr(StrainLevel.word(avg)).lowercased(), Fmt.decimal(avg))
        case .recovery:
            if avg >= 67 { return tr("Your recovery averaged green in this period. Your body has been coping well with what you asked of it.") }
            if avg >= 34 { return tr("Your recovery averaged yellow in this period. Your body has been holding steady.") }
            return tr("Your recovery averaged red in this period. Lighter days and earlier nights give your body room to catch up.")
        case .sleepScore:
            if avg >= 85 { return tr("Your sleep performance has been optimal in this period.") }
            if avg >= 70 { return tr("Your sleep performance has been sufficient in this period.") }
            return tr("Your sleep performance has been poor in this period. Nights well short of your need leave your body less time to recover.")
        default:
            guard let hi = points.max(by: { $0.value < $1.value }), let lo = points.min(by: { $0.value < $1.value }), points.count >= 2 else {
                return tr("One day with this so far in this period.")
            }
            if metric.format(hi.value) == metric.format(lo.value) { return tr("It was %@ on every day measured in this period.", metric.format(hi.value)) }
            return tr("Your highest was %@ on %@ and your lowest %@ on %@.", metric.format(hi.value), Fmt.format(hi.day, .dateTime.weekday(.wide).day()),
                      metric.format(lo.value), Fmt.format(lo.day, .dateTime.weekday(.wide).day()))
        }
    }
}

extension TrendMetric {
    /// WHOOP's sections in the Trend View list.
    enum ListGroup: String, CaseIterable { case strain = "Strain", recovery = "Recovery", sleep = "Sleep" }

    var group: ListGroup {
        switch self {
        case .strain, .steps, .calories, .vo2max: .strain
        case .recovery, .hrv, .restingHR, .respiratoryRate, .skinTemp: .recovery
        case .sleepScore, .sleepHours, .hoursNeeded, .sleepConsistency, .efficiency, .timeInBed, .restorative, .sleepStress, .sleepDebt: .sleep
        }
    }

    var symbol: String {
        switch self {
        case .recovery: "figure.mind.and.body"
        case .hrv: "waveform.path.ecg"
        case .restingHR: "heart"
        case .sleepHours: "bed.double"
        case .sleepScore: "moon"
        case .efficiency: "percent"
        case .strain: "flame"
        case .steps: "figure.walk"
        case .calories: "bolt.heart"
        case .respiratoryRate: "lungs"
        case .skinTemp: "thermometer.medium"
        case .sleepDebt: "moon.zzz"
        case .vo2max: "lungs"
        case .hoursNeeded: "moon.zzz"
        case .sleepConsistency: "moon.circle"
        case .timeInBed: "bed.double"
        case .restorative: "moon.stars"
        case .sleepStress: "gauge.with.needle"
        }
    }

    /// The Sleep page's own words for this, where it has them.
    var sleepInfo: SleepInfo? {
        switch self {
        case .hoursNeeded: .needed
        case .sleepConsistency: .consistency
        case .efficiency: .efficiency
        case .sleepStress: .stress
        default: nil
        }
    }

    /// Bars for scores and totals, lines for readings.
    var bars: Bool { [.recovery, .sleepScore, .sleepHours, .strain, .steps, .calories, .sleepDebt,
                       .hoursNeeded, .sleepConsistency, .timeInBed, .restorative, .sleepStress].contains(self) }
}

// MARK: - The chart: y labels on the left, grid, bars or a line, your usual range

/// A tapped bar or point: its day (first day of the week on 6M) and value.
struct TrendPick: Equatable {
    let day: Date
    let value: Double
    let week: Bool
}

private struct TrendChart: View {
    let metric: TrendMetric
    let period: TrendsView.Period
    let window: (start: Date, end: Date)
    let points: [TrendPoint]
    let typical: ClosedRange<Double>?
    let format: (Double) -> String
    /// The day (or week) you tapped, WHOOP's dashed selector.
    @Binding var picked: TrendPick?
    var plotH: CGFloat = 330
    /// Press, then slide: the day under your finger.
    @State private var scrubX: CGFloat?

    /// One slot per day (week, month) or per week (6 months): (first day, value, any imported).
    typealias Slot = (day: Date, value: Double?, imported: Bool)
    private var back0: Bool { Fmt.calendar.isDateInToday(window.end) }

    private var slots: [Slot] {
        let cal = Fmt.calendar
        let byDay = Dictionary(points.map { ($0.day, $0) }, uniquingKeysWith: { _, b in b })
        let days = (0..<period.rawValue).compactMap { cal.date(byAdding: .day, value: $0, to: window.start) }
        guard period == .sixMonths else {
            return days.map { (day: $0, value: byDay[$0]?.value, imported: byDay[$0]?.imported ?? false) }
        }
        return stride(from: 0, to: days.count, by: 7).map { i in
            let chunk = days[i..<min(i + 7, days.count)].compactMap { byDay[$0] }
            return (day: days[i], value: Stats.mean(chunk.map(\.value)), imported: chunk.contains(where: \.imported))
        }
    }

    private func ticks(_ slots: [Slot]) -> [Double] {
        switch metric {
        case .recovery: return [0, 33, 66, 100]
        case .sleepScore, .efficiency, .hoursNeeded, .sleepConsistency: return [0, 25, 50, 75, 100]
        case .sleepStress:
            let top = slots.compactMap(\.value).max() ?? 0
            let step: Double = top <= 10 ? 2 : top <= 25 ? 5 : top <= 50 ? 10 : 20
            return (0...5).map { Double($0) * step }
        case .strain: return [0, 5, 10, 15, 21]
        default: break
        }
        var vals = slots.compactMap(\.value)
        if let t = typical { vals += [t.lowerBound, t.upperBound] }
        guard let lo0 = vals.min(), let hi0 = vals.max() else { return [0, 1] }
        let lo = metric.bars ? 0 : lo0, hi = hi0
        let span = max(hi - lo, abs(hi) * 0.1, 1)
        let raw = span * (metric.bars ? 1.25 : 1.6) / 5
        let mag = pow(10, floor(log10(raw)))
        let step = [1, 2, 2.5, 5, 10].map { $0 * mag }.first { $0 >= raw } ?? raw
        let mid = (lo + hi) / 2
        let base = metric.bars ? 0 : (floor((mid - step * 2.5) / step) * step)
        return (0...5).map { base + Double($0) * step }
    }

    private func tickColor(_ t: Double) -> Color {
        guard metric == .recovery else { return Palette.textSecondary }
        return t >= 100 ? Palette.recoveryHigh : t >= 66 ? Palette.recoveryMid : Palette.recoveryLow
    }

    private func color(_ s: [Slot], _ i: Int, _ v: Double) -> Color {
        switch metric {
        case .recovery:
            let isToday = Fmt.calendar.isDateInToday(s[i].day) || (period == .sixMonths && back0 && i == s.count - 1)
            return isToday || v >= 67 ? Palette.recovery(score: Int(v.rounded())) : RecoveryColors.neutralBar
        case .sleepScore, .sleepHours, .sleepDebt, .hoursNeeded, .sleepConsistency, .timeInBed, .restorative, .sleepStress: return Palette.sleep
        case .strain, .steps, .calories: return Palette.activity
        default: return RecoveryColors.line
        }
    }

    private func xLabel(_ s: [Slot], _ i: Int) -> (String, String)? {
        let d = s[i].day
        switch period {
        case .week: return (Fmt.format(d, .dateTime.weekday(.abbreviated)), Fmt.format(d, .dateTime.day()))
        case .month: return i % 7 == 0 ? (Fmt.format(d, .dateTime.month(.abbreviated)), Fmt.format(d, .dateTime.day())) : nil
        case .sixMonths:
            let cal = Fmt.calendar
            let first = i == 0 || cal.component(.month, from: s[i - 1].day) != cal.component(.month, from: d)
            return first ? (Fmt.format(d, .dateTime.month(.abbreviated)), "") : nil
        }
    }

    var body: some View {
        let s = slots, tk = ticks(s)
        let lo = tk.first ?? 0, hi = tk.last ?? 1
        let axisW: CGFloat = 46
        // Long numbers over the days would touch in the smaller chart.
        let valueSize: CGFloat = plotH < 300 && (metric == .steps || metric == .calories) ? 12 : 14
        GeometryReader { g in
            let w = g.size.width - axisW
            let colW = w / CGFloat(max(1, s.count))
            let y = { (v: Double) -> CGFloat in plotH * CGFloat(1 - (min(max(v, lo), hi) - lo) / max(hi - lo, 0.0001)) }
            ZStack(alignment: .topLeading) {
                if let t = typical {
                    Rectangle().fill(Palette.textPrimary.opacity(0.09))
                        .frame(width: g.size.width - axisW + 18, height: max(3, y(t.lowerBound) - y(t.upperBound)))
                        .position(x: axisW - 9 + (g.size.width - axisW + 18) / 2, y: (y(t.lowerBound) + y(t.upperBound)) / 2)
                }
                ForEach(Array(tk.enumerated()), id: \.offset) { _, t in
                    Path { p in p.move(to: CGPoint(x: axisW, y: y(t))); p.addLine(to: CGPoint(x: g.size.width, y: y(t))) }
                        .stroke(Palette.textPrimary.opacity(0.1), lineWidth: 1)
                    Text(tickText(t)).font(.wNum(12.5, .semibold)).monospacedDigit().foregroundStyle(tickColor(t))
                        .fixedSize().position(x: axisW / 2 - 4, y: y(t))
                }
                let showValues = period == .week
                if metric.bars {
                    ForEach(Array(s.enumerated()), id: \.offset) { i, slot in
                        if let v = slot.value {
                            let cx = axisW + colW * (CGFloat(i) + 0.5)
                            let h = max(1, plotH - y(v))
                            RoundedRectangle(cornerRadius: 2).fill(color(s, i, v)).opacity(slot.imported ? 0.45 : 1)
                                .frame(width: min(36, max(3, colW * 0.42)), height: h)
                                .position(x: cx, y: plotH - h / 2)
                            if showValues {
                                Text(format(v)).font(.wNum(valueSize, .semibold)).monospacedDigit().foregroundStyle(color(s, i, v))
                                    .fixedSize().position(x: cx, y: plotH - h - 13)
                            }
                        }
                    }
                } else {
                    let pts = s.enumerated().compactMap { i, slot in slot.value.map { (CGPoint(x: axisW + colW * (CGFloat(i) + 0.5), y: y($0)), $0, i) } }
                    if let first = pts.first, let last = pts.last {
                        Path { p in
                            p.move(to: CGPoint(x: first.0.x, y: plotH)); p.addLines(pts.map(\.0))
                            p.addLine(to: CGPoint(x: last.0.x, y: plotH)); p.closeSubpath()
                        }
                        .fill(LinearGradient(colors: [RecoveryColors.line.opacity(0.14), RecoveryColors.line.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    }
                    Path { p in p.addLines(pts.map(\.0)) }.stroke(RecoveryColors.line.opacity(0.75), lineWidth: 2)
                    ForEach(Array(pts.enumerated()), id: \.offset) { _, pt in
                        Circle().fill(Palette.cardBottom).overlay(Circle().stroke(RecoveryColors.line, lineWidth: 2.5))
                            .frame(width: showValues ? 13 : 7, height: showValues ? 13 : 7).position(pt.0)
                        if showValues {
                            Text(format(pt.1)).font(.wNum(15, .semibold)).monospacedDigit().foregroundStyle(RecoveryColors.line)
                                .fixedSize().position(x: pt.0.x, y: pt.0.y - 19)
                        }
                    }
                }
                if let pk = picked, let i = s.firstIndex(where: { $0.day == pk.day }) {
                    let cx = axisW + colW * (CGFloat(i) + 0.5)
                    Path { p in p.move(to: CGPoint(x: cx, y: 0)); p.addLine(to: CGPoint(x: cx, y: plotH)) }
                        .stroke(Palette.textPrimary.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                        .allowsHitTesting(false)
                }
                ForEach(Array(s.indices), id: \.self) { i in
                    if let l = xLabel(s, i) {
                        VStack(spacing: 4) {
                            Text(l.0).font(.w(13.5))
                            if !l.1.isEmpty { Text(l.1).font(.w(13, .semibold)) }
                        }
                        .foregroundStyle(Palette.textSecondary).fixedSize()
                        .position(x: period == .week ? axisW + colW * (CGFloat(i) + 0.5) : min(axisW + colW * (CGFloat(i) + 2), g.size.width - 20), y: plotH + 30)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { loc in
                let i = Int(((loc.x - axisW) / colW).rounded(.down))
                guard s.indices.contains(i), let v = s[i].value else { picked = nil; return }
                let pk = TrendPick(day: s[i].day, value: v, week: period == .sixMonths)
                picked = picked == pk ? nil : pk
            }
            .scrubbing($scrubX)
            .onChange(of: scrubX) { _, x in
                // Let go and the last day you slid to stays picked, as a tap would leave it.
                guard let x else { return }
                let i = min(max(0, Int(((x - axisW) / colW).rounded(.down))), s.count - 1)
                guard s.indices.contains(i), let v = s[i].value else { return }
                let pk = TrendPick(day: s[i].day, value: v, week: period == .sixMonths)
                if picked != pk { picked = pk }
            }
            .sensoryFeedback(.selection, trigger: picked)
        }
        .frame(height: plotH + 56)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr(metric.title))
        .accessibilityValue(s.compactMap { slot in slot.value.map { Fmt.format(slot.day, .dateTime.month(.wide).day()) + " " + metric.format($0) } }.joined(separator: ", "))
    }

    private func tickText(_ t: Double) -> String {
        switch metric {
        case .recovery, .sleepScore, .efficiency, .hoursNeeded, .sleepConsistency, .sleepStress: Fmt.percent(t)
        case .respiratoryRate: Fmt.decimal(t, 1)
        case .sleepHours, .sleepDebt: Fmt.decimal(t, t.rounded() == t ? 0 : 1)
        case .skinTemp: Fmt.signed(t)
        case .steps, .calories: Fmt.number(t)
        default: Fmt.decimal(t, t.rounded() == t ? 0 : 1)
        }
    }
}

// MARK: - Recovery and sleep breakdown

private struct TrendBreakdown: View {
    let metric: TrendMetric
    let values: [Double]
    var small = false

    private var bands: [(count: Int, color: Color, title: String)] {
        if metric == .recovery {
            return [(values.filter { $0 >= 67 }.count, Palette.recoveryHigh, "Green (67–99%)"),
                    (values.filter { $0 >= 34 && $0 < 67 }.count, Palette.recoveryMid, "Yellow (34–66%)"),
                    (values.filter { $0 < 34 }.count, Palette.recoveryLow, "Red (1–33%)")]
        }
        if metric == .strain {
            return [(values.filter { $0 >= 18 }.count, Palette.activity, "All out (18 and up)"),
                    (values.filter { $0 >= 14 && $0 < 18 }.count, Palette.activity.opacity(0.85), "Strenuous (14–17.9)"),
                    (values.filter { $0 >= 10 && $0 < 14 }.count, Palette.activity.opacity(0.7), "Moderate (10–13.9)"),
                    (values.filter { $0 < 10 }.count, Palette.activity.opacity(0.55), "Light (under 10)")]
        }
        return [(values.filter { $0 >= 85 }.count, SleepColors.optimal, "Optimal (85%+)"),
                (values.filter { $0 >= 70 && $0 < 85 }.count, SleepColors.sufficient, "Sufficient (70–85%)"),
                (values.filter { $0 < 70 }.count, SleepColors.poor, "Poor (under 70%)")]
    }

    var body: some View {
        let b = bands
        let total = max(1, b.reduce(0) { $0 + $1.count })
        VStack(alignment: .leading, spacing: small ? 11 : 14) {
            HStack(spacing: 10) {
                Text(tr(metric == .recovery ? "Recovery breakdown" : metric == .strain ? "Strain breakdown" : "Sleep breakdown")).homeCaps(12.5)
                Text("(Days)").homeCaps(12.5, color: Palette.textSecondary)
            }
            GeometryReader { g in
                HStack(spacing: 3) {
                    ForEach(Array(b.enumerated()), id: \.offset) { _, band in
                        if band.count > 0 {
                            Rectangle().fill(band.color)
                                .frame(width: max(2, (g.size.width - 6) * CGFloat(band.count) / CGFloat(total)))
                        }
                    }
                }
            }
            .frame(height: 14)
            .background(Palette.textPrimary.opacity(values.isEmpty ? 0.1 : 0))
            ForEach(Array(b.enumerated()), id: \.offset) { _, band in
                HStack(spacing: 16) {
                    Rectangle().fill(band.color).frame(width: 14, height: 14)
                    Text(tr("%lldx", band.count)).font(.wNum(small ? 18 : 21, .bold)).monospacedDigit().foregroundStyle(.wText)
                        .frame(minWidth: 38, alignment: .leading)
                    Text(tr(band.title).displayDigits).font(.w(small ? 16 : 19)).foregroundStyle(.wText2)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - What is ...? (Wateen's own words from the metric explainers)

private struct WhatIsCard: View {
    let id: MetricID
    var sleep: SleepInfo? = nil
    var body: some View {
        let info = MetricInfo.of(id)
        VStack(alignment: .leading, spacing: 16) {
            Text(sleep.map { tr($0.title) } ?? tr("What is %@?", tr(info.title))).font(.w(21, .semibold)).foregroundStyle(.wText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(sleep?.paragraphs ?? [info.line, info.science], id: \.self) { p in
                Text(tr(p)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Bests and lows over 1 month, 3 months or all time.
struct HighlightsSection: View {
    @State private var span = 30
    @State private var h: Highlights?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            SectionHeader("Highlights")
            Picker(tr("Period"), selection: $span) {
                Text(tr("1 month")).tag(30)
                Text(tr("3 months")).tag(91)
                Text(tr("All time")).tag(3650)
            }
            .pickerStyle(.segmented)
            Card {
                if let h, !h.isEmpty {
                    VStack(spacing: Spacing.xs) {
                        row("Peak recovery", h.bestRecovery, .recovery)
                        row("Lowest recovery", h.lowestRecovery, .recovery)
                        row("Longest sleep", h.longestSleep, .sleepHours)
                        row("Highest strain", h.maxStrain, .strain)
                        row("Highest HRV", h.highestHRV, .hrv)
                        row("Lowest HRV", h.lowestHRV, .hrv)
                        row("Lowest resting HR", h.lowestRHR, .restingHR)
                        row("Highest resting HR", h.highestRHR, .restingHR)
                        Divider().overlay(.wSeparator)
                        count("Nights with 7 hours or more", h.sevenHourNights)
                        count("Days with high recovery (67+)", h.highRecoveryDays)
                        count("Hard days (strain 14+)", h.hardDays)
                    }
                } else {
                    PendingNote(text: "Your bests and lows appear after a few days with the band.")
                }
            }
        }
        .task(id: span) { h = Highlights(days: span) }
    }

    private func row(_ label: String, _ p: TrendPoint?, _ m: TrendMetric) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(tr(label)).font(.w(.footnote)).foregroundStyle(.wText2)
            Spacer()
            if let p {
                Text(Fmt.date(p.day)).font(.w(.caption)).foregroundStyle(.wText3)
                Text(m.format(p.value)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
            } else {
                Text("—").foregroundStyle(.wText3)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func count(_ label: String, _ n: Int) -> some View {
        HStack {
            Text(tr(label)).font(.w(.footnote)).foregroundStyle(.wText2)
            Spacer()
            Text(Fmt.number(n)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
        }
        .accessibilityElement(children: .combine)
    }
}

