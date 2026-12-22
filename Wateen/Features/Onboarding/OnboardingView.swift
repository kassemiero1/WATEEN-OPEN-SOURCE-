import SwiftUI
import WateenCore

/// First-run setup, in the Atmosphere style: welcome, man or woman, features,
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
            Palette.background.ignoresSafeArea()
            AtmosphereGlow(style: glow)
                .frame(height: 520)
                .frame(maxHeight: .infinity, alignment: .top)
                .offset(y: -120)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.8), value: step)

            VStack(spacing: 0) {
                if step != .welcome && step != .done { progress.padding(.top, Spacing.s) }
                ZStack {
                    if step != .band { content
                        .id(step)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                            removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                    }
                }
                .frame(maxHeight: .infinity)
                controls
            }
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, Spacing.m)
            .opacity(step == .band ? 0 : 1)

            if step == .band {
                PairingFlow(onBack: { go(-1) }, onSkip: { go(1) }, onFinish: { go(1) })
                    .transition(.opacity)
            }
        }
        .interactiveDismissDisabled()
    }

    private var glow: GlowStyle {
        switch step {
        case .welcome, .done: .today
        case .sex, .features: .coach
        case .body, .goals: .nutrition
        case .ai: .coach
        case .health: .sleep
        case .band: .strain
        case .whoop: .sleep
        }
    }

    // MARK: Progress and controls

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(1..<Step.done.rawValue, id: \.self) { i in
                Capsule()
                    .fill(i <= step.rawValue ? AnyShapeStyle(CategoryGradient.horizontal(CategoryGradient.ai)) : AnyShapeStyle(Palette.track))
                    .frame(height: 4)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: step)
        .accessibilityElement()
        .accessibilityLabel("Step \(step.rawValue) of \(Step.done.rawValue - 1)")
    }

    private var controls: some View {
        HStack(spacing: Spacing.s) {
            if step != .welcome && step != .done {
                Button { go(-1) } label: {
                    Image(systemName: "chevron.backward").frame(width: 20)
                }
                .buttonStyle(.wSecondary)
                .accessibilityLabel("Back")
            }
            Button { primaryAction() } label: {
                Text(tr(primaryTitle)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.wPrimary)
            .disabled(step == .sex && sex == .unset)
        }
        .sensoryFeedback(.selection, trigger: step)
    }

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
        VStack(spacing: Spacing.l) {
            Spacer()
            WelcomeLockup()
            Spacer()
            LanguageChoice()
            DigitChoice()
            Text("Everything Wateen measures and works out stays on this iPhone.")
                .font(.w(.footnote)).foregroundStyle(.wText3)
                .multilineTextAlignment(.center)
        }
        // Room between the privacy line and the Get started button.
        .padding(.bottom, Spacing.l)
    }

    private var sexStep: some View {
        stepLayout(title: "About you", subtitle: "This sets your baselines and which features Wateen turns on. You can change it later.") {
            TextField("Your first name", text: $name)
                .textContentType(.givenName)
                .submitLabel(.done)
                .font(.w(.headline))
                .padding(.horizontal, Spacing.m)
                .frame(minHeight: 52)
                .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            HStack(spacing: Spacing.s) {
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
            VStack(spacing: Spacing.s) {
                Image(systemName: symbol)
                    .font(.w(44, .semibold))
                    .foregroundStyle(selected ? AnyShapeStyle(CategoryGradient.diagonal(CategoryGradient.ai)) : AnyShapeStyle(Palette.textSecondary))
                    .symbolEffect(.bounce, value: selected)
                Text(tr(title)).font(.w(.headline)).foregroundStyle(.wText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.xl)
            .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(selected ? AnyShapeStyle(CategoryGradient.diagonal(CategoryGradient.ai)) : AnyShapeStyle(Color.clear), lineWidth: 2)
            }
            .scaleEffect(selected && !reduceMotion ? 1.03 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var featuresStep: some View {
        stepLayout(title: "Your features", subtitle: sex == .woman
                   ? "Picked for you. Cycle tracking uses your skin temperature and resting heart rate once the band is on."
                   : "Picked for you. Turn on or off anything you like.") {
            VStack(spacing: 0) {
                featureRow("Recovery, sleep and strain", "From your band", symbol: "heart.fill", color: Palette.recovery, isOn: .constant(true), locked: true)
                Divider().overlay(.wSeparator)
                if sex == .woman {
                    featureRow("Cycle tracking", "Phases, and how they shift your recovery", symbol: "circle.circle", color: Palette.sleep, isOn: $cycle)
                    Divider().overlay(.wSeparator)
                }
                featureRow("Caffeine", "How much is still active, and when it's sleep-safe", symbol: "cup.and.saucer.fill", color: Palette.nutrition, isOn: $caffeine)
                Divider().overlay(.wSeparator)
                featureRow("Hijri date", "Shown next to today's date", symbol: "moon.stars.fill", color: Palette.ai, isOn: $hijri)
                Divider().overlay(.wSeparator)
                featureRow("Ramadan mode", "Fasting timer and hydration plan during Ramadan", symbol: "moon.haze.fill", color: Palette.ai,
                           isOn: Binding(get: { ramadanMode != .off }, set: { ramadanMode = $0 ? .automatic : .off }))
            }
            .padding(.horizontal, Spacing.m)
            .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
    }

    private func featureRow(_ title: String, _ detail: String, symbol: String, color: Color, isOn: Binding<Bool>, locked: Bool = false) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: Spacing.s) {
                Image(systemName: symbol).foregroundStyle(color).frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr(title)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                    Text(tr(detail)).font(.w(.caption)).foregroundStyle(.wText2)
                }
            }
        }
        .disabled(locked)
        .tint(Palette.brand)
        .padding(.vertical, 12)
    }

    private var bodyStep: some View {
        stepLayout(title: "Body basics", subtitle: "Used for heart-rate zones, calories and strain. Rough numbers are fine.") {
            VStack(spacing: 0) {
                stepperRow("Born in", "\(birthYear)") { Stepper("", value: $birthYear, in: 1930...2015).labelsHidden() }
                Divider().overlay(.wSeparator)
                stepperRow("Height", tr("%lld cm", Int(heightCm))) { Stepper("", value: $heightCm, in: 120...230, step: 1).labelsHidden() }
                Divider().overlay(.wSeparator)
                stepperRow("Weight", tr("%lld kg", Int(weightKg))) { Stepper("", value: $weightKg, in: 35...220, step: 1).labelsHidden() }
            }
            .padding(.horizontal, Spacing.m)
            .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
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

    private var goalsStep: some View {
        stepLayout(title: "Daily goals", subtitle: "Worked out from your body and activity. Adjust anything.") {
            VStack(spacing: Spacing.s) {
                VStack(spacing: 0) {
                    HStack {
                        Text("Activity").font(.w(.subheadline)).foregroundStyle(.wText)
                        Spacer()
                        Picker("Activity", selection: $activity) {
                            ForEach(ActivityLevel.allCases) { Text(tr($0.title)).tag($0) }
                        }
                        .tint(Palette.textPrimary)
                    }
                    .padding(.vertical, 4)
                    Divider().overlay(.wSeparator)
                    HStack {
                        Text("Goal").font(.w(.subheadline)).foregroundStyle(.wText)
                        Spacer()
                        Picker("Goal", selection: $weightGoal) {
                            ForEach(WeightGoal.allCases) { Text(tr($0.title)).tag($0) }
                        }
                        .tint(Palette.textPrimary)
                    }
                    .padding(.vertical, 4)
                    Text(tr(weightGoal.detail))
                        .font(.w(.footnote)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 8)
                }
                .padding(.horizontal, Spacing.m)
                .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))

                VStack(spacing: 0) {
                    stepperRow("Calories", Fmt.kcal(kcalGoal)) { Stepper("", value: $kcalGoal, in: 1200...4500, step: 50).labelsHidden() }
                    Divider().overlay(.wSeparator)
                    stepperRow("Protein", Fmt.grams(proteinGoal)) { Stepper("", value: $proteinGoal, in: 40...300, step: 5).labelsHidden() }
                    Divider().overlay(.wSeparator)
                    stepperRow("Water", Fmt.water(waterGoal)) { Stepper("", value: $waterGoal, in: 1000...5000, step: 250).labelsHidden() }
                }
                .padding(.horizontal, Spacing.m)
                .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                Text("Resting energy \(Int(target.restingKcal)) kcal (Mifflin-St Jeor), maintenance \(Int(target.maintenanceKcal)) kcal.")
                    .font(.w(.caption)).foregroundStyle(.wText3)
            }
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
        stepLayout(title: "Apple Health", subtitle: "Optional. Save what you log to Health, and fill in your weight and height from it.") {
            VStack(spacing: Spacing.m) {
                ZStack {
                    Circle().fill(CategoryGradient.diagonal(CategoryGradient.sleep)).frame(width: 96, height: 96)
                    Image(systemName: "heart.fill").font(.w(42, .semibold)).foregroundStyle(.white)
                        .symbolEffect(.bounce, value: healthSync)
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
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
                        if healthBusy { ProgressView() }
                        Label(tr(healthBusy ? "Asking Apple Health…" : healthSync ? "Connected to Apple Health" : "Connect Apple Health"),
                              systemImage: healthSync ? "checkmark" : "heart.text.square")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.wSecondary)
                .disabled(healthSync || healthBusy)
                if let healthNote {
                    Text(tr(healthNote)).font(.w(.footnote)).foregroundStyle(.wText2).multilineTextAlignment(.center)
                }
                Text("Water, caffeine and meal calories and macros go to Health as you log them.")
                    .font(.w(.caption)).foregroundStyle(.wText3).multilineTextAlignment(.center)
            }
        }
    }

    private var aiStep: some View {
        ScrollView {
            stepLayout(title: "Your AI", subtitle: "Optional. Connect your own Claude, ChatGPT or Gemini to switch on Coach and meal logging by photo or text. You can do this later in Settings.") {
                AIConnectPanel()
                    .padding(Spacing.m)
                    .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private func stepperRow<S: View>(_ title: String, _ value: String, @ViewBuilder stepper: () -> S) -> some View {
        HStack {
            Text(tr(title)).font(.w(.subheadline)).foregroundStyle(.wText)
            Spacer()
            Text(value.displayDigits).font(.w(.subheadline, .semibold)).monospacedDigit().foregroundStyle(.wText)
                .contentTransition(.numericText())
            stepper()
        }
        .padding(.vertical, 10)
    }

    private var whoopStep: some View {
        ScrollView {
            stepLayout(title: "Coming from Whoop?", subtitle: "Optional. Import your Whoop history so recovery has a baseline from day one. You can do this later in Settings.") {
                WhoopImportPanel()
                    .padding(Spacing.m)
                    .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
        }
        .scrollIndicators(.hidden)
    }

    private var doneStep: some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            ZStack {
                Circle().fill(CategoryGradient.diagonal(CategoryGradient.recovery)).frame(width: 96, height: 96)
                Image(systemName: "checkmark").font(.w(40, .bold)).foregroundStyle(.white)
                    .symbolEffect(.bounce, value: step == .done)
            }
            .accessibilityHidden(true)
            Text("You're set").font(.w(.largeTitle, .bold)).foregroundStyle(.wText)
            Text("Wear the band tonight. Your first recovery score comes tomorrow morning.")
                .font(.w(.headline)).foregroundStyle(.wText2)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .sensoryFeedback(.success, trigger: step == .done)
    }

    private func stepLayout<C: View>(title: String, subtitle: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(tr(title)).font(.w(.largeTitle, .bold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
                Text(tr(subtitle)).font(.w(.subheadline)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, Spacing.xl)
            content()
            Spacer()
        }
    }
}

// MARK: - Animations

/// Welcome: the waw draws itself, moves up, then وتين in El Messiri Bold is
/// revealed by an ink wipe from right to left, the way Arabic is written.
struct WelcomeLockup: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var lifted = false
    @State private var ink: CGFloat = 0
    @State private var latin = false
    @State private var tagline = false

    private var gradient: LinearGradient {
        scheme == .dark
            ? LinearGradient(colors: [Color(hex: 0xA98BFF), Color(hex: 0x7C7CFF), Color(hex: 0x4A9BFF)], startPoint: .leading, endPoint: .trailing)
            : LinearGradient(colors: [Color(hex: 0x7C5CFF), Color(hex: 0x3D6BEF)], startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        VStack(spacing: Spacing.m) {
            DrawnMark(size: 104)
                .offset(y: lifted ? 0 : 70)
            VStack(spacing: Spacing.s) {
                Text("وتين")
                    .font(.custom("ElMessiri-Bold", size: 64, relativeTo: .largeTitle))
                    .foregroundStyle(gradient)
                    .environment(\.layoutDirection, .rightToLeft)
                    .mask { InkWipe(progress: ink) }
                    .accessibilityLabel(tr("Wateen"))
                Text("WATEEN")
                    .font(.w(13, .semibold))
                    .tracking(13 * 0.32)
                    .foregroundStyle(.wText2)
                    .opacity(latin ? 1 : 0)
                    .offset(y: latin ? 0 : 8)
                    .accessibilityHidden(true)
                Text("Understand your body. Own your day.")
                    .font(.w(.headline)).foregroundStyle(.wText2)
                    .multilineTextAlignment(.center)
                    .opacity(tagline ? 1 : 0)
                    .offset(y: tagline ? 0 : 8)
                    .padding(.top, Spacing.xs)
            }
            .opacity(lifted ? 1 : 0)
        }
        .onAppear {
            if reduceMotion { lifted = true; ink = 1; latin = true; tagline = true; return }
            withAnimation(.spring(response: 0.7, dampingFraction: 0.9).delay(1.5)) { lifted = true }
            withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: 1.5).delay(1.8)) { ink = 1 }
            withAnimation(.easeOut(duration: 0.6).delay(3.2)) { latin = true }
            withAnimation(.easeOut(duration: 0.6).delay(3.32)) { tagline = true }
        }
    }
}

/// Mask strip [clear | 10 % soft edge | black] sliding left, so ink appears
/// from the right edge and runs leftwards.
private struct InkWipe: View, Animatable {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            HStack(spacing: 0) {
                Color.clear.frame(width: w)
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: w * 0.1)
                Color.black.frame(width: w)
            }
            .offset(x: -w * 1.1 * progress)
        }
    }
}

/// The waw mark drawing itself, then breathing softly.
struct DrawnMark: View {
    var size: CGFloat = 120
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @State private var breathe = false

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [CategoryGradient.ai[1].opacity(0.45), .clear], center: .center, startRadius: 0, endRadius: size))
                .frame(width: size * 2, height: size * 2)
                .scaleEffect(breathe ? 1.08 : 0.92)
                .opacity(drawn)
            WateenMark()
                .trim(from: 0, to: drawn)
                .stroke(CategoryGradient.diagonal(CategoryGradient.ai), style: StrokeStyle(lineWidth: size / 10, lineCap: .round))
                .frame(width: size, height: size)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
        .onAppear {
            if reduceMotion { drawn = 1; return }
            withAnimation(.easeInOut(duration: 1.4)) { drawn = 1 }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true).delay(1.4)) { breathe = true }
        }
    }
}

/// Rings rippling out from the band while it searches.
struct PairingPulse: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .stroke(CategoryGradient.diagonal(CategoryGradient.activity), lineWidth: 2)
                    .scaleEffect(animate ? 1.6 : 0.6)
                    .opacity(animate ? 0 : 0.8)
                    .animation(reduceMotion ? nil : .easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(i) * 0.8), value: animate)
            }
            .frame(width: 120, height: 120)
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.wSurface)
                .frame(width: 70, height: 96)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Palette.raised)
                        .frame(width: 44, height: 60)
                }
                .overlay {
                    Image(systemName: "dot.radiowaves.right").foregroundStyle(Palette.activity)
                }
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Looking for your band")
        .onAppear { animate = true }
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
                                .foregroundStyle(current == d ? Palette.onInk : Palette.textSecondary)
                                .frame(minWidth: 72, minHeight: 36)
                                .background(current == d ? Palette.ink : .clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr(d == .arabic ? "Arabic digits" : "Western digits"))
                        .accessibilityAddTraits(current == d ? .isSelected : [])
                    }
                }
                .padding(4)
                .background(Palette.track, in: Capsule())
            }
            .accessibilityElement(children: .contain)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

/// First thing in setup: English or Saudi Arabic. Switches the app at once.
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
                        .foregroundStyle(current == lang ? Palette.onInk : Palette.textSecondary)
                        .frame(minWidth: 96, minHeight: 40)
                        .background(current == lang ? Palette.ink : .clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(current == lang ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Palette.track, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Language")
    }
}
