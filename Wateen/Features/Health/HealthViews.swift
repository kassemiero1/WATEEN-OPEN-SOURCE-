import SwiftUI
import WateenCore

// MARK: - Health tab
//
// The hub for band data. Sleep and Strain are pushed from here (and from the
// cards on Today) so the tab bar stays at five. Until the band is paired, each
// screen keeps its full shape but shows honest empty states: an empty ring
// track and a dash, never a fake zero.

enum HealthRoute: Hashable {
    case recovery, sleep, strain, alarm, band, trends, stress, vitals, calibration, profile, age

    @MainActor @ViewBuilder var destination: some View {
        switch self {
        case .recovery: RecoveryView()
        case .stress: StressView()
        case .vitals: VitalsView()
        case .calibration: CalibrationView()
        case .trends: TrendsView()
        case .sleep: SleepView()
        case .strain: StrainView()
        case .alarm: SleepPlannerView()
        case .band: BandView()
        case .profile: ProfileView()
        case .age: WateenAgeDetailView()
        }
    }
}

/// The purple light behind Health's header and the Wateen Age card (WHOOP's Healthspan).
struct HealthGlow: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        Ellipse()
            .fill(RadialGradient(colors: [Color(hex: dark ? 0x6E2FA8 : 0xD8B4F2).opacity(dark ? 0.55 : 0.6), .clear],
                                 center: .center, startRadius: 0, endRadius: 260))
            .frame(width: 520, height: 520)
            .blur(radius: 40)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct HealthView: View {
    @AppStorage(SettingsKey.featureCycle) private var cycle = false
    @AppStorage(SettingsKey.sex) private var sex: Sex = .unset
    @AppStorage(HiddenMetrics.ageKey) private var hideAge = false
    @AppStorage(AgeReveal.key) private var ageRevealed = false
    @AppStorage(NewDesign.key) private var newDesign = true
    @State private var oxygen: Double?
    @State private var pull = HomePull()
    @ObservedObject private var insights = BandInsights.shared
    @State private var calibrationNights = 21
    @State private var vitals: [Vital] = []
    @ObservedObject private var age = HealthspanModel.shared

    private var recoveryNote: String {
        if let r = insights.recovery {
            return tr(r.hrvZ >= 0 ? "HRV is above your baseline." : "HRV is below your baseline.") + " " + tr(r.rhrZ <= 0 ? "Resting heart rate is at or below it." : "Resting heart rate is above it.") + " " + (insights.cycleMatched ? tr("From %lld nights in the same cycle phase.", insights.baseline.nights) : tr("From %lld nights.", insights.baseline.nights))
        }
        if insights.night != nil {
            if insights.calibrationNightsLeft == 0 { return tr("Last night didn't have enough heart-rate data for a score.") }
            return insights.calibrationNightsLeft == 1 ? tr("Learning your baseline: 1 more night before your first score.") : tr("Learning your baseline: %lld more nights before your first score.", insights.calibrationNightsLeft)
        }
        return "Your recovery score needs a few nights with the band to learn your baseline HRV and resting heart rate."
    }

    /// WHOOP's Health tab: the orb with your age in it, then Pace of Aging and the way in.
    /// Purple with a countdown until there's enough data; grey until you've opened it once.
    private var ageHero: some View {
        let r = age.age
        let look: OrbLook = r.map { ageRevealed ? OrbLook.of(gap: $0.gap) : .hidden } ?? .locked
        return VStack(spacing: 0) {
            ZStack {
                AgeOrb(size: 236, look: look, pace: ageRevealed ? r?.pace ?? 1 : 1, interactive: true)
                if let r, ageRevealed { AgeWords(result: r, size: 40).allowsHitTesting(false) }
                else if r == nil { Image(systemName: "lock.fill").font(.w(26)).foregroundStyle(.white.opacity(0.85)).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .frame(maxWidth: .infinity)
            NavigationLink { WateenAgeDetailView() } label: {
                VStack(alignment: .leading, spacing: 14) {
                    if let r, ageRevealed {
                        PaceGauge(pace: r.pace, days: r.days)
                        Text(tr("Go to Wateen Age")).homeCaps(13).frame(maxWidth: .infinity, minHeight: 48)
                            .background(Palette.textPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else if r != nil {
                        Text(tr("Ready to view your Wateen Age?")).font(.w(20, .semibold)).foregroundStyle(.wText)
                        Text(tr("See how your habits are shaping your long-term health.")).font(.w(15)).foregroundStyle(.wBody)
                        Text(tr("Reveal Wateen Age")).homeCaps(13, color: .black).frame(maxWidth: .infinity, minHeight: 48)
                            .background(Color(hex: 0x19EC8A), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        Text("Unlock Wateen Age").homeCaps(15)
                        Text(tr("%lld more days to unlock your Wateen Age.", max(0, WateenAge.minDays - age.dataDays)))
                            .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                        GeometryReader { g in
                            Capsule().fill(Color.wRaised).overlay(alignment: .leading) {
                                Capsule().fill(Color(hex: 0xC85BE0)).frame(width: g.size.width * min(1, Double(age.dataDays) / Double(WateenAge.minDays)))
                            }
                        }
                        .frame(height: 6)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(WCardFill(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
        }
        .background(alignment: .top) { if r == nil { HealthGlow().offset(y: -150) } }
    }

    private var labsCard: some View {
        NavigationLink { LabResultsView() } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Lab results").homeCaps(14)
                    Text("Add blood tests from a photo or PDF and see them with your lab's ranges, next to your band data.")
                        .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        Text("Get started").homeCaps(13, color: Color(hex: 0x6FA8FF))
                        Image(systemName: "arrow.forward").font(.w(15, .semibold)).foregroundStyle(Color(hex: 0x6FA8FF))
                    }
                }
                Spacer(minLength: 0)
                VStack {
                    Image(systemName: "chevron.forward").font(.w(15, .medium)).foregroundStyle(.wText2)
                    Image(systemName: "testtube.2").font(.w(46, .light)).foregroundStyle(Color(hex: 0x5DE0A0)).padding(.top, 14)
                        .accessibilityHidden(true)
                }
            }
            .padding(22)
            .background {
                RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WCardFill())
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(RadialGradient(colors: [Color(hex: 0x3A7A5C).opacity(0.55), .clear], center: .topTrailing, startRadius: 4, endRadius: 260)))
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    /// WHOOP-085: RESP · RHR · HRV · TEMP with a status square each (no SpO₂: the band doesn't send it).
    private var monitorCard: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("Health monitor").homeCaps(14)
                Spacer()
                Image(systemName: "chevron.forward").font(.w(15, .medium)).foregroundStyle(.wText2)
            }
            HStack(spacing: 0) {
                ForEach(Array(vitals.enumerated()), id: \.element.id) { i, v in
                    if i > 0 { Rectangle().fill(.wSeparator).frame(width: 1, height: 96) }
                    VStack(spacing: 12) {
                        Image(systemName: Self.symbol(v.metric)).font(.w(24, .light)).foregroundStyle(.wText2)
                        Text(tr(Self.short(v.metric))).homeCaps(12.5)
                        Circle().fill(Self.dot(v)).frame(width: 9, height: 9)
                            .frame(width: 26, height: 26)
                            .background(Color(light: 0xE2E5E8, dark: 0x45494D), in: RoundedRectangle(cornerRadius: 6))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tr(Self.short(v.metric)))
                    .accessibilityValue(tr(Self.word(v.status)))
                }
            }
            if !insights.baseline.isReady {
                VStack(alignment: .leading, spacing: 14) {
                    Text(tr(insights.calibrationNightsLeft == 1 ? "Wear the band to sleep for 1 more night to unlock." : "Wear the band to sleep for %lld more nights to unlock.", insights.calibrationNightsLeft))
                        .font(.w(16)).foregroundStyle(.wText)
                    HStack(spacing: 6) {
                        let total = max(1, insights.calibrationNightsLeft + insights.baseline.nights)
                        ForEach(0..<min(total, 14), id: \.self) { i in
                            Capsule().fill(i < insights.baseline.nights ? Color(hex: 0xC85BE0) : Color.wRaised).frame(height: 5)
                        }
                    }
                }
                .padding(18)
                .background(wWellFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(22)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    static func symbol(_ m: TrendMetric) -> String {
        switch m {
        case .respiratoryRate: "lungs"
        case .restingHR: "heart"
        case .hrv: "waveform.path.ecg"
        case .skinTemp: "thermometer.medium"
        default: "circle"
        }
    }
    static func short(_ m: TrendMetric) -> String {
        switch m {
        case .respiratoryRate: "Resp"
        case .restingHR: "RHR"
        case .hrv: "HRV"
        case .skinTemp: "Temp"
        default: ""
        }
    }
    /// Green unless last night sat on the worse side of your range, as WHOOP's chips.
    static func dot(_ v: Vital) -> Color {
        switch v.status {
        case .inRange, .near: Palette.recoveryHigh
        case .above, .below: v.concern ? Palette.caution : Palette.recoveryHigh
        case .calibrating, .none: Palette.textSecondary
        }
    }
    static func word(_ s: Vital.Status) -> String {
        switch s {
        case .inRange: "Within range"
        case .near: "Near your range"
        case .above: "Above your range"
        case .below: "Below your range"
        case .calibrating: "Calibrating"
        case .none: "No reading yet"
        }
    }

    private var earlierTop: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            if !hideAge { ageHero }
            labsCard
            NavigationLink(value: HealthRoute.vitals) { monitorCard }.buttonStyle(.plain)
            NavigationLink(value: HealthRoute.stress) { StressHomeCard() }.buttonStyle(.plain)
        }
    }

    var body: some View {
        Screen(title: "Health", ground: newDesign ? AnyView(CornerGround(color: CornerGround.health, shade: true)) : nil) {
            // WHOOP-085/089: Healthspan (Wateen Age), labs, Health Monitor, Stress Monitor.
            if newDesign {
                AnyView(NewHealthTop(hideAge: hideAge, revealed: ageRevealed, vitals: vitals, oxygen: oxygen, age: age, insights: insights))
                    .background { SystemRefreshSpinnerHider().frame(width: 0, height: 0) }
            } else {
                AnyView(earlierTop)
            }

            Text("More from Wateen").homeCaps(13, color: Palette.textSecondary).padding(.top, Spacing.s)

            NavigationLink(value: HealthRoute.recovery) {
            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    HStack {
                        CardTitle(title: "Recovery", symbol: "heart.fill", color: Palette.recovery)
                        Spacer()
                        Image(systemName: "chevron.forward").font(.w(.footnote, .semibold)).foregroundStyle(.wText3)
                    }
                    HStack(spacing: Spacing.m) {
                        GradientRing(progress: insights.recovery.map { Double($0.score) / 100 }, stops: CategoryGradient.recovery, size: 72, lineWidth: 8) {
                            Text(insights.recovery.map { "\($0.score)".displayDigits } ?? "—").font(.w(.title2, .bold))
                                .foregroundStyle(insights.recovery == nil ? Palette.textTertiary : Palette.textPrimary)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            if insights.recovery != nil { ClaimChip(kind: .estimate) }
                            Text(tr(recoveryNote))
                                .font(.w(.footnote)).foregroundStyle(.wText2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            }
            .buttonStyle(.plain)

            if calibrationNights < 21 {
                NavigationLink(value: HealthRoute.calibration) { CalibrationCard(nights: calibrationNights) }
                    .buttonStyle(.plain)
            }

            VStack(spacing: Spacing.s) {
                NavigationLink(value: HealthRoute.sleep) {
                    HealthLinkRow(title: "Sleep", detail: "Stages, need and 7-night trend", symbol: "moon.fill",
                                  color: Palette.sleep, stops: CategoryGradient.sleep, value: insights.night.map { ($0.asleepMinutes / 60).hoursMinutes })
                }
                NavigationLink(value: HealthRoute.strain) {
                    HealthLinkRow(title: "Strain", detail: "Day strain, heart-rate zones and activities", symbol: "flame.fill",
                                  color: Palette.activity, stops: CategoryGradient.activity, value: insights.strain.map { Fmt.decimal($0.strain) })
                }
                NavigationLink(value: HealthRoute.stress) {
                    HealthLinkRow(title: "Stress", detail: "Your body's stress today, and breathing sessions", symbol: "waveform.path",
                                  color: Palette.hrv, stops: CategoryGradient.hrv, value: insights.stress?.latest?.value.map { Fmt.decimal($0) })
                }
                NavigationLink(value: HealthRoute.vitals) {
                    HealthLinkRow(title: "Vitals", detail: "Heart, breathing and temperature against your normal", symbol: "waveform.path.ecg",
                                  color: Palette.heartRate, stops: CategoryGradient.heartRate, value: insights.night?.restingHR.map { Fmt.bpm($0) })
                }
                NavigationLink(value: HealthRoute.trends) {
                    HealthLinkRow(title: "Trends", detail: "Every metric by week, month or 6 months", symbol: "chart.xyaxis.line",
                                  color: Palette.ai, stops: CategoryGradient.ai, value: "")
                }
                    NavigationLink(value: HealthRoute.alarm) {
                    AlarmLinkRow()
                }
            }
            .buttonStyle(.plain)

            if sex == .woman && cycle {
                CycleCard()
                NavigationLink { CycleDetailView() } label: {
                    HealthLinkRow(title: "Cycle calendar", detail: "Phases, symptoms and settings", symbol: "calendar", color: Palette.sleep, stops: CategoryGradient.sleep)
                }
                .buttonStyle(.plain)
            }

            if !hideAge, let v = age.vo2 { NavigationLink { WateenAgeDetailView() } label: { VO2Summary(vo2: v, profile: age.profile) }.buttonStyle(.plain) }

            NavigationLink(value: HealthRoute.band) { BandStatusRow() }
                .buttonStyle(.plain)
        }
        // Pulling down brings the band's latest, with the logo Home shows.
        .modifier(HealthRefresh(on: newDesign, pull: pull) {
            BandHub.ble.checkConnection()
            await insights.refreshNow()
            await age.refresh(force: true)
        })
        .pageCoach(.health, bar: false)
        .featureIntro(.he)
        .background(alignment: .top) {
            RadialGradient(colors: [Color(light: 0xEBDDF5, dark: 0x4A2358), .clear], center: .topTrailing, startRadius: 10, endRadius: 520)
                .frame(height: 560).ignoresSafeArea().allowsHitTesting(false)
        }
        .onAppear {
            insights.refresh(); calibrationNights = CalibrationPlan.nights
            vitals = [.respiratoryRate, .restingHR, .hrv, .skinTemp].map { Vital.make($0, measured: $0 != .respiratoryRate) }
        }
        .task { await age.refresh() }
        .task(id: insights.updated) {
            // Blood oxygen comes only with a WHOOP export; last night's counts here, an old one doesn't.
            oxygen = await Task.detached(priority: .utility) { () -> Double? in
                guard let d = BandStore.shared.savedImport()?.days.filter({ $0.spo2 != nil }).max(by: { $0.cycleStart < $1.cycleStart }) else { return nil }
                let morning = d.wakeOnset ?? d.cycleStart.addingTimeInterval(86400)
                return Fmt.calendar.isDateInToday(morning) || Fmt.calendar.isDateInYesterday(morning) ? d.spo2 : nil
            }.value
        }
        .navigationDestination(for: HealthRoute.self) { $0.destination }
    }
}

private struct HealthRefresh: ViewModifier {
    let on: Bool
    let pull: HomePull
    let load: @MainActor () async -> Void

    func body(content: Content) -> some View {
        if on {
            content.trackHomePull(pull)
                .refreshable { pull.refreshing = true; await load(); pull.refreshing = false }
                .overlay(alignment: .top) { PullLogo(model: pull).padding(.top, 8) }
        } else { content }
    }
}

struct HealthLinkRow: View {
    let title: String
    let detail: String
    let symbol: String
    let color: Color
    let stops: [Color]
    var value: String? = nil

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: symbol)
                .font(.w(.body, .semibold))
                .foregroundStyle(color)
                .frame(width: 40, height: 40)
                .background(.wRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(title)).font(.w(.body, .semibold)).foregroundStyle(.wText)
                Text(tr(detail)).font(.w(.caption)).foregroundStyle(.wText2)
            }
            Spacer()
            Text(value?.displayDigits ?? tr("No data yet")).font(value == nil ? .caption : .subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(value == nil ? Palette.textTertiary : Palette.textPrimary)
            Image(systemName: "chevron.forward").font(.w(.footnote, .semibold)).foregroundStyle(.wText3)
        }
        .padding(Spacing.m)
        .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(tr("Opens %@", tr(title)))
    }
}

/// Health row for the band alarm, showing the set time.
struct AlarmLinkRow: View {
    @AppStorage(SettingsKey.alarmOn) private var bandOn = false
    @AppStorage(SettingsKey.phoneAlarmOn) private var phoneOn = false
    @AppStorage(SettingsKey.alarmMinutes) private var minutesOfDay = 7 * 60
    private var isOn: Bool { bandOn || phoneOn }

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: "alarm.fill")
                .font(.w(.body, .semibold))
                .foregroundStyle(Palette.sleep)
                .frame(width: 40, height: 40)
                .background(.wRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Alarm").font(.w(.body, .semibold)).foregroundStyle(.wText)
                Text("Band vibration, iPhone alarm, breathing check").font(.w(.caption)).foregroundStyle(.wText2)
            }
            Spacer()
            Text(isOn ? Fmt.time(minutesOfDay: minutesOfDay) : tr("Off"))
                .font(.w(.subheadline, .semibold)).monospacedDigit()
                .foregroundStyle(isOn ? Palette.textPrimary : Palette.textTertiary)
            Image(systemName: "chevron.forward").font(.w(.footnote, .semibold)).foregroundStyle(.wText3)
        }
        .padding(Spacing.m)
        .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(tr("Opens the alarm"))
    }
}

/// Compact band status; opens the Band screen.
struct BandStatusRow: View {
    @ObservedObject private var band = BandHub.ble
    /// Live heart rate lives apart from the band; this page shows it beat by beat.
    @ObservedObject private var pulse = BandHub.ble.pulse

    var body: some View {
        HStack(spacing: Spacing.s) {
            StatusDot(phase: band.phase)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(title)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                Text(tr(detail)).font(.w(.footnote)).foregroundStyle(.wText2)
            }
            Spacer()
            Image(systemName: "chevron.forward").font(.w(.footnote, .semibold)).foregroundStyle(.wText3)
        }
        .padding(Spacing.m)
        .background(.wRaised, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(tr("Opens band settings"))
    }

    private var title: String {
        guard band.isPaired else { return "Whoop 5.0 · not paired" }
        switch band.phase {
        case .connected: return tr("Whoop 5.0 · connected") + (band.battery.map { " · \(Int($0.rounded()))%" } ?? "")
        case .connecting: return "Whoop 5.0 · waiting for the band"
        default: return "Whoop 5.0 · not connected"
        }
    }

    private var detail: String {
        if !band.isPaired { return "Tap to pair your band." }
        if let bpm = band.liveBPM { return tr("Live %lld bpm", bpm) + (band.lastSync.map { " · " + tr("synced %@", $0.wRelative) } ?? "") }
        return band.lastSync.map { tr("Last sync %@", $0.wRelative) } ?? tr("Not synced yet")
    }
}

// MARK: - Sleep

/// Stage per 30 s across the night: awake on top, deep at the bottom.
struct Hypnogram: View {
    static let stageColors: [SleepStage: Color] = [
        .deep: StageColor.deep, .rem: StageColor.rem, .light: StageColor.light, .awake: StageColor.awake,
    ]
    let stages: [SleepStage]
    /// When the first stage starts (stages are 30 seconds each), for the time while you press and slide.
    var start: Date? = nil
    @Environment(\.layoutDirection) private var direction

    private func level(_ s: SleepStage) -> CGFloat {
        switch s { case .awake: 0; case .rem: 1; case .light: 2; case .deep: 3 }
    }

    var body: some View {
        Canvas { ctx, size in
            guard !stages.isEmpty else { return }
            let w = size.width / CGFloat(stages.count)
            let rowH = size.height / 4
            var i = 0
            while i < stages.count {
                var j = i
                while j < stages.count && stages[j] == stages[i] { j += 1 }
                let rect = CGRect(x: CGFloat(i) * w, y: level(stages[i]) * rowH + 2, width: max(1, CGFloat(j - i) * w), height: rowH - 4)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(Hypnogram.stageColors[stages[i]]!))
                i = j
            }
        }
        // Time runs from the leading edge: left to right in English, right to left in Arabic.
        .flipsForRightToLeftLayoutDirection(true)
        .overlay {
            GeometryReader { g in
                let w = g.size.width / CGFloat(max(1, stages.count)), rowH = g.size.height / 4
                let rtl = direction == .rightToLeft
                ScrubLayer(count: stages.count,
                           point: { i in
                               let x = (CGFloat(i) + 0.5) * w
                               return CGPoint(x: rtl ? g.size.width - x : x, y: (level(stages[i]) + 0.5) * rowH)
                           },
                           readout: { i in (tr(stages[i].title), start.map { $0.addingTimeInterval(Double(i) * 30).wTime }) },
                           color: { i in Hypnogram.stageColors[stages[i]] ?? Palette.textPrimary },
                           bottom: g.size.height, width: g.size.width, ticks: false)
                    .environment(\.layoutDirection, .leftToRight)
            }
        }
        .accessibilityLabel(tr("Hypnogram of last night"))
        .accessibilityValue(summary)
    }

    private var summary: String {
        SleepStage.allCases.map { s in
            let m = stages.filter { $0 == s }.count / 2
            return tr(s.title) + " " + Fmt.spokenDuration(minutes: Double(m))
        }.joined(separator: ", ")
    }
}

/// Hours asleep per night against the need line.
struct NightBars: View {
    let nights: [SleepNight]
    let need: Double

    var body: some View {
        GeometryReader { geo in
            let top = max(need, nights.map { $0.asleepMinutes / 60 }.max() ?? need) + 0.5
            let barW = min(28, geo.size.width / CGFloat(max(nights.count, 1)) - 10)
            ZStack(alignment: .bottomLeading) {
                Rectangle().fill(Palette.textTertiary.opacity(0.6)).frame(height: 1)
                    .offset(y: -geo.size.height * 0.82 * need / top)
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(nights.indices, id: \.self) { i in
                        let h = nights[i].asleepMinutes / 60
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(CategoryGradient.diagonal(CategoryGradient.sleep))
                                .frame(width: barW, height: geo.size.height * 0.82 * h / top)
                            Text(nights[i].outOfBed.wFormatted(.dateTime.weekday(.narrow)))
                                .font(.w(.caption2)).foregroundStyle(.wText3)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement()
                        .accessibilityLabel(nights[i].outOfBed.wFormatted(.dateTime.weekday(.wide)) + "، " + Fmt.spokenDuration(minutes: h * 60))
                    }
                }
            }
        }
    }
}

/// 0-21 scale with today's target band and where you are now.
struct TargetBar: View {
    let strain: Double
    let target: ClosedRange<Double>

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.wTrack).frame(height: 8)
                Capsule().fill(Palette.activity.opacity(0.35))
                    .frame(width: w * (target.upperBound - target.lowerBound) / 21, height: 8)
                    .offset(x: w * target.lowerBound / 21)
                Circle().fill(Palette.activity).frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Palette.surface, lineWidth: 2))
                    .offset(x: max(0, min(w - 14, w * strain / 21 - 7)))
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(tr("Strain %@, target %@", Fmt.decimal(strain), Fmt.decimal(target.lowerBound, 0) + "–" + Fmt.decimal(target.upperBound, 0)))
    }
}
