import SwiftData
import SwiftUI
import UserNotifications
import WateenCore

@main
struct WateenApp: App {
    @UIApplicationDelegateAdaptor(IconMenuDelegate.self) private var iconMenu
    /// Read so a change in setup or Settings re-renders the whole app at once.
    @AppStorage(AppLanguage.key) private var languageRaw = ""
    @AppStorage(AppDigits.key) private var digitsRaw = ""

    init() {
        #if DEBUG && arch(arm64)
        MainThreadSampler.startIfAsked()
        #endif
        LocalizedLookupCache.install()
        Logo.appIsArabic = { AppLanguage.isArabic }
        // A read or save of your data that goes wrong leaves a line in the connection log.
        SafeFile.onProblem = { ConnectionLog.add("Saved data: " + $0) }
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        // Create the Bluetooth central at launch, not when the first screen
        // appears: when iOS relaunches Wateen in the background overnight for
        // the band, the restored connection is lost unless it exists by then.
        BandHub.ble.resume()
        BandAlertCenter.shared.start()
        OffWristReminder.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if let screen = UITestHook.screen { UITestScreen(name: screen) } else { RootView() }
                #else
                RootView()
                #endif
            }
                // WHOOP's text face for any text that doesn't set its own (Typography.swift).
                .font(.w(.body))
                .tint(.wBrand)
                // Live switch: SwiftUI text, layout direction and formats follow the
                // in-app choice right away; iOS-level strings follow on next launch.
                .environment(\.locale, AppLanguage.formattingLocale(raw: languageRaw, digits: digitsRaw))
                // Date pickers follow the environment calendar, not the locale's:
                // on a Saudi-region iPhone that is Hijri, so pin Gregorian.
                .environment(\.calendar, AppLanguage.formattingCalendar(raw: languageRaw, digits: digitsRaw))
                .environment(\.layoutDirection, AppLanguage.resolved(raw: languageRaw) == .arabic ? .rightToLeft : .leftToRight)
                .id(languageRaw + digitsRaw)
                .onAppear { KeyboardDismissTap.shared.install(); IconMenu.refresh() }
                .onOpenURL { AppRouter.shared.open($0) }
        }
        .modelContainer(for: [IntakeEntry.self, SavedFood.self])
    }
}

/// Whoop-style dock: four tabs in a floating pill, Today,
/// Nutrition, Health and Lab, plus a separate round Coach button that opens the
/// Coach as a sheet. Each tab keeps its own navigation stack alive.
struct RootView: View {
    @SceneStorage("tab") private var tab = Tab.today
    @AppStorage(SettingsKey.onboarded) private var onboarded = false
    @AppStorage(SettingsKey.appearance) private var appearance: Appearance = .automatic
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.pendingBreathCheck) private var pendingBreathCheck = false
    @Environment(\.modelContext) private var modelContext
    @State private var coachOpen = false
    /// Today's pages, so a notification tap can open one (AppRouter).
    @State private var todayPath = NavigationPath()
    @ObservedObject private var router = AppRouter.shared
    @ObservedObject private var dock = DockState.shared
    /// The last notification tap acted on, so each opens its page once.
    @State private var handledRoute: UUID?

    enum Tab: String, CaseIterable { case today, nutrition, health, lab, coach }

    var body: some View {
        ZStack {
            NavigationStack(path: $todayPath) { TodayView().modifier(TabRootPresence(tab: .today)) }
                .modifier(TabRootStyle(tab: .today, visible: tab == .today))
            tabRoot(.nutrition) { NutritionView() }
            tabRoot(.health) { HealthView() }
            tabRoot(.lab) { LabView() }
        }
        // Drawn over the tabs, not as a safe-area inset: an inset set here never reached the
        // pages inside each tab's NavigationStack, so Today's last card stayed under the dock. Each tab's main page keeps the dock's height clear itself (TabRootPresence).
        .overlay(alignment: .bottom) {
            // WHOOP: the tab pill shows only on the main pages.
            // A deeper page keeps the round Coach button, or its own long Coach bar instead.
            let shown = tab == .coach ? Tab.today : tab
            // Today's own path also counts: a page opened from a notification at launch is
            // pushed before Today's main page ever appears, so it never "disappears".
            let deep = dock.deep.contains(shown) || (shown == .today && !todayPath.isEmpty)
            if !(deep && (dock.bars[shown] ?? 0) > 0) {
                Dock(tab: Binding(get: { shown }, set: { tab = $0 }), showsTabs: !deep) { coachOpen = true }
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: dock.deep)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: todayPath.isEmpty)
        .environment(\.openCoach, OpenCoachAction { coachOpen = true })
        // WHOOP: the AI key opens a panel part way up; the full Coach is one tap inside it.
        .sheet(isPresented: $coachOpen) { CoachSheet(page: tab == .nutrition ? .nutrition : tab == .health ? .health : .today) }
        .onAppear {
            if tab == .coach { tab = .today }
            // A tap that launched the app arrives before this view exists.
            openRequestedPage()
            openFromOutside()
        }
        .onChange(of: router.request?.id) { openRequestedPage() }
        .onChange(of: router.nutrition) { openFromOutside() }
        // As it is asked, before Home takes the request.
        .onReceive(router.$startActivity) { if $0 { coachOpen = false; tab = .today; todayPath = NavigationPath() } }
        .preferredColorScheme(appearance.colorScheme)
        .task {
            // Reconnect to a paired band and work out the latest scores.
            BandHub.ble.resume()
            BandInsights.shared.refresh()
            SigningExpiry.reschedule()
            SleepPlanner.syncReminder()
            BandStore.shared.catchUp()
            #if DEBUG
            // Responsiveness test: -wateen.ui.route <page> acts like a notification tap;
            // -wateen.ui.flood 1 sends "new band data" 50 times a second for a minute,
            // like the Whoop app's history frames in benchmark mode.
            if let r = UITestHook.arg("route") {
                AppRouter.shared.open(NotificationRouter.route(for: r) ?? .recovery)
                openRequestedPage()
            }
            if UITestHook.arg("flood") == "1" {
                Task { @MainActor in
                    for _ in 0..<3000 {
                        BandHub.ble.onNewData?()
                        try? await Task.sleep(nanoseconds: 20_000_000)
                    }
                }
            }
            #endif
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                BandInsights.shared.refresh()
                BandHub.ble.checkConnection()
                WakeLoop.shared.tick()
                Task { await PhoneAlarm.refresh() }
                ClaudeConnector.syncIfDue(context: modelContext)
            }
            // Deletes and goal changes reach the widget when you leave the app.
            if scenePhase != .active { WidgetSync.update(modelContext) }
            // What you just logged reaches your Claude connector too.
            if scenePhase == .background { ClaudeConnector.syncIfDue(context: modelContext, minutes: 5) }
        }
        .fullScreenCover(isPresented: $pendingBreathCheck) {
            BreathingCheckView { pendingBreathCheck = false }
                .preferredColorScheme(appearance.colorScheme)
        }
        .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { if !$0 { onboarded = true } })) {
            OnboardingView()
                .preferredColorScheme(appearance.colorScheme)
        }
        .modifier(LaunchCovered(wanted: onboarded && router.request == nil && LaunchState.shared.covered))
    }

    /// The food widget shows Nutrition.
    private func openFromOutside() {
        if router.nutrition { router.nutrition = false; coachOpen = false; tab = .nutrition }
    }

    /// A notification was tapped: show Today with that page on top.
    private func openRequestedPage() {
        guard let r = router.request, r.id != handledRoute else { return }
        handledRoute = r.id
        coachOpen = false
        tab = .today
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { todayPath = NavigationPath([r.route]) }
    }

    /// Every tab stays alive (keeps its scroll and pushed pages); only the chosen one shows.
    private func tabRoot<V: View>(_ t: Tab, @ViewBuilder _ content: () -> V) -> some View {
        NavigationStack { content().modifier(TabRootPresence(tab: t)) }
            .modifier(TabRootStyle(tab: t, visible: tab == t))
    }
}

/// Only the chosen tab shows and takes touches; the others stay alive behind it.
private struct TabRootStyle: ViewModifier {
    let tab: RootView.Tab
    let visible: Bool
    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
            .environment(\.tabVisible, visible)
            .environment(\.dockTab, tab)
    }
}

/// A tab's main page: when a page is pushed over it, the main page disappears and the
/// tab counts as "deep" (the dock hides its tab pill). Switching tabs never fires this:
/// hidden tabs stay on screen at zero opacity.
private struct TabRootPresence: ViewModifier {
    let tab: RootView.Tab
    @ObservedObject private var dock = DockState.shared
    func body(content: Content) -> some View {
        content
            // Room for the dock, so the page's last card scrolls clear of it.
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: dock.height) }
            .onAppear { DockState.shared.deep.remove(tab) }
            .onDisappear { DockState.shared.deep.insert(tab) }
    }
}

/// What the dock needs to know about each tab's pages.
@MainActor final class DockState: ObservableObject {
    static let shared = DockState()
    /// Tabs with a page pushed over their main page.
    @Published var deep: Set<RootView.Tab> = []
    /// Long Coach bars on screen per tab (pages that bring their own).
    @Published var bars: [RootView.Tab: Int] = [:]
    /// The dock's height, measured (it grows with larger text).
    @Published var height: CGFloat = 66

    func bar(_ tab: RootView.Tab?, _ delta: Int) {
        guard let tab else { return }
        bars[tab] = max(0, (bars[tab] ?? 0) + delta)
    }
}

private struct DockTabKey: EnvironmentKey { static let defaultValue: RootView.Tab? = nil }
extension EnvironmentValues {
    /// The dock tab a page belongs to (nil in sheets and covers).
    var dockTab: RootView.Tab? {
        get { self[DockTabKey.self] }
        set { self[DockTabKey.self] = newValue }
    }
}

/// The floating tab pill and the round Coach button.
struct Dock: View {
    @Binding var tab: RootView.Tab
    /// False on a deeper page: only the Coach button stays (WHOOP).
    var showsTabs = true
    var openCoach: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let items: [(RootView.Tab, String, String)] = [
        (.today, "Today", "house"),
        (.nutrition, "Nutrition", "fork.knife"),
        (.health, "Health", "heart.text.square"),
        (.lab, "Lab", "chart.bar.xaxis"),
    ]

    var body: some View {
        HStack(spacing: 10) {
            if showsTabs { tabPill } else { Spacer(minLength: 0) }
            coachButton
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 2)
        .background {
            GeometryReader { g in
                Color.clear
                    .onAppear { note(g.size.height) }
                    .onChange(of: g.size.height) { _, h in note(h) }
            }
        }
    }

    private func note(_ h: CGFloat) {
        // Only the full dock sets the room pages keep; the Coach key alone is the same height or less.
        guard showsTabs, h > 0, abs(DockState.shared.height - h) > 0.5 else { return }
        DockState.shared.height = h
    }

    private var tabPill: some View {
            HStack(spacing: 0) {
                ForEach(items, id: \.0) { item in
                    let on = tab == item.0
                    Button {
                        if reduceMotion { tab = item.0 } else { withAnimation(.snappy(duration: 0.25)) { tab = item.0 } }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: item.2).font(.w(19, on ? .semibold : .regular))
                            Text(tr(item.1)).font(.w(10, .medium)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .foregroundStyle(on ? Palette.textPrimary : Palette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr(item.1))
                    .accessibilityIdentifier("dock." + item.1)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(5)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Palette.separator, lineWidth: 1))
            .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    private var coachButton: some View {
            Button(action: openCoach) {
                // WHOOP's Coach key: a rounded square, the ring logo in the AI gradient, a light running round it.
                CoachKey()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Coach"))
    }
}

/// In-app language. The language is applied by iOS at the next launch
/// (AppleLanguages), which also turns on right-to-left layout. Digits follow
/// AppDigits: Western (0-9) by default, Arabic-Indic (٠-٩) by choice in Arabic.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, english, arabic
    var id: Self { self }
    var title: String {
        switch self {
        case .system: "System"
        case .english: "English"
        case .arabic: "Arabic"
        }
    }

    static let key = "app.language"

    static var current: AppLanguage {
        get { AppLanguage(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: key)
            switch newValue {
            case .system: UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            case .english: UserDefaults.standard.set(["en"], forKey: "AppleLanguages")
            case .arabic: UserDefaults.standard.set(["ar"], forKey: "AppleLanguages")
            }
        }
    }

    /// The two real choices. "System" (never picked yet) follows the iPhone.
    static let choices: [AppLanguage] = [.english, .arabic]
    /// Each language named in itself, so it's findable whatever is showing.
    var nativeName: String { self == .arabic ? "العربية" : "English" }

    static func resolved(raw: String) -> AppLanguage {
        switch AppLanguage(rawValue: raw) ?? .system {
        case .english: .english
        case .arabic: .arabic
        case .system: Locale.preferredLanguages.first?.hasPrefix("ar") == true ? .arabic : .english
        }
    }

    static var isArabic: Bool { resolved(raw: UserDefaults.standard.string(forKey: key) ?? "") == .arabic }

    /// Text, number and date formatting: Saudi Arabic with the chosen digits and
    /// the Gregorian calendar (ar_SA defaults to Hijri and Arabic-Indic digits);
    /// English with Saudi region (metric).
    static func formattingLocale(raw: String, digits: String = UserDefaults.standard.string(forKey: AppDigits.key) ?? "") -> Locale {
        guard resolved(raw: raw) == .arabic else { return Locale(identifier: "en_SA") }
        let numbers = AppDigits(rawValue: digits) == .arabic ? "arab" : "latn"
        return Locale(identifier: "ar_SA@calendar=gregorian;numbers=\(numbers)")
    }

    /// Gregorian, in the app language, first day Sunday (Saudi week).
    static func formattingCalendar(raw: String, digits: String = UserDefaults.standard.string(forKey: AppDigits.key) ?? "") -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = formattingLocale(raw: raw, digits: digits)
        c.timeZone = .current
        c.firstWeekday = 1
        return c
    }
}

/// Which digits numbers use: Western (123, the default) or Arabic-Indic (١٢٣).
/// Arabic-Indic only applies while the app is in Arabic; English always uses
/// Western digits. Chosen in setup and Settings.
enum AppDigits: String, CaseIterable, Identifiable {
    case western, arabic
    var id: Self { self }
    static let key = "app.digits"

    static var current: AppDigits {
        get { AppDigits(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .western }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    /// True when numbers should show as ١٢٣.
    static var useArabic: Bool { AppLanguage.isArabic && current == .arabic }

    /// The choice shown in its own digits, so it's clear at a glance.
    var sample: String { self == .arabic ? "١٢٣" : "123" }
    var title: String { self == .arabic ? "Arabic" : "Western" }
}

/// Looks up text in the language chosen in Wateen (not the iPhone's), for
/// strings built in code. Keys are the English format strings in
/// Localizable.xcstrings; %@ for text, %lld for whole numbers.
func tr(_ key: String, _ args: CVarArg...) -> String {
    var format = L10n.bundle.localizedString(forKey: key, value: key, table: nil)
    // Extra.xcstrings: strings added by side branches, kept apart so they don't clash with Localizable's edits.
    if format == key { format = L10n.bundle.localizedString(forKey: key, value: key, table: "Extra") }
    // POSIX formats numbers Western (15.2) first; ArabicCount works on those,
    // then displayDigits turns them into ١٥٫٢ if Arabic digits are chosen.
    let text = (args.isEmpty ? format : String(format: format, locale: Locale(identifier: "en_US_POSIX"), arguments: args)).latinDigits
    return (AppLanguage.isArabic && !args.isEmpty ? ArabicCount.fix(text) : text).displayDigits
}

/// Arabic counted nouns: 1 يوم, يومين, 3–10 أيام, 11–99 يومًا, 100 يوم. The catalog has one
/// form per key (tr() can't do Arabic plural rules), so fix them after formatting.
enum ArabicCount {
    /// singular, dual, plural (3–10), counted (11–99)
    static let nouns: [(String, String, String, String)] = [
        ("يوم", "يومين", "أيام", "يومًا"), ("ليلة", "ليلتين", "ليالٍ", "ليلة"), ("ساعة", "ساعتين", "ساعات", "ساعة"),
        ("دقيقة", "دقيقتين", "دقائق", "دقيقة"), ("أسبوع", "أسبوعين", "أسابيع", "أسبوعًا"), ("شهر", "شهرين", "أشهر", "شهرًا"),
        ("تمرين", "تمرينين", "تمارين", "تمرينًا"), ("مرة", "مرتين", "مرات", "مرة"),
        ("رسالة", "رسالتين", "رسائل", "رسالة"), ("نتيجة", "نتيجتين", "نتائج", "نتيجة"), ("نسخة", "نسختين", "نسخ", "نسخة"), ("نموذج", "نموذجين", "نماذج", "نموذجًا"),
        ("عادة", "عادتين", "عادات", "عادة"), ("مجموعة", "مجموعتين", "مجموعات", "مجموعة"), ("نقطة", "نقطتين", "نقاط", "نقطة"), ("خطوة", "خطوتين", "خطوات", "خطوة"),
        ("ثانية", "ثانيتين", "ثوانٍ", "ثانية"), ("مؤشر", "مؤشرين", "مؤشرات", "مؤشرًا"), ("صفحة", "صفحتين", "صفحات", "صفحة"), ("سنة", "سنتين", "سنوات", "سنة"),
    ]

    /// Every form of every noun in one pattern, longest first, built once: tr() runs this for most
    /// labels, and it took most of the time of Today's stutters in Arabic. A pattern
    /// per noun was 20 passes over each text.
    private static let forms: [String: (one: String, two: String, few: String, many: String)] = {
        var out: [String: (one: String, two: String, few: String, many: String)] = [:]
        for n in nouns { for f in [n.0, n.2, n.3] where out[f] == nil { out[f] = (n.0, n.1, n.2, n.3) } }
        return out
    }()
    private static let regex = try? NSRegularExpression(
        pattern: "(?<![0-9.,])([0-9]+) (" + forms.keys.sorted { ($0.count, $0) > ($1.count, $1) }.joined(separator: "|") + ")(?![\\p{L}\\p{M}])")

    /// A digit, a space, then an Arabic letter: one quick pass over the text.
    private static func numberThenWord(_ text: String) -> Bool {
        var step = 0
        for s in text.unicodeScalars {
            let v = s.value
            if v >= 48 && v <= 57 { step = 1 }
            else if step == 1 && v == 32 { step = 2 }
            else if step == 2 && v >= 0x620 && v <= 0x64A { return true }
            else { step = 0 }
        }
        return false
    }

    static func fix(_ text: String) -> String {
        // Only text with a digit followed by a counted noun needs any work.
        guard numberThenWord(text), let regex else { return text }
        let ns = text as NSString
        let found = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !found.isEmpty else { return text }
        var result = ""
        var last = 0
        for m in found {
            result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            last = m.range.location + m.range.length
            guard let (one, two, few, many) = forms[ns.substring(with: m.range(at: 2))] else { result += ns.substring(with: m.range); continue }
            let n = Int(ns.substring(with: m.range(at: 1))) ?? 0
            switch n % 100 {
            case 2 where n == 2:
                // The subject of a sentence, or on its own: يومان. Elsewhere: يومين.
                let before = result.trimmingCharacters(in: .whitespaces)
                result += before.isEmpty || before.hasSuffix("بقي") || before.hasSuffix("بقيت") ? String(two.dropLast(2)) + "ان" : two
            case 3...10: result += "\(n) \(few)"
            case 11...99: result += "\(n) \(many)"
            default: result += "\(n) \(one)"
            }
        }
        return result + ns.substring(from: last)
    }
}

enum L10n {
    /// The language folder of the app's text, found once per language (tr() runs for most labels).
    static var bundle: Bundle { AppLanguage.isArabic ? arabic : english }
    private static let arabic = folder("ar")
    private static let english = folder("en")
    private static func folder(_ code: String) -> Bundle {
        Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }
    static var locale: Locale {
        AppLanguage.formattingLocale(raw: UserDefaults.standard.string(forKey: AppLanguage.key) ?? "")
    }
}
