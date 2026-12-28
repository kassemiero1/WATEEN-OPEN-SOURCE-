import SwiftUI
import WateenCore

// MARK: - Recovery page, laid out like WHOOP's
//
// Top to bottom: TODAY bar with (i) to the recovery guide, the big ring in its
// level colour, four rows (HRV, resting HR, respiratory rate, sleep performance)
// with today over the last 30 days, Behavior Insights from yesterday's Journal and
// strain, then Weekly Trends. Wateen's own cards follow under "More from Wateen".
// Every number comes from Wateen's existing methods; this file only lays them out.
// Explainer text is Wateen's own.

/// The last 7 days and 30-day averages for the page, read from TrendData.
struct RecoveryWeek {
    var days: [Date] = []
    var recovery: [Double?] = []
    var hrv: [Double?] = []
    var rhr: [Double?] = []
    var resp: [Double?] = []
    var sleep: [Double?] = []
    /// Averages over the 30 days before today.
    var avgHRV: Double?
    var avgRHR: Double?
    var avgResp: Double?
    var avgSleep: Double?

    /// Call off the main thread: each night's sleep is scored against its own need.
    static func load(now: Date = .now) -> RecoveryWeek {
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: now)
        var w = RecoveryWeek()
        w.days = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        func pick(_ m: TrendMetric) -> ([Double?], Double?) {
            let pts = TrendData.series(m, days: 31, now: now, ownNeed: true)
            let byDay = Dictionary(pts.map { ($0.day, $0.value) }, uniquingKeysWith: { _, b in b })
            let prior = pts.filter { $0.day < today }.map(\.value)
            return (w.days.map { byDay[$0] }, prior.isEmpty ? nil : prior.reduce(0, +) / Double(prior.count))
        }
        w.recovery = pick(.recovery).0
        (w.hrv, w.avgHRV) = pick(.hrv)
        (w.rhr, w.avgRHR) = pick(.restingHR)
        (w.resp, w.avgResp) = pick(.respiratoryRate)
        (w.sleep, w.avgSleep) = pick(.sleepScore)
        return w
    }
}

/// A week of one number, drawn in its own card on the earlier pages and one at a time on the new ones.
struct WeekChart: Identifiable {
    let title: String
    /// Its name where there is little room.
    let short: String
    let place: TrendPlace
    let content: AnyView
    var id: TrendPlace { place }

    init<C: View>(_ title: String, _ short: String, _ place: TrendPlace, @ViewBuilder content: () -> C) {
        self.title = title; self.short = short; self.place = place; self.content = AnyView(content())
    }
    init<C: View>(_ title: String, _ short: String, _ metric: TrendMetric, @ViewBuilder content: () -> C) {
        self.init(title, short, .trend(metric), content: content)
    }
}

extension RecoveryWeek {
    var charts: [WeekChart] {
        func line(_ title: String, _ short: String, _ metric: TrendMetric, _ values: [Double?], _ digits: Int = 0) -> WeekChart {
            WeekChart(title, short, metric) {
                WeekLines(days: days, series: [(values, RecoveryColors.line)], label: { Fmt.decimal($0, digits) }, above: true)
            }
        }
        var out = [
            WeekChart("Recovery", "Recovery", .recovery) {
                WeekBars(days: days, max: 100, values: recovery, label: { Fmt.percent($0) }, tint: { i, v in
                    i == 6 || v >= 67 ? Palette.recovery(score: Int(v)) : RecoveryColors.neutralBar
                })
            },
            line("Heart rate variability", "HRV", .hrv, hrv),
            line("Resting heart rate", "Resting HR", .restingHR, rhr),
        ]
        if resp.contains(where: { $0 != nil }) { out.append(line("Respiratory rate", "Respiratory rate", .respiratoryRate, resp, 1)) }
        out.append(WeekChart("Sleep performance", "Sleep", .sleepScore) {
            WeekBars(days: days, max: 100, values: sleep, label: { Fmt.percent($0) }, tint: { _, _ in Palette.sleep })
        })
        return out
    }
}

enum RecoveryColors {
    static let line = Color(light: 0x4F86C6, dark: 0x7FAEDD)
    static let neutralBar = Color(light: 0xB9BDC2, dark: 0xE2E3E4)
    static let up = Color(light: 0x1E7F4F, dark: 0x0F5A3C)
    static let down = Color(light: 0x8A5A1E, dark: 0x5E4220)
}

struct RecoveryView: View {
    /// An earlier day from Home's day pager; nil for today.
    var past: PastDay? = nil
    @ObservedObject private var insights = BandInsights.shared
    @ObservedObject private var journal = JournalStore.shared
    @State private var week = RecoveryWeek()
    @AppStorage(NewDesign.key) private var newDesign = true

    private var night: SleepNight? { past.map { $0.night } ?? insights.night }
    private var dayTitle: String {
        past.map { $0.label.wFormatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) } ?? tr("Today")
    }

    var body: some View {
        let score = past.map { $0.recoveryValue } ?? insights.recovery?.score
        ScrollView {
            Group {
                if newDesign { AnyView(NewRecovery(insights: insights, past: past, week: week, behaviors: behaviors)) } else { AnyView(earlier(score: score)) }
            }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
        .accessibilityIdentifier("page.recovery")
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Text(dayTitle).homeCaps(14).accessibilityAddTraits(.isHeader) }
        }
        .modifier(PageGuideButton(label: "About recovery") { RecoveryGuideView() })
        .pageCoach(.recovery, past: past)
        .featureIntro(.rc)
        .onAppear { if past == nil { insights.refresh() } }
        .task(id: insights.updated) {
            let now = past.map { $0.label.addingTimeInterval(12 * 3600) } ?? .now
            var w = await Task.detached(priority: .userInitiated) { RecoveryWeek.load(now: now) }.value
            // Last night as its ring shows it.
            if past == nil, let n = insights.night, let p = SleepNumbers.percent(insights),
               let i = w.days.firstIndex(of: Fmt.calendar.startOfDay(for: n.outOfBed)), w.sleep.indices.contains(i) { w.sleep[i] = Double(p) }
            week = w
        }
    }

    /// The page before the new design (Settings > App settings > New design).
    private func earlier(score: Int?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink { TrendsView(metric: .recovery, period: .month) } label: {
                RecoveryRing(score: score).frame(maxWidth: .infinity).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(tr("Trend view"))
            .padding(.top, 8)
            contributors.padding(.top, 30)

            if !behaviors.isEmpty {
                BehaviorInsightsCard(chips: behaviors).padding(.top, 24)
            }

            if week.recovery.contains(where: { $0 != nil }) || week.hrv.contains(where: { $0 != nil }) {
                WSectionTitle(title: "Weekly Trends") { EmptyView() }.padding(.top, 34).padding(.horizontal, 4)
                weeklyTrends.padding(.top, 10)
            }

            if past == nil { moreFromWateen.padding(.top, 34) }
        }
    }

    // MARK: Contributors (WHOOP: four rows under the ring with a notch pointing at it)

    private var contributors: some View {
        let sleep = (past.map { $0.sleepPercent } ?? SleepNumbers.percent(insights)).map(Double.init)
        return VStack(spacing: 0) {
            row("Heart rate variability", .hrv, symbol: "waveform.path.ecg", value: night?.rmssd, avg: week.avgHRV,
                higherIsBetter: true, step: 0.5) { Fmt.decimal($0, 0) }
            Divider().overlay(.wSeparator)
            row("Resting heart rate", .restingHR, symbol: "heart", value: night?.restingHR, avg: week.avgRHR,
                higherIsBetter: false, step: 0.5) { Fmt.decimal($0, 0) }
            Divider().overlay(.wSeparator)
            row("Respiratory rate", .respiratoryRate, symbol: "lungs", value: past.map { $0.respiratoryRate } ?? insights.respiratoryRate, avg: week.avgResp,
                higherIsBetter: false, step: 0.05) { Fmt.decimal($0, 1) }
            Divider().overlay(.wSeparator)
            row("Sleep performance", .sleepScore, symbol: "moon", value: sleep, avg: week.avgSleep,
                higherIsBetter: true, step: 0.5) { Fmt.percent($0) }
            HStack(spacing: 12) {
                HStack(spacing: 2) {
                    Image(systemName: "arrowtriangle.up.fill").foregroundStyle(SleepColors.optimal)
                    Image(systemName: "arrowtriangle.down.fill").foregroundStyle(SleepColors.poor)
                }
                .font(.w(9)).accessibilityHidden(true)
                (Text(verbatim: dayTitle).foregroundColor(Palette.textPrimary) + Text(verbatim: " ") + Text("vs. last 30 days").foregroundColor(Palette.textBody))
                    .font(.w(13))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).frame(height: 36)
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
    private func row(_ title: String, _ metric: TrendMetric, symbol: String, value: Double?, avg: Double?, higherIsBetter: Bool, step: Double,
                     fmt: @escaping (Double) -> String) -> some View {
        NavigationLink { TrendsView(metric: metric, period: .month) } label: { HStack(spacing: 12) {
            Image(systemName: symbol).font(.w(16)).foregroundStyle(.wText2).frame(width: 24)
            Text(tr(title)).homeCaps(10.3).lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 8)
            if let value {
                VersusValue.make(value, avg, higherIsBetter: higherIsBetter, step: step, fmt: fmt)
                    .scaleEffect(0.7, anchor: .trailing)
            } else {
                Text("—").font(.w(24, .bold)).foregroundStyle(.wText3)
            }
        }
        .frame(height: 66)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine) }
        .buttonStyle(.plain)
        .accessibilityHint(tr("Trend view"))
    }

    // MARK: Behavior insights (yesterday's Journal answers and strain)

    /// Habits that can move the next morning's numbers.
    private static let affecting = ["late-meal", "heavy-dinner", "sweets-late", "shisha", "smoking", "caffeine", "screens-bed",
                                    "qiyam", "late-sleep", "late-workout", "sick", "sore", "stressful-day", "work-late",
                                    "gaming", "alcohol", "fajr-sleep", "child-woke", "exams", "travel", "long-drive", "hot-day", "nap", "sauna", "meditation", "outdoors"]

    private var behaviors: [String] {
        let cal = Fmt.calendar
        guard let yesterday = cal.date(byAdding: .day, value: -1, to: past?.label ?? insights.dayLabel) else { return [] }
        var out: [String] = []
        if past == nil, let s = insights.week.first(where: { cal.isDate($0.day, inSameDayAs: yesterday) })?.strain, s >= 10 {
            out.append(tr("%@+ strain", Fmt.decimal(s >= 14 ? 14 : 10, 0)))
        }
        let answers = journal.day(yesterday).answers
        for id in Self.affecting where answers[id]?.yes == true {
            if let h = journal.habit(id) { out.append(tr(h.title)) }
        }
        return out
    }

    // MARK: Weekly trends

    private var weeklyTrends: some View {
        VStack(spacing: 16) { ForEach(week.charts) { c in trendCard(c.title, c.place) { c.content } } }
    }

    private func trendCard<C: View>(_ title: String, _ place: TrendPlace, @ViewBuilder content: () -> C) -> some View {
        NavigationLink { place.page() } label: {
            VStack(alignment: .leading, spacing: 16) {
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
        }
        .buttonStyle(.plain)
    }

    // MARK: Wateen's own cards

    @ViewBuilder private var moreFromWateen: some View {
        VStack(alignment: .leading, spacing: 16) {
            WSectionTitle(title: "More from Wateen") { EmptyView() }.padding(.horizontal, 4)
            RecoveryCalibration(insights: insights)
            MovedCard(insights: insights)
            UsualTiles(insights: insights)
            StrainRecoveryGuideLink()
        }
    }
}

struct RecoveryCalibration: View {
    @ObservedObject var insights: BandInsights
    var body: some View {
        CalibrationStrip(goal: 3, done: min(insights.baseline.hrvNights, insights.baseline.rhrNights),
                         text: "Wear the band to sleep for %lld more nights to fully calibrate your recovery.")
    }
}

/// What added points to today's score and what took them away.
struct MovedCard: View {
    @ObservedObject var insights: BandInsights
    var corner: CGFloat = 16

    var body: some View {
        let r = insights.recovery
        VStack(alignment: .leading, spacing: 14) {
            Text("What moved it").homeCaps(12)
            if let r {
                ForEach(r.drivers) { d in DriverRow(driver: d) }
                if let t = r.tempDelta, abs(t) >= 0.5 {
                    HStack(alignment: .top, spacing: Spacing.xs) {
                        Image(systemName: "thermometer.medium").foregroundStyle(Palette.caution).accessibilityHidden(true)
                        Text(tr("Skin temperature was %@° from your usual. It isn't part of the score, but a rise can come with illness.", Fmt.signed(t)))
                            .font(.w(.footnote)).foregroundStyle(.wText2)
                    }
                }
                Divider().overlay(.wSeparator)
                Text(r.isOwnMethod
                     ? tr("A normal day for you scores about %lld. The bars show how many points each part added or took away.", r.neutral)
                     : tr("The score shown comes from the method that matched Whoop best in Lab > Scores. The bars show Wateen's own method (%lld), which uses the same inputs.", r.ownScore))
                    .font(.w(.caption)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                PendingNote(text: insights.calibrationNightsLeft > 0
                            ? tr("Learning your baseline: %lld more nights before your first score.", insights.calibrationNightsLeft)
                            : "Your recovery score needs a few nights with the band to learn your baseline HRV and resting heart rate.")
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

/// Your usual ranges, and how many nights they come from.
struct UsualTiles: View {
    @ObservedObject var insights: BandInsights

    var body: some View {
        HStack(spacing: Spacing.xs) {
            StatTile(value: usualHRV, label: "HRV range")
            StatTile(value: usualRHR, label: "Resting HR range")
            StatTile(value: "\(insights.baseline.nights)", label: "Nights used")
        }
    }

    private var usualHRV: String? {
        insights.baseline.lnRMSSD.map { tr("%lld–%lld ms", Int(exp($0.mean - $0.sd).rounded()), Int(exp($0.mean + $0.sd).rounded())) }
    }

    private var usualRHR: String? {
        insights.baseline.restingHR.map { tr("%lld–%lld bpm", Int(($0.mean - $0.sd).rounded()), Int(($0.mean + $0.sd).rounded())) }
    }
}

/// WHOOP's big ring in the recovery colour: wordmark, the score with a small %, caps label.
struct RecoveryRing: View {
    let score: Int?
    var body: some View {
        WDial(progress: score.map { Double($0) / 100 }, color: score.map { Palette.recovery(score: $0) } ?? Palette.track,
              size: 244, lineWidth: 16) {
            VStack(spacing: 0) {
                WateenNameView(size: 16).foregroundStyle(.wText2)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityHidden(true)
                DialNumber(value: score.map(String.init), unit: "%", size: 66).padding(.top, 2)
                Text("Recovery").homeCaps(12.5).padding(.top, 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Recovery"))
        .accessibilityValue(score.map { Fmt.percent(Double($0)) } ?? tr("No score yet"))
    }
}

/// "BEHAVIOR INSIGHTS  >": what you logged yesterday that may have moved today's numbers.
struct BehaviorInsightsCard: View {
    let chips: [String]
    @State private var journal = false
    var body: some View {
        Button { journal = true } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "lightbulb").font(.w(18)).foregroundStyle(.wText2).accessibilityHidden(true)
                    Text("Behavior insights").homeCaps(12)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.w(15, .medium)).foregroundStyle(.wText2)
                }
                Text("Some of what you did yesterday may have moved today's recovery.")
                    .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                FlowChips(chips: chips)
            }
            .padding(.horizontal, 16).padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $journal) { JournalView() }
    }
}

private struct FlowChips: View {
    let chips: [String]
    var body: some View {
        FlowLayout(spacing: 10) {
            ForEach(chips, id: \.self) { c in
                HStack(spacing: 8) {
                    Image(systemName: "hourglass").font(.w(12, .semibold)).accessibilityHidden(true)
                    Text(c).font(.w(15, .medium)).lineLimit(1)
                }
                .foregroundStyle(.wText)
                .padding(.horizontal, 14).frame(height: 38)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.textPrimary.opacity(0.22), lineWidth: 1.5))
            }
        }
    }
}

/// WHOOP's plain outlined (i) at the top right, without iOS 26's glass capsule behind it.
struct PageGuideButton<Destination: View>: ViewModifier {
    let label: String
    @ViewBuilder let destination: () -> Destination

    private var link: some View {
        NavigationLink { destination() } label: {
            Image(systemName: "info").font(.w(15, .semibold)).foregroundStyle(.wText2)
                .frame(width: 30, height: 30)
                .overlay(Circle().stroke(Palette.textSecondary, lineWidth: 1.5))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(tr(label))
    }

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.toolbar { ToolbarItem(placement: .topBarTrailing) { link }.sharedBackgroundVisibility(.hidden) }
        } else {
            content.toolbar { ToolbarItem(placement: .topBarTrailing) { link } }
        }
    }
}

// MARK: - The (i) page: Wateen's own explanation of its recovery score

struct RecoveryGuideView: View {
    @State private var method = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                heading("What is recovery?")
                para("A morning reading of how ready your body is for the day. Wateen compares last night with your own usual, never with other people.")
                para("It doesn't tell you how much to train. It shows how well your body is coping with everything that loads it: training, work, worry, illness and short nights.")
                para("Sleep matters a lot, but it isn't everything. Food, water, a late meal, travel or a stressful day can all show up here, so a good night can still bring a low score, and the other way round.")

                heading("What do the colours mean?").padding(.top, 14)
                RecoveryScaleGauge().frame(width: 270, height: 270).frame(maxWidth: .infinity)
                para("Recovery runs from 1 to 99%:")
                range("Green (67% and up)", "Your body is well recovered. A hard day is a reasonable choice.", Palette.recoveryHigh)
                range("Yellow (34–66%)", "Your body is holding steady. A normal day is fine; listen to how you feel before going all out.", Palette.recoveryMid)
                range("Red (33% and under)", "Your body is working to recover. A lighter day, more water and an early night will help.", Palette.recoveryLow)

                heading("How does Wateen work it out?").padding(.top, 14)
                InputsGraphic().frame(maxWidth: .infinity).padding(.vertical, 10)
                para("Once the band has a few nights of your sleep, Wateen knows your usual numbers. Each morning it checks how far last night sat from them:")
                sub("Heart rate variability (HRV)", "The small changes in time between heartbeats while you sleep. Higher than your usual is a good sign. It counts the most.")
                sub("Resting heart rate", "Your lowest steady heart rate during sleep. Lower than your usual is a good sign.")
                sub("Sleep against your need", "How much of tonight's sleep need you got. Short nights pull the score down.")
                para("Respiratory rate and skin temperature are shown beside the score but don't change it. A sudden change in either can be an early sign of illness.")

                heading("How do I raise my recovery?").padding(.top, 14)
                HabitsGrid().frame(maxWidth: .infinity).padding(.vertical, 10)
                para("Sleep is the biggest lever: go to bed at a steady time and give yourself enough hours for your need.")
                para("Drink enough water through the day, keep dinner light and at least three hours before bed, and leave shisha, cigarettes and late caffeine out of the evening.")
                para("Log your evenings in the Journal. After a few weeks, Wateen can show which habits move your recovery most.")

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
        .toolbar { ToolbarItem(placement: .principal) { Text("Recovery").homeCaps(14).accessibilityAddTraits(.isHeader) } }
        .sheet(isPresented: $method) {
            MetricInfoSheet(id: .recovery, personal: nil).presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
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
    private func range(_ title: String, _ text: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr(title).displayDigits).font(.w(17, .medium)).foregroundStyle(color)
            para(text)
        }
    }
}

/// Three inputs feeding one ring.
private struct InputsGraphic: View {
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 34) {
                ForEach(["waveform.path.ecg", "heart", "moon"], id: \.self) {
                    Image(systemName: $0).font(.w(30, .light)).foregroundStyle(.wText)
                }
            }
            Image(systemName: "chevron.compact.down").font(.w(22)).foregroundStyle(.wText3)
            WDial(progress: 0.78, color: Palette.recoveryHigh, size: 96, lineWidth: 8) { WateenMarkView(size: 26) }
        }
        .accessibilityHidden(true)
    }
}

/// Habits that help (up) and hurt (down), from Wateen's Journal.
private struct HabitsGrid: View {
    private let items: [(String, Bool)] = [
        ("book", true), ("fork.knife", false), ("moon.zzz", true),
        ("smoke", false), ("drop", true), ("iphone", false),
        ("figure.walk", true), ("airplane", false), ("wind", true),
    ]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(84), spacing: 26), count: 3), spacing: 24) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                Image(systemName: it.0).font(.w(40, .light)).foregroundStyle(.wText3)
                    .frame(width: 64, height: 64)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: it.1 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                            .font(.w(11)).foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(it.1 ? RecoveryColors.up : RecoveryColors.down, in: RoundedRectangle(cornerRadius: 3))
                            .offset(x: 10, y: 4)
                    }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// One input to recovery as a bar pushing left (lower) or right (higher).
struct DriverRow: View {
    let driver: RecoveryScore.Driver

    static func title(_ k: RecoveryScore.Driver.Kind) -> String {
        switch k {
        case .hrv: "HRV"
        case .restingHR: "Resting HR"
        case .sleep: "Sleep vs need"
        }
    }

    private var detail: String {
        let z = driver.z
        switch driver.kind {
        case .hrv: return z >= 0.5 ? "Higher than usual" : z <= -0.5 ? "Lower than usual" : "About usual"
        case .restingHR: return z <= -0.5 ? "Lower than usual" : z >= 0.5 ? "Higher than usual" : "About usual"
        case .sleep: return z >= 0.5 ? "Enough sleep" : z <= -0.5 ? "Short of your need" : "A little short"
        }
    }

    var body: some View {
        let pts = driver.points
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(tr(Self.title(driver.kind))).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                Text(tr(detail)).font(.w(.caption)).foregroundStyle(.wText2)
                Spacer()
                Text(Fmt.signed(pts, 0)).font(.w(.subheadline, .semibold)).monospacedDigit()
                    .foregroundStyle(pts >= 0 ? Palette.recovery : Palette.alert)
            }
            GeometryReader { g in
                let half = g.size.width / 2
                let w = min(half, half * CGFloat(abs(pts)) / 25)
                ZStack(alignment: .leading) {
                    Capsule().fill(.wTrack)
                    Rectangle().fill(.wText3).frame(width: 1).offset(x: half)
                    Capsule().fill(pts >= 0 ? Palette.recovery : Palette.alert)
                        .frame(width: max(4, w))
                        .offset(x: pts >= 0 ? half : half - max(4, w))
                }
            }
            .frame(height: 8)
            .environment(\.layoutDirection, .leftToRight)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr(Self.title(driver.kind)) + "، " + tr(detail))
        .accessibilityValue(tr("%@ points", Fmt.signed(pts, 0)))
    }
}
