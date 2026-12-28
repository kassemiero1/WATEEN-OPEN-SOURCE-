import SwiftUI
import UserNotifications
import WateenCore

// MARK: - Stress Monitor, laid out like WHOOP's
//
// TODAY bar with day arrows and a gear (settings), the 0-3 dial with its (i), the 24-hour
// line with sleep shaded and a zoom, then Total day / Non activity / Sleep cards (today
// against the 7 days before, SEE TRENDS), breathing sessions, and How it works (hideable).
// Numbers come from StressMonitor (WateenCore) over the band's stored records; this file
// only lays them out. "Activity" is what WorkoutDetector finds in the same records.

// MARK: Data

/// Minutes in each stress level (a point every minute).
struct StressLevels: Sendable, Equatable {
    var low = 0.0, medium = 0.0, high = 0.0
    var total: Double { low + medium + high }

    mutating func add(_ v: Double) {
        let m = StressMonitor.step / 60
        if v >= 2 { high += m } else if v >= 1 { medium += m } else { low += m }
    }

    static func average(_ xs: [StressLevels]) -> StressLevels? {
        let has = xs.filter { $0.total > 0 }
        guard !has.isEmpty else { return nil }
        let n = Double(has.count)
        return StressLevels(low: has.map(\.low).reduce(0, +) / n, medium: has.map(\.medium).reduce(0, +) / n,
                            high: has.map(\.high).reduce(0, +) / n)
    }
}

enum StressPart: String, CaseIterable, Identifiable, Sendable {
    case total, nonActivity, sleep
    var id: String { rawValue }

    var title: String {
        switch self {
        case .total: "Total day"
        case .nonActivity: "Non activity"
        case .sleep: "Sleep"
        }
    }

    var trendTitle: String {
        switch self {
        case .total: "Total day stress"
        case .nonActivity: "Non activity stress"
        case .sleep: "Sleep stress"
        }
    }

    var about: String {
        switch self {
        case .total: "Stress through the whole day, sleep and activities included."
        case .nonActivity: "Stress outside sleep and activities, the ones the band finds and the ones you log."
        case .sleep: "Stress while you slept."
        }
    }

    var symbol: String {
        switch self {
        case .total: "gauge.with.needle"
        case .nonActivity: "figure.stand"
        case .sleep: "moon"
        }
    }
}

/// One stretch of time: its stress points, and when you slept or were active.
struct StressSpan: Sendable {
    let start: Date
    let end: Date
    var points: [StressPoint] = []
    var sleep: [ClosedRange<Date>] = []
    var activity: [ClosedRange<Date>] = []

    /// - Parameter from: count only from here (today: since you fell asleep, Whoop's day).
    func levels(_ part: StressPart, from: Date? = nil) -> StressLevels {
        var out = StressLevels()
        for p in points {
            guard let v = p.value, from.map({ p.time >= $0 }) ?? true else { continue }
            let asleep = sleep.contains { $0.contains(p.time) }
            switch part {
            case .total: out.add(v)
            case .sleep: if asleep { out.add(v) }
            case .nonActivity: if !asleep && !activity.contains(where: { $0.contains(p.time) }) { out.add(v) }
            }
        }
        return out
    }

    var latest: StressPoint? { points.last { $0.value != nil } }
    var average: Double? { Stats.mean(points.compactMap(\.value)) }

    /// With newer live points added after the last one loaded.
    func adding(_ live: [StressPoint]) -> StressSpan {
        let last = points.last?.time ?? .distantPast
        var s = self
        s.points += live.filter { $0.time > last && $0.time >= start }
        return s
    }
}

enum StressLoader {
    struct Inputs: Sendable {
        let restingHR: Double
        let lnRMSSD: Double
        let age: Int
        let female: Bool
        let zones: HeartZones?
        let nights: [SleepNight]
        /// Activities you logged or recorded (workouts, Strength Trainer sessions).
        var logged: [ClosedRange<Date>] = []
    }

    @MainActor static func inputs() -> Inputs? {
        let i = BandInsights.shared
        guard let ln = i.baseline.lnRMSSD?.mean else { return nil }
        return Inputs(restingHR: i.baseline.effortRestingHR ?? i.night?.effortRestHR ?? 60, lnRMSSD: ln, age: SettingsKey.age,
                      female: (UserDefaults.standard.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue,
                      zones: i.zones, nights: BandStore.shared.nights().filter { !$0.isImported },
                      logged: ActivityStore.manual.filter { $0.minutes > 0 }.map { $0.start...$0.start.addingTimeInterval($0.minutes * 60) })
    }

    /// Reads the band's records for one stretch. Call off the main thread.
    static func span(_ start: Date, _ end: Date, _ x: Inputs) -> StressSpan {
        let epochs = Epoch.build(from: BandStore.shared.records(from: start, to: end))
        var s = StressSpan(start: start, end: end)
        guard !epochs.isEmpty else { return s }
        s.points = StressMonitor.day(epochs, restingHR: x.restingHR, baselineLnRMSSD: x.lnRMSSD).points
        s.sleep = x.nights.filter { $0.outOfBed > start && $0.inBed < end }.map { $0.inBed...$0.outOfBed }
        // Non-activity stress leaves out both the workouts the band found and the ones you logged.
        s.activity = WorkoutDetector.detect(epochs, restingHR: x.restingHR, age: x.age, female: x.female, zones: x.zones)
            .map { $0.start...$0.end }
            + x.logged.filter { $0.upperBound > start && $0.lowerBound < end }
        return s
    }

    /// The calendar days ending `days` days back, oldest first (today so far last).
    static func days(_ count: Int, endingOn day: Date, now: Date, _ x: Inputs) -> [StressSpan] {
        let cal = Fmt.calendar
        return (0..<count).reversed().compactMap { back in
            guard let d = cal.date(byAdding: .day, value: -back, to: cal.startOfDay(for: day)),
                  let e = cal.date(byAdding: .day, value: 1, to: d) else { return nil }
            return span(d, min(e, now), x)
        }
    }
}

enum StressColors {
    static let low = Color(light: 0x4F86C6, dark: 0x6FA8DC)
    static let medium = Color(light: 0x1E9E5A, dark: 0x6EEDA5)
    static let high = Color(light: 0xD9821E, dark: 0xF5A73B)
    /// The same levels, dimmed, for the previous 7 days' bar.
    static let lowDim = Color(light: 0x9DB8D6, dark: 0x45607A)
    static let mediumDim = Color(light: 0x8FCBA8, dark: 0x2E7A55)
    static let highDim = Color(light: 0xE8B987, dark: 0x8A6230)

    static func of(_ v: Double) -> Color {
        switch StressMonitor.level(v) {
        case .low: low
        case .medium: medium
        case .high: high
        }
    }

    /// Bottom-to-top colours for a 0-3 line.
    static let line = LinearGradient(stops: [.init(color: high, location: 0), .init(color: medium, location: 0.45),
                                             .init(color: low, location: 1)], startPoint: .top, endPoint: .bottom)
}

// MARK: - The page

struct StressView: View {
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage("stress.howItWorksHidden") private var howHidden = false
    @State private var dayOffset = 0
    @State private var span: StressSpan?
    @State private var previous: [StressSpan] = []
    @State private var loading = false
    @State private var zoom = false
    @State private var settings = false
    /// The minute under your finger on the chart; the dial shows it while you hold.
    @State private var picked: StressPoint?
    @State private var part = StressPart.total
    @AppStorage(NewDesign.key) private var newDesign = true

    var body: some View { bodyCore.featureIntro(.sm) }

    private var shownDay: Date { Fmt.calendar.date(byAdding: .day, value: -dayOffset, to: .now) ?? .now }

    @ViewBuilder private var bodyCore: some View {
        // Today's dial reads live and matches the Home tile; an earlier day shows its average.
        let span = dayOffset == 0 ? self.span?.adding(insights.stress?.points ?? []) : self.span
        let latest = dayOffset == 0 ? [insights.stress?.latest, span?.latest].compactMap { $0 }.max { $0.time < $1.time } : nil
        let dayValue = dayOffset == 0 ? latest?.value : span?.average
        let value = picked?.value ?? dayValue
        let caption = picked.map { $0.readAt().wTime }
            ?? (dayOffset == 0 ? latest.map { $0.readAt().wTime } : (dayValue == nil ? nil : tr("Day average")))
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                dayBar.frame(maxWidth: .infinity).padding(.top, 2)

                // Today's dial says "Calculating" while the band is sending data but the newest reading isn't in yet (WHOOP).
                StressCalculating(latest: latest?.readAt(), active: dayOffset == 0 && picked == nil && insights.baseline.lnRMSSD != nil) { calculating in
                    let dial = StressDial(value: calculating ? nil : value, caption: calculating ? nil : caption, personal: personal, calculating: calculating)
                    if newDesign {
                        // Under a finger the dial follows the line; the light and the words stay with the day.
                        VStack(spacing: 0) {
                            dial
                            if let v = dayValue, !calculating { PageSays(sentence: .stress(v, detail: personal, today: dayOffset == 0)) }
                        }
                        .frame(maxWidth: .infinity)
                        .ringGlow(calculating ? nil : dayValue.map { StressColors.of($0) })
                    } else {
                        dial
                    }
                }
                .frame(maxWidth: .infinity).padding(.top, 22)

                if insights.baseline.lnRMSSD == nil {
                    PendingNote(text: insights.calibrationNightsLeft > 0
                                ? tr("Stress needs your sleeping baseline: %lld more nights with the band.", insights.calibrationNightsLeft)
                                : "Stress appears while you wear the band. It's measured only when you are still.")
                        .padding(.horizontal, 8).padding(.top, 16)
                } else if let span, span.points.contains(where: { $0.value != nil }) {
                    StressDayChart(span: span, now: dayOffset == 0 ? .now : nil, picked: $picked)
                        .frame(height: 190).padding(.top, newDesign ? 0 : 28)
                        .overlay(alignment: .bottomTrailing) {
                            Button { zoom = true } label: {
                                Image(systemName: "plus.magnifyingglass").font(.w(17, .medium)).foregroundStyle(.wText)
                                    .frame(width: 32, height: 32)
                                    .background(Color(light: 0xE6E8EA, dark: 0x000000), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 10).padding(.bottom, 22)
                            .accessibilityLabel(tr("Zoom in"))
                        }
                        .modifier(InNewCard(on: newDesign)).padding(.top, newDesign ? 24 : 0)
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 190).padding(.top, 28)
                } else {
                    PendingNote(text: "A reading every minute while you're wearing the band.")
                        .padding(.horizontal, 8).padding(.top, 16)
                }

                if newDesign {
                    VStack(alignment: .leading, spacing: 0) {
                        Picker(tr("Stress"), selection: $part) {
                            ForEach(StressPart.allCases) { Text(tr($0.title)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        StressPartBody(part: part, day: shownDay, today: span?.levels(part, from: dayOffset == 0 ? insights.day?.start : nil),
                                       before: StressLevels.average(previous.map { $0.levels(part) }))
                    }
                    .padding(.bottom, -8)
                    .newCard()
                    .padding(.top, 12)
                    PageHead(title: "Sessions")
                } else {
                    VStack(spacing: 16) {
                        ForEach(StressPart.allCases) { part in
                            StressPartCard(part: part, day: shownDay, today: span?.levels(part, from: dayOffset == 0 ? insights.day?.start : nil),
                                           before: StressLevels.average(previous.map { $0.levels(part) }))
                        }
                    }
                    .padding(.top, 34)

                    Text("Sessions").homeCaps(12.5, color: Palette.textSecondary).padding(.top, 34).padding(.horizontal, 4)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(BreathKind.allCases) { k in
                            NavigationLink { BreathSessionView(kind: k) } label: { SessionCard(kind: k) }.buttonStyle(.plain)
                        }
                    }
                }
                .scrollClipDisabled()
                .padding(.top, newDesign ? 0 : 10)

                if !howHidden { howItWorks.padding(.top, 30).padding(.horizontal, -16) }

                Text("Stress shows your body's reaction (heart rate up, HRV down). Excitement, caffeine, heat or standing up can raise it too, so it isn't a measure of your feelings.")
                    .font(.w(.caption)).foregroundStyle(.wText2).padding(.top, 24).padding(.horizontal, 4)
            }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Stress monitor").homeCaps(14).accessibilityAddTraits(.isHeader) } }
        .modifier(StressSettingsButton(open: $settings))
        .sheet(isPresented: $zoom) { if let span { StressZoomSheet(span: span, now: dayOffset == 0 ? .now : nil) } }
        .sheet(isPresented: $settings) { StressSettingsSheet() }
        .pageCoach(.stress)
        .onAppear { insights.refresh() }
        .task(id: "\(dayOffset)-\(insights.updated?.timeIntervalSince1970 ?? 0)") { await load() }
        .task(id: dayOffset) {
            // Live, as Whoop's: today's dial and line take a new reading every 30 seconds.
            guard dayOffset == 0 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                insights.updateLiveStress()
            }
        }
    }

    private var personal: String? {
        guard dayOffset == 0, let d = insights.stress, let avg = d.average else { return nil }
        return tr("Today so far: average %@, %@ in high stress.", Fmt.decimal(avg), Fmt.duration(minutes: d.highMinutes))
    }

    /// ‹ TODAY › : step back through the last week.
    private var dayBar: some View {
        HStack(spacing: 18) {
            Button { dayOffset += 1 } label: {
                Image(systemName: "chevron.backward").font(.w(17, .semibold)).frame(width: 36, height: 36)
            }
            .disabled(dayOffset >= 6)
            .accessibilityLabel(tr("Previous day"))
            Text(dayOffset == 0 ? tr("Today") : Fmt.format(shownDay, .dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                .homeCaps(13).frame(minWidth: 96)
            Button { dayOffset -= 1 } label: {
                Image(systemName: "chevron.forward").font(.w(17, .semibold)).frame(width: 36, height: 36)
            }
            .disabled(dayOffset == 0)
            .accessibilityLabel(tr("Next day"))
        }
        .foregroundStyle(.wText)
        .buttonStyle(.plain)
    }

    private func load() async {
        guard let x = StressLoader.inputs() else { span = nil; previous = []; return }
        loading = true
        let offset = dayOffset, now = Date.now
        let result = await Task.detached(priority: .userInitiated) { () -> (StressSpan, [StressSpan]) in
            let cal = Fmt.calendar
            let day = cal.date(byAdding: .day, value: -offset, to: cal.startOfDay(for: now)) ?? now
            // Today: the last 24 hours, as WHOOP shows it. An earlier day: that calendar day.
            let main = offset == 0 ? StressLoader.span(now.addingTimeInterval(-86_400), now, x)
                : StressLoader.span(day, cal.date(byAdding: .day, value: 1, to: day) ?? now, x)
            let before = cal.date(byAdding: .day, value: -1, to: day) ?? day
            return (main, StressLoader.days(7, endingOn: before, now: now, x))
        }.value
        guard offset == dayOffset else { return }
        span = result.0; previous = result.1; loading = false
    }

    // MARK: How it works (Wateen's own Stress intro pages)

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("How it works").homeCaps(12.5, color: Palette.ai)
                Spacer()
                Button { withAnimation { howHidden = true } } label: {
                    HStack(spacing: 8) { Text("Hide").homeCaps(12); Image(systemName: "xmark").font(.w(13, .semibold)) }
                        .foregroundStyle(.wText).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(Array(IntroSet.sm.cards.dropFirst().dropLast().enumerated()), id: \.offset) { _, c in
                        HowCard(card: c)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 18)
        .background(Color(light: 0xF2F0F5, dark: 0x111214))
        .overlay(alignment: .leading) {
            LinearGradient(colors: [Color(hex: 0xFF8A5C), Color(hex: 0xC04BE0)], startPoint: .top, endPoint: .bottom)
                .frame(width: 3).accessibilityHidden(true)
        }
    }
}

/// The gear at the top right, without iOS 26's glass capsule behind it.
private struct StressSettingsButton: ViewModifier {
    @Binding var open: Bool
    private var button: some View {
        Button { open = true } label: {
            Image(systemName: "gearshape").font(.w(20)).foregroundStyle(.wText).frame(width: 44, height: 44)
        }
        .accessibilityLabel(tr("Stress settings"))
    }
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.toolbar { ToolbarItem(placement: .topBarTrailing) { button }.sharedBackgroundVisibility(.hidden) }
        } else {
            content.toolbar { ToolbarItem(placement: .topBarTrailing) { button } }
        }
    }
}

/// The new design's card around the day's line.
private struct InNewCard: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View { if on { content.newCard(14) } else { content } }
}

// MARK: - Dial

/// WHOOP's dial: an arc of about 220 degrees whose ends sit just
/// under the middle, blue through green to orange, a short white needle fading inward at
/// the value, the number large in the middle with its level and time under it, and 0.0
/// and 3.0 under the ends.
/// Works out whether today's newest reading is still on its way: the band is sending heart
/// rate (or its history) but the latest reading is over 6 minutes old. Only this small view
/// follows the band, so the chart below doesn't redraw with every heartbeat.
private struct StressCalculating<Content: View>: View {
    let latest: Date?
    let active: Bool
    @ViewBuilder let content: (Bool) -> Content
    @ObservedObject private var band = BandHub.ble

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in content(on(ctx.date)) }
    }

    private func on(_ now: Date) -> Bool {
        guard active, latest.map({ now.timeIntervalSince($0) > 6 * 60 }) ?? true else { return false }
        if case .syncing = band.sync { return true }
        return band.liveAt.map { now.timeIntervalSince($0) < 120 } ?? false
    }
}

private struct StressDial: View {
    let value: Double?
    let caption: String?
    let personal: String?
    /// WHOOP's "Calculating": the mark breathing in the middle, no needle.
    var calculating = false
    @State private var breathe = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Measured on WHOOP's dial: a 220° arc whose band is a
    // thin bright rim on the outside with a dim shade of the same colour inside it, round
    // ends; a white head across the rim with a tail fading in towards the middle.
    /// Outer edge of the arc.
    private let outer: CGFloat = 114
    /// The bright rim and the whole band (rim + inner shade).
    private let rim: CGFloat = 3.2, band: CGFloat = 12.2
    /// The arc runs clockwise from `start` degrees (0 = 3 o'clock).
    private static let start = 160.0, sweep = 220.0

    /// The rim's colours from the low end to the high end, sampled along WHOOP's arc.
    private static let stops: [Gradient.Stop] = [
        .init(color: Color(light: 0x4F86C6, dark: 0x78ABE3), location: 0),
        .init(color: Color(light: 0x4F86C6, dark: 0x78ABE3), location: 0.16),
        .init(color: Color(light: 0x4D93B8, dark: 0x6FB3D8), location: 0.20),
        .init(color: Color(light: 0x3FA3AC, dark: 0x74C4CD), location: 0.25),
        .init(color: Color(light: 0x2FA897, dark: 0x76D7C4), location: 0.30),
        .init(color: Color(light: 0x22A67E, dark: 0x6CE0B9), location: 0.35),
        .init(color: Color(light: 0x1E9E5A, dark: 0x6FEFA6), location: 0.40),
        .init(color: Color(light: 0x1E9E5A, dark: 0x6FEFA6), location: 0.61),
        .init(color: Color(light: 0x5AA43A, dark: 0x90DD8B), location: 0.66),
        .init(color: Color(light: 0x8AA22C, dark: 0xB0D17A), location: 0.70),
        .init(color: Color(light: 0xB39A22, dark: 0xD4C769), location: 0.75),
        .init(color: Color(light: 0xC98E1F, dark: 0xE3B158), location: 0.80),
        .init(color: Color(light: 0xD9821E, dark: 0xF5AB45), location: 0.85),
        .init(color: Color(light: 0xD9821E, dark: 0xF5AB45), location: 1),
    ]

    var body: some View {
        let w = 2 * outer + 48, cx = w / 2, cy = outer + 6
        let mid = outer - band / 2, rimR = outer - rim / 2
        let gradient = AngularGradient(stops: Self.stops, center: .center,
                                       startAngle: .degrees(0), endAngle: .degrees(Self.sweep))
        let s = Self.start * .pi / 180, e = (Self.start + Self.sweep) * .pi / 180
        let at = { (r: CGFloat, a: Double) in CGPoint(x: cx + r * CGFloat(cos(a)), y: cy + r * CGFloat(sin(a))) }
        let low = Self.stops.first!.color, high = Self.stops.last!.color
        let drop = mid * CGFloat(sin(s))   // how far the ends sit under the middle
        ZStack(alignment: .topLeading) {
            Group {
                // The inner shade: the band in its own colours, dimmed, with round ends.
                arc(radius: mid, width: band, gradient: gradient, centre: CGPoint(x: cx, y: cy)).opacity(0.2)
                Circle().fill(low.opacity(0.2)).frame(width: band, height: band).position(at(mid, s))
                Circle().fill(high.opacity(0.2)).frame(width: band, height: band).position(at(mid, e))
                // The bright rim along the outside.
                arc(radius: rimR, width: rim, gradient: gradient, centre: CGPoint(x: cx, y: cy))
                Circle().fill(low).frame(width: rim, height: rim).position(at(rimR, s))
                Circle().fill(high).frame(width: rim, height: rim).position(at(rimR, e))
            }
            .opacity(value == nil && !calculating ? 0.35 : 1)
            if let value {
                needle(at: Self.start + Self.sweep * min(3, max(0, value)) / 3)
                    .frame(width: w, height: w)
                    .position(x: cx, y: cy)
                    .animation(.easeInOut(duration: 0.4), value: value)
            }
            if calculating {
                WateenMarkView(size: 34, ring: false)
                    .foregroundStyle(Palette.textSecondary)
                    .opacity(breathe ? 0.9 : 0.35)
                    .position(x: cx, y: cy - 30)
                    .onAppear {
                        guard !reduceMotion else { breathe = true; return }
                        withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { breathe = true }
                    }
                Text("Calculating").homeCaps(14, color: Palette.textPrimary)
                    .position(x: cx, y: cy + 4)
            } else {
                Text(value.map { Fmt.decimal($0) } ?? "—").font(.wNum(50, .bold)).monospacedDigit()
                    .foregroundStyle(value == nil ? Palette.textTertiary : Palette.textPrimary)
                    .position(x: cx, y: cy - 21)
                Text(tr(value.map { StressGauge.word(StressMonitor.level($0)) } ?? "No reading yet"))
                    .homeCaps(13, color: value.map { StressColors.of($0) } ?? Palette.textSecondary)
                    .position(x: cx, y: cy + 25)
            }
            if let caption {
                Text(caption).font(.w(12)).monospacedDigit()
                    .foregroundStyle(Color(light: 0x6B7177, dark: 0x9DA1A4))
                    .position(x: cx, y: cy + 48)
            }
            Group {
                Text(Fmt.decimal(0)).position(x: cx - 90.5, y: cy + 57)
                Text(Fmt.decimal(3)).position(x: cx + 90.5, y: cy + 57)
            }
            .font(.wNum(15, .semibold)).foregroundStyle(Color(light: 0x8B9197, dark: 0x676C70))
        }
        .frame(width: w, height: cy + max(drop, 57) + 12)
        .environment(\.layoutDirection, .leftToRight)
        .overlay(alignment: .topTrailing) { InfoButton(id: .stress, personal: personal).offset(x: 22, y: 4) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("Stress"))
        .accessibilityValue(calculating ? tr("Calculating")
                            : value.map { Fmt.decimal($0) + "، " + tr(StressGauge.word(StressMonitor.level($0))) } ?? tr("No reading yet"))
    }

    /// One stroke of the arc, square-ended (the round ends are drawn as dots, so each takes
    /// its own end colour).
    private func arc(radius: CGFloat, width: CGFloat, gradient: AngularGradient, centre: CGPoint) -> some View {
        Circle().trim(from: 0, to: Self.sweep / 360)
            .stroke(gradient, style: StrokeStyle(lineWidth: width, lineCap: .butt))
            .rotationEffect(.degrees(Self.start))
            .frame(width: 2 * radius, height: 2 * radius)
            .position(centre)
    }

    /// WHOOP's marker: a solid head 8 pt wide reaching 3 pt past the rim and 8 pt into the
    /// band, then a tail of the same width fading from half to nothing over 40 pt.
    private func needle(at degrees: Double) -> some View {
        let ink = Palette.textPrimary
        let head: CGFloat = 8.3, tail: CGFloat = 40, thick: CGFloat = 8
        let tip = outer + 3
        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(LinearGradient(colors: [ink.opacity(0), ink.opacity(0.5)], startPoint: .leading, endPoint: .trailing))
                .frame(width: tail, height: thick - 0.6)
            RoundedRectangle(cornerRadius: 2.2, style: .continuous).fill(ink)
                .frame(width: head, height: thick)
                .offset(x: tail)
        }
        .frame(width: tail + head, height: thick, alignment: .leading)
        // Its outer end sits at `tip` from the centre.
        .offset(x: tip - (tail + head) / 2)
        .shadow(color: .black.opacity(0.25), radius: 1.5)
        .rotationEffect(.degrees(degrees))
    }
}

enum StressGauge {
    static func word(_ l: StressMonitor.Level) -> String {
        switch l {
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        }
    }
}

// MARK: - 24-hour line

private struct StressDayChart: View {
    let span: StressSpan
    /// The current time, for the dashed "now" line; nil on an earlier day.
    let now: Date?
    /// The minute under your finger (press, then slide), nil when you let go.
    @Binding var picked: StressPoint?
    /// Show the picked reading over the line (the zoomed chart, which has no dial).
    var readout = false
    @State private var scrubX: CGFloat?

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { g in
                let left: CGFloat = 34, top: CGFloat = 26
                let w = g.size.width - left, h = g.size.height - top
                let total = max(1, span.end.timeIntervalSince(span.start))
                let x = { (t: Date) -> CGFloat in left + w * CGFloat(t.timeIntervalSince(span.start) / total) }
                let y = { (v: Double) -> CGFloat in top + h * CGFloat(1 - v / 3) }
                ZStack(alignment: .topLeading) {
                    ForEach(span.sleep, id: \.lowerBound) { r in
                        let a = max(x(r.lowerBound), left), b = min(x(r.upperBound), g.size.width)
                        if b > a {
                            Rectangle().fill(Palette.textPrimary.opacity(0.06)).frame(width: b - a, height: h).position(x: (a + b) / 2, y: top + h / 2)
                            Path { p in p.move(to: CGPoint(x: a, y: top)); p.addLine(to: CGPoint(x: b, y: top)) }
                                .stroke(Palette.sleep, lineWidth: 2)
                            Image(systemName: "moon.fill").font(.w(15)).foregroundStyle(.wText).position(x: (a + b) / 2, y: 8)
                        }
                    }
                    ForEach(0..<4, id: \.self) { i in
                        Path { p in p.move(to: CGPoint(x: left, y: y(Double(i)))); p.addLine(to: CGPoint(x: g.size.width, y: y(Double(i)))) }
                            .stroke(Palette.textPrimary.opacity(0.1), lineWidth: 1)
                        Text(Fmt.decimal(Double(i))).font(.w(11, .semibold)).foregroundStyle(.wText2).position(x: 13, y: y(Double(i)))
                    }
                    Path { p in
                        var drawing = false
                        for pt in span.points {
                            guard let v = pt.value else { drawing = false; continue }
                            let c = CGPoint(x: x(pt.time), y: y(v))
                            if drawing { p.addLine(to: c) } else { p.move(to: c); drawing = true }
                        }
                    }
                    .stroke(StressColors.line, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                    .opacity(picked == nil ? 1 : 0.35)
                    if let p = picked, let v = p.value {
                        ScrubMarker(x: x(p.time), y: y(v), top: top, bottom: top + h, color: StressColors.of(v),
                                    value: readout ? Fmt.decimal(v) : nil, detail: readout ? p.readAt().wTime : nil,
                                    width: g.size.width)
                    } else if let now {
                        Path { p in p.move(to: CGPoint(x: x(now), y: top)); p.addLine(to: CGPoint(x: x(now), y: top + h)) }
                            .stroke(Palette.textPrimary.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        Circle().fill(Palette.textPrimary).frame(width: 6, height: 6).position(x: x(now), y: top + h)
                    }
                }
                .scrubbing($scrubX)
                .onChange(of: scrubX) { _, sx in
                    guard let sx else { picked = nil; return }
                    let valued = span.points.filter { $0.value != nil }
                    let i = nearestIndex(valued.count, to: sx) { x(valued[$0].time) }
                    let next = i.map { valued[$0] }
                    if next != picked { picked = next }
                }
            }
            HStack {
                ForEach(0..<4, id: \.self) { i in
                    let t = span.start.addingTimeInterval(span.end.timeIntervalSince(span.start) * Double(i) / 3)
                    Text(t.wTime).fontWeight(i == 3 && now != nil ? .bold : .medium)
                        .foregroundStyle(i == 3 && now != nil ? Palette.textPrimary : Palette.textSecondary)
                    if i < 3 { Spacer(minLength: 0) }
                }
            }
            .font(.wNum(11.5)).monospacedDigit().padding(.leading, 22)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Stress during the day"))
        .accessibilityValue(span.levels(.total).total > 0 ? tr("%@ in high stress", Fmt.duration(minutes: span.levels(.total).high)) : "")
    }
}

/// The same line, wider, to scroll through.
private struct StressZoomSheet: View {
    let span: StressSpan
    let now: Date?
    @Environment(\.dismiss) private var dismiss
    @State private var picked: StressPoint?

    var body: some View {
        NavigationStack {
            ScrollView(.horizontal) {
                StressDayChart(span: span, now: now, picked: $picked, readout: true).frame(width: 1100, height: 300)
                    .padding(.horizontal, 16).padding(.top, 60).padding(.bottom, 16)
            }
            .defaultScrollAnchor(.trailing)
            .environment(\.layoutDirection, .leftToRight)
            .whoopPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Text("Stress").homeCaps(14) }
                ToolbarItem(placement: .topBarTrailing) { Button(tr("Done")) { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Total day / Non activity / Sleep

private struct StressPartCard: View {
    let part: StressPart
    let day: Date
    let today: StressLevels?
    let before: StressLevels?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: part.symbol).font(.w(15)).foregroundStyle(.wText2).frame(width: 20)
                Text(tr(part.title)).homeCaps(12.5)
            }
            StressPartBody(part: part, day: day, today: today, before: before)
        }
        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct StressPartBody: View {
    let part: StressPart
    let day: Date
    let today: StressLevels?
    let before: StressLevels?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let named = Fmt.format(day, .dateTime.weekday(.abbreviated).month(.abbreviated).day())
            (Text(AppLanguage.isArabic ? tr("stress") + " " + named : named + " " + tr("stress"))
                .foregroundColor(Palette.textPrimary)
             + Text(" " + tr("vs. previous 7 days")).foregroundColor(Palette.textSecondary))
                .font(.w(AppLanguage.isArabic ? 13 : 11.5, .bold)).tracking(AppLanguage.isArabic ? 0 : 1.1)
                .textCase(.uppercase).padding(.top, 14)

            VStack(spacing: 5) {
                StackBar(levels: today, colors: (StressColors.low, StressColors.medium, StressColors.high)).frame(height: 11)
                StackBar(levels: before, colors: (StressColors.lowDim, StressColors.mediumDim, StressColors.highDim)).frame(height: 6)
            }
            .padding(.top, 14)
            .accessibilityHidden(true)

            HStack(alignment: .top, spacing: 0) {
                column(tr("Low"), today?.low, before?.low, StressColors.low)
                column(tr("Medium"), today?.medium, before?.medium, StressColors.medium)
                column(tr("High"), today?.high, before?.high, StressColors.high)
            }
            .padding(.top, 18)

            Text(tr(part.about)).font(.w(15)).foregroundStyle(.wText2).padding(.top, 16)
                .fixedSize(horizontal: false, vertical: true)

            NavigationLink { StressTrendsView(part: part) } label: {
                HStack(spacing: 10) {
                    Text("See trends").homeCaps(12)
                    Image(systemName: "arrow.forward").font(.w(15, .medium))
                }
                .foregroundStyle(.wText).frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func column(_ name: String, _ v: Double?, _ was: Double?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(v.map { Fmt.clock(minutes: $0) } ?? "—").font(.wNum(22, .bold)).monospacedDigit().foregroundStyle(.wText)
            if let v, let was, was > 0, abs(v - was) >= 1 {
                HStack(spacing: 4) {
                    Image(systemName: v > was ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill").font(.w(8))
                    Text(Fmt.percent(abs(v - was) / was * 100)).font(.wNum(12.5, .semibold)).monospacedDigit()
                }
                .foregroundStyle(.wText)
                .padding(.horizontal, 6).frame(height: 22)
                .background(Palette.textPrimary.opacity(0.1), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .environment(\.layoutDirection, .leftToRight)
            } else {
                Color.clear.frame(height: 22)
            }
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 1).fill(color).frame(width: 10, height: 10)
                Text(name).homeCaps(11.5, color: Palette.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(v.map { Fmt.duration(minutes: $0) } ?? tr("No reading yet"))
    }
}

private struct StackBar: View {
    let levels: StressLevels?
    let colors: (Color, Color, Color)
    var body: some View {
        GeometryReader { g in
            if let l = levels, l.total > 0 {
                HStack(spacing: 2) {
                    colors.0.frame(width: max(0, (g.size.width - 4) * l.low / l.total))
                    colors.1.frame(width: max(0, (g.size.width - 4) * l.medium / l.total))
                    colors.2.frame(width: max(0, (g.size.width - 4) * l.high / l.total))
                }
            } else {
                Palette.textPrimary.opacity(0.08)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Sessions and How it works

private struct SessionCard: View {
    let kind: BreathKind

    private var art: [Color] {
        switch kind {
        case .calm: [Color(hex: 0x9FB3C8), Color(hex: 0x3B4A5C)]
        case .sigh: [Color(hex: 0x8FA6B8), Color(hex: 0x2E4057)]
        case .energise: [Color(hex: 0xE07A6C), Color(hex: 0x7A2E3A)]
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: art, startPoint: .top, endPoint: .bottom)
                Image(systemName: kind.symbol).font(.w(34, .light)).foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                LinearGradient(colors: [.clear, Palette.cardBottom], startPoint: .center, endPoint: .bottom)
            }
            .frame(height: 96)
            Image(systemName: kind == .energise ? "arrow.clockwise.circle" : "arrow.counterclockwise.circle")
                .font(.w(20)).foregroundStyle(.wText).padding(.top, -14).padding(.leading, 14)
            Text(tr(kind.title)).homeCaps(12.5).lineLimit(2).padding(.top, 10).padding(.horizontal, 14)
            Text(tr(kind == .energise ? "Raises alertness" : "Lowers stress")).font(.w(14)).foregroundStyle(.wText2)
                .padding(.top, 6).padding(.horizontal, 14)
            Spacer(minLength: 12)
        }
        .frame(width: 160, height: 196, alignment: .topLeading)
        .background(WCardFill())
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint(tr(kind.subtitle))
    }
}

private struct HowCard: View {
    let card: IntroCard
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            IntroArt(card: card, colors: IntroSet.sm.colors, side: 144)
                .frame(width: 240, height: 150)
                .background(LinearGradient(colors: [Color(hex: 0x1F2A30), Color(hex: 0x0F1518)], startPoint: .top, endPoint: .bottom))
                .accessibilityHidden(true)
            Text(tr(card.title)).homeCaps(12.5).padding(.top, 14).padding(.horizontal, 14)
            if let body = card.body {
                Text(tr(body)).font(.w(14)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8).padding(.horizontal, 14)
            }
            Spacer(minLength: 14)
        }
        .frame(width: 240, height: 300, alignment: .topLeading)
        .background(WCardFill())
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Settings (the gear)

/// WHOOP's Stress Monitor gear opens NOTIFICATIONS with an X.
/// Wateen adds one line at the bottom to bring back How it works once it was hidden.
struct StressSettingsSheet: View {
    @AppStorage("stress.howItWorksHidden") private var howHidden = false

    var body: some View {
        NavigationStack {
            NotificationsView(modal: true) {
                if howHidden {
                    Button { howHidden = false } label: {
                        Text("Show How it works again").homeCaps(12).frame(maxWidth: .infinity, minHeight: 44)
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.textPrimary.opacity(0.35), lineWidth: 1.5))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Trends (SEE TRENDS)

struct StressTrendsView: View {
    @State var part: StressPart
    @State private var month = false
    @State private var days: [StressSpan] = []
    @State private var loading = true
    @AppStorage(NewDesign.key) private var newDesign = true

    var body: some View {
        let levels = days.map { $0.levels(part) }
        let withData = levels.filter { $0.total > 0 }
        let avgHigh = withData.isEmpty ? nil : withData.map(\.high).reduce(0, +) / Double(withData.count)
        ScrollView {
            Group { if newDesign { AnyView(newer(levels, avgHigh)) } else { AnyView(earlier(levels, avgHigh)) } }
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Trend view").homeCaps(14).accessibilityAddTraits(.isHeader) } }
        .task(id: month) {
            loading = true
            guard let x = StressLoader.inputs() else { days = []; loading = false; return }
            let n = month ? 30 : 7, now = Date.now
            days = await Task.detached(priority: .userInitiated) { StressLoader.days(n, endingOn: now, now: now, x) }.value
            loading = false
        }
    }

    private func earlier(_ levels: [StressLevels], _ avgHigh: Double?) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Menu {
                Picker(tr("Stress"), selection: $part) {
                    ForEach(StressPart.allCases) { Text(tr($0.trendTitle)).tag($0) }
                }
            } label: {
                HStack {
                    Image(systemName: part.symbol).foregroundStyle(.wText2)
                    Text(tr(part.trendTitle)).homeCaps(12.5)
                    Spacer()
                    Image(systemName: "chevron.down").font(.w(13, .semibold))
                }
                .foregroundStyle(.wText).padding(.horizontal, 16).frame(minHeight: 48)
                .background(WCardFill(), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Avg. high stress").homeCaps(11, color: Palette.textSecondary)
                    highTime(avgHigh, 34)
                }
                Spacer()
                Picker(tr("Period"), selection: $month) {
                    Text("W").tag(false)
                    Text("M").tag(true)
                }
                .pickerStyle(.segmented).frame(width: 120)
            }

            if let avgHigh {
                Text(tr(month ? "You spent an average of %@ a day in high stress this month." : "You spent an average of %@ a day in high stress this week.",
                        Fmt.duration(minutes: avgHigh)))
                    .font(.w(15)).foregroundStyle(.wText2)
            }

            keys

            if loading {
                ProgressView().frame(maxWidth: .infinity, minHeight: 240)
            } else {
                StressShareChart(days: days, levels: levels).frame(height: 260)
            }

            Text(tr(part.about)).font(.w(15)).foregroundStyle(.wText2)
        }
        .padding(16)
    }

    private func newer(_ levels: [StressLevels], _ avgHigh: Double?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(StressPart.allCases) { p in PickChip(title: p.trendTitle, on: p == part) { part = p } } }
                    .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
            VStack(alignment: .leading, spacing: 0) {
                Picker(tr("Period"), selection: $month) {
                    Text(tr("Week")).tag(false)
                    Text(tr("Month")).tag(true)
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Avg. high stress").homeCaps(12, color: Palette.textSecondary)
                    highTime(avgHigh, 46)
                }
                .accessibilityElement(children: .combine)
                .padding(.top, 16)
                if let avgHigh {
                    Text(tr(month ? "You spent an average of %@ a day in high stress this month." : "You spent an average of %@ a day in high stress this week.",
                            Fmt.duration(minutes: avgHigh)))
                        .font(.w(15.5)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                }
                keys.padding(.top, 18).padding(.bottom, 16)
                if loading {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    StressShareChart(days: days, levels: levels).frame(height: 260)
                }
            }
            .newCard()
            Text(tr(part.about)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true).newCard()
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 40)
    }

    private func highTime(_ v: Double?, _ size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(v.map { Fmt.clock(minutes: $0) } ?? "—").font(.wNum(size, .bold)).monospacedDigit()
            Text("hr").font(.w(15, .semibold)).foregroundStyle(.wText2)
        }
        .foregroundStyle(.wText)
    }

    private var keys: some View {
        HStack(spacing: 14) { key(StressColors.high, "High"); key(StressColors.medium, "Medium"); key(StressColors.low, "Low") }
    }

    private func key(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { RoundedRectangle(cornerRadius: 1).fill(c).frame(width: 10, height: 10); Text(tr(t)).homeCaps(10.5) }
    }
}

/// One 100% bar a day: low at the bottom, high on top.
private struct StressShareChart: View {
    let days: [StressSpan]
    let levels: [StressLevels]

    var body: some View {
        GeometryReader { g in
            let n = max(days.count, 1)
            let left: CGFloat = 36, h = g.size.height - 30, w = g.size.width - left
            let colW = w / CGFloat(n)
            let barW = min(16, colW * 0.62)
            ZStack(alignment: .topLeading) {
                ForEach(0..<5, id: \.self) { i in
                    let yy = h * CGFloat(i) / 4
                    Path { p in p.move(to: CGPoint(x: left, y: yy)); p.addLine(to: CGPoint(x: g.size.width, y: yy)) }
                        .stroke(Palette.textPrimary.opacity(0.1), lineWidth: 1)
                    Text("\(100 - i * 25)%".displayDigits).font(.w(10.5, .semibold)).foregroundStyle(.wText2)
                        .position(x: 16, y: yy)
                }
                ForEach(Array(levels.enumerated()), id: \.offset) { i, l in
                    let cx = left + colW * (CGFloat(i) + 0.5)
                    if l.total > 0 {
                        VStack(spacing: 1) {
                            StressColors.high.frame(height: max(0, h * l.high / l.total - 1))
                            StressColors.medium.frame(height: max(0, h * l.medium / l.total - 1))
                            StressColors.low.frame(height: max(0, h * l.low / l.total))
                        }
                        .frame(width: barW, height: h).position(x: cx, y: h / 2)
                    }
                    if n <= 7 || i % 7 == (n - 1) % 7 {
                        Text(Fmt.format(days[i].start, n <= 7 ? .dateTime.weekday(.abbreviated) : .dateTime.month(.abbreviated).day()))
                            .font(.w(11)).foregroundStyle(i == n - 1 ? Palette.textPrimary : Palette.textSecondary)
                            .fixedSize().position(x: cx, y: h + 16)
                    }
                }
                ScrubLayer(count: min(days.count, levels.count),
                           point: { i in levels[i].total > 0 ? CGPoint(x: left + colW * (CGFloat(i) + 0.5), y: 0) : nil },
                           readout: { i in (tr("%@ in high stress", Fmt.duration(minutes: levels[i].high)), days[i].start.scrubDay) },
                           bottom: h, width: g.size.width, dot: false)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Time in each stress level per day"))
        .accessibilityValue(zip(days, levels).filter { $0.1.total > 0 }.map {
            Fmt.format($0.0.start, .dateTime.weekday(.wide)) + " " + tr("%@ in high stress", Fmt.duration(minutes: $0.1.high))
        }.joined(separator: ", "))
    }
}

// MARK: - Evening summary

/// Evening stress summary: a local notification at 21:00 with the day so far.
enum StressSummary {
    static let key = "stress.eveningSummary"
    static let id = "wateen.stress.evening"

    static func scheduleIfNeeded(_ day: StressDay?) {
        let center = UNUserNotificationCenter.current()
        guard UserDefaults.standard.bool(forKey: key) else {
            center.removePendingNotificationRequests(withIdentifiers: [id]); return
        }
        var comps = DateComponents(); comps.hour = 21; comps.minute = 0
        let content = UNMutableNotificationContent()
        content.title = tr("Today's stress")
        if let d = day, let avg = d.average {
            content.body = tr("Average %@ while still, %@ in high stress. A 3-minute breathing session can help you wind down.",
                              Fmt.decimal(avg), Fmt.duration(minutes: d.highMinutes))
        } else {
            content.body = tr("Open Wateen to see today's stress and try a short breathing session.")
        }
        center.add(UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }
}
