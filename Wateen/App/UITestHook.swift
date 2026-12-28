import SwiftUI
import WateenCore

#if DEBUG
/// Debug-only hook for the Arabic audit UI tests (WateenUITests). Launch
/// arguments like `-wateen.ui.screen sleep` open one screen directly, with
/// demo data, so every screen can be rendered and checked in both languages.
/// Never active in the release IPA.
enum UITestHook {
    static func arg(_ name: String) -> String? { UserDefaults.standard.string(forKey: "wateen.ui." + name) }
    static var screen: String? { arg("screen") }
}

/// An earlier day's pages, loaded the way Home loads them (CI screen check).
private struct PastDayScreen: View {
    let kind: String
    @State private var day: PastDay?
    @State private var workout: (DetectedWorkout, HeartZones)?
    @State private var done = false

    var body: some View {
        Group {
            switch kind {
            case "activityDetail":
                if let pair = workout { ActivityDetailView(detected: pair.0, zones: pair.1) } else if done { Color.clear } else { ProgressView() }
            default:
                if let day {
                    switch kind {
                    case "pastSleep": SleepView(past: day)
                    case "pastRecovery": RecoveryView(past: day)
                    default: StrainView(past: day)
                    }
                } else { ProgressView() }
            }
        }
        .task {
            let label = BandInsights.shared.dayLabel
            let found = await Task.detached { () -> (PastDay?, (DetectedWorkout, HeartZones)?) in
                let cal = Fmt.calendar
                let first = cal.date(byAdding: .day, value: -1, to: label).flatMap { DayHistory.load(label: $0) }
                for back in 0...6 {
                    guard let d = cal.date(byAdding: .day, value: -back, to: label), let p = DayHistory.load(label: d) else { continue }
                    if let w = p.workouts.max(by: { $0.strain < $1.strain }) { return (first, (w, p.zones)) }
                }
                return (first, nil)
            }.value
            day = found.0; workout = found.1; done = true
        }
    }
}

struct UITestScreen: View {
    let name: String
    @State private var ready = UITestHook.arg("demo") != "1"
    @AppStorage(SettingsKey.appearance) private var appearance: Appearance = .automatic
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Group {
            if ready { content } else { ProgressView() }
        }
        .preferredColorScheme(appearance.colorScheme)
        .task {
            // -wateen.ui.intake 1: a few drinks today, so the caffeine and
            // water cards show real numbers in screenshots.
            if UITestHook.arg("intake") == "1", !UserDefaults.standard.bool(forKey: "uitest.intakeSeeded") {
                UserDefaults.standard.set(true, forKey: "uitest.intakeSeeded")
                let log = IntakeLogger(context: modelContext)
                log.logCaffeine(130, label: "Coffee", at: .now.addingTimeInterval(-3 * 3600))
                log.logCaffeine(90, label: "Tea", at: .now.addingTimeInterval(-40 * 60))
                log.logWater(500, at: .now.addingTimeInterval(-2 * 3600))
                // Meals today and over the week, for the meal cards, "Eat again" and the last 7 days.
                log.logMeal("Omelette", kcal: 420, protein: 28, carbs: 30, fat: 18, at: .now.addingTimeInterval(-4 * 3600))
                log.logMeal("Chicken kabsa", kcal: 650, protein: 38, carbs: 80, fat: 19, at: .now.addingTimeInterval(-3600))
                for (i, kcal) in [2150.0, 1900, 2600, 1750, 2050].enumerated() {
                    log.logMeal("Chicken kabsa", kcal: kcal, protein: kcal * 0.05, carbs: 210, fat: 70, at: .now.addingTimeInterval(-Double(i + 1) * 86_400))
                }
            }
            guard !ready else { return }
            if !DemoMode.isOn { await DemoMode.turnOn() } else { BandInsights.shared.refresh() }
            ready = true
        }
    }

    @ViewBuilder private var content: some View {
        switch name {
        case "tabs": RootView()
        case "launch": ZStack { Color.black; LaunchMark(at: UITestHook.arg("at").flatMap(Double.init) ?? 1.5) }.ignoresSafeArea()
        case "onboarding": OnboardingView()
        case "pairing": PairingFlow(onBack: {}, onSkip: {}, onFinish: {})
        case "breathing": BreathingCheckView {}
        case "insightCards": InsightGallery()
        case "sinkScan": SinkScanSheet(expected: nil) { _ in }
        case "addFood": AddFoodSheet { _, _, _, _, _, _ in }
        case "meal": MealSheet { _, _, _, _, _, _ in }
        case "caffeine": CustomCaffeineSheet { _, _ in }
        case "cycleLog": CycleLogSheet()
        case "experiment": NewExperimentSheet { _ in }
        case "activity": AddActivitySheet { _ in }
        case "screenshotImport": ScreenshotImportView()
        case "coachSheet": CoachSheet(page: .strain)
        case "outlookSheet": CoachSheet(page: .today, opening: .outlook)
        // Layout check for Coach's answers (headings, bold, bullets, the fading tail): a fixed
        // sample in the test build only, never shown in the app.
        case "coachMarkdown":
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ThinkingStatus()
                    CoachMarkdown(text: UITestHook.markdownSample, fade: 28)
                }
                .padding(16)
            }
            .background { CoachPanelBackground() }
        case "infoSheet": MetricInfoSheet(id: .sleepStages)
        case "stressInfo": MetricInfoSheet(id: .stress)
        case "stressSettings": StressSettingsSheet()
        case let n where n.hasPrefix("intro-"): IntroView(set: IntroSet(rawValue: String(n.dropFirst(6))) ?? .sm)
        case "introGallery": IntroGallery()
        case "ageRevealed": AgeRevealView(result: WateenAge.score(HealthspanAverages(values: [.sleepHours: 7.9, .sleepRegularity: 88, .steps: 11_000, .zoneLow: 320, .zoneHigh: 40, .restingHR: 50], days: 120), profile: HealthspanSettings.profile), shown: true) {}.whoopPage()
        case "articles": AllArticlesView()
        case "strength": StrengthTrainerView()
        case "strainTarget": StrainTargetView()
        case "widgets": WidgetGallery()
        case "strengthIntro": IntroView(set: .st)
        case "exercisePicker": ExercisePicker { _ in }
        case "strengthSession": StrengthSessionView(session: StrengthSession(name: tr("Push day"), start: .now.addingTimeInterval(-1260), exercises: [
            StrengthExercise(name: "Bench press", sets: [StrengthSet(kg: 60, reps: 8, done: true), StrengthSet(kg: 60, reps: 8, done: true), StrengthSet(kg: 62.5, reps: 6)]),
            StrengthExercise(name: "Overhead press", sets: [StrengthSet(kg: 40, reps: 8), StrengthSet(kg: 40, reps: 8)])]))
        case "journal": JournalView()
        case "journalStart": JournalStart(close: {}) {}
        case "journalMorning": JournalView(morning: true)
        case "breathLive": BreathLiveView(kind: BreathKind(rawValue: UITestHook.arg("breathKind") ?? "") ?? .calm) { _ in }
        case "breathSafety": BreathSafetyView(kind: .energise, onStart: {}, onClose: {})
        default:
            NavigationStack {
                switch name {
                case "today": TodayView()
                case "sleepPlanner": SleepPlannerView()
                case "breathSession": BreathSessionView(kind: .sigh)
                case "wateenAge": WateenAgeDetailView()
                case "wateenAgeLong":
                    let _ = HealthspanModel.shared.weeks.isEmpty ? HealthspanModel.shared.showSample() : ()
                    WateenAgeDetailView()
                case "sleepSchedule": SleepScheduleView()
                case "streak": StreakInfoView()
                case "streakPopup": StreakCelebration(milestone: 5)
                case "customize": CustomizeDashboardView()
                case "article": MetricInfoSheet(id: .recovery)
                case "nutrition": NutritionView()
                case "health": HealthView()
                case "lab": LabView()
                case "labClose": ClosePage()
                case "labRule": CloseRulePage()
                case "coach": CoachView()
                case "sleep": SleepView()
                case "strain": StrainView()
                case "band": BandView()
                case "alarm": AlarmView()
                case "settings": SettingsView()
                case "memory": CoachMemoryView()
                case "chatHistory": ChatHistoryView()
                case "addActivity": AddActivitySheet { _ in }
                case "labResults": LabResultsView()
                case "labsSample":
                    // A made-up report, for the screenshot check only.
                    let _ = LabStore.reports.isEmpty ? LabStore.showSample() : ()
                    LabResultsView()
                case "biomarkers": BiomarkersView()
                case "biomarkersSample":
                    let _ = LabStore.reports.isEmpty ? LabStore.showSample() : ()
                    BiomarkersView()
                case "biomarkerNew": UntestedMarkerView(marker: Biomarker.all[0])
                case "healthLong":
                    let _ = HealthspanModel.shared.weeks.isEmpty ? HealthspanModel.shared.showSample() : ()
                    HealthView()
                case "hormonalSetup": HormonalSetupView()
                case "activityPicker": NavigationStack { ActivityTypePicker(selection: .constant("padel")) }
                case "memorySnapshot": MemorySnapshotView()
                case "calibration": CalibrationView()
                case "profile": ProfileView()
                case "levels": LevelsView()
                case "achievements": AchievementsView()
                case "achievement": AchievementDetailView(id: "sleep-specialist")
                case "achievementEarned":
                    // A sample earned badge, to see the lit art and Milestones in UI tests.
                    AchievementDetailView(id: "", preview: Achievements.Badge(
                        id: "steady-stepper", title: "Steady Stepper", detail: "Total days with 10,000+ steps", symbol: "shoeprints.fill",
                        category: .strain, outline: .diamond,
                        dates: (0..<7).map { Calendar.current.date(byAdding: .day, value: -12 + $0, to: .now)! }, count: 7))
                case "achievementGallery": AchievementGallery()
                case "achievementUnlocked":
                    AchievementCelebrationView(badges: [
                        Achievements.Badge(id: "green-monster", title: "Green Monster", detail: "Total green Recoveries", symbol: "leaf.fill",
                                           category: .recovery, outline: .shield, count: 100),
                        Achievements.Badge(id: "strain-seeker", title: "Strain Seeker", detail: "Total days hitting 15+ Strain", symbol: "flame.fill",
                                           category: .strain, outline: .diamond, count: 25),
                    ]) {}
                case "appSettings": AppSettingsView()
                case "settingsAccount": SettingsForm(page: .account)
                case "settingsPersonalise": SettingsForm(page: .personalise)
                case "settingsIntegrations": SettingsForm(page: .integrations)
                case "settingsNutrition": SettingsForm(page: .nutrition)
                case "settingsAbout": SettingsForm(page: .about)
                case "settingsLanguage": SettingsForm(page: .language)
                case "settingsRamadan": SettingsForm(page: .ramadan)
                case "settingsBackup": SettingsForm(page: .backup)
                case "settingsClaude": SettingsForm(page: .claude)
                case "settingsAppleHealth": SettingsForm(page: .appleHealth)
                case "sleepGoal": SleepGoalView()
                case "claudeConnector": ClaudeConnectorView()
                case "notificationsPage": NotificationsView()
                case "dataExport": DataExportView()
                case "heartZones": HeartZonesView()
                case "deviceGuide": DeviceGuideView()
                case "privacy": PrivacySettingsView()
                case "journalSettings": JournalSettingsView()
                case "hormonal": SettingsForm(page: .hormonal)
                case "tutorials": TutorialsView()
                case "bandAlerts": BandAlertsView()
                case "hideMetrics": HideMetricsView()
                case "ai": AISettingsView()
                case "comparison": ComparisonView()
                case "whoopImport": WhoopImportView()
                case "healthImport": AppleHealthImportView()
                case "replay": ReplayView()
                case "recovery": RecoveryView()
                case "pastSleep", "pastRecovery", "pastStrain", "activityDetail": PastDayScreen(kind: name)
                case "stress": StressView()
                case "stressTrends": StressTrendsView(part: .total)
                case "vitals": VitalsView()
                case "trends": TrendsView(metric: UITestHook.arg("metric").flatMap(TrendMetric.init) ?? .recovery, period: UITestHook.arg("metric") == nil ? .week : .month)
                case "zones": ZoneTrendView(kind: .low)
                case "strainGuide": StrainRecoveryGuide()
                case "learn": ScrollView { LearnSection().padding() }
                default: Text(verbatim: "Unknown screen \(name)")
                }
            }
        }
    }
}
#endif

#if DEBUG
extension UITestHook {
    static var markdownSample: String {
        AppLanguage.isArabic ? """
        # بداية ثابتة 👏
        بدأت اليوم بتعافٍ **75% أخضر** و**60 ms HRV** وكفاءة نوم **90%**، وهذه قاعدة قوية تبني عليها.
        ## حركة اليوم
        - **مشي** 🚶 – مشي خفيف يحرّكك دون أن يزيد الإجهاد.
        - **يوغا** 🧘 – تساعدك على الهدوء قبل النوم.
        أخبرني أيها تريد، وسأساعدك على ترتيب بقية يومك.
        """ : """
        # Steady start 👏
        You came into today with a **75% green Recovery, 60 ms HRV, and 90% sleep efficiency** — a solid base to build from.
        ## Today's move set
        - **Walking** 🚶 – Easy walking keeps you moving without piling on more strain.
        - **Yoga** 🧘 – Gentle yoga helps you settle down later tonight.
        Let me know which one you want to lean into, and I'll help you shape the rest of the day.
        """
    }
}
/// Every achievement drawn unlocked, two to a row (UI tests: to see the earned art).
struct AchievementGallery: View {
    private var badges: [Achievements.Badge] {
        var list = Achievements.shared.badges.map { b -> Achievements.Badge in
            var e = b
            if e.kind == .state { e.years = -1.2 } else { e.count = max(e.count, [5, 25, 100, 500][e.title.count % 4]) }
            return e
        }
        if !list.contains(where: { $0.category == .activities }), let t = ActivityType.find("padel") {
            var a = Achievements.Badge(id: "activity-padel", title: t.name, detail: "Total %@ activities logged", symbol: t.symbol,
                                       category: .activities, outline: .seal, count: 5)
            a.detailArg = t.name
            list.append(a)
        }
        return list
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 34) {
                ForEach(badges) { b in
                    VStack(spacing: 0) {
                        AchievementArt(badge: b, scale: 2.1)
                            .frame(height: 150)
                            .overlay(alignment: .top) {
                                if b.kind != .state {
                                    Text(Fmt.number(b.reached)).font(.wNum(56, .bold)).foregroundStyle(Palette.textPrimary)
                                        .shadow(color: .black.opacity(0.7), radius: 3).fixedSize().padding(.top, 108)
                                }
                            }
                        Text(b.shownTitle).font(.w(15, .semibold)).foregroundStyle(Palette.textPrimary)
                            .multilineTextAlignment(.center).padding(.top, 34)
                        Text(tr(b.category.rawValue)).homeCaps(10.5, color: Palette.textSecondary).padding(.top, 4)
                    }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 24)
        }
        .background(AchievementsView.background.ignoresSafeArea())
        .navigationTitle(Text(verbatim: ""))
    }
}
#endif
