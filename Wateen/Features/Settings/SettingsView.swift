import UserNotifications
import SwiftUI
import WateenCore

/// The controls behind each Settings row, laid out in WHOOP's settings style.
struct SettingsForm: View {
    enum Page: String {
        case account = "My account", integrations = "Integrations", notifications = "Notifications", language = "Language preferences"
        case export = "Data export", personalise = "Appearance and Today", nutrition = "Nutrition goals", ramadan = "Ramadan and Hijri"
        case about = "About", hormonal = "Hormonal insights", backup = "Backup and restore"
        case claude = "Claude", appleHealth = "Apple Health"
    }
    let page: Page
    @Environment(\.dismiss) private var dismiss

    @AppStorage(SettingsKey.hijriAdjustment) private var hijriAdjustment = 0
    @AppStorage(SettingsKey.name) private var name = ""
    @State private var introsReset = false
    @AppStorage(SettingsKey.appearance) private var appearance: Appearance = .automatic
    @AppStorage(MorningSummary.notifyKey) private var recoveryReady = false
    @State private var language = AppLanguage.current
    @State private var languageChanged = false
    @AppStorage(AppDigits.key) private var digitsRaw = AppDigits.western.rawValue
    @AppStorage(SettingsKey.appIcon) private var appIcon: AppIconChoice = .automatic
    @AppStorage(SettingsKey.onboarded) private var onboarded = false
    @AppStorage(SettingsKey.sex) private var sex: Sex = .unset
    @AppStorage(SettingsKey.featureCycle) private var cycle = false
    @AppStorage(CycleSetup.doneKey) private var cycleSetupDone = false
    @AppStorage(CycleSetup.contraceptionKey) private var contraception = CycleSetup.Contraception.none.rawValue
    @AppStorage(CycleSetup.goalKey) private var cycleGoals = ""
    @AppStorage(SettingsKey.periodLength) private var periodLength = 5
    @AppStorage(CycleStore.typicalKey) private var cycleLength = 28
    @State private var showCycleSetup = false
    @AppStorage(SettingsKey.featureCaffeine) private var caffeine = true
    @AppStorage(SettingsKey.featureHijri) private var hijri = true
    @State private var iconError = false
    @AppStorage(SettingsKey.waterGoal) private var waterGoal = 2500.0
    @AppStorage(SettingsKey.caffeineHalfLife) private var halfLife = 5.0
    @AppStorage(SettingsKey.caffeineSleepThreshold) private var threshold = 50.0
    @AppStorage(SettingsKey.kcalGoal) private var kcalGoal = 2300.0
    @AppStorage(SettingsKey.proteinGoal) private var proteinGoal = 140.0
    @AppStorage(SettingsKey.carbsGoal) private var carbsGoal = 260.0
    @AppStorage(SettingsKey.fatGoal) private var fatGoal = 75.0
    @AppStorage(SettingsKey.aiConnected) private var aiConnected = false
    @AppStorage(SettingsKey.birthYear) private var birthYear = 1995
    @AppStorage(SettingsKey.heightCm) private var heightCm = 175.0
    @AppStorage(SettingsKey.weightKg) private var weightKg = 75.0
    @AppStorage(SettingsKey.activity) private var activity: ActivityLevel = .moderate
    @AppStorage(SettingsKey.weightGoal) private var goal: WeightGoal = .maintain
    @AppStorage(SettingsKey.ramadanMode) private var ramadanMode: RamadanMode = .automatic
    @AppStorage(SettingsKey.suhoorEnd) private var suhoorEnd = -1
    @AppStorage(SettingsKey.iftarTime) private var iftarTime = -1
    @AppStorage(SettingsKey.healthSync) private var healthSync = false
    @AppStorage(BandStore.importStampKey) private var whoopStamp = 0.0
    @State private var healthNote: String?

    private var target: EnergyTarget {
        EnergyTarget(sex: sex == .woman ? .female : .male, age: SettingsKey.age, heightCm: heightCm,
                     weightKg: weightKg, activity: activity, goal: goal)
    }

    private func timeBinding(_ value: Binding<Int>, fallback: @escaping () -> Int) -> Binding<Date> {
        Binding {
            let m = value.wrappedValue >= 0 ? value.wrappedValue : fallback()
            return Fmt.calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let c = Fmt.calendar.dateComponents([.hour, .minute], from: date)
            value.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }
    }

    // WHOOP's settings style (SCR-37…45) for every page.
    var body: some View {
        switch page {
        case .account: accountPage
        case .integrations: integrationsPage
        case .language: languagePage
        case .personalise: personalisePage
        case .nutrition: nutritionPage
        case .ramadan: ramadanPage
        case .about: aboutPage
        case .hormonal: hormonalPage
        case .notifications: NotificationsView()
        case .export: DataExportView()
        case .backup: WSettingsPage(title: page.rawValue) { BackupSection() }
        case .claude: WSettingsPage(title: page.rawValue) { ClaudeSection() }
        case .appleHealth: WSettingsPage(title: page.rawValue) { AppleHealthSection(note: $healthNote, weightKg: $weightKg, heightCm: $heightCm) }
        }
    }

    // MARK: My account

    private var accountPage: some View {
        WSettingsPage(title: page.rawValue) {
            WFieldRow(title: "First name", text: $name, placeholder: "Your first name")
            WMenuRow(title: "Sex", selection: $sex, options: [(Sex.unset, "Not set"), (Sex.man, "Male"), (Sex.woman, "Female")])
            if sex == .woman { WToggleRow(title: "Cycle tracking", isOn: $cycle) }
            WToggleRow(title: "Caffeine", isOn: $caffeine)
            WToggleRow(title: "Hijri date", isOn: $hijri)

            WSettingsGroup(title: "Body and calories") {
                WStepRow(title: "Born in", int: $birthYear, range: 1930...2015) { String($0) }
                WStepRow(title: "Height", value: $heightCm, range: 120...230) { tr("%lld cm", Int($0)) }
                WStepRow(title: "Weight", value: $weightKg, range: 35...220) { tr("%lld kg", Int($0)) }
                WMenuRow(title: "Activity", selection: $activity, options: ActivityLevel.allCases.map { ($0, $0.title) })
                WMenuRow(title: "Goal", selection: $goal, options: WeightGoal.allCases.map { ($0, $0.title) })
            }
            VStack(alignment: .leading, spacing: 10) {
                WOutlinedPill(title: tr("Use %lld kcal · %lld g protein", Int(target.kcal), Int(target.proteinG)), color: Palette.recoveryHigh) {
                    // Keep within the steppers' ranges so the first tap doesn't jump.
                    kcalGoal = min(max(target.kcal, 1200), 4500); proteinGoal = min(max(target.proteinG, 40), 300)
                    carbsGoal = min(max(target.carbsG, 50), 500); fatGoal = min(max(target.fatG, 20), 200)
                }
                .disabled(sex == .unset).opacity(sex == .unset ? 0.4 : 1)
                WSettingsNote(text: sex == .unset ? "Set Sex above for an accurate target."
                              : tr(goal.detail) + " " + tr("Mifflin-St Jeor resting energy (%lld kcal) times your activity, then adjusted for your goal. Carbs %lld g and fat %lld g fill the rest.", Int(target.restingKcal), Int(target.carbsG), Int(target.fatG)))
            }
            darkPill("Run setup again") { onboarded = false; dismiss() }.padding(.top, 8)
        }
    }

    // MARK: Integrations

    private var integrationsPage: some View {
        WSettingsPage(title: page.rawValue) {
            VStack(spacing: 12) {
                SettingsRow(title: "Claude", detail: "Ask Claude about your data", symbol: "sparkles") { SettingsForm(page: .claude) }
                SettingsRow(title: "Apple Health", detail: healthSync ? "On" : "Off", symbol: "heart.text.square") { SettingsForm(page: .appleHealth) }
                SettingsRow(title: "Import from Whoop", detail: whoopStamp >= 0 && BandStore.shared.savedImport() == nil ? nil : "Imported", symbol: "square.and.arrow.down") { WhoopImportView() }
                SettingsRow(title: "Import from Apple Health", detail: BandStore.shared.hasAppleImport ? "Imported" : nil, symbol: "clock.arrow.circlepath") { AppleHealthImportView() }
            }
            WSettingsNote(text: "Moving from the Whoop app, or have years of sleep in Apple Health? Bring your history over from their data exports.")
        }
    }

    // MARK: Language

    private var languagePage: some View {
        WSettingsPage(title: page.rawValue) {
            Menu {
                Picker(tr("Language"), selection: Binding(get: { AppLanguage.resolved(raw: language.rawValue) },
                                                          set: { language = $0; AppLanguage.current = $0; languageChanged = true })) {
                    ForEach(AppLanguage.choices) { Text(verbatim: $0.nativeName).tag($0) }
                }
            } label: {
                WValueBox(title: "Language") {
                    HStack(spacing: 6) {
                        Text(verbatim: AppLanguage.resolved(raw: language.rawValue).nativeName).font(.w(16, .medium)).foregroundStyle(.wText)
                        Image(systemName: "chevron.up.chevron.down").font(.w(12, .semibold)).foregroundStyle(.wText2)
                    }
                }
            }
            .buttonStyle(.plain)
            // Arabic-Indic digits only make sense in Arabic; English always uses 123.
            if AppLanguage.resolved(raw: language.rawValue) == .arabic {
                WSettingsGroup(title: "Digits") {
                    HStack(spacing: 10) {
                        ForEach(AppDigits.allCases) { d in
                            Button { digitsRaw = d.rawValue } label: {
                                // The samples are verbatim so they never get converted.
                                Text(verbatim: d.sample).font(.w(17, .semibold)).foregroundStyle(.wText)
                                    .frame(maxWidth: .infinity, minHeight: 52)
                                    .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(digitsRaw == d.rawValue ? Palette.recoveryHigh : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tr(d == .arabic ? "Arabic digits" : "Western digits"))
                            .accessibilityAddTraits(digitsRaw == d.rawValue ? .isSelected : [])
                        }
                    }
                }
            }
            WSettingsNote(text: languageChanged ? "Done. A few system texts, like Siri and notifications, switch the next time you open Wateen." : "Arabic switches the whole app to right-to-left, and lets you pick how numbers look.")
        }
    }

    // MARK: Appearance and Today

    private var personalisePage: some View {
        WSettingsPage(title: page.rawValue) {
            VStack(spacing: 12) {
                SettingsRow(title: "Customise Today", symbol: "rectangle.3.group") { TodayLayoutView() }
                SettingsRow(title: "Sleep goal and wake times", symbol: "bed.double") { SleepGoalView() }
            }
            WOutlinedPill(title: introsReset ? "Introductions will show again" : "Show introductions again") { IntroSet.showAgain(); introsReset = true }
                .disabled(introsReset)
            WSettingsGroup(title: "Appearance") {
                HStack(spacing: 10) {
                    ForEach(Appearance.allCases) { a in
                        Button { appearance = a } label: {
                            Text(tr(a.title)).homeCaps(12)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(appearance == a ? Palette.recoveryHigh : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(appearance == a ? .isSelected : [])
                    }
                }
            }
            WSettingsGroup(title: "App icon", note: iconError ? "iOS didn't allow the icon change. Try again." : "Automatic follows your iPhone's light or dark icon style.") {
                HStack(spacing: 12) {
                    ForEach(AppIconChoice.allCases) { choice in
                        Button {
                            let previous = appIcon
                            appIcon = choice
                            Task {
                                let ok = await AppIconChoice.apply(choice)
                                iconError = !ok
                                if !ok { appIcon = previous }   // don't keep a choice iOS refused
                            }
                        } label: {
                            VStack(spacing: 8) {
                                Image(decorative: choice.preview)
                                    .resizable()
                                    .frame(width: 60, height: 60)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(appIcon == choice ? Palette.recoveryHigh : Palette.separator, lineWidth: appIcon == choice ? 2.5 : 1)
                                    }
                                Text(tr(choice.title)).homeCaps(10.5, color: appIcon == choice ? Palette.textPrimary : Palette.textSecondary)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(appIcon == choice ? .isSelected : [])
                    }
                }
            }
        }
    }

    // MARK: Nutrition goals

    private var nutritionPage: some View {
        WSettingsPage(title: page.rawValue) {
            WSettingsGroup(title: "Food") {
                WStepRow(title: "Daily calories", value: $kcalGoal, range: 1200...4500, step: 50) { Fmt.kcal($0) }
                WStepRow(title: "Protein", value: $proteinGoal, range: 40...300, step: 5) { Fmt.grams($0) }
                WStepRow(title: "Carbs", value: $carbsGoal, range: 50...500, step: 10) { Fmt.grams($0) }
                WStepRow(title: "Fat", value: $fatGoal, range: 20...200, step: 5) { Fmt.grams($0) }
            }
            WSettingsGroup(title: "Water") {
                WStepRow(title: "Daily water goal", value: $waterGoal, range: 1000...5000, step: 250) { Fmt.water($0) }
            }
            WSettingsGroup(title: "Caffeine", note: "Most adults clear half their caffeine in about 5 hours, but it ranges from 3 to 7. Once the band is paired, Wateen can learn yours from sleep data.") {
                WStepRow(title: "Caffeine half-life", value: $halfLife, range: 3...8, step: 0.5) { Fmt.duration(hours: $0) }
                WStepRow(title: "Sleep-friendly level", value: $threshold, range: 20...150, step: 10) { Fmt.mg($0) }
            }
        }
    }

    // MARK: Ramadan and Hijri

    private var ramadanPage: some View {
        WSettingsPage(title: page.rawValue) {
            WSettingsGroup(title: "Ramadan", note: "Automatic turns on with the Hijri month. Set the times from your local mosque; iftar follows Riyadh sunset until you change it.") {
                WMenuRow(title: "Ramadan mode", selection: $ramadanMode, options: RamadanMode.allCases.map { ($0, $0.title) })
                WValueBox(title: "Suhoor ends") { TimeField("Suhoor ends", date: timeBinding($suhoorEnd) { RamadanSchedule.suhoorEnd }, labelsHidden: true) }
                WValueBox(title: "Iftar") { TimeField("Iftar", date: timeBinding($iftarTime) { RamadanSchedule.iftar() }, labelsHidden: true) }
                if iftarTime >= 0 {
                    WOutlinedPill(title: "Use sunset in Riyadh for iftar") { iftarTime = -1 }
                }
            }
            WSettingsGroup(title: "Hijri date", note: "Based on the Umm al-Qura calendar. Adjust if your country follows a local moon sighting.") {
                WStepRow(title: "Adjustment", int: $hijriAdjustment, range: -2...2) { v in
                    v == 0 ? tr("None") : (v > 0 ? "+" : "−") + tr(abs(v) == 1 ? "%lld day" : "%lld days", abs(v))
                }
            }
        }
    }

    // MARK: About

    private var aboutPage: some View {
        WSettingsPage(title: page.rawValue) {
            WInfoRow(title: "Version", value: SettingsView.version)
            WInfoRow(title: "Build", value: SettingsView.build)
            if let expiry = SigningExpiry.expiry {
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Reinstall with iloader-health by %@", expiry.wFormatted(.dateTime.weekday(.wide).day().month(.abbreviated).hour().minute())))
                        .font(.w(16, .semibold))
                        .foregroundStyle(expiry.timeIntervalSinceNow < 86_400 ? Palette.caution : Palette.textPrimary)
                    WSettingsNote(text: "Free Apple ID installs stop opening after 7 days. You'll get a reminder a day before.")
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            WSettingsNote(text: "Wateen is open source. Everything is computed and stored on this iPhone.")
            DemoToggleRow()
        }
    }

    // MARK: Hormonal insights (SCR-44)

    private var hormonalPage: some View {
        WSettingsPage(title: page.rawValue) {
            WMenuRow(title: "Sex", selection: $sex, options: [(Sex.unset, "Not set"), (Sex.man, "Male"), (Sex.woman, "Female")])
            if sex == .woman {
                WToggleRow(title: "Hormonal insights", isOn: Binding(get: { cycle }, set: { on in
                    if on && !cycleSetupDone { showCycleSetup = true } else { cycle = on }
                }), note: "Cycle tracking adds a cycle card and calendar to Health, and lets Coach take your cycle into account.")
                if cycle {
                    WInfoRow(title: "Mode", value: tr("Menstruating"))
                    goalsMenu
                    WMenuRow(title: "Contraception type", selection: $contraception,
                             options: CycleSetup.Contraception.allCases.map { ($0.rawValue, $0.title) })
                    WStepRow(title: "Period length", int: $periodLength, range: 2...10) { tr($0 == 1 ? "%lld day" : "%lld days", $0) }
                    WStepRow(title: "Typical cycle length", int: $cycleLength, range: 21...45) { tr("%lld days", $0) }
                    WOutlinedPill(title: "Run setup again") { showCycleSetup = true }
                }
            } else {
                WSettingsNote(text: "Cycle tracking is for women. Set Sex to Female to turn it on.")
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Privacy").font(.w(19, .semibold)).foregroundStyle(.wText)
                WSettingsNote(text: "Your cycle data stays on this iPhone. Turning this off hides it; Data export and Backup include it.")
            }
            .padding(.top, 10)
        }
        .fullScreenCover(isPresented: $showCycleSetup) { HormonalSetupView() }
    }

    /// Goals, several at once (WHOOP's chips in the setup).
    private var goalsMenu: some View {
        let picked = CycleGoals.decode(cycleGoals)
        return Menu {
            ForEach(CycleSetup.Goal.allCases) { g in
                Button {
                    var set = picked
                    if set.contains(g) { set.remove(g) } else { set.insert(g) }
                    cycleGoals = CycleGoals.encode(set)
                } label: {
                    if picked.contains(g) { Label(tr(g.title), systemImage: "checkmark") } else { Text(tr(g.title)) }
                }
            }
        } label: {
            WValueBox(title: "Goal") {
                HStack(spacing: 6) {
                    Text(picked.isEmpty ? tr("None") : CycleSetup.Goal.allCases.filter(picked.contains).map { tr($0.title) }.joined(separator: tr(", ")))
                        .font(.w(15, .medium)).foregroundStyle(.wText).lineLimit(2).multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.up.chevron.down").font(.w(12, .semibold)).foregroundStyle(.wText2)
                }
            }
        }
        .buttonStyle(.plain)
        .menuActionDismissBehavior(.disabled)
    }
}
