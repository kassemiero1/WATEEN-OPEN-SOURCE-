import SwiftData
import SwiftUI
import WateenCore

/// Today in the Whoop layout: top bar with the streak,
/// day pager and band battery; the و wordmark; Sleep, Recovery and Strain
/// rings; the daily insight; Health and Stress monitor tiles; calibration;
/// My day (ask bar, activities, tonight's sleep); My dashboard.
struct TodayView: View {
    @AppStorage(SettingsKey.hijriAdjustment) private var hijriAdjustment = 0
    // Settings opens over everything from Profile's gear (WHOOP). It is held here, not on the
    // Profile page: switching the language rebuilds the views, and Settings must stay open.
    @ObservedObject private var settings = SettingsPresenter.shared

    var body: some View {
        TimelineView(.everyMinute) { context in
            TodayContent(clock: context.date, hijri: HijriDate(context.date, adjustmentDays: hijriAdjustment))
        }
        .navigationDestination(for: HealthRoute.self) { $0.destination }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $settings.isOpen) { NavigationStack { SettingsView() } }
    }
}

private struct TodayContent: View {
    let clock: Date
    /// The timeline ticks once a minute; a drink logged since must still count.
    var now: Date { max(clock, Date.now) }
    let hijri: HijriDate
    @Environment(\.modelContext) private var context
    @Environment(\.openCoach) private var openCoach
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    @AppStorage(SettingsKey.waterGoal) private var waterGoal = 2500.0
    @AppStorage("home.getStarted.hidden") private var getStartedHidden = false
    @AppStorage(SettingsKey.kcalGoal) private var kcalGoal = 2300.0
    @AppStorage(SettingsKey.proteinGoal) private var proteinGoal = 140.0
    @AppStorage(SettingsKey.featureCaffeine) private var showCaffeine_ = true
    @AppStorage(SettingsKey.sleepNeed) private var sleepNeed = 8.0
    @AppStorage(SettingsKey.featureHijri) private var showHijri = true
    @AppStorage(SettingsKey.hijriAdjustment) private var hijriAdjustment = 0
    @AppStorage(SettingsKey.caffeineHalfLife) private var halfLife = 5.0
    @AppStorage(SettingsKey.caffeineSleepThreshold) private var threshold = 50.0
    @AppStorage(TodaySection.briefing.key) private var hideBriefing = false
    @AppStorage(TodaySection.responses.key) private var hideResponses = false
    @AppStorage(TodaySection.body.key) private var hideBody = false
    @AppStorage(TodaySection.fuel.key) private var hideFuel = false
    @AppStorage(TodaySection.timeline.key) private var hideTimeline = true
    @AppStorage(DashStore.key) private var dashRaw = ""
    @AppStorage(HiddenMetrics.recoveryKey) private var hideRecovery = false
    @AppStorage(TodaySection.journalKey) private var hideJournal = false
    @AppStorage(HiddenMetrics.weightKey) private var hideWeight = false
    @State private var showMeal = false
    @State private var showCaffeine = false
    @State private var showJournal = false
    /// The journal opened by itself after waking (WHOOP asks about yesterday first).
    @State private var morningJournal = false
    @State private var showAddActivity = false
    @State private var showStrength = false
    @State private var recording = false
    @State private var customizing = false
    @State private var showStreak = false
    @State private var celebrate: Int?
    @State private var confirming: DetectedWorkout?
    @State private var dayOffset = TodayContent.startOffset
    @State private var logged = 0
    /// Settings > App settings > New design.
    @AppStorage(NewDesign.key) private var newDesign = true
    /// The dashboard tiles' last seven days, read away from the main thread.
    @State private var dashWeeks: [DashMetric: [DashWeek.Point]] = [:]
    @State private var manual = ActivityStore.manual
    /// Today's insight, worked out outside body (it reads and writes UserDefaults).
    @State private var insightStack: [(DailyInsight, String)] = []
    /// Stored nights, read once per refresh, never while drawing.
    @State private var storedNights: [SleepNight] = []
    private var nightsStored: Int { storedNights.count }
    /// The earlier day on show (dayOffset < 0), rebuilt from stored data off the main thread.
    @State private var pastDay: PastDay?
    @State private var pastLoading = false
    /// The first day with stored data: how far back the pager goes.
    @State private var firstDay: Date?
    @State private var showCalendar = false
    /// Pull to refresh: the insight capsule spins, then WHOOP's "Data caught up" banner.
    @State private var refreshing = false
    @State private var caughtUp: Date? = TodayContent.testCaughtUp
    /// The pull past the top (WHOOP's arrow and logo). Held, not watched: a scroll frame
    /// redraws only the arrow, the logo and the top bar.
    @State private var pull = HomePull()
    /// Breathing rate per night, read once per refresh (Health monitor).
    @State private var respHistory: [Date: Double] = [:]
    /// WHOOP's own nightly breathing rate and blood oxygen from an imported export, by wake day.
    @State private var whoopResp: [Date: Double] = [:]
    @State private var whoopSpO2: [Date: Double] = [:]
    /// Health Monitor's vitals with their ranges, so the Home tile says what the page says.
    @State private var healthVitals: [Vital] = []
    @ObservedObject private var insights = BandInsights.shared
    @ObservedObject private var band = BandHub.ble
    @ObservedObject private var ach = Achievements.shared
    @ObservedObject private var launch = LaunchState.shared
    @AppStorage(IntroSet.td.seenKey) private var introSeen = false
    @ObservedObject private var responses = ResponseCenter.shared
    @ObservedObject private var journal = JournalStore.shared
    /// Whether the big rings have scrolled away; watched only by the small pinned rings, so
    /// crossing that point no longer redraws the whole page.
    @State private var sticky = StickyRingsState()
    private static let scrollSpace = "home.scroll"

    var body: some View {
        let dayStart = Fmt.calendar.startOfDay(for: now)
        let today = entries.filter { $0.date >= dayStart && $0.date < dayStart.addingTimeInterval(86_400) }
        let meals = today.filter { $0.kind == .meal }
        let kcal = meals.reduce(0) { $0 + $1.amount }
        let protein = meals.reduce(0) { $0 + ($1.protein ?? 0) }
        let water = today.filter { $0.kind == .water }.reduce(0) { $0 + $1.amount }
        let logger = IntakeLogger(context: context)
        let _ = dashRaw

        ScrollView {
            // Wateen's own cards follow
            // under "More from Wateen".
            VStack(alignment: .leading, spacing: 0) {
                // Each section is its own view behind AnyView. As one view, the page's type grew so
                // deep that working it out overflowed the iPhone's main-thread stack at launch.
                AnyView(headerSection)
                if dayOffset == 0 {
                    if newDesign { AnyView(newDaySection(logger: logger)) } else { AnyView(myDaySection(logger: logger)) }
                    AnyView(dashboardSection)
                    AnyView(moreSection(dayStart: dayStart, today: today, kcal: kcal, protein: protein, water: water, logger: logger))
                } else {
                    AnyView(pastSection(logger: logger))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, pull.simulated)
            .padding(.bottom, 24)
            .background { SystemRefreshSpinnerHider().frame(width: 0, height: 0) }
            .background(alignment: .top) {
                // Behind the rings' middle; wider than the page so its edge never shows.
                if newDesign, let glow { HomeGlow(color: glow).padding(.horizontal, -60).offset(y: -80 + pull.simulated) }
            }
        }
        .coordinateSpace(.named(Self.scrollSpace))
        .trackHomePull(pull)
        .refreshable {
            guard dayOffset == 0 else { await loadPast(); return }
            refreshing = true
            pull.refreshing = true
            BandHub.ble.checkConnection()
            await insights.refreshNow()
            pull.refreshing = false
            refreshing = false
            let synced = band.lastSync ?? insights.updated ?? .now
            // WHOOP: the page springs back first, then the banner opens under the top bar,
            // stays a moment and closes.
            Task {
                try? await Task.sleep(nanoseconds: 450_000_000)
                withAnimation(.easeOut(duration: 0.3)) { caughtUp = synced }
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                withAnimation(.easeInOut(duration: 0.3)) { caughtUp = nil }
            }
        }
        // WHOOP-005/006: once the rings scroll away, small rings stay pinned at the top.
        .overlay(alignment: .top) {
            StickyRingsOverlay(state: sticky, shown: dayOffset == 0) { stickyRings }
        }
        .whoopPage()
        .pageCoach(.today, bar: false)
        .featureIntro(.td)
        .sensoryFeedback(.success, trigger: logged)
        .onAppear {
            pickInsight(protein: protein)
            storedNights = BandStore.shared.nights()
            respHistory = RespStore.all()
            responses.evaluate(entries.filter { $0.kind != .water && $0.date > now.addingTimeInterval(-86400) }.map(\.date))
            if let z = insights.strain?.zoneMinutes { ZoneLog.record(z) }
            celebrateStreak()
        }
        .onChange(of: introduced) { celebrateStreak() }
        .onChange(of: entries.count) { pickInsight(protein: protein) }
        // The minute's tick, never `now`: that reads the clock, so it changed at every draw, and
        // the live stress it asked for drew the page again. Home, Health and Lab redrew without
        // end and the whole app lagged.
        .onChange(of: clock) {
            // Night 3: with the app left open all night, sleep debt and tonight's
            // need stayed on yesterday's numbers. Re-score every 10 minutes.
            if now.timeIntervalSince(insights.updated ?? .distantPast) > 600 { insights.refresh() }
            // Stress reads live between full refreshes, as Whoop's tile does.
            else { insights.updateLiveStress(now: now) }
            pickInsight(protein: protein)
            responses.evaluate(entries.filter { $0.kind != .water && $0.date > now.addingTimeInterval(-86400) }.map(\.date))
            if let z = insights.strain?.zoneMinutes { ZoneLog.record(z) }
        }
        .onChange(of: insights.updated) {
            pickInsight(protein: protein); storedNights = BandStore.shared.nights(); respHistory = RespStore.all()
        }
        .task(id: PastKey(day: shownDay, past: dayOffset < 0, updated: insights.updated)) { await loadPast() }
        .task(id: insights.updated) {
            // Off the main thread: each vital reads 30 days of nights and the Whoop export.
            healthVitals = await Task.detached(priority: .utility) {
                [TrendMetric.respiratoryRate, .restingHR, .hrv, .skinTemp].map { Vital.make($0, measured: $0 != .respiratoryRate) }
            }.value
            pickInsight(protein: protein)
        }
        .task(id: DashKey(on: newDesign, raw: dashRaw, updated: insights.updated)) {
            guard newDesign else { return }
            let weeks = await DashWeek.load(DashStore.metrics)
            if weeks != dashWeeks { dashWeeks = weeks }
        }
        .task { firstDay = await Task.detached(priority: .utility) { DayHistory.firstDay() }.value }
        .task {
            // Read off the main thread: the export can be large.
            let found = await Task.detached(priority: .utility) { () -> ([Date: Double], [Date: Double]) in
                var resp: [Date: Double] = [:], spo2: [Date: Double] = [:]
                for d in BandStore.shared.savedImport()?.days ?? [] {
                    let day = Fmt.calendar.startOfDay(for: d.wakeOnset ?? d.cycleStart.addingTimeInterval(86400))
                    if let r = d.respiratoryRate { resp[day] = r }
                    if let o = d.spo2 { spo2[day] = o }
                }
                return (resp, spo2)
            }.value
            whoopResp = found.0; whoopSpO2 = found.1
        }
        .sheet(isPresented: $showCalendar) { calendarSheet }
        .onChange(of: ach.streak) { _, s in
            celebrateStreak(s)
        }
        .sheet(isPresented: $showMeal) {
            AddFoodSheet { name, kcal, p, c, f, date in
                logger.logMeal(name, kcal: kcal, protein: p, carbs: c, fat: f, at: date); logged += 1
            }
        }
        .sheet(isPresented: $showJournal) { JournalView() }
        .fullScreenCover(isPresented: $morningJournal) { JournalView(morning: true) }
        .modifier(MorningJournalOpener(busy: somethingOpen, open: $morningJournal))
        .sheet(isPresented: $showCaffeine) {
            CustomCaffeineSheet { mg, date in logger.logCaffeine(mg, label: "Caffeine", at: date); logged += 1 }
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showAddActivity) {
            AddActivitySheet { m in manual.append(m); ActivityStore.manual = manual }
                .presentationDetents([.medium])
        }
        .sheet(item: $confirming) { w in ConfirmWorkoutSheet(workout: w) { logged += 1 } }
        .sheet(isPresented: $customizing) { CustomizeDashboardView { dashRaw = UserDefaults.standard.string(forKey: DashStore.key) ?? "" } }
        .sheet(isPresented: $showStreak) { NavigationStack { StreakInfoView() } }
        .sheet(item: Binding(get: { celebrate.map { Milestone(id: $0) } }, set: { if $0 == nil { celebrate = nil } })) { m in
            StreakCelebration(milestone: m.id)
                .onDisappear { StreakCelebration.markShown(m.id) }
        }
        // Also fires with the current value when Home appears, so a launch from the icon counts.
        .onReceive(AppRouter.shared.$startActivity) { asked in
            // A moment for an open Coach sheet to close: iOS shows only one thing at a time.
            if asked { Task { try? await Task.sleep(nanoseconds: 450_000_000); startIfAsked() } }
        }
        .fullScreenCover(isPresented: $recording, onDismiss: { manual = ActivityStore.manual }) { LiveWorkoutView() }
        .fullScreenCover(isPresented: $showStrength, onDismiss: { manual = ActivityStore.manual }) { StrengthTrainerView() }
        .modifier(AchievementUnlocks(busy: somethingOpen))
    }

    /// "Start Activity" on the app icon.
    private func startIfAsked() {
        guard AppRouter.shared.startActivity else { return }
        AppRouter.shared.startActivity = false
        recording = true
    }

    /// A new streak milestone, once nothing lies over Home.
    private func celebrateStreak(_ streak: Int? = nil) {
        guard introduced, celebrate == nil, !morningJournal, !Self.screenCheck, let m = StreakCelebration.due(streak: streak ?? ach.streak) else { return }
        celebrate = m
    }

    /// Home's introduction was seen and the opening logo is gone.
    private var introduced: Bool { introSeen && !launch.covered }

    /// A sheet, a workout or a past day is open: a new achievement waits.
    private var somethingOpen: Bool {
        morningJournal || showMeal || showCaffeine || showJournal || showAddActivity || showStrength || recording || customizing
            || showStreak || showCalendar || !(introduced || Self.screenCheck) || celebrate != nil || confirming != nil || dayOffset != 0
    }

    // MARK: Page sections

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            PinnedTopBar(model: pull) { topBar }
            if let t = caughtUp, dayOffset == 0 {
                // WHOOP: 31.3 pt under the top bar, pushing the page down while it shows.
                CaughtUpBanner(time: t)
                    .padding(.top, 31.3)
                    .transition(.opacity)
            }
            wordmark
                .overlay(alignment: .trailing) { DemoBadge() }
                .overlay { PullLogo(model: pull).offset(y: -HomePull.M.logoAboveWordmark) }
                .padding(.top, 26)
            rings
                .padding(.top, 22)
                .background {
                    GeometryReader { g in
                        Color.clear
                            .onChange(of: g.frame(in: .named(Self.scrollSpace)).maxY < 0) { _, gone in if sticky.gone != gone { sticky.gone = gone } }
                    }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func myDaySection(logger: IntakeLogger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !insightStack.isEmpty && HomePin.current == nil {
                InsightStack(cards: insightStack, refreshing: refreshing) { id in
                    DailyInsights.dismiss(id)
                    withAnimation(.spring(duration: 0.4)) { insightStack.removeAll { $0.0.id == id } }
                }
                .padding(.top, 27)
                .transition(.opacity)
            }
            HStack(spacing: 12) {
                healthTile
                stressTile
            }
            .padding(.top, insightStack.isEmpty || HomePin.current != nil ? 27 : 17)

            if !insights.baseline.isReady && !getStartedHidden && HomePin.current == nil {
                getStarted.padding(.top, 33)
            }

            WSectionTitle(title: "My Day") { plusMenu(logger: logger) }.padding(.top, 33)
            OutlookButton(night: NightHome.isNight(now)).padding(.top, 17)
            activitiesCard.padding(.top, 17)
            tonightCard(corner: 12).padding(.top, 17)
            if !hideJournal { journalCard.padding(.top, 17) }

            if !insights.baseline.isReady {
                WSectionTitle(title: "Looking Ahead") { EmptyView() }.padding(.top, 27)
                calibrationCard.padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The glow's colour: Recovery's, once there is one to show.
    private var glow: Color? {
        guard !hideRecovery else { return nil }
        return (dayOffset == 0 ? insights.recovery?.score : pastDay?.recoveryValue).map { Palette.recovery(score: $0) }
    }

    /// The new design's middle: the sentence, My Day, the journal, then the cards and monitors.
    private func newDaySection(logger: IntakeLogger) -> some View {
        let recovery = insights.recovery?.score
        return VStack(alignment: .leading, spacing: 0) {
            DaySentenceView(sentence: hideRecovery ? nil : .of(recovery: recovery, strain: insights.strain?.strain,
                                                               target: StrainTarget.range(recovery: recovery), ready: insights.baseline.isReady),
                            night: NightHome.isNight(now))
                .padding(.top, 22)
            if !insights.baseline.isReady && !getStartedHidden { getStarted.padding(.top, 22) }
            newDayCard(logger: logger).padding(.top, 16)
            tonightCard(corner: 18).padding(.top, 12)
            if !hideJournal { newJournalCard.padding(.top, 12) }
            if !insightStack.isEmpty {
                InsightStack(cards: insightStack, refreshing: refreshing) { id in
                    DailyInsights.dismiss(id)
                    withAnimation(.spring(duration: 0.4)) { insightStack.removeAll { $0.0.id == id } }
                }
                .padding(.top, 14)
                .transition(.opacity)
            }
            HStack(spacing: 12) {
                healthTile
                stressTile
            }
            .padding(.top, insightStack.isEmpty ? 12 : 22)
            if !insights.baseline.isReady {
                WSectionTitle(title: "Looking Ahead") { EmptyView() }.padding(.top, 27)
                calibrationCard.padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// My Day as a line from last night through today's activities.
    private func newDayCard(logger: IntakeLogger) -> some View {
        let dayStart = insights.day?.start ?? Fmt.calendar.startOfDay(for: now)
        let rows = dayRows(manual.filter { $0.start >= dayStart })
        let night = insights.night
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("My Day").homeCaps(12).accessibilityAddTraits(.isHeader)
                Spacer()
                plusMenu(logger: logger)
            }
            .padding(.bottom, 6)
            if let n = night {
                NavigationLink(value: HealthRoute.sleep) {
                    DayLine(title: tr("Sleep"), detail: tr("%@ to %@", n.inBed.wTime, n.outOfBed.wTime), value: Fmt.clock(minutes: n.asleepMinutes), tint: Palette.sleep)
                }
                .buttonStyle(.plain)
                .dayLineRow(first: true, last: rows.isEmpty)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                dayLine(row).dayLineRow(first: i == 0 && night == nil, last: i == rows.count - 1)
            }
            if night == nil && rows.isEmpty {
                Text(tr("Nothing yet.")).font(.w(15)).foregroundStyle(.wText2).frame(minHeight: 40)
            }
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder private func dayLine(_ row: DayRow) -> some View {
        switch row {
        case .nap(let nap):
            NavigationLink(value: HealthRoute.sleep) {
                DayLine(title: tr("Nap"), detail: tr("%@ to %@", nap.start.wTime, nap.end.wTime), value: Fmt.clock(minutes: nap.minutes), tint: Palette.sleep)
            }
            .buttonStyle(.plain)
        case .detected(let w):
            NavigationLink { ActivityDetailView(detected: w, zones: insights.zones) } label: {
                DayLine(title: WorkoutTypeGuess.title(for: w),
                        detail: w.start.wTime + " · " + Fmt.duration(minutes: w.minutes) + (WorkoutTypeGuess.isConfirmed(w) ? "" : " · " + tr("Auto-detected")),
                        value: Fmt.decimal(w.strain), tint: Palette.activity)
            }
            .buttonStyle(.plain)
        case .manual(let m):
            NavigationLink { WorkoutDetailView(manual: m) } label: {
                DayLine(title: m.name, detail: m.start.wTime + " · " + Fmt.duration(minutes: m.minutes), value: m.strain.map { Fmt.decimal($0) } ?? "—", tint: Palette.activity)
            }
            .buttonStyle(.plain)
        }
    }

    /// Asks about yesterday until it is answered; then it leads to what the habits do to you.
    private var newJournalCard: some View {
        let cal = Fmt.calendar
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now)) ?? now
        let done = !journal.day(yesterday).answers.isEmpty
        return HStack(spacing: 12) {
            Button { if done { showJournal = true } else { morningJournal = true } } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tr(done ? "Yesterday is logged" : "How was yesterday?")).font(.w(17, .semibold)).foregroundStyle(.wText)
                        Text(tr(done ? "Tap to open your journal" : "A few quick questions")).font(.w(13)).foregroundStyle(.wText2)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if !done { CapsuleButtonLabel(title: "Start") }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if done {
                NavigationLink {
                    ScrollView { PatternsSection(entries: entries).padding(16) }
                        .whoopPage()
                        .navigationTitle(tr("Behavior insights"))
                        .navigationBarTitleDisplayMode(.inline)
                } label: { CapsuleButtonLabel(title: "Insights", filled: false) }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Behavior insights"))
            }
        }
        .newCard()
    }

    /// The dashboard's tiles in pairs, its charts across the page.
    private func tiles(_ metrics: [DashMetric]) -> some View {
        VStack(spacing: 12) {
            ForEach(DashMetric.rows(metrics), id: \.self) { row in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(row) { m in tile(m) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func tile(_ m: DashMetric) -> some View {
        switch m {
        case .stressChart: NavigationLink(value: HealthRoute.stress) { StressHomeCard() }.buttonStyle(.plain)
        case .strainRecoveryChart: NavigationLink(value: HealthRoute.strain) { WeekBarsCard() }.buttonStyle(.plain)
        default:
            let face = DashTile(metric: m, value: DashValues.value(m, entries: entries), week: dashWeeks[m] ?? [])
            if let t = m.trend {
                NavigationLink { TrendsView(metric: t) } label: { face }.buttonStyle(.plain)
            } else if let k = m.zoneKind {
                NavigationLink { ZoneTrendView(kind: k) } label: { face }.buttonStyle(.plain)
            } else { face }
        }
    }

    private var dashboardSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            WSectionTitle(title: "My Dashboard") {
                Button { customizing = true } label: {
                    HStack(spacing: 10) {
                        Text("Customize").homeCaps(11.3)
                        Image(systemName: "pencil").font(.w(18)).foregroundStyle(.wText)
                    }
                    .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 26)
            if !insights.baseline.isReady {
                // WHOOP's note while the band calibrates.
                VStack(alignment: .leading, spacing: 6) {
                    Text("Personalization in progress").font(.w(16, .semibold)).foregroundStyle(.wText)
                    Text("As your band calibrates to your body, you'll gain more insight into your trends here.")
                        .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 6)
            }
            let shown = DashStore.metrics.filter { !HiddenMetrics.hides($0, recoverySleep: hideRecovery, weight: hideWeight) }
            Group {
                if newDesign { tiles(shown) } else {
                VStack(spacing: 14) {
                    ForEach(shown) { m in
                        switch m {
                        case .stressChart: NavigationLink(value: HealthRoute.stress) { StressHomeCard() }.buttonStyle(.plain)
                        case .strainRecoveryChart: NavigationLink(value: HealthRoute.strain) { StrainRecoveryHomeCard() }.buttonStyle(.plain)
                        default:
                            if let t = m.trend {
                                NavigationLink { TrendsView(metric: t) } label: { DashRow(metric: m, value: DashValues.value(m, entries: entries)) }.buttonStyle(.plain)
                            } else if let k = m.zoneKind {
                                NavigationLink { ZoneTrendView(kind: k) } label: { DashRow(metric: m, value: DashValues.value(m, entries: entries)) }.buttonStyle(.plain)
                            } else {
                                DashRow(metric: m, value: DashValues.value(m, entries: entries))
                            }
                        }
                    }
                }
                }
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func moreSection(dayStart: Date, today: [IntakeEntry], kcal: Double, protein: Double, water: Double, logger: IntakeLogger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Wateen's own cards, below WHOOP's sections.
            WSectionTitle(title: "More from Wateen") { EmptyView() }.padding(.top, 26)
            VStack(alignment: .leading, spacing: 17) {
                dateLine
                if missedNight { missedNightCard }
                if RamadanSchedule.isActive(now: now) {
                    // Water since the last iftar: the eating window runs past midnight.
                    let rDay = RamadanSchedule.day(now: now)
                    let windowStart = rDay.state == .eating ? rDay.iftar.addingTimeInterval(-86_400) : dayStart
                    RamadanCard(now: now, waterToday: entries.filter { $0.kind == .water && $0.date >= windowStart && $0.date <= now }.reduce(0) { $0 + $1.amount })
                }
                if !hideBriefing { briefingCard(today: today, water: water, kcal: kcal) }
                if !hideResponses { responsesCard(today: today) }
                if !hideBody { bodyCard }
                if !hideFuel { fuelCard(kcal: kcal, protein: protein, water: water, logger: logger) }
                if !hideTimeline {
                    Text("Timeline").font(.w(21, .semibold)).foregroundStyle(.wText)
                        .accessibilityAddTraits(.isHeader).padding(.top, 9)
                    Timeline(entries: today, now: now, responses: responses.responses, bandEvents: bandEvents(dayStart: dayStart))
                }
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pastSection(logger: IntakeLogger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // WHOOP's earlier day: rings, My Day, that day's
            // activities sleep to sleep, and My Journal for that week.
            WSectionTitle(title: "My Day") { plusMenu(logger: logger) }.padding(.top, 33)
            if let d = pastDay {
                OutlookButton(past: d).padding(.top, 17)
            }
            pastActivitiesCard.padding(.top, 17)
            if !hideJournal { journalCard.padding(.top, 17) }
            dateLine.padding(.top, 24)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct Milestone: Identifiable { let id: Int }
    private struct DashKey: Equatable { let on: Bool; let raw: String; let updated: Date? }
    /// CI screen check: `-wateen.ui.daysBack 1` opens the day before (a "-1" value would read as a flag).
    private static var startOffset: Int {
        #if DEBUG
        return -max(0, Int(UITestHook.arg("daysBack") ?? "") ?? 0)
        #else
        return 0
        #endif
    }
    private struct PastKey: Equatable { let day: Date; let past: Bool; let updated: Date? }

    private func loadPast() async {
        guard dayOffset < 0 else { pastDay = nil; return }
        let day = shownDay
        if pastDay.map({ !Fmt.calendar.isDate($0.label, inSameDayAs: day) }) ?? true { pastDay = nil }
        pastLoading = true
        let loaded = await Task.detached(priority: .userInitiated) { DayHistory.load(label: day) }.value
        guard Fmt.calendar.isDate(day, inSameDayAs: shownDay) else { return }
        pastDay = loaded
        pastLoading = false
    }

    /// How far back the pager goes: the first day with stored data (at least a week, so
    /// the arrows behave the same before the first sync finishes).
    private var minOffset: Int {
        let cal = Fmt.calendar
        guard let first = firstDay else { return -6 }
        let back = cal.dateComponents([.day], from: cal.startOfDay(for: first), to: insights.dayLabel).day ?? 0
        return -max(0, back)
    }

    /// WHOOP: tapping the date opens a calendar back to the first recorded day.
    private var calendarSheet: some View {
        let cal = Fmt.calendar
        let today = insights.dayLabel
        let first = cal.date(byAdding: .day, value: minOffset, to: today) ?? today
        return NavigationStack {
            DatePicker(tr("Day"), selection: Binding(get: { shownDay }, set: { d in
                let off = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: d)).day ?? 0
                dayOffset = min(0, max(minOffset, off))
                showCalendar = false
            }), in: first...today, displayedComponents: .date)
            .datePickerStyle(.graphical)
            .tint(Palette.brand)
            .padding(.horizontal, 16)
            .navigationTitle(tr("Go to a day"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { showCalendar = false } }
                if dayOffset != 0 {
                    ToolbarItem(placement: .confirmationAction) { Button(tr("Today")) { dayOffset = 0; showCalendar = false } }
                }
            }
            Spacer(minLength: 0)
        }
        .presentationDetents([.medium, .large])
    }

    /// Screen checks: the "Data caught up" banner on show.
    private static var testCaughtUp: Date? {
        #if DEBUG
        if UITestHook.arg("caughtUp") == "1" { return Fmt.calendar.date(bySettingHour: 15, minute: 0, second: 0, of: .now) }
        #endif
        return nil
    }

    /// The CI screen check opens Today directly; the streak pop-up would cover it.
    private static var screenCheck: Bool {
        #if DEBUG
        UITestHook.screen != nil
        #else
        false
        #endif
    }

    // MARK: Top bar

    /// The day on show. Today is the tracked day (sleep to sleep), so after midnight
    /// and before sleeping it is still the day you woke on, as in WHOOP.
    private var shownDay: Date { Fmt.calendar.date(byAdding: .day, value: dayOffset, to: insights.dayLabel) ?? now }
    /// Today's day began on an earlier date: you're still up from yesterday (WHOOP keeps you on that day until you sleep).
    private var spansMidnight: Bool { !Fmt.calendar.isDate(insights.dayLabel, inSameDayAs: now) }

    private var topBar: some View {
        ZStack {
        HStack(spacing: 8) {
            // WHOOP: the profile picture (32 pt) with the streak pill
            // laid over its right side, cutting about 5 pt off it; tapping the picture opens
            // Profile as a page, whose gear opens Settings.
            ZStack(alignment: .leading) {
                NavigationLink(value: HealthRoute.profile) { ProfileAvatar(size: 32) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("Profile"))
                Button { showStreak = true } label: {
                    StreakPill(bare: true).padding(.leading, 16).padding(.trailing, 10).frame(height: 32)
                        .background(Color(light: 0xE4E7EA, dark: 0x2F373C), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.leading, 27)
            }
            Spacer(minLength: 4)
            batteryView
        }
        // WHOOP: just opened, its logo turns here until today is worked out; the last numbers show meanwhile.
        if insights.settled || dayOffset != 0 || Self.screenCheck { pager } else { TurningMark(size: 24).transition(.opacity) }
        }
        .frame(height: 32)
    }

    private var pager: some View {
        HStack(spacing: 0) {
            Button { withAnimation(.snappy) { dayOffset = max(minOffset, dayOffset - 1) } } label: {
                Image(systemName: "chevron.backward").font(.w(12, .bold)).frame(width: 28, height: 30)
            }
            .disabled(dayOffset <= minOffset)
            .accessibilityLabel(tr("Previous day"))
            // WHOOP: "TODAY", "DEC 8 TO TODAY" while up past midnight, else the date ("SAT, DEC 12"); tap for a calendar.
            Button { showCalendar = true } label: {
                Text(dayOffset != 0 ? shownDay.wFormatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
                     : spansMidnight ? tr("%@ to Today", shownDay.wFormatted(.dateTime.month(.abbreviated).day())) : tr("Today"))
                    .homeCaps(11.5)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 10)
                    .frame(minWidth: 82, minHeight: 26)
                    .background(Color(light: 0xD5D9DC, dark: 0x454C51), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint(tr("Opens a calendar"))
            Button { withAnimation(.snappy) { dayOffset = min(0, dayOffset + 1) } } label: {
                Image(systemName: "chevron.forward").font(.w(12, .bold)).frame(width: 28, height: 30)
            }
            .disabled(dayOffset >= 0)
            .accessibilityLabel(tr("Next day"))
        }
        .foregroundStyle(.wText)
        .frame(minWidth: 138, minHeight: 30)
        .background(Color(light: 0xE6E9EB, dark: 0x31383D), in: Capsule())
    }

    private var batteryView: some View {
        let connected = band.phase == .connected || HomePin.current != nil
        return NavigationLink(value: HealthRoute.band) {
            HStack(spacing: 5) {
                if let b = HomePin.current?.battery ?? band.battery {
                    Text(Fmt.percent(b)).font(.wNum(15, .medium)).monospacedDigit().foregroundStyle(.wText2)
                }
                // WHOOP's band seen from the side, with a green dot while connected.
                ZStack(alignment: .topTrailing) {
                    BandGlyph().stroke(Palette.textPrimary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 18, height: 23)
                    if connected {
                        Circle().fill(Color(hex: 0x16D98A)).frame(width: 7, height: 7)
                            .overlay(Circle().stroke(Palette.background, lineWidth: 1.2)).offset(x: 2, y: 2)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(connected ? tr("Band connected") : tr("Band not connected"))
        .accessibilityValue(band.battery.map { Fmt.percent($0) } ?? "")
    }

    private var wordmark: some View {
        // The name alone, without the round mark.
        WateenNameView(size: 14).foregroundStyle(.wText)
        .environment(\.layoutDirection, .leftToRight)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wateen")
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Date (restored from build 158: Gregorian and, if switched on, Hijri)

    private var dateLine: some View {
        let day = shownDay
        let hijriDay = dayOffset == 0 ? hijri : HijriDate(day, adjustmentDays: hijriAdjustment)
        let gregorian = day.wFormatted(.dateTime.weekday(.wide).day().month(.wide))
        let text = showHijri ? gregorian + " · " + (AppLanguage.isArabic ? hijriDay.arabicText : hijriDay.englishText).displayDigits : gregorian
        return Text(verbatim: text)
            .font(.w(15)).foregroundStyle(.wText2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
    }

    // MARK: Briefing, responses, body (restored from build 158)

    private func briefingCard(today: [IntakeEntry], water: Double, kcal: Double) -> some View {
        let model = CaffeineModel(halfLifeHours: halfLife)
        let doses = entries.filter { $0.kind == .caffeine && $0.date > now.addingTimeInterval(-model.lookback) }.caffeineDoses
        let caffeine = model.amount(at: now, doses: doses)
        let clearBy = model.timeBelow(threshold, after: now, doses: doses)
        let plan = SleepPlanner.plan(entries: entries, now: now)
        return WCard {
            VStack(alignment: .leading, spacing: 10) {
                WCardHeader(title: "Today's briefing", chevron: false)
                Text(tr(briefingLine)).font(.w(15, .semibold)).foregroundStyle(.wText)
                    .fixedSize(horizontal: false, vertical: true)
                if let r = insights.recovery, !hideRecovery {
                    evidence(.estimate, tr("Recovery %lld%%.", r.score) + " " + tr(r.hrvZ >= 0 ? "HRV is above your baseline." : "HRV is below your baseline.") + " " + tr(r.rhrZ <= 0 ? "Resting heart rate is at or below it." : "Resting heart rate is above it."),
                             note: tempNote(r))
                }
                if showCaffeine_ && caffeine >= 1 {
                    evidence(.estimate, tr("About %lld mg of caffeine is still active.", Int(caffeine.rounded())),
                             note: clearBy.map { $0 <= now ? tr("Already below the %lld mg sleep-safe level.", Int(threshold))
                                   : $0.daysAfter(now) >= 2 ? tr("Stays above %lld mg for more than a day.", Int(threshold))
                                   : tr($0.daysAfter(now) == 0 ? "Below %lld mg from about %@." : "Below %lld mg from about %@ tomorrow.", Int(threshold), $0.wTime) })
                }
                if water > 0 || kcal > 0 {
                    evidence(.measured, tr("Logged so far: %@ of water, %lld kcal.", Fmt.water(water), Int(kcal)), note: nil)
                }
                let coffeeNote: String? = !showCaffeine_ ? nil
                    : (plan.coffeeCutoff.map { tr("Last coffee by %@.", $0.wTime) } ?? tr("No more coffee today if you want to sleep well."))
                evidence(.estimate, plan.bedIsNow(now) ? tr("Go to bed now for your sleep need.") : tr("Bed by %@ for your sleep need.", plan.bedtime.wTime), note: coffeeNote)
                if (!showCaffeine_ || caffeine < 1) && water == 0 && kcal == 0 {
                    evidence(.measured, tr("Nothing logged yet today."), note: nil)
                }
            }
        }
    }

    private var briefingLine: String {
        if insights.recovery != nil { return "Here's how your body is doing today." }
        if insights.night != nil { return "Sleep is recorded. Recovery starts once Wateen knows your baseline." }
        return "Your recovery, sleep and strain start after your first night with the band."
    }

    private func tempNote(_ r: RecoveryScore) -> String? {
        guard insights.night?.liveOnly != true, let d = r.tempDelta, abs(d) >= 0.5 else { return nil }
        return tr("Skin temperature is %@° from your normal.", Fmt.signed(d))
    }

    private func evidence(_ kind: ClaimChip.Kind, _ text: String, note: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            ClaimChip(kind: kind)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: text).font(.w(14)).foregroundStyle(.wText)
                if let note { Text(verbatim: note).font(.w(13)).foregroundStyle(.wText2) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Heart-rate change after today's caffeine and meals. Measured once each, never called a cause.
    @ViewBuilder private func responsesCard(today: [IntakeEntry]) -> some View {
        let reacted = today.filter { $0.kind != .water }.compactMap { e in responses.response(for: e.date).map { (e, $0) } }
        if !reacted.isEmpty {
            WCard {
                VStack(alignment: .leading, spacing: 10) {
                    WCardHeader(title: "How your body responded", chevron: false)
                    ForEach(reacted.indices, id: \.self) { i in
                        let pair = reacted[i]
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            ClaimChip(kind: .measured)
                            Text(verbatim: ResponseCenter.sentence(pair.1, label: pair.0.displayName))
                                .font(.w(14)).foregroundStyle(.wText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text("One event is a measurement, not a pattern. Lab looks for patterns over weeks.")
                        .font(.w(12)).foregroundStyle(.wText3)
                }
            }
        }
    }

    /// Live heart rate (resting HR when not live), HRV and the usual range.
    private var bodyCard: some View {
        NavigationLink(value: HealthRoute.vitals) {
            WCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        // Its own view: each beat redraws this number, not the whole page.
                        TodayLiveHR(resting: insights.night?.restingHR)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text(tr("HRV")).trackedCaps(11, color: .wText2)
                            bodyValue(insights.night?.rmssd.map { "\(Int($0.rounded()))" }, unit: tr("ms"))
                        }
                    }
                    if let b = insights.baseline.lnRMSSD, let r = insights.baseline.restingHR {
                        Text(tr("Your usual: HRV %lld–%lld ms, resting HR %lld–%lld bpm.", Int(exp(b.mean - b.sd)), Int(exp(b.mean + b.sd)), Int(r.mean - r.sd), Int(r.mean + r.sd)))
                            .font(.w(13)).foregroundStyle(.wText2)
                    } else {
                        Text(tr(band.isPaired ? "Your usual range appears after 3 nights with the band." : "Live heart rate and your usual range appear once the band is paired."))
                            .font(.w(13)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func bodyValue(_ value: String?, unit: String) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 3) {
            Text((value ?? "—").displayDigits).font(.wNum(22, .bold)).monospacedDigit()
                .foregroundStyle(value == nil ? Palette.textTertiary : Palette.textPrimary)
            Text(unit).font(.w(12)).foregroundStyle(.wText2)
        }
    }

    // MARK: Rings

    private var rings: some View {
        // The ring shows the sleep score, the same number as the Sleep page. An earlier day
        // comes from DayHistory: scored as the Trends view scores it, against the four nights before it.
        let pin = dayOffset == 0 ? HomePin.current : nil
        let past = dayOffset < 0 ? pastDay : nil
        let sleepPct: Int? = pin?.sleep ?? (dayOffset == 0 ? SleepNumbers.percent(insights) : past?.sleepPercent)
        let recovery = pin?.recovery ?? (dayOffset == 0 ? insights.recovery?.score : past?.recoveryValue)
        let strain = pin?.strain ?? (dayOffset == 0 ? insights.strain?.strain : past?.strainValue)
        let target = dayOffset == 0 ? StrainTarget.range(recovery: recovery)
            : (StrainTarget.isOn ? recovery.map { StrainPlanner.target(recovery: $0) } : nil)
        let small: CGFloat = newDesign ? 92 : 82, big: CGFloat = newDesign ? 128 : 82, line: CGFloat = newDesign ? 8 : 6
        let unit: String? = newDesign ? nil : "%"
        return HStack(alignment: newDesign ? .bottom : .top, spacing: 0) {
            ringLink(.sleep, title: "Sleep") {
                if hideRecovery { hiddenDial(small, line) } else {
                WDial(progress: sleepPct.map { Double($0) / 100 }, color: Palette.sleep, size: small, lineWidth: line) {
                    DialNumber(value: sleepPct.map(String.init), unit: unit, size: 27)
                }
                }
            }
            if newDesign { Spacer(minLength: 0) }
            ringLink(.recovery, title: "Recovery") {
                if hideRecovery { hiddenDial(big, newDesign ? 11 : 6) } else {
                WDial(progress: recovery.map { Double($0) / 100 }, color: recovery.map { Palette.recovery(score: $0) } ?? Palette.recoveryHigh,
                      size: big, lineWidth: newDesign ? 11 : 6) {
                    DialNumber(value: recovery.map(String.init), unit: unit, size: newDesign ? 38 : 27)
                }
                }
            }
            if newDesign { Spacer(minLength: 0) }
            ringLink(.strain, title: "Strain") {
                WDial(progress: strain.map { $0 / 21 }, color: Palette.activity, size: small, lineWidth: line,
                      band: hideRecovery ? nil : target.map { ($0.lowerBound / 21)...($0.upperBound / 21) },
                      tick: hideRecovery ? nil : target.map { ($0.lowerBound + $0.upperBound) / 2 / 21 }) {
                    DialNumber(value: strain.map { Fmt.decimal($0) }, size: 27)
                }
            }
        }
        .padding(.horizontal, newDesign ? 6 : 0)
    }

    /// A ring with its number hidden (Settings > Hide metrics).
    private func hiddenDial(_ size: CGFloat, _ line: CGFloat) -> some View {
        WDial(progress: nil, color: Palette.textTertiary, size: size, lineWidth: line) {
            Image(systemName: "eye.slash").font(.w(20, .medium)).foregroundStyle(.wText3)
                .accessibilityLabel(tr("Hidden"))
        }
    }

    private func ringLink<D: View>(_ route: HealthRoute, title: String, @ViewBuilder dial: () -> D) -> some View {
        let label = VStack(spacing: 13) {
            dial()
            HStack(spacing: 4) {
                Text(tr(title)).homeCaps(11.4)
                if !newDesign { Image(systemName: "chevron.forward").font(.w(10, .heavy)).foregroundStyle(.wText2) }
            }
        }
        // The new design's big middle ring is wider than a third of the page.
        .frame(maxWidth: newDesign ? nil : .infinity)
        return Group {
            if dayOffset < 0 {
                // An earlier day opens that day's page (WHOOP: "SAT, DEC 12" sleep).
                NavigationLink { pastPage(route) } label: { label }
                    .disabled(pastDay == nil)
            } else {
                NavigationLink(value: route) { label }
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint(tr("Opens %@", tr(title)))
    }

    @ViewBuilder private func pastPage(_ route: HealthRoute) -> some View {
        if let d = pastDay {
            switch route {
            case .sleep: SleepView(past: d)
            case .recovery: RecoveryView(past: d)
            default: StrainView(past: d)
            }
        }
    }

    private func stickyItem(_ route: HealthRoute, _ title: String, _ progress: Double?, _ color: Color) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 8) {
                WDial(progress: progress, color: color, size: 24, lineWidth: 2.5) { EmptyView() }
                Text(tr(title)).homeCaps(11)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(tr("Opens %@", tr(title)))
    }

    /// WHOOP-005/006: the pinned strip of small rings shown once the big rings scroll away.
    private var stickyRings: some View {
        let sleepPct = SleepNumbers.percent(insights)
        let recovery = insights.recovery?.score
        let strain = insights.strain?.strain
        return HStack(spacing: 0) {
            stickyItem(.sleep, "Sleep", hideRecovery ? nil : sleepPct.map { Double($0) / 100 }, Palette.sleep)
            stickyItem(.recovery, "Recovery", hideRecovery ? nil : recovery.map { Double($0) / 100 }, recovery.map { Palette.recovery(score: $0) } ?? Palette.recoveryHigh)
            stickyItem(.strain, "Strain", strain.map { $0 / 21 }, Palette.activity)
        }
        .padding(.leading, 16).padding(.trailing, 40)
        .padding(.bottom, 28)
        .background {
            LinearGradient(stops: [.init(color: Palette.pageTop, location: 0),
                                   .init(color: Palette.pageTop, location: 0.78),
                                   .init(color: Palette.pageTop.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        }
    }

    // MARK: Monitors

    /// Vitals inside your usual range: Health Monitor's ranges once it has them, before that
    /// mean ± 2 SD of the last 30 nights.
    private var vitalsInRange: (inRange: Int, total: Int)? {
        guard let n = insights.night else { return nil }
        // Once Health Monitor has ranges (7 nights), count as its page does.
        let judged = healthVitals.filter { $0.status != .calibrating && $0.status != .none }
        if !judged.isEmpty {
            let o = whoopSpO2[Fmt.calendar.startOfDay(for: n.outOfBed)]
            let total = judged.count + (o == nil ? 0 : 1)
            let off = judged.filter { $0.flagWord != nil }.count + ((o ?? 100) < 90 ? 1 : 0)
            return (total - off, total)
        }
        var total = 0, ok = 0
        if let b = insights.baseline.lnRMSSD, let v = n.rmssd, v > 0 {
            total += 1; if abs(log(v) - b.mean) <= 2 * b.sd { ok += 1 }
        }
        if let b = insights.baseline.restingHR, let v = n.restingHR {
            total += 1; if abs(v - b.mean) <= 2 * b.sd { ok += 1 }
        }
        if n.liveOnly != true, let t = n.skinTemp, let b = insights.baseline.skinTemp {
            total += 1; if abs(t - b) <= 1 { ok += 1 }
        }
        let night = Fmt.calendar.startOfDay(for: n.outOfBed)
        /// Against the 30 nights before (needs 5 of them): mean ± 2 SD, at least ± `floor`.
        func check(_ v: Double, _ history: [Date: Double], floor: Double) {
            let prior = history.filter { $0.key < night && $0.key >= night.addingTimeInterval(-30 * 86400) }.map(\.value)
            guard prior.count >= 5, let m = Stats.mean(prior) else { return }
            let sd = sqrt(prior.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(prior.count - 1))
            total += 1; if abs(v - m) <= max(floor, 2 * sd) { ok += 1 }
        }
        // Breathing rate: Wateen's own nights, with WHOOP's imported ones filling the gaps.
        if let r = insights.respiratoryRate { check(r, whoopResp.merging(respHistory) { _, own in own }, floor: 0.5) }
        // Blood oxygen: the band doesn't share it with Wateen, so only WHOOP's imported value for this night.
        if let o = whoopSpO2[night] { check(o, whoopSpO2, floor: 1) }
        return total == 0 ? nil : (ok, total)
    }

    /// WHOOP's Home tile when a vital is off: the state in
    /// coloured caps and the vital's name under it, "VERY ELEVATED / Skin Temperature", red
    /// past your usual ± 2 SD, yellow otherwise. Judged as the Health Monitor page judges it.
    /// With several off, the worst is named and the rest counted ("Skin Temperature +1").
    private var healthFlag: (word: String, name: String, severe: Bool)? {
        guard HomePin.current == nil, let n = insights.night else { return nil }
        var off = healthVitals.filter { $0.flagWord != nil }.map { (word: $0.flagWord!, name: $0.homeName, severe: $0.severe) }
        // Blood oxygen: only WHOOP's imported value for this night, low under 90 % as on the page.
        if let o = whoopSpO2[Fmt.calendar.startOfDay(for: n.outOfBed)], o < 90 { off.append((word: "Low", name: "Blood Oxygen", severe: false)) }
        guard let worst = off.first(where: { $0.severe }) ?? off.first else { return nil }
        let name = off.count > 1 ? tr("%@ +%lld", tr(worst.name), off.count - 1).displayDigits : tr(worst.name)
        return (tr(worst.word), name, worst.severe)
    }

    private var healthTile: some View {
        let v = HomePin.current == nil ? vitalsInRange : nil
        return NavigationLink(value: HealthRoute.vitals) {
            halfCard(title: "Health monitor") {
                if let f = healthFlag {
                    let tint = f.severe ? Palette.alert : Palette.caution
                    Image(systemName: "exclamationmark").font(.w(12, .heavy)).foregroundStyle(tint)
                        .frame(width: 24, height: 24)
                        .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(f.word).homeCaps(10.5, color: tint).lineLimit(1).minimumScaleFactor(0.8)
                        Text(f.name).font(.w(12.5)).foregroundStyle(.wText).lineLimit(1).minimumScaleFactor(0.8)
                    }
                } else if let v {
                    // WHOOP: a tinted square with a tick, the status in coloured caps, and
                    // how many of the night's metrics sat in your usual range.
                    let ok = v.inRange == v.total
                    let tint = ok ? Palette.recoveryHigh : Palette.caution
                    Image(systemName: ok ? "checkmark" : "exclamationmark").font(.w(12, .heavy)).foregroundStyle(tint)
                        .frame(width: 24, height: 24)
                        .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(ok ? tr("Within range") : tr("Outside range")).homeCaps(10.5, color: tint)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Text(tr("%lld/%lld Metrics", v.inRange, v.total).displayDigits).font(.w(12.5)).foregroundStyle(.wText)
                    }
                } else {
                    Circle().fill(Palette.textSecondary).frame(width: 7, height: 7)
                        .frame(width: 24, height: 24)
                        .background(Color(light: 0xE2E5E8, dark: 0x45494D), in: RoundedRectangle(cornerRadius: 6))
                    Text(insights.baseline.isReady && HomePin.current == nil ? tr("No night yet") : tr("Calibrating")).font(.w(12.5)).foregroundStyle(.wText2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// WHOOP's half card on Home: header with chevron, one row of content at the bottom.
    private func halfCard<C: View>(title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(tr(title)).homeCaps(11.3).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.w(13, .medium)).foregroundStyle(.wText2)
            }
            Spacer(minLength: 8)
            HStack(spacing: 10) { content() }
        }
        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 18)
        .frame(maxWidth: .infinity, minHeight: 92, maxHeight: 92, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: newDesign ? 18 : 12, style: .continuous))
    }

    private var stressTile: some View {
        let latest = insights.stress?.latest
        let pin = HomePin.current
        return NavigationLink(value: HealthRoute.stress) {
            halfCard(title: "Stress monitor") {
                if let v = pin?.stress ?? latest?.value {
                    Text(Fmt.decimal(v)).font(.wNum(14, .bold)).monospacedDigit().foregroundStyle(StressHomeCard.color(v))
                        .frame(width: 24, height: 24)
                        .background(StressHomeCard.color(v).opacity(0.18), in: RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(tr(StressGauge.word(StressMonitor.level(v)))).homeCaps(10.5, color: StressHomeCard.color(v))
                        if let t = pin?.stressTime ?? latest?.readAt() { Text(t.wTime).font(.w(12.5)).foregroundStyle(.wText) }
                    }
                } else {
                    Circle().fill(Palette.textSecondary).frame(width: 7, height: 7)
                        .frame(width: 24, height: 24)
                        .background(Color(light: 0xE2E5E8, dark: 0x45494D), in: RoundedRectangle(cornerRadius: 6))
                    Text(tr("No reading yet")).font(.w(12.5)).foregroundStyle(.wText2)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: Get started

    /// WHOOP's first-days cards, with Wateen's own things to do. Each card opens something real.
    private var getStarted: some View {
        VStack(alignment: .leading, spacing: 12) {
            WSectionTitle(title: "Get Started") {
                Button { withAnimation { getStartedHidden = true } } label: {
                    Image(systemName: "xmark").font(.w(14, .semibold)).foregroundStyle(.wText2)
                        .frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Hide Get Started"))
            }
            if !band.isPaired {
                NavigationLink(value: HealthRoute.band) {
                    startCard(title: "Pair your band", text: "Wear it day and night. Sleep, Recovery and Strain come from its heart rate.",
                              link: "Pair band", outlined: true)
                }
                .buttonStyle(.plain)
            }
            Button { recording = true } label: {
                startCard(title: "Ready to get moving?", text: "Start an activity and see its Strain build from your heart rate.",
                          link: "Start activity", outlined: band.isPaired)
            }
            .buttonStyle(.plain)
            NavigationLink { SettingsForm(page: .integrations) } label: {
                startCard(title: "Unlock new potential", text: "Bring in your Apple Health or WHOOP history so Wateen knows you sooner.",
                          link: "Explore integrations", outlined: false)
            }
            .buttonStyle(.plain)
        }
    }

    private func startCard(title: String, text: String, link: String, outlined: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr(title)).font(.w(17, .semibold)).foregroundStyle(.wText)
            Text(tr(text)).font(.w(15)).foregroundStyle(.wText2).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Text(tr(link)).homeCaps(12, color: Palette.ai)
                Image(systemName: "arrow.forward").font(.w(12, .bold)).foregroundStyle(Palette.ai)
                    .flipsForRightToLeftLayoutDirection(true)
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 20).padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            if outlined {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(LinearGradient(colors: CategoryGradient.ai, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
            }
        }
        .contentShape(Rectangle())
    }

    private var calibrationCard: some View {
        let left = insights.calibrationNightsLeft
        let done = max(0, 3 - left)
        return NavigationLink(value: HealthRoute.calibration) {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Calibration timeline").homeCaps(12)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.w(16, .medium)).foregroundStyle(.wText2)
                }
                HStack(alignment: .center, spacing: 16) {
                    Text(left == 1 ? tr("One more night to a fully personal Recovery.") : tr("%lld more nights to a fully personal Recovery.", left))
                        .font(.w(15.5)).foregroundStyle(.wText2).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    WDial(progress: Double(done) / 3, color: Palette.ai, size: 56, lineWidth: 4) {
                        Text("\(done)/3".displayDigits).font(.w(17, .bold)).foregroundStyle(.wText)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// Paired band, morning, and no night recorded (night 2 was lost to a force-quit).
    private var missedNight: Bool {
        let h = Fmt.calendar.component(.hour, from: now)
        return band.isPaired && insights.night == nil && h >= 5 && h < 15 && nightsStored > 0
    }

    private var missedNightCard: some View {
        WCard {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "moon.zzz").font(.w(20)).foregroundStyle(Palette.caution)
                VStack(alignment: .leading, spacing: 4) {
                    Text("No sleep recorded last night").font(.w(16, .semibold)).foregroundStyle(.wText)
                    Text("Was Wateen swiped closed, or the band off? iPhone can't wake a closed app for Bluetooth, so leave Wateen in the background at night.")
                        .font(.w(14)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: My day

    private func plusMenu(logger: IntakeLogger) -> some View {
        Menu {
            Button(tr("Journal"), systemImage: "book.closed") { showJournal = true }
            Button(tr("Meal"), systemImage: "fork.knife") { showMeal = true }
            Button(tr("Water, 250 ml"), systemImage: "drop") { logger.logWater(250); logged += 1 }
            if showCaffeine_ {
                Menu(tr("Caffeine")) {
                    ForEach(CaffeinePreset.all) { preset in
                        Button(tr("%@, %lld mg", tr(preset.name), Int(preset.milligrams))) {
                            logger.logCaffeine(preset.milligrams, label: preset.name); logged += 1
                        }
                    }
                    Divider()
                    Button(tr("Custom amount or time…")) { showCaffeine = true }
                }
            }
            Button(tr("Add activity"), systemImage: "plus.circle") { showAddActivity = true }
            Button(tr("Start activity"), systemImage: "stopwatch") { recording = true }
            Button(tr("Strength Trainer"), systemImage: "dumbbell") { showStrength = true }
        } label: {
            Image(systemName: "plus").font(.w(16, .bold)).foregroundStyle(Palette.onInk)
                .frame(width: 32, height: 32)
                .background(Palette.ink, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .accessibilityLabel(tr("Add to my day"))
    }

    private var activitiesCard: some View {
        let dayStart = insights.day?.start ?? Fmt.calendar.startOfDay(for: now)
        let todayManual = manual.filter { $0.start >= dayStart }
        return VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(spansMidnight ? LocalizedStringKey("Activities") : "Today's activities").homeCaps(11.3)
                    Spacer()
                    NavigationLink(value: HealthRoute.strain) {
                        Image(systemName: "arrow.down.left.and.arrow.up.right").font(.w(15, .regular)).foregroundStyle(.wText2)
                            .frame(width: 30, height: 16).contentShape(Rectangle().inset(by: -8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("Strain"))
                }
                .padding(.horizontal, 4).padding(.top, 2)
                if let p = HomePin.current {
                    activityRow(symbol: "moon.fill", tint: Palette.sleep, value: Fmt.clock(minutes: p.sleepMinutes),
                                title: tr("Sleep"), times: "\(p.sleepStart.wTime)\n\(p.sleepEnd.wTime)", tag: nil)
                    activityRow(symbol: "chair.lounge.fill", tint: Palette.sleep, value: Fmt.clock(minutes: p.napMinutes),
                                title: tr("Nap"), times: "\(p.napStart.wTime)\n\(p.napEnd.wTime)", tag: nil)
                } else {
                if let n = insights.night {
                    NavigationLink(value: HealthRoute.sleep) {
                        activityRow(symbol: "moon.fill", tint: Palette.sleep, value: Fmt.clock(minutes: n.asleepMinutes),
                                    title: tr("Sleep"), times: "\(n.inBed.wTime)\n\(n.outOfBed.wTime)", tag: nil)
                    }
                    .buttonStyle(.plain)
                }
                // After the night, naps and activities in the order they happened.
                ForEach(dayRows(todayManual)) { row in
                    switch row {
                    case .nap(let nap):
                        NavigationLink(value: HealthRoute.sleep) {
                            activityRow(symbol: "chair.lounge.fill", tint: Palette.sleep, value: Fmt.clock(minutes: nap.minutes),
                                        title: tr("Nap"), times: "\(nap.start.wTime)\n\(nap.end.wTime)", tag: nil)
                        }
                        .buttonStyle(.plain)
                    case .detected(let w):
                        let t = WorkoutTypeGuess.type(for: w)
                        // WHOOP opens the activity (strain, heart rate, zones); naming it is on that page.
                        NavigationLink { ActivityDetailView(detected: w, zones: insights.zones) } label: {
                            activityRow(symbol: t.symbol, tint: Palette.activity, value: Fmt.decimal(w.strain),
                                        title: WorkoutTypeGuess.title(for: w), times: "\(w.start.wTime)\n\(w.end.wTime)",
                                        tag: WorkoutTypeGuess.isConfirmed(w) ? nil : tr("Auto-detected"))
                        }
                        .buttonStyle(.plain)
                    case .manual(let m):
                        NavigationLink { WorkoutDetailView(manual: m) } label: {
                            activityRow(symbol: ActivityType.find(m.type)?.symbol ?? "figure.mixed.cardio", tint: Palette.activity,
                                        value: m.strain.map { Fmt.decimal($0) } ?? "—", title: m.name,
                                        times: "\(m.start.wTime)\n\(m.start.addingTimeInterval(m.minutes * 60).wTime)", tag: nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
                }
                if HomePin.current == nil && insights.night == nil && insights.nap == nil && insights.workouts.isEmpty && todayManual.isEmpty {
                    PendingNote(text: "Workouts are detected from heart rate and steps, and named by type. You can also add one or start one live.")
                        .padding(.horizontal, 4)
                }
                HStack(spacing: 12) {
                    Button { showAddActivity = true } label: { Label("Add activity", systemImage: "plus") }.buttonStyle(HomeButtonStyle())
                    Button { recording = true } label: { Label("Start activity", systemImage: "stopwatch") }.buttonStyle(HomeButtonStyle())
                }
                .padding(.top, 8)
        }
        .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private enum DayRow: Identifiable {
        case nap(Nap), detected(DetectedWorkout), manual(ActivityStore.Manual)
        var start: Date {
            switch self { case .nap(let n): n.start; case .detected(let w): w.start; case .manual(let m): m.start }
        }
        var id: String {
            switch self {
            case .nap(let n): "n\(n.start.timeIntervalSince1970)"
            case .detected(let w): "d\(w.start.timeIntervalSince1970)"
            case .manual(let m): "m\(m.id)"
            }
        }
    }

    /// Today's nap, detected activities and logged ones, earliest first.
    private func dayRows(_ manual: [ActivityStore.Manual], nap: Nap? = nil, workouts: [DetectedWorkout]? = nil, today: Bool = true) -> [DayRow] {
        let n = today ? insights.nap : nap
        let naps: [DayRow] = n.map { [.nap($0)] } ?? []
        return (naps + (workouts ?? insights.workouts).map(DayRow.detected) + manual.map(DayRow.manual)).sorted { $0.start < $1.start }
    }

    /// An earlier day's activities, sleep to sleep.
    private var pastActivitiesCard: some View {
        let d = pastDay
        let end = d?.span.end ?? .distantFuture
        let dayManual = d.map { p in manual.filter { $0.start >= p.span.start && $0.start < end } } ?? []
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Activities").homeCaps(11.3)
                Spacer()
                if let d {
                    NavigationLink { StrainView(past: d) } label: {
                        Image(systemName: "arrow.down.left.and.arrow.up.right").font(.w(15, .regular)).foregroundStyle(.wText2)
                            .frame(width: 30, height: 16).contentShape(Rectangle().inset(by: -8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("Strain"))
                }
            }
            .padding(.horizontal, 4).padding(.top, 2)
            if let d {
                if let n = d.night {
                    NavigationLink { SleepView(past: d) } label: {
                        activityRow(symbol: "moon.fill", tint: Palette.sleep, value: Fmt.clock(minutes: n.asleepMinutes),
                                    title: tr("Sleep"), times: "\(n.inBed.wTime)\n\(n.outOfBed.wTime)", tag: nil)
                    }
                    .buttonStyle(.plain)
                }
                ForEach(dayRows(dayManual, nap: d.nap, workouts: d.workouts, today: false)) { row in
                    switch row {
                    case .nap(let nap):
                        activityRow(symbol: "chair.lounge.fill", tint: Palette.sleep, value: Fmt.clock(minutes: nap.minutes),
                                    title: tr("Nap"), times: "\(nap.start.wTime)\n\(nap.end.wTime)", tag: nil)
                    case .detected(let w):
                        let t = WorkoutTypeGuess.type(for: w)
                        NavigationLink { ActivityDetailView(detected: w, zones: d.zones) } label: {
                            activityRow(symbol: t.symbol, tint: Palette.activity, value: Fmt.decimal(w.strain),
                                        title: WorkoutTypeGuess.title(for: w), times: "\(w.start.wTime)\n\(w.end.wTime)", tag: nil)
                        }
                        .buttonStyle(.plain)
                    case .manual(let m):
                        NavigationLink { WorkoutDetailView(manual: m) } label: {
                            activityRow(symbol: ActivityType.find(m.type)?.symbol ?? "figure.mixed.cardio", tint: Palette.activity,
                                        value: m.strain.map { Fmt.decimal($0) } ?? "—", title: m.name,
                                        times: "\(m.start.wTime)\n\(m.start.addingTimeInterval(m.minutes * 60).wTime)", tag: nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
                // Imported WHOOP workouts on days the band didn't record.
                if !d.measured {
                    ForEach(d.whoopWorkouts, id: \.start) { w in
                        activityRow(symbol: "figure.mixed.cardio", tint: Palette.activity, value: w.strain.map { Fmt.decimal($0) } ?? "—",
                                    title: w.name, times: "\(w.start.wTime)\n\((w.end ?? w.start).wTime)", tag: tr("From Whoop"))
                    }
                }
                if d.night == nil && d.nap == nil && d.workouts.isEmpty && dayManual.isEmpty && (d.measured || d.whoopWorkouts.isEmpty) {
                    PendingNote(text: d.measured ? "No sleep or activities were recorded on this day."
                                : "The band didn't record this day, so there's nothing to show.")
                        .padding(.horizontal, 4)
                }
            } else if pastLoading {
                ProgressView().frame(maxWidth: .infinity, minHeight: 56)
            }
            Button { showAddActivity = true } label: { Label("Add activity", systemImage: "plus") }
                .buttonStyle(HomeButtonStyle())
                .padding(.top, 8)
        }
        .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func activityRow(symbol: String, tint: Color, value: String, title: String, times: String, tag: String?) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.w(17, .semibold))
                Text(value.displayDigits).font(.wNum(17, .bold)).monospacedDigit()
            }
            .foregroundStyle(.white)
            .frame(width: 95, height: 38)
            .background(tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).homeCaps(12)
                if let tag { Text(tag).homeCaps(9.5, color: Palette.brand) }
            }
            .padding(.leading, 16)
            Spacer(minLength: 4)
            Text(times.displayDigits).font(.wNum(12, .semibold)).foregroundStyle(.wText2)
                .multilineTextAlignment(.trailing).lineSpacing(4)
            Capsule().fill(tint).frame(width: 2, height: 27).padding(.leading, 8)
        }
        .padding(.leading, 8).padding(.trailing, 12)
        .frame(height: 56)
        .background(Color(light: 0xE9EBED, dark: 0x3F4244), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func tonightCard(corner: CGFloat) -> some View {
        let plan = SleepPlanner.plan(entries: entries, now: now)
        #if DEBUG
        let bedNow = plan.bedIsNow(now) || UITestHook.arg("night") == "1"
        #else
        let bedNow = plan.bedIsNow(now)
        #endif
        let d = UserDefaults.standard
        let alarmOn = d.bool(forKey: SettingsKey.alarmOn) || d.bool(forKey: SettingsKey.phoneAlarmOn)
        let green = Color(light: 0x1E9E5A, dark: 0x6EEDA5)
        return VStack(spacing: 0) {
            NavigationLink(value: HealthRoute.alarm) {
                HStack {
                    Text("Tonight's sleep").homeCaps(11.3)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.w(15, .medium)).foregroundStyle(.wText2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "sunset").font(.w(17)).foregroundStyle(.wText2)
                        Text(bedNow ? tr("Now") : Fmt.shortTime(plan.bedtime)).font(bedNow ? .w(21, .bold) : .wNum(21, .bold)).monospacedDigit().foregroundStyle(.wText)
                            .accessibilityLabel(bedNow ? tr("Now") : plan.bedtime.wTime)
                    }
                    Text("Recommended bedtime").homeCaps(10.8, color: Palette.textSecondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                Line()
                    .stroke(Palette.textTertiary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .frame(width: 58, height: 1).padding(.top, 12)
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        // WHOOP's alarm icon: the band buzzing, zigzags either side.
                        BandAlarmGlyph()
                            .stroke(Color.wText2, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                            .frame(width: 30, height: 24)
                            .environment(\.layoutDirection, .leftToRight)
                            .accessibilityHidden(true)
                        Text(Fmt.shortTime(plan.wake)).font(.wNum(21, .bold)).monospacedDigit().foregroundStyle(.wText)
                            .accessibilityLabel(plan.wake.wTime)
                    }
                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Circle().fill(alarmOn ? green : Palette.textTertiary).frame(width: 7, height: 7)
                            Text(alarmOn ? tr("Alarm on") : tr("Alarm off")).homeCaps(10.8, color: alarmOn ? green : Palette.textSecondary)
                        }
                        if alarmOn { Text(tr(AlarmMode.current.title)).homeCaps(10.8, color: Palette.textSecondary) }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 22)

            NavigationLink(value: HealthRoute.alarm) { Label("Edit alarm", systemImage: "pencil") }
                .buttonStyle(HomeButtonStyle())
                .padding(.top, 20)
        }
        .padding(.horizontal, 16).padding(.top, 17).padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    /// WHOOP's My Journal card: this week Sun-Sat, a tick on logged days,
    /// today's ring still open, and Behavior insights (Wateen: Lab patterns).
    private var journalCard: some View {
        let cal = Fmt.calendar
        // The week of the day on show (WHOOP's past day keeps its own week).
        let today = dayOffset == 0 ? cal.startOfDay(for: now) : shownDay
        let weekday = cal.component(.weekday, from: today)   // 1 = Sunday
        let sunday = cal.date(byAdding: .day, value: 1 - weekday, to: today) ?? today
        let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: sunday) }
        return VStack(spacing: 0) {
            Button { showJournal = true } label: {
                VStack(spacing: 0) {
                    HStack {
                        Text("My Journal").homeCaps(11.3)
                        Spacer()
                        Image(systemName: "chevron.forward").font(.w(15, .medium)).foregroundStyle(.wText2)
                    }
                    HStack(spacing: 0) {
                        ForEach(days, id: \.self) { d in
                            let isToday = cal.isDate(d, inSameDayAs: today)
                            let mark: JournalDayMark.Mark = !journal.day(d).answers.isEmpty ? .done : (isToday ? .open : .empty)
                            VStack(spacing: 10) {
                                Text(Fmt.format(d, .dateTime.weekday(.abbreviated)))
                                    .homeCaps(9.5, color: isToday ? Palette.textPrimary : Palette.textSecondary)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                JournalDayMark(mark: mark)
                            }
                            .frame(width: 45.3)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Fmt.format(d, .dateTime.weekday(.wide)))
                            .accessibilityValue(mark == .done ? tr("Logged") : tr("Not logged"))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 35)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            NavigationLink {
                ScrollView { PatternsSection(entries: entries).padding(16) }
                    .whoopPage()
                    .navigationTitle(tr("Behavior insights"))
                    .navigationBarTitleDisplayMode(.inline)
            } label: {
                Label("Behavior insights", systemImage: "lightbulb.max")
            }
            .buttonStyle(HomeButtonStyle())
            .padding(.top, 31)
        }
        .padding(.horizontal, 16).padding(.top, 17).padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func fuelCard(kcal: Double, protein: Double, water: Double, logger: IntakeLogger) -> some View {
        WCard {
            VStack(alignment: .leading, spacing: 10) {
                WCardHeader(title: "Fuel", chevron: false)
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Fmt.number(kcal)).font(.wNum(22, .bold)).monospacedDigit().foregroundStyle(.wText)
                        Text(tr("of %lld kcal", Int(kcalGoal))).font(.w(12)).foregroundStyle(.wText2)
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Fmt.grams(protein)).font(.w(22, .bold)).foregroundStyle(.wText)
                        Text(tr("of %lld g protein", Int(proteinGoal))).font(.w(12)).foregroundStyle(.wText2)
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Fmt.water(water)).font(.w(22, .bold)).foregroundStyle(.wText)
                        Text(tr("of %@ water", Fmt.water(waterGoal))).font(.w(12)).foregroundStyle(.wText2)
                    }
                }
                HStack(spacing: 8) {
                    Button { showMeal = true } label: { Label("Meal", systemImage: "fork.knife") }.buttonStyle(.wWell)
                    Button { logger.logWater(250); logged += 1 } label: { Label { Text(Fmt.ml(250)) } icon: { Image(systemName: "drop").accessibilityHidden(true) } }.buttonStyle(.wWell)
                        .accessibilityLabel(tr("Log 250 millilitres of water"))
                }
            }
        }
    }

    // MARK: Data

    private func pickInsight(protein: Double) {
        let next = DailyInsights.stack(DailyInsights.context(water: waterByDay(), waterGoal: waterGoal,
                                                             proteinToday: protein, proteinGoal: proteinGoal,
                                                             vitals: vitalsInRange), now: now)
        // Set only on a real change, so the page isn't drawn again for the same cards.
        let key = { (cards: [(DailyInsight, String)]) in cards.map { $0.0.id + "|" + $0.1 } }
        if key(next) != key(insightStack) { insightStack = next }
    }

    private func waterByDay() -> [Date: Double] {
        var out: [Date: Double] = [:]
        let cutoff = Fmt.calendar.date(byAdding: .day, value: -10, to: now) ?? now
        for e in entries where e.kind == .water && e.date >= cutoff {
            out[Fmt.calendar.startOfDay(for: e.date), default: 0] += e.amount
        }
        return out
    }

    private func bandEvents(dayStart: Date) -> [Timeline.BandEvent] {
        var out: [Timeline.BandEvent] = []
        if let n = insights.night, n.outOfBed >= dayStart.addingTimeInterval(-6 * 3600) {
            if n.inBed >= dayStart {
                out.append(.init(date: n.inBed, title: tr("In bed"), detail: tr("Sleep started"), symbol: "moon.fill"))
            }
            out.append(.init(date: max(n.outOfBed, dayStart), title: tr("Woke up"),
                             detail: tr("%@ asleep", (n.asleepMinutes / 60).hoursMinutes), symbol: "sun.max.fill"))
        }
        for w in insights.workouts {
            out.append(.init(date: w.start, title: WorkoutTypeGuess.title(for: w),
                             detail: tr("%@ · strain %@", Fmt.duration(minutes: w.minutes), Fmt.decimal(w.strain)), symbol: WorkoutTypeGuess.type(for: w).symbol))
        }
        return out
    }
}

/// The day as a list of what happened, with a "Now" marker.
private struct Timeline: View {
    @ScaledMetric(relativeTo: .caption) private var timeWidth: CGFloat = 62
    let entries: [IntakeEntry]
    let now: Date
    var responses: [TimeInterval: InstantResponse] = [:]
    var bandEvents: [BandEvent] = []

    struct BandEvent: Hashable {
        let date: Date
        let title: String
        let detail: String
        let symbol: String
    }

    private enum Item: Identifiable {
        case entry(IntakeEntry)
        case band(BandEvent)
        case now(Date)
        var id: String {
            switch self {
            case .entry(let e): String(describing: e.persistentModelID)
            case .band(let b): "band-\(b.date.timeIntervalSince1970)-\(b.title)"
            case .now: "now"
            }
        }
        var date: Date {
            switch self {
            case .entry(let e): e.date
            case .band(let b): b.date
            case .now(let d): d
            }
        }
    }

    var body: some View {
        let items = (entries.map(Item.entry) + bandEvents.map(Item.band) + [.now(now)]).sorted { $0.date < $1.date }
        VStack(spacing: 0) {
            ForEach(items) { item in
                row(item)
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, 6)
        .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    @ViewBuilder private func row(_ item: Item) -> some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            Text(item.date.wTime)
                .font(.w(.caption)).monospacedDigit().foregroundStyle(.wText2)
                .frame(width: timeWidth, alignment: .leading)
            Circle()
                .fill(dotColor(item))
                .frame(width: 10, height: 10)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 1) {
                switch item {
                case .now:
                    Text("Now").font(.w(.subheadline, .bold)).foregroundStyle(.wText)
                    if entries.isEmpty { Text("Logs you add today appear on this line.").font(.w(.caption)).foregroundStyle(.wText2) }
                case .band(let b):
                    Label(tr(b.title), systemImage: b.symbol).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                    Text(tr(b.detail)).font(.w(.caption)).foregroundStyle(.wText2)
                case .entry(let e):
                    Text(e.displayName).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                    Text(detail(e)).font(.w(.caption)).foregroundStyle(.wText2)
                    if let r = responses[e.date.timeIntervalSince1970], r.isNotable {
                        HStack(spacing: 4) {
                            ClaimChip(kind: .measured)
                            Text(tr("HR %@%lld bpm after", r.deltaBPM > 0 ? "+" : "−", Int(abs(r.deltaBPM).rounded())))
                                .font(.w(.caption, .semibold)).foregroundStyle(Palette.heartRate)
                        }
                    }
                }
            }
            Spacer()
        }
        .padding(.vertical, 9)
        .accessibilityElement(children: .combine)
    }

    private func dotColor(_ item: Item) -> Color {
        switch item {
        case .now: Palette.textPrimary
        case .band(let b): b.symbol == "moon.fill" || b.symbol == "sun.max.fill" ? Palette.sleep : Palette.activity
        case .entry(let e):
            switch e.kind {
            case .water: CategoryGradient.water[1]
            case .caffeine, .meal: CategoryGradient.nutrition[2]
            }
        }
    }

    private func detail(_ e: IntakeEntry) -> String {
        switch e.kind {
        case .water: Fmt.ml(e.amount)
        case .caffeine: tr("%lld mg caffeine", Int(e.amount))
        case .meal: e.protein.map { tr("%@, %@", Fmt.kcal(e.amount), tr("%lld g protein", Int($0))) } ?? Fmt.kcal(e.amount)
        }
    }
}


// MARK: - Home pieces measured from WHOOP

/// WHOOP's tracked capitals on Home. Unlike `trackedCaps` it can wrap
/// ("RECOMMENDED / BEDTIME") and tracks a little tighter.
extension View {
    func homeCaps(_ size: CGFloat, color: Color = Palette.textPrimary) -> some View {
        font(.w(AppLanguage.isArabic ? size + 1.5 : size, .bold))
            .tracking(AppLanguage.isArabic ? 0 : size * 0.1)
            // Arabic has no capitals; leave brand names inside it (Apple Health) as written.
            .textCase(AppLanguage.isArabic ? nil : .uppercase)
            .foregroundStyle(color)
    }
}

/// Opens the journal once a morning, asking about yesterday, when Home is on screen and nothing lies over it.
/// Before streaks and achievements: those wait until it is closed.
struct MorningJournalOpener: ViewModifier {
    let busy: Bool
    @Binding var open: Bool
    @ObservedObject private var insights = BandInsights.shared
    @ObservedObject private var dock = DockState.shared
    @AppStorage(SettingsKey.onboarded) private var onboarded = false
    @Environment(\.tabVisible) private var tabVisible
    @Environment(\.scenePhase) private var scenePhase

    private var free: Bool {
        insights.settled && !busy && tabVisible && onboarded && scenePhase == .active && !dock.deep.contains(.today)
    }

    func body(content: Content) -> some View {
        content
            .onAppear { look() }
            .onChange(of: free) { look() }
            .onChange(of: insights.updated) { look() }
    }

    private func look() {
        guard free, !open, UserDefaults.standard.string(forKey: "wateen.ui.screen") == nil else { return }
        let store = JournalStore.shared
        guard store.due(woke: insights.night?.outOfBed) else { return }
        store.asked()
        open = true
    }
}

/// WHOOP's inner card button: 40 pt tall, radius 8, #3E4143, small tracked caps.
struct HomeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(HomeButtonLabel())
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Color(light: 0xE4E7E9, dark: 0x3E4143), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct HomeButtonLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon.font(.w(15, .regular))
            configuration.title.homeCaps(11)
        }
        .foregroundStyle(Palette.textPrimary)
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.horizontal, 10)
    }
}

/// One day on the My Journal card: a green tick, today's open ring, or an empty circle.
struct JournalDayMark: View {
    enum Mark { case done, open, empty }
    let mark: Mark
    private static let green = Color(light: 0x1E9E5A, dark: 0x6EEDA5)

    var body: some View {
        ZStack {
            switch mark {
            case .done:
                Circle().fill(Self.green)
                Image(systemName: "checkmark").font(.w(10, .heavy)).foregroundStyle(.black)
            case .open:
                Circle().stroke(Color(light: 0xC9CDD0, dark: 0x55585A), lineWidth: 2)
                Circle().trim(from: 0, to: 0.3)
                    .stroke(Self.green, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            case .empty:
                Circle().stroke(Color(light: 0xC9CDD0, dark: 0x55585A), lineWidth: 2)
            }
        }
        .frame(width: 20, height: 20)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// A straight horizontal line (dashed between bedtime and alarm).
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// Made-up Home numbers for layout checks (`-wateen.ui.pin whoop`). Always nil in the release app.
struct HomePin {
    var sleep = 80, recovery = 70, strain = 10.0, stress = 1.0, streak = 5, battery = 80.0
    var stressTime: Date, sleepStart: Date, sleepEnd: Date, napStart: Date, napEnd: Date
    var sleepMinutes: Double { 420 }
    var napMinutes: Double { 30 }

    static var current: HomePin? {
        #if DEBUG
        guard UITestHook.arg("pin") == "whoop" else { return nil }
        let cal = Fmt.calendar, day = cal.startOfDay(for: .now)
        func at(_ h: Int, _ m: Int) -> Date { day.addingTimeInterval(Double(h * 3600 + m * 60)) }
        return HomePin(stressTime: at(8, 0), sleepStart: at(0, 0), sleepEnd: at(7, 30), napStart: at(14, 0), napEnd: at(14, 30))
        #else
        return nil
        #endif
    }
}

/// WHOOP's band outline for the top bar: the strap's loop, the sensor's slanted top
/// and edge, and the clasp line. Drawn on a 20 x 26 grid.
struct BandGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 20, sy = rect.height / 26
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        // Strap: down the left, round the bottom, up the right to the dot.
        path.move(to: p(5, 1.5))
        path.addCurve(to: p(3.2, 20), control1: p(2, 6), control2: p(1.6, 15))
        path.addCurve(to: p(8, 25), control1: p(4, 23.5), control2: p(5.5, 25))
        path.addLine(to: p(16, 25))
        path.addCurve(to: p(19, 21), control1: p(18, 25), control2: p(19, 23.5))
        path.addLine(to: p(19, 14))
        // Sensor top, slanted, and its front edge.
        path.move(to: p(5, 1.5))
        path.addLine(to: p(14.5, 1))
        path.addQuadCurve(to: p(16.5, 2.5), control: p(16, 1))
        path.move(to: p(15.2, 2))
        path.addCurve(to: p(13.6, 19.5), control1: p(13.6, 7), control2: p(13.2, 14))
        path.addLine(to: p(14.6, 21.5))
        // Clasp.
        path.move(to: p(3.2, 18))
        path.addLine(to: p(12.5, 18))
        return path
    }
}

/// WHOOP's wake-alarm icon (Tonight's Sleep): the band in the middle, buzzing, with a
/// zigzag on each side.
struct BandAlarmGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        // The band, in the middle 46 % of the width.
        let w = rect.width * 0.46
        path.addPath(BandGlyph().path(in: CGRect(x: rect.midX - w / 2, y: rect.minY, width: w, height: rect.height)))
        // Zigzags: five points between 25 % and 75 % of the height, close to the band.
        func zigzag(_ x: CGFloat, _ out: CGFloat) {
            let top = rect.minY + rect.height * 0.25, step = rect.height * 0.125
            path.move(to: CGPoint(x: x, y: top))
            for i in 1...4 {
                path.addLine(to: CGPoint(x: x + (i % 2 == 1 ? out : 0), y: top + CGFloat(i) * step))
            }
        }
        let gap = rect.width * 0.06, depth = rect.width * 0.09
        zigzag(rect.midX - w / 2 - gap, -depth)
        zigzag(rect.midX + w / 2 + gap, depth)
        return path
    }
}

/// Today's live heart rate (resting HR when the band isn't streaming). It watches the beat
/// itself, so the rest of Today redraws only when its own data changes.
private struct TodayLiveHR: View {
    @ObservedObject private var pulse = BandHub.ble.pulse
    let resting: Double?

    var body: some View {
        let live = pulse.bpm
        let value = live.map(String.init) ?? resting.map { "\(Int($0.rounded()))" }
        VStack(alignment: .leading, spacing: 4) {
            Text(tr(live == nil ? "Resting HR" : "Heart rate")).trackedCaps(11, color: .wText2)
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text((value ?? "—").displayDigits).font(.wNum(22, .bold)).monospacedDigit()
                    .foregroundStyle(value == nil ? Palette.textTertiary : Palette.textPrimary)
                Text(tr("bpm")).font(.w(12)).foregroundStyle(.wText2)
            }
        }
    }
}

/// Whether Today's big rings have scrolled off the top.
final class StickyRingsState: ObservableObject {
    @Published var gone = false
}

/// WHOOP-005/006: once the rings scroll away, small rings stay pinned at the top.
private struct StickyRingsOverlay<Content: View>: View {
    @ObservedObject var state: StickyRingsState
    let shown: Bool
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            if shown && state.gone { content.transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.18), value: state.gone)
    }
}
