import SwiftUI
import WateenCore

// MARK: - Strain page, laid out like WHOOP's
//
// Top to bottom: TODAY bar with (i) to the strain guide, the big ring with today's
// target band and tick, four rows (zones 1-3, zones 4-5, strength activity time,
// steps) with today over the last 30 days, then Weekly Trends (strain, zones 1-3,
// zones 4-5, steps, calories, strength time; each opens its Trend View). Wateen's own cards
// (target and workout planner, activities, movement, zones) follow under "More from
// Wateen". Every number comes from Wateen's existing methods (StrainScore,
// WorkoutDetector, StrainPlanner); this file only lays them out. Explainer text is
// Wateen's own. Wateen reads heart rate only, so there is no muscular load.

/// One day's heart-rate zones and workouts, read from the band's records.
struct StrainDay: Sendable {
    let day: Date
    var zones: [Double]?
    var workouts: [DetectedWorkout] = []
}

enum StrainLoader {
    struct Inputs: Sendable {
        let restingHR: Double
        let age: Int
        let female: Bool
        let zones: HeartZones?
    }

    @MainActor static func inputs() -> Inputs {
        let i = BandInsights.shared
        return Inputs(restingHR: i.baseline.effortRestingHR ?? i.night?.effortRestHR ?? 60, age: SettingsKey.age,
                      female: (UserDefaults.standard.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue,
                      zones: i.zones)
    }

    /// The `count` calendar days before today, oldest first. Call off the main thread.
    static func days(_ count: Int, now: Date, _ x: Inputs) -> [StrainDay] {
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: now)
        return (1...count).reversed().compactMap { back in
            guard let d = cal.date(byAdding: .day, value: -back, to: today),
                  let e = cal.date(byAdding: .day, value: 1, to: d) else { return nil }
            let epochs = Epoch.build(from: BandStore.shared.records(from: d, to: e))
            guard epochs.contains(where: { $0.bpm != nil }) else { return StrainDay(day: d) }
            let s = StrainScore(epochs: epochs, restingHR: x.restingHR, age: x.age, female: x.female, zones: x.zones)
            let w = WorkoutDetector.detect(epochs, restingHR: x.restingHR, age: x.age, female: x.female, zones: x.zones)
            return StrainDay(day: d, zones: s.zoneMinutes, workouts: w)
        }
    }

    /// Minutes of strength training on a day: detected workouts typed as strength, and ones you added.
    @MainActor static func strengthMinutes(_ workouts: [DetectedWorkout], on day: Date) -> Double {
        let cal = Fmt.calendar
        let detected = workouts.filter { isStrength(WorkoutTypeGuess.type(for: $0)) }.reduce(0) { $0 + $1.minutes }
        let manual = ActivityStore.manual.filter { cal.isDate($0.start, inSameDayAs: day) && isStrength(ActivityType.find($0.type)) }
            .reduce(0) { $0 + $1.minutes }
        return detected + manual
    }

    private static func isStrength(_ t: ActivityType?) -> Bool {
        guard let t else { return false }
        return t.group == .strength || t.id == "gym"
    }
}

enum StrainLevel {
    /// Light under 10, moderate 10-14, strenuous 14-18, all out 18 and up.
    static func word(_ s: Double) -> String {
        s >= 18 ? "All out" : s >= 14 ? "Strenuous" : s >= 10 ? "Moderate" : "Light"
    }
}

struct StrainView: View {
    /// An earlier day from Home's day pager; nil for today.
    var past: PastDay? = nil
    @ObservedObject private var insights = BandInsights.shared
    @State private var history: [StrainDay] = []
    @State private var strainSeries: [TrendPoint] = []
    @State private var stepSeries: [TrendPoint] = []
    @State private var calSeries: [TrendPoint] = []

    var body: some View { bodyCore.featureIntro(.sv) }

    @AppStorage(StrainTarget.onKey) private var targetOn = true
    @AppStorage(StrainTarget.goalKey) private var ownGoal = 0.0
    @State private var showTarget = false
    @AppStorage(NewDesign.key) private var newDesign = true

    /// From Recovery, else your own goal (Strain Target sheet); none when switched off.
    private var target: ClosedRange<Double>? {
        guard targetOn else { return nil }
        if let past { return past.recoveryValue.map { StrainPlanner.target(recovery: $0) } }
        if let r = insights.recovery { return StrainPlanner.target(recovery: r.score) }
        return ownGoal > 0 ? max(0, ownGoal - 0.5)...min(21, ownGoal + 0.5) : nil
    }

    private var dayTitle: String {
        past.map { $0.label.wFormatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) } ?? tr("Today")
    }

    @ViewBuilder private var bodyCore: some View {
        let shown = past.map { $0.strainValue } ?? insights.strain?.strain
        ScrollView {
            Group { if newDesign { AnyView(newer(shown)) } else { AnyView(earlier(shown)) } }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Text(dayTitle).homeCaps(14).accessibilityAddTraits(.isHeader) }
        }
        .modifier(PageGuideButton(label: "About strain") { StrainGuideView() })
        .pageCoach(.strain, past: past)
        .onAppear { if past == nil { insights.refresh() } }
        .task(id: insights.updated) { await load() }
    }

    /// Tap the ring for WHOOP's Strain Target sheet.
    private func ring(_ shown: Double?) -> some View {
        Button { showTarget = true } label: {
            StrainRing(strain: shown, target: target).frame(maxWidth: .infinity).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(past != nil)
        .accessibilityHint(tr("Opens Strain target"))
        .padding(.top, 8)
        .sheet(isPresented: $showTarget) { StrainTargetView() }
    }

    private func earlier(_ shown: Double?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ring(shown)
            contributors.padding(.top, 30)

            if !weekDays.isEmpty {
                WSectionTitle(title: "Weekly Trends") { EmptyView() }.padding(.top, 34).padding(.horizontal, 4)
                weeklyTrends.padding(.top, 10)
            }

            if let past {
                pastActivities(past).padding(.top, 34)
            } else {
                MoreFromWateenStrain(target: target).padding(.top, 34)
            }
        }
    }

    /// The new design: the day in a sentence, the target, a tile for each part, then one weekly chart at a time.
    private func newer(_ shown: Double?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ring(shown)
            PageSays(sentence: .strain(shown, target: target, today: past == nil))
            VStack(spacing: 12) {
                if past == nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Today's target")).homeCaps(12)
                        StrainTargetParts(target: target)
                            .font(.w(16)).foregroundStyle(.wText).fixedSize(horizontal: false, vertical: true)
                    }
                    .newCard()
                }
                tiles
                if past == nil { StrainCalibration() }
            }
            .padding(.top, 24)

            PageHead(title: "Activities")
            if let past { pastList(past) } else { ActivitiesCard(workouts: insights.workouts) }

            if !weekDays.isEmpty {
                PageHead(title: "Weekly Trends")
                WeekCard(charts: charts)
            }

            VStack(alignment: .leading, spacing: 16) {
                if let past {
                    pastTotals(past)
                } else {
                    ZonesCard(strain: insights.strain, showMax: true)
                    MovementSection()
                    StrainRecoveryGuideLink()
                }
            }
            .padding(.top, 18)
        }
        .ringGlow(shown == nil ? nil : Palette.activity)
    }

    @ViewBuilder private var tiles: some View {
        let zones = weekDays.map(zonesOn)
        TilePair {
            PageTile(title: "HR zones 1-3", place: .zones(.low), tint: ZoneColor.all[1], value: todayZones.map(low),
                     usual: avg(measured.compactMap { $0.zones.map(low) }), week: zones.map { $0.map(low) }) { Fmt.clock(minutes: $0) }
        } b: {
            PageTile(title: "HR zones 4-5", place: .zones(.high), tint: ZoneColor.all[3], value: todayZones.map(high),
                     usual: avg(measured.compactMap { $0.zones.map(high) }), week: zones.map { $0.map(high) }) { Fmt.clock(minutes: $0) }
        }
        TilePair {
            PageTile(title: "Strength activity time", place: .zones(.strength), tint: Palette.activity, value: dayHasStrain ? todayStrength : nil,
                     usual: avg(measured.map { StrainLoader.strengthMinutes($0.workouts, on: $0.day) }), week: weekStrength) { Fmt.clock(minutes: $0) }
        } b: {
            PageTile(title: "Steps", place: .trend(.steps), tint: Palette.activity, value: daySteps.map(Double.init),
                     usual: avg(priorSteps), week: weekSteps, step: 50) { Fmt.number($0) }
        }
    }

    /// An earlier day's activities, each opening its own page, and its totals.
    private func pastActivities(_ d: PastDay) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            WSectionTitle(title: "Activities") { EmptyView() }.padding(.horizontal, 4)
            pastList(d)
            pastTotals(d)
        }
    }

    private func pastTotals(_ d: PastDay) -> some View {
        HStack(spacing: Spacing.xs) {
            StatTile(value: d.kcal.map { Fmt.kcal($0) }, label: "Calories")
            StatTile(value: d.steps.map { Fmt.number($0) }, label: "Steps")
        }
    }

    private func pastList(_ d: PastDay) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if d.workouts.isEmpty {
                PendingNote(text: "No activities were detected on this day.").padding(.horizontal, 4)
            }
            ForEach(d.workouts) { w in
                NavigationLink { ActivityDetailView(detected: w, zones: d.zones) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: WorkoutTypeGuess.type(for: w).symbol).font(.w(17, .semibold)).foregroundStyle(Palette.activity)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(WorkoutTypeGuess.title(for: w)).homeCaps(12)
                            Text("\(w.start.wTime) – \(w.end.wTime)".displayDigits).font(.wNum(12.5)).foregroundStyle(.wText2)
                        }
                        Spacer()
                        Text(Fmt.decimal(w.strain)).font(.wNum(20, .bold)).foregroundStyle(.wText)
                        Image(systemName: "chevron.forward").font(.w(13, .semibold)).foregroundStyle(.wText2)
                    }
                    .padding(14)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func load() async {
        strainSeries = TrendData.series(.strain, days: 31)
        stepSeries = TrendData.series(.steps, days: 31)
        calSeries = TrendData.series(.calories, days: 31)
        let x = StrainLoader.inputs()
        history = await Task.detached(priority: .userInitiated) { StrainLoader.days(30, now: .now, x) }.value
    }

    // MARK: Values

    private var todayZones: [Double]? { past.map { $0.strain?.zoneMinutes } ?? insights.strain?.zoneMinutes }
    private var todayStrength: Double {
        past.map { StrainLoader.strengthMinutes($0.workouts, on: $0.label) } ?? StrainLoader.strengthMinutes(insights.workouts, on: .now)
    }
    private var dayHasStrain: Bool { past.map { $0.strain != nil } ?? (insights.strain != nil) }
    private var daySteps: Int? { past.map { $0.steps } ?? insights.steps }

    private func avg(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }
    private func low(_ z: [Double]) -> Double { z.prefix(3).reduce(0, +) }
    private func high(_ z: [Double]) -> Double { z.suffix(2).reduce(0, +) }
    private var measured: [StrainDay] { history.filter { $0.zones != nil } }

    // MARK: Contributors (WHOOP: four rows under the ring with a notch pointing at it)

    private var priorSteps: [Double] {
        let today = past?.label ?? Fmt.calendar.startOfDay(for: .now)
        return stepSeries.filter { $0.day < today }.map(\.value)
    }

    private var contributors: some View {
        VStack(spacing: 0) {
            row("Heart rate zones 1-3", .zones(.low), symbol: "heart", value: todayZones.map(low),
                avg: measured.isEmpty ? nil : avg(measured.compactMap { $0.zones.map(low) }), step: 0.5) { Fmt.clock(minutes: $0) }
            Divider().overlay(.wSeparator)
            row("Heart rate zones 4-5", .zones(.high), symbol: "heart.fill", value: todayZones.map(high),
                avg: measured.isEmpty ? nil : avg(measured.compactMap { $0.zones.map(high) }), step: 0.5) { Fmt.clock(minutes: $0) }
            Divider().overlay(.wSeparator)
            row("Strength activity time", .zones(.strength), symbol: "dumbbell", value: dayHasStrain ? todayStrength : nil,
                avg: measured.isEmpty ? nil : avg(measured.map { StrainLoader.strengthMinutes($0.workouts, on: $0.day) }), step: 0.5) {
                Fmt.clock(minutes: $0)
            }
            Divider().overlay(.wSeparator)
            row("Steps", .trend(.steps), symbol: "shoeprints.fill", value: daySteps.map(Double.init), avg: avg(priorSteps), step: 50) {
                Fmt.number($0)
            }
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
    private func row(_ title: String, _ target: TrendPlace, symbol: String, value: Double?, avg: Double?, step: Double,
                     fmt: @escaping (Double) -> String) -> some View {
        NavigationLink { target.page(month: true) } label: { HStack(spacing: 12) {
            Image(systemName: symbol).font(.w(16)).foregroundStyle(.wText2).frame(width: 24)
            Text(tr(title)).homeCaps(11.3).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            if let value {
                // More activity than usual is shown green, less orange.
                VersusValue.make(value, avg, higherIsBetter: true, step: step, fmt: fmt)
                    .scaleEffect(0.8, anchor: .trailing)
            } else {
                Text("—").font(.w(24, .bold)).foregroundStyle(.wText3)
            }
        }
        .frame(height: 76)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine) }
        .buttonStyle(.plain)
        .accessibilityHint(tr("Trend view"))
    }

    // MARK: Weekly trends

    /// The last 7 days, today last.
    private var weekDays: [Date] {
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: .now)
        guard insights.strain != nil || strainSeries.contains(where: { $0.day > cal.date(byAdding: .day, value: -7, to: today)! }) else { return [] }
        return (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    private func zonesOn(_ d: Date) -> [Double]? {
        if Fmt.calendar.isDateInToday(d) { return todayZones }
        return history.first { $0.day == d }?.zones
    }

    /// A number for each of the week's days, today as the page shows it.
    private func weekly(_ series: [TrendPoint], today: Double?) -> [Double?] {
        let by = Dictionary(series.map { ($0.day, $0.value) }, uniquingKeysWith: { _, b in b })
        return weekDays.map { Fmt.calendar.isDateInToday($0) ? today ?? by[$0] : by[$0] }
    }
    private var weekSteps: [Double?] { weekly(stepSeries, today: insights.steps.map(Double.init)) }
    private var weekStrength: [Double?] {
        weekDays.map { d in
            if Fmt.calendar.isDateInToday(d) { return insights.strain == nil ? nil : todayStrength }
            return history.first { $0.day == d }.flatMap { $0.zones == nil ? nil : StrainLoader.strengthMinutes($0.workouts, on: d) }
        }
    }

    private var charts: [WeekChart] {
        let days = weekDays
        let zones = days.map(zonesOn)
        let cals = weekly(calSeries, today: insights.burn?.totalKcal)
        var out = [
            WeekChart("Strain", "Strain", .strain) {
                WeekBars(days: days, max: 21, values: weekly(strainSeries, today: insights.strain?.strain), label: { Fmt.decimal($0) }, tint: { _, _ in Palette.activity })
            },
            WeekChart("HR zones 1-3", "HR zones 1-3", .zones(.low)) { stacks(days, zones, [0, 1, 2]) },
            WeekChart("HR zones 4-5", "HR zones 4-5", .zones(.high)) { stacks(days, zones, [3, 4]) },
            WeekChart("Steps", "Steps", .steps) {
                WeekBars(days: days, max: nil, values: weekSteps, label: { Fmt.number($0) }, tint: { _, _ in Palette.activity })
            },
        ]
        if cals.contains(where: { $0 != nil }) {
            out.append(WeekChart("Calories", "Calories", .calories) {
                WeekBars(days: days, max: nil, values: cals, label: { Fmt.number($0) }, tint: { _, _ in Palette.activity })
            })
        }
        out.append(WeekChart("Strength activity time", "Strength", .zones(.strength)) {
            WeekBars(days: days, max: nil, values: weekStrength, label: { Fmt.clock(minutes: $0) }, tint: { _, _ in Palette.activity })
        })
        return out
    }

    private func stacks(_ days: [Date], _ zones: [[Double]?], _ which: [Int]) -> some View {
        VStack(alignment: .trailing, spacing: 10) {
            HStack(spacing: 14) { ForEach(which, id: \.self) { i in key(ZoneColor.all[i], "Zone \(i + 1)") } }
            WeekStacks(days: days, stacks: zones.map { z in z.map { z in which.map { (z[$0], ZoneColor.all[$0]) } } },
                       label: { s in Fmt.clock(minutes: s.reduce(0) { $0 + $1.0 }) }, fill: false)
        }
    }

    private var weeklyTrends: some View {
        VStack(spacing: 16) { ForEach(charts) { c in card(c.title, c.place) { c.content } } }
    }

    @ViewBuilder private func card<C: View>(_ title: String, _ target: TrendPlace, @ViewBuilder content: () -> C) -> some View {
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
        NavigationLink { target.page() } label: { box }.buttonStyle(.plain)
    }

    private func key(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 12, height: 12)
            Text(tr(title)).homeCaps(10.5)
        }
    }
}

/// WHOOP's big strain ring: wordmark, the strain, caps label; today's target as a band with a tick.
private struct StrainRing: View {
    let strain: Double?
    let target: ClosedRange<Double>?
    var body: some View {
        WDial(progress: strain.map { $0 / 21 }, color: Palette.activity, size: 244, lineWidth: 16,
              band: target.map { ($0.lowerBound / 21)...($0.upperBound / 21) },
              tick: target.map { ($0.lowerBound + $0.upperBound) / 2 / 21 }) {
            VStack(spacing: 0) {
                WateenNameView(size: 16).foregroundStyle(.wText2)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityHidden(true)
                DialNumber(value: strain.map { Fmt.decimal($0) }, size: 66).padding(.top, 2)
                Text("Strain").homeCaps(12.5).padding(.top, 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Strain"))
        .accessibilityValue(strain.map { tr("%@ of 21", Fmt.decimal($0)) } ?? tr("No band data yet"))
    }
}

// MARK: - Wateen's own cards

private struct MoreFromWateenStrain: View {
    let target: ClosedRange<Double>?
    @ObservedObject private var insights = BandInsights.shared

    var body: some View {
        let strain = insights.strain
        VStack(alignment: .leading, spacing: 16) {
            WSectionTitle(title: "More from Wateen") { EmptyView() }.padding(.horizontal, 4)

            StrainCalibration()

            AICard(title: "Today's target") { StrainTargetParts(target: target) }

            HStack(spacing: Spacing.xs) {
                StatTile(value: insights.burn.map { Fmt.kcal($0.totalKcal) }, label: "Calories burned")
                StatTile(value: strain.map { Fmt.bpm($0.maxHR) }, label: "Max HR used")
            }

            SectionHeader("Activities")
            ActivitiesCard(workouts: insights.workouts)

            MovementSection()

            ZonesCard(strain: strain)

            StrainRecoveryGuideLink()
        }
    }
}

private struct StrainCalibration: View {
    @ObservedObject private var insights = BandInsights.shared
    var body: some View {
        CalibrationStrip(goal: 3, done: min(insights.baseline.hrvNights, insights.baseline.rhrNights),
                         text: "Wear the band to sleep for %lld more nights to get your personal daily strain target.")
    }
}

/// Where today's target comes from, the bar, and the ways to change or reach it.
private struct StrainTargetParts: View {
    let target: ClosedRange<Double>?
    @ObservedObject private var insights = BandInsights.shared
    @State private var showPlan = false
    @State private var showTargetSheet = false
    @AppStorage(StrainTarget.onKey) private var targetOn = true

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                ClaimChip(kind: .estimate)
                Text(targetLine)
            }
            if let target {
                TargetBar(strain: insights.strain?.strain ?? 0, target: target).padding(.top, Spacing.xs)
            }
            HStack(spacing: 10) {
                Button { showTargetSheet = true } label: { Text("Strain target").frame(maxWidth: .infinity) }
                Button { showPlan = true } label: { Text("Plan a workout").frame(maxWidth: .infinity) }
            }
            .buttonStyle(SecondaryButtonStyle())
            .padding(.top, Spacing.xs)
        }
        .sheet(isPresented: $showPlan) { StrainPlanSheet() }
        .sheet(isPresented: $showTargetSheet) { StrainTargetView() }
    }

    private var targetText: String? {
        target.map { Fmt.decimal($0.lowerBound, 0) + "–" + Fmt.decimal($0.upperBound, 0) }
    }

    /// Says where today's target comes from: Recovery, your own goal, or nothing yet.
    private var targetLine: String {
        let note = tr("Strain is worked out from your heart rate, so it's an estimate.")
        if !targetOn { return tr("The Strain target is off. Switch it on in Strain target.") }
        if let t = targetText {
            return (insights.recovery != nil ? tr("Aim for about %@ today, from your Recovery.", t)
                                             : tr("Aim for about %@ today, your own goal.", t)) + " " + note
        }
        return tr("Your daily Strain target will come from your Recovery once the band has recorded a night. Until then you can set your own goal in Strain target.")
    }
}

/// Minutes in each of the five zones today, with the bpm ranges and a link to edit them.
private struct ZonesCard: View {
    let strain: StrainScore?
    var showMax = false
    @ScaledMetric(relativeTo: .footnote) private var labelWidth: CGFloat = 62
    @ScaledMetric(relativeTo: .footnote) private var valueWidth: CGFloat = 52
    @ObservedObject private var insights = BandInsights.shared
    private let names = ["Zone 1", "Zone 2", "Zone 3", "Zone 4", "Zone 5"]
    private let fallback = ["50–60%", "60–70%", "70–80%", "80–90%", "90–100%"]

    var body: some View {
        let maxZone = max(1, strain?.zoneMinutes.max() ?? 1)
        VStack(alignment: .leading, spacing: Spacing.xs) {
            SectionHeader(title: "Heart rate zones") {
                NavigationLink { HeartZonesView() } label: { Text("Edit").font(.w(.footnote, .semibold)) }
            }
            Card {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    ForEach(0..<5, id: \.self) { i in
                        let minutes = strain?.zoneMinutes[i]
                        HStack(spacing: Spacing.s) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(tr(names[i])).font(.w(.footnote)).foregroundStyle(.wText)
                                Text(range(i)).font(.w(.caption2)).foregroundStyle(.wText2)
                            }
                            .frame(width: labelWidth, alignment: .leading)
                            GeometryReader { g in
                                Capsule().fill(.wTrack)
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(ZoneColor.all[i]).frame(width: max(8, g.size.width * CGFloat((minutes ?? 0) / maxZone)))
                                    }
                            }
                            .frame(height: 8)
                            Text(minutes.map { Fmt.minutes($0) } ?? "—").font(.w(.footnote, .semibold)).monospacedDigit()
                                .foregroundStyle(minutes == nil ? Palette.textTertiary : Palette.textPrimary).frame(width: valueWidth, alignment: .trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(tr(names[i]) + "، " + range(i))
                        .accessibilityValue(minutes.map { Fmt.minutes($0) } ?? "—")
                    }
                    if showMax, let strain {
                        Divider().overlay(.wSeparator)
                        HStack {
                            Text("Max HR used").foregroundStyle(.wText2)
                            Spacer()
                            Text(Fmt.bpm(strain.maxHR)).font(.w(.footnote, .semibold)).foregroundStyle(.wText)
                        }
                        .font(.w(.footnote))
                        .accessibilityElement(children: .combine)
                    }
                    if strain == nil { PendingNote(text: "Minutes in each zone, from your heart-rate reserve (max minus resting).") }
                }
            }
        }
    }

    /// "122–134 bpm" once zones are known, else the share of heart-rate reserve.
    private func range(_ i: Int) -> String {
        guard let z = insights.zones else { return fallback[i].displayDigits }
        return tr("%lld–%lld bpm", Int(z.lowerBounds[i]), Int(z.upperBounds[i]))
    }
}

// MARK: - The (i) page: Wateen's own explanation of strain

struct StrainGuideView: View {
    @State private var method = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                heading("What is strain?")
                para("How much work your heart did today, on a scale from 0 to 21. Wateen adds up every minute your heart rate sits above resting, from the moment the day starts, so walking to the mosque, a busy day at work and a workout all count.")
                para("Wateen reads heart rate only. Lifting weights counts as far as it raises your heart rate; the load on your muscles and joints isn't measured.")
                para("The scale gets harder to climb the higher you go. Going from 4 to 8 takes far less than going from 16 to 20.")

                heading("What do the numbers mean?").padding(.top, 14)
                StrainScaleBar().padding(.vertical, 12)
                level("Light (0–9.9)", "Easy on the body. Days like this help you recover.")
                level("Moderate (10–13.9)", "Enough to build fitness without making recovery hard.")
                level("Strenuous (14–17.9)", "Builds fitness, but your body will need more time to recover tomorrow.")
                level("All out (18–21)", "A very big day. Good for occasional peaks; too many in a row raise the risk of injury and illness.")

                heading("Day strain and workouts").padding(.top, 14)
                para("Day strain is everything from the start of your day until now, sleep included. That's why it isn't zero when you wake up.")
                para("When the band sees a workout, it gets its own strain number, worked out the same way over just that stretch. A workout's strain and the day's don't simply add up, because the scale curves.")
                para("Strain is personal: it uses your own resting and maximum heart rate. The same run can be light for one person and hard for another.")

                heading("How do I use today's target?").padding(.top, 14)
                TargetExamples().padding(.vertical, 12)
                para("Each morning Wateen turns your recovery into a strain range for the day. A higher recovery gives a higher range. Staying inside it lets you train without digging a hole you can't sleep off.")
                para("Plan a workout on the Strain page to see how long and how hard to go to land in your range.")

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
        .toolbar { ToolbarItem(placement: .principal) { Text("Strain").homeCaps(14).accessibilityAddTraits(.isHeader) } }
        .sheet(isPresented: $method) {
            MetricInfoSheet(id: .strain, personal: nil).presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
    }

    private func heading(_ s: String) -> some View {
        Text(tr(s)).font(.w(26, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
    }
    private func para(_ s: String) -> some View {
        Text(tr(s)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
    }
    private func level(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr(title).displayDigits).font(.w(17, .medium)).foregroundStyle(.wText)
            para(text)
        }
    }
}

/// 0-21 bar in four parts, darker blue to lighter, with an icon over each part.
private struct StrainScaleBar: View {
    private let parts: [(from: Double, to: Double, symbol: String, opacity: Double)] = [
        (0, 10, "figure.mind.and.body", 0.45), (10, 14, "figure.walk", 0.62), (14, 18, "figure.run", 0.8), (18, 21, "figure.run.circle", 1),
    ]
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .topLeading) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    let x0 = w * p.from / 21, x1 = w * p.to / 21
                    Image(systemName: p.symbol).font(.w(22)).foregroundStyle(.wText)
                        .position(x: (x0 + x1) / 2, y: 14)
                    Capsule().fill(Palette.activity.opacity(p.opacity)).frame(width: max(4, x1 - x0 - 3), height: 9)
                        .position(x: (x0 + x1) / 2, y: 44)
                    Text(Fmt.decimal(p.from, 0)).font(.w(12.5, .semibold)).foregroundStyle(.wText2)
                        .fixedSize().position(x: max(8, x0 + 8), y: 66)
                }
                Text(Fmt.decimal(21, 0)).font(.w(12.5, .semibold)).foregroundStyle(.wText2)
                    .fixedSize().position(x: w - 8, y: 66)
            }
        }
        .frame(height: 76)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// Today's target at 25, 50 and 75% recovery, from Wateen's own planner.
private struct TargetExamples: View {
    var body: some View {
        let rows = [25, 50, 75].map { ($0, StrainPlanner.target(recovery: $0)) }
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(rows, id: \.0) { r, t in
                VStack(spacing: 8) {
                    Text(Fmt.decimal(t.lowerBound, 0) + "–" + Fmt.decimal(t.upperBound, 0))
                        .font(.wNum(18, .bold)).monospacedDigit().foregroundStyle(Palette.activity)
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 3).fill(Palette.activity.opacity(0.22)).frame(width: 30, height: 150 * t.upperBound / 21)
                        RoundedRectangle(cornerRadius: 3).fill(Palette.activity).frame(width: 30, height: 150 * t.lowerBound / 21)
                    }
                    .frame(height: 150, alignment: .bottom)
                    Rectangle().fill(Palette.recovery(score: r)).frame(height: 3)
                    Text(Fmt.percent(Double(r))).font(.w(15, .bold)).foregroundStyle(Palette.recovery(score: r))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
