import SwiftUI
import WateenCore

/// First-run setup, in Home's look (SetupKit): welcome, man or woman, features,
/// body basics, goals, pair the band. Everything is stored on the iPhone and can
/// be changed later in Settings, where setup can also be run again.
struct OnboardingView: View {
    enum Step: Int, CaseIterable { case welcome, sex, features, health, body, goals, ai, band, whoop, done }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage(SettingsKey.onboarded) private var onboarded = false
    @AppStorage(SettingsKey.sex) private var sex: Sex = .unset
    @AppStorage(SettingsKey.name) private var name = ""
    @AppStorage(SettingsKey.birthYear) private var birthYear = 1995
    @AppStorage(SettingsKey.heightCm) private var heightCm = 175.0
    @AppStorage(SettingsKey.weightKg) private var weightKg = 75.0
    @AppStorage(SettingsKey.featureCycle) private var cycle = false
    @AppStorage(SettingsKey.featureCaffeine) private var caffeine = true
    @AppStorage(SettingsKey.featureHijri) private var hijri = true
    @AppStorage(SettingsKey.waterGoal) private var waterGoal = 2500.0
    @AppStorage(SettingsKey.kcalGoal) private var kcalGoal = 2300.0
    @AppStorage(SettingsKey.proteinGoal) private var proteinGoal = 140.0
    @AppStorage(SettingsKey.carbsGoal) private var carbsGoal = 260.0
    @AppStorage(SettingsKey.fatGoal) private var fatGoal = 75.0
    @AppStorage(SettingsKey.activity) private var activity: ActivityLevel = .moderate
    @AppStorage(SettingsKey.weightGoal) private var weightGoal: WeightGoal = .maintain
    @AppStorage(SettingsKey.ramadanMode) private var ramadanMode: RamadanMode = .automatic
    @AppStorage(BandStore.importStampKey) private var whoopStamp = 0.0
    @State private var targetApplied = false
    @AppStorage(SettingsKey.aiConnected) private var aiConnected = false
    @AppStorage(SettingsKey.healthSync) private var healthSync = false
    @State private var healthNote: String?
    @State private var healthBusy = false

    @State private var step: Step = {
        #if DEBUG
        if let s = UITestHook.arg("step").flatMap(Int.init).flatMap(Step.init(rawValue:)) { return s }
        #endif
        return .welcome
    }()
    @State private var forward = true

    var body: some View {
        ZStack {
            PageBackground()
            if step == .band {
                PairingFlow(onBack: { go(-1) }, onSkip: { go(1) }, onFinish: { go(1) })
                    .transition(.opacity)
            } else {
                VStack(spacing: 0) {
                    if step != .welcome && step != .done { SetupTop(step: step.rawValue, steps: Step.done.rawValue - 1) { go(-1) } }
                    ZStack {
                        content
                            .id(step)
                            .transition(reduceMotion ? .opacity : .asymmetric(
                                insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                    }
                    .frame(maxHeight: .infinity)
                    Button { primaryAction() } label: { Text(verbatim: tr(primaryTitle)) }
                        .buttonStyle(SetupButtonStyle())
                        .disabled(step == .sex && sex == .unset)
                        .padding(.horizontal, Spacing.gutter)
                        .padding(.bottom, 10)
                }
                .transition(.opacity)
            }
        }
        .sensoryFeedback(.selection, trigger: step)
        .interactiveDismissDisabled()
    }

    // MARK: Forward and back

    private var primaryTitle: String {
        switch step {
        case .welcome: "Get started"
        case .band: "Pair later"
        case .whoop: whoopStamp >= 0 && BandStore.shared.savedImport() == nil ? "Skip" : "Continue"
        case .ai: aiConnected ? "Continue" : "Skip for now"
        case .health: healthSync ? "Continue" : "Skip for now"
        case .done: "Open Wateen"
        default: "Continue"
        }
    }

    private func primaryAction() {
        if step == .done {
            onboarded = true
            dismiss()
        } else {
            go(1)
        }
    }

    private func go(_ delta: Int) {
        guard var next = Step(rawValue: step.rawValue + delta) else { return }
        // Builds without Apple Health skip that step.
        if next == .health && !HealthSync.isAvailable, let skip = Step(rawValue: next.rawValue + delta) { next = skip }
        forward = delta > 0
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.88)) {
            step = next
        }
    }

    // MARK: Steps

    @ViewBuilder private var content: some View {
        switch step {
        case .welcome: welcome
        case .sex: sexStep
        case .features: featuresStep
        case .body: bodyStep
        case .goals: goalsStep
        case .health: healthStep
        case .ai: aiStep
        case .band: EmptyView()
        case .whoop: whoopStep
        case .done: doneStep
        }
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            SetupLockup()
            SetupRings(sleep: 0.85, recovery: 0.67, strain: 0.5)
                .padding(.top, 58)
                .padding(.horizontal, Spacing.gutter)
            Spacer(minLength: 0)
            Spacer(minLength: 0)
            VStack(spacing: 14) {
                LanguageChoice()
                DigitChoice()
            }
            Text("Everything Wateen measures and works out stays on this iPhone.")
                .font(.w(12.5)).lineSpacing(2).foregroundStyle(.wText3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 42)
                .padding(.vertical, 16)
        }
    }

    private var sexStep: some View {
        SetupPage(title: "About you", subtitle: "This sets your baselines and which features Wateen turns on. You can change it later.") {
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: tr("Name")).homeCaps(12).accessibilityHidden(true)
                TextField("Your first name", text: $name)
                    .textContentType(.givenName)
                    .submitLabel(.done)
                    .font(.w(21, .semibold))
                    .foregroundStyle(.wText)
                    .tint(Palette.activity)
                    .frame(minHeight: 28)
            }
            .setupCard()
            HStack(spacing: 12) {
                choiceCard(.man, title: "Male", symbol: "figure.stand")
                choiceCard(.woman, title: "Female", symbol: "figure.stand.dress")
            }
        }
    }

    private func choiceCard(_ value: Sex, title: String, symbol: String) -> some View {
        let selected = sex == value
        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                sex = value
                cycle = value == .woman
            }
        } label: {
            VStack(spacing: 18) {
                Image(systemName: symbol).font(.w(52)).foregroundStyle(.wText).frame(height: 58)
                Text(verbatim: tr(title)).homeCaps(12)
            }
            .frame(maxWidth: .infinity, minHeight: 164)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(selected ? Palette.ink : .clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark").font(.w(10, .bold)).foregroundStyle(.wOnInk)
                        .frame(width: 20, height: 20).background(.wInk, in: Circle())
                        .padding(12)
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: tr(title)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var featuresStep: some View {
        SetupPage(title: "Your features", subtitle: sex == .woman
                  ? "Picked for you. Cycle tracking uses your skin temperature and resting heart rate once the band is on."
                  : "Picked for you. Turn on or off anything you like.") {
            VStack(spacing: 0) {
                featureRow("Recovery, sleep and strain", "From your band", symbol: "heart", color: Palette.recovery, isOn: .constant(true), locked: true)
                if sex == .woman {
                    Divider().overlay(.wSeparator)
                    featureRow("Cycle tracking", "Phases, and how they shift your recovery", symbol: "circle.circle", color: Palette.sleep, isOn: $cycle)
                }
                Divider().overlay(.wSeparator)
                featureRow("Caffeine", "How much is still active, and when it's sleep-safe", symbol: "cup.and.saucer", color: Palette.nutrition, isOn: $caffeine)
                Divider().overlay(.wSeparator)
                featureRow("Hijri date", "Shown next to today's date", symbol: "moon.stars", color: Palette.ai, isOn: $hijri)
                Divider().overlay(.wSeparator)
                featureRow("Ramadan mode", "Fasting timer and hydration plan during Ramadan", symbol: "sunset", color: Palette.heartRate,
                           isOn: Binding(get: { ramadanMode != .off }, set: { ramadanMode = $0 ? .automatic : .off }))
            }
            .setupCard(16, 4)
        }
    }

    private func featureRow(_ title: String, _ detail: String, symbol: String, color: Color, isOn: Binding<Bool>, locked: Bool = false) -> some View {
        Toggle(isOn: isOn) { SetupRow(symbol: symbol, color: color, title: title, detail: detail) }
            .disabled(locked)
            .tint(Palette.activity)
            .padding(.vertical, 13)
    }

    private var bodyStep: some View {
        SetupPage(title: "Body basics", subtitle: "Used for heart-rate zones, calories and strain. Rough numbers are fine.") {
            SetupRuler(title: "Born in", range: 1930...2015, value: birthYear) { birthYear = $0 }
            SetupRuler(title: "Height", unit: "cm", range: 120...230, value: Int(heightCm.rounded())) { heightCm = Double($0) }
            SetupRuler(title: "Weight", unit: "kg", range: 35...220, value: Int(weightKg.rounded())) { weightKg = Double($0) }
        }
    }

    private var target: EnergyTarget {
        EnergyTarget(sex: sex == .woman ? .female : .male, age: max(14, Fmt.calendar.component(.year, from: .now) - birthYear),
                     heightCm: heightCm, weightKg: weightKg, activity: activity, goal: weightGoal)
    }

    private func applyTarget() {
        withAnimation(.snappy) {
            kcalGoal = target.kcal; proteinGoal = target.proteinG
            carbsGoal = target.carbsG; fatGoal = target.fatG
        }
    }

    /// "Light (1-3 workouts a week)" is "Light" on its button; the rest shows under the row.
    private func short(_ level: ActivityLevel) -> String {
        if level == .sedentary { return tr("Sitting") }
        let full = tr(level.title)
        return full.split(separator: "(").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? full
    }

    private var goalsStep: some View {
        SetupPage(title: "Daily goals", subtitle: "Worked out from your body and activity. Adjust anything.") {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: tr("Activity")).homeCaps(12)
                SetupChoices(options: ActivityLevel.allCases, selected: activity, perRow: 5, title: short) { activity = $0 }
                    .padding(.top, 11)
                Text(verbatim: tr(activity.title)).font(.w(13)).foregroundStyle(.wText2).padding(.top, 8)
                Text(verbatim: tr("Goal")).homeCaps(12).padding(.top, 16)
                SetupChoices(options: WeightGoal.allCases, selected: weightGoal, perRow: 3, title: { tr($0.title) }) { weightGoal = $0 }
                    .padding(.top, 11)
                Text(verbatim: tr(weightGoal.detail)).font(.w(13)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
            .setupCard()
            SetupGoal(symbol: "flame", title: "Calories", value: Fmt.kcal(kcalGoal), canLower: kcalGoal > 1200, canRaise: kcalGoal < 4500) {
                kcalGoal = min(4500, max(1200, kcalGoal + Double($0) * 50))
            }
            SetupGoal(symbol: "fork.knife", title: "Protein", value: Fmt.grams(proteinGoal), canLower: proteinGoal > 40, canRaise: proteinGoal < 300) {
                proteinGoal = min(300, max(40, proteinGoal + Double($0) * 5))
            }
            SetupGoal(symbol: "drop", title: "Water", value: Fmt.water(waterGoal), canLower: waterGoal > 1000, canRaise: waterGoal < 5000) {
                waterGoal = min(5000, max(1000, waterGoal + Double($0) * 250))
            }
            Text("Resting energy \(Int(target.restingKcal)) kcal (Mifflin-St Jeor), maintenance \(Int(target.maintenanceKcal)) kcal.")
                .setupNote()
        }
        .onAppear {
            // Once: coming Back to this step must not wipe the person's edits.
            if !targetApplied { applyTarget(); targetApplied = true }
            if waterGoal == 2500 { waterGoal = (weightKg * 35 / 250).rounded() * 250 }
        }
        .onChange(of: activity) { applyTarget() }
        .onChange(of: weightGoal) { applyTarget() }
    }

    private var healthStep: some View {
        SetupPage(title: "Apple Health", subtitle: "Optional. Save what you log to Health, and fill in your weight and height from it.") {
            VStack(spacing: 0) {
                healthRow("heart.text.square", "Height and weight", "Filled in on the next page", "From Health")
                Divider().overlay(.wSeparator)
                healthRow("drop", "Water and caffeine", "As you log them", "To Health")
                Divider().overlay(.wSeparator)
                healthRow("fork.knife", "Meals", "Calories and macros", "To Health")
            }
            .setupCard(16, 4)
            Button {
                healthNote = nil
                healthBusy = true
                Task {
                    defer { healthBusy = false }
                    if await HealthSync.requestAccess(), HealthSync.writeAuthorized {
                        healthSync = true
                        let body = await HealthSync.latestBody()
                        if let w = body.weightKg { weightKg = w.rounded() }
                        if let h = body.heightCm { heightCm = h.rounded() }
                        healthNote = body.weightKg == nil && body.heightCm == nil
                            ? "Connected. No weight or height in Health yet, so you'll enter them next."
                            : "Connected. Weight and height filled in from Health."
                    } else {
                        healthSync = false
                        healthNote = HealthSync.lastProblem ?? "Apple Health didn't allow access. You can try again later in Settings."
                    }
                }
            } label: {
                HStack(spacing: Spacing.xs) {
                    if healthBusy { ProgressView() } else if healthSync { Image(systemName: "checkmark") }
                    Text(verbatim: tr(healthBusy ? "Asking Apple Health…" : healthSync ? "Connected to Apple Health" : "Connect Apple Health"))
                }
            }
            .buttonStyle(SetupButtonStyle(filled: false, height: 46))
            .disabled(healthSync || healthBusy)
            if let healthNote { Text(verbatim: tr(healthNote)).setupNote() }
        }
    }

    private func healthRow(_ symbol: String, _ title: String, _ detail: String, _ way: String) -> some View {
        HStack(spacing: 8) {
            SetupRow(symbol: symbol, title: title, detail: detail)
            Text(verbatim: tr(way)).font(.w(13)).foregroundStyle(.wText2)
        }
        .padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }

    private var aiStep: some View {
        SetupPage(title: "Your AI", subtitle: "Optional. Connect your own Claude, ChatGPT or Gemini to switch on Coach and meal logging by photo or text. You can do this later in Settings.") {
            AIConnectPanel(setup: true)
        }
    }

    private var whoopStep: some View {
        SetupPage(title: "Coming from Whoop?", subtitle: "Optional. Import your Whoop history so recovery has a baseline from day one. You can do this later in Settings.") {
            WhoopImportPanel(setup: true)
        }
    }

    private var doneStep: some View {
        VStack(spacing: 0) {
            SetupWordmark().padding(.top, 36)
            SetupRings(sleep: nil, recovery: nil, strain: nil)
                .padding(.top, 24)
                .padding(.horizontal, Spacing.gutter)
            Text("You're set").font(.w(32, .semibold)).foregroundStyle(.wText)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 84)
            Text("Wear the band tonight. Your first recovery score comes tomorrow morning.")
                .font(.w(15)).lineSpacing(3).foregroundStyle(.wText2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 7)
                .padding(.horizontal, 46)
            Spacer(minLength: 0)
        }
        .sensoryFeedback(.success, trigger: step == .done)
    }
}

/// Under the language in setup, in Arabic only: Western (123) or Arabic (١٢٣)
/// digits. Western is the default. Also in Settings > Language.
struct DigitChoice: View {
    @AppStorage(AppLanguage.key) private var languageRaw = ""
    @AppStorage(AppDigits.key) private var raw = AppDigits.western.rawValue

    var body: some View {
        if AppLanguage.resolved(raw: languageRaw) == .arabic {
            let current = AppDigits(rawValue: raw) ?? .western
            VStack(spacing: Spacing.xs) {
                Text(tr("Numbers")).font(.w(.footnote, .semibold)).foregroundStyle(.wText2)
                HStack(spacing: 4) {
                    ForEach(AppDigits.allCases) { d in
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { raw = d.rawValue }
                        } label: {
                            // Verbatim: the sample shows its own digits whatever is chosen.
                            Text(verbatim: d.sample)
                                .font(.w(.subheadline, .semibold)).monospacedDigit()
                                .foregroundStyle(current == d ? Palette.textPrimary : Palette.textSecondary)
                                .frame(minWidth: 72, minHeight: 36)
                                .background(current == d ? SetupLook.chosen : .clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr(d == .arabic ? "Arabic digits" : "Western digits"))
                        .accessibilityAddTraits(current == d ? .isSelected : [])
                    }
                }
                .padding(3)
                .background(SetupLook.well, in: Capsule())
            }
            .accessibilityElement(children: .contain)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

/// First thing in setup: English or Arabic. Switches the app at once.
struct LanguageChoice: View {
    @AppStorage(AppLanguage.key) private var raw = ""

    var body: some View {
        let current = AppLanguage.resolved(raw: raw)
        HStack(spacing: 4) {
            ForEach(AppLanguage.choices) { lang in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { AppLanguage.current = lang }
                } label: {
                    Text(verbatim: lang.nativeName)
                        .font(.w(.subheadline, .semibold))
                        .foregroundStyle(current == lang ? Palette.textPrimary : Palette.textSecondary)
                        .frame(minWidth: 96, minHeight: 36)
                        .background(current == lang ? SetupLook.chosen : .clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(current == lang ? .isSelected : [])
            }
        }
        .padding(3)
        .background(SetupLook.well, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Language")
    }
}
