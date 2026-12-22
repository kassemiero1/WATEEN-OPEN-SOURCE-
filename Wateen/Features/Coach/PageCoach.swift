import SwiftData
import SwiftUI
import WateenCore

/// The main pages that carry a Coach bar and a first-visit tip.
enum CoachPage: String, CaseIterable, Identifiable {
    case today, recovery, sleep, strain, stress, vitals, trends, health, nutrition
    var id: Self { self }

    /// The pages whose Coach bar stays long, with a line about the page.
    var longBar: Bool { [.recovery, .sleep, .strain, .stress].contains(self) }

    var title: String {
        switch self {
        case .today: "Today"
        case .recovery: "Recovery"
        case .sleep: "Sleep"
        case .strain: "Strain"
        case .stress: "Stress"
        case .vitals: "Vitals"
        case .trends: "Trends"
        case .health: "Health"
        case .nutrition: "Nutrition"
        }
    }

    /// First-visit tip, in Wateen's own words.
    var tip: String {
        switch self {
        case .today: "Your day at a glance: how ready you are, how you slept and how hard you've pushed. Tap any card to see more."
        case .recovery: "How ready your body is today, from your HRV, resting heart rate and sleep, compared only with your own usual."
        case .sleep: "How long and how well you slept, and how much sleep you need tonight. Wear the band to bed to fill this page."
        case .strain: "How much load your heart has carried today, on a 0 to 21 scale. Your target comes from this morning's recovery."
        case .stress: "How hard your body is working while you're still, from heart rate and HRV. 0 is calm, 3 is high."
        case .vitals: "Your overnight vitals next to your own normal range, so a change stands out early."
        case .trends: "How your numbers move over weeks and months. Look for direction, not single days."
        case .health: "Everything the band measures, in one place. Each row opens its own page."
        case .nutrition: "Meals, water and caffeine you log, against the goals you set."
        }
    }

    /// What Coach should focus on when opened from this page.
    var focus: String {
        switch self {
        case .today: "their whole day so far (recovery, sleep, strain, food)"
        case .recovery: "today's recovery score and what moved it"
        case .sleep: "last night's sleep and tonight's sleep need"
        case .strain: "today's strain so far against today's target"
        case .stress: "today's stress readings: where it is now, its peak and when, how long they spent in high, medium and low stress, and what to do about it"
        case .vitals: "their overnight vitals against their usual range"
        case .trends: "how their numbers have moved over recent weeks"
        case .health: "the overall picture from the band"
        case .nutrition: "what they ate and drank today against their goals"
        }
    }

    /// Other pages' topics, which this page's opening should leave alone; nil for overview pages.
    var offTopic: String? {
        guard ![.today, .health, .trends].contains(self) else { return nil }
        let all: [CoachPage: String] = [.recovery: "recovery", .sleep: "sleep", .strain: "strain", .stress: "stress",
                                        .vitals: "vitals", .nutrition: "food and drink"]
        return all.filter { $0.key != self }.map(\.value).sorted().joined(separator: ", ")
    }

    /// Questions offered when the Coach panel opens from this page.
    var suggestions: [String] {
        switch self {
        case .today: ["How should I plan my day?", "Why is my recovery where it is?"]
        case .recovery: ["What moved my recovery today?", "How can I recover better tonight?"]
        case .sleep: ["How can I sleep better tonight?", "When should I go to bed?"]
        case .strain: ["How hard should I train today?", "What counts toward my strain?"]
        case .stress: ["How can I bring my stress down?", "What raised my stress today?"]
        default: ["What stands out in my numbers?"]
        }
    }

    /// Explainer for a toolbar (i) button, on pages that don't have one inline.
    var toolbarInfo: MetricID? {
        switch self {
        case .health: .limits
        case .nutrition: .nutrition
        default: nil
        }
    }

    /// Whether the page has an (i) button at all.
    var hasInfo: Bool { self != .today }

    var tipKey: String { "coachmark.seen." + rawValue }

    static func resetTips() {
        for p in allCases { UserDefaults.standard.removeObject(forKey: p.tipKey) }
    }

    /// One line built on the phone, no AI needed.
    @MainActor var teaser: String {
        let i = BandInsights.shared
        let first = (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "")
            .split(separator: " ").first.map(String.init) ?? ""
        let hello = first.isEmpty ? "" : first + (AppLanguage.isArabic ? "، " : ", ")
        let line: String? = {
            switch self {
            case .recovery:
                return i.recovery.map { tr("Recovery is %@ today. Ask what moved it.", "\($0.score)%") }
            case .strain:
                guard let s = i.strain else { return nil }
                if let r = i.recovery {
                    let t = StrainPlanner.target(recovery: r.score)
                    return tr("Strain is %@ so far, aiming for about %@. Ask how to get there.",
                              Fmt.decimal(s.strain), Fmt.decimal((t.lowerBound + t.upperBound) / 2))
                }
                return tr("Strain is %@ so far. Ask what it means for today.", Fmt.decimal(s.strain))
            case .sleep:
                return i.night.map { tr("You slept %@. Ask how to sleep better tonight.", ($0.asleepMinutes / 60).hoursMinutes) }
            case .stress:
                return i.stress?.latest?.value.map { tr("Stress is %@ of 3 right now. Ask how to bring it down.", Fmt.decimal($0)) }
            case .today:
                if let r = i.recovery { return tr("Recovery %@ today. Ask how to plan your day.", "\(r.score)%") }
                return nil
            default:
                return nil
            }
        }()
        let fallback = self == .today ? tr("Ask Coach how to plan your day") : tr("Ask Coach about your %@", tr(title).lowercased())
        var text = line ?? fallback
        // "Sara, strain is…": lower-case the first letter after the name in English.
        if !hello.isEmpty && !AppLanguage.isArabic, let f = text.first {
            text = f.lowercased() + text.dropFirst()
        }
        return hello + text
    }
}

extension View {
    /// Adds the Coach bar at the bottom and the first-visit tip.
    /// `bar: false` keeps the first-visit tip, sheet and toolbar but leaves out the floating Coach bar
    /// (Today has its own Coach bar in the page).
    /// `past`: an earlier day on show (the bar and Coach talk about that day). `text`: the page's own line.
    func pageCoach(_ page: CoachPage, bar: Bool = true, past: PastDay? = nil, text: String? = nil) -> some View {
        modifier(PageCoachModifier(page: page, bar: bar, past: past, text: text))
    }
}

private struct PageCoachModifier: ViewModifier {
    let page: CoachPage
    var bar = true
    var past: PastDay? = nil
    var text: String? = nil
    @State private var open = false
    @State private var showTip = false
    @ObservedObject private var insights = BandInsights.shared
    @Environment(\.dockTab) private var dockTab

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom) {
                if bar {
                    // Recordings: the detail pages (Sleep, Recovery, Strain, Stress) keep the long bar with
                    // a line about the page; Home and Trends show only the round button.
                    CoachBar(page: page, past: past, text: text) { open = true }
                        .padding(.horizontal, Spacing.gutter)
                        .padding(.bottom, Spacing.xs)
                        // The page brings its own Coach button: the dock steps aside on deeper pages.
                        .onAppear { DockState.shared.bar(dockTab, 1) }
                        .onDisappear { DockState.shared.bar(dockTab, -1) }
                }
            }
            .overlay {
                if showTip {
                    CoachMark(page: page) {
                        UserDefaults.standard.set(true, forKey: page.tipKey)
                        withAnimation(.easeOut(duration: 0.2)) { showTip = false }
                    }
                    .transition(.opacity)
                }
            }
            .sheet(isPresented: $open) { CoachSheet(page: page, past: past) }
            .toolbar {
                if let id = page.toolbarInfo {
                    ToolbarItem(placement: .topBarTrailing) { InfoButton(id: id) }
                }
            }
            .task {
                guard !UserDefaults.standard.bool(forKey: page.tipKey) else { return }
                #if DEBUG
                // UI tests and screenshots: no tips unless asked for (-wateen.ui.tips 1).
                if UITestHook.screen != nil && UITestHook.arg("tips") != "1" { return }
                #endif
                try? await Task.sleep(nanoseconds: 450_000_000)
                withAnimation(.easeOut(duration: 0.25)) { showTip = true }
            }
    }
}

/// WHOOP's Coach bar. On Sleep, Recovery, Strain and Stress it reads
/// the page by itself: it grows from the corner to a short bar with a light running round
/// its edge while the AI works, then opens to the full width showing the first words of
/// the answer, and stops glowing. Tapping opens the panel with the whole answer ready.
/// Without an AI (or on an earlier day) it shows a line made on the phone.
struct CoachBar: View {
    let page: CoachPage
    var past: PastDay? = nil
    /// The page's own line (an activity), instead of an analysis.
    var text: String? = nil
    let action: () -> Void
    @AppStorage(SettingsKey.aiConnected) private var connected = false
    @ObservedObject private var openings = CoachOpenings.shared
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    @State private var appeared = false

    private var key: String { CoachOpenings.key(.page, page: page, past: past) }
    /// Writes its own analysis: today's long-bar pages, with an AI connected.
    private var analyses: Bool { connected && page.longBar && past == nil && text == nil }
    private var plainLine: String {
        text ?? past.map { tr("Ask Coach about %@", $0.label.wFormatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) } ?? page.teaser
    }

    private enum Stage: Equatable { case key, working, line(String) }
    private var stage: Stage {
        guard page.longBar else { return .key }
        guard analyses else { return .line(plainLine) }
        if let a = openings.answer(key) {
            let p = CoachOpenings.preview(a)
            return .line(p.isEmpty ? plainLine : p)
        }
        if let j = openings.jobs[key], j.done { return .line(plainLine) }
        return appeared ? .working : .key
    }

    var body: some View {
        let stage = stage
        Button(action: action) {
            if stage == .key {
                // WHOOP's round button in the corner, with Wateen's ring.
                CoachKey()
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity))
            } else {
                HStack(spacing: Spacing.s) {
                    WateenMarkView(size: 24, gradient: stage == .working)
                        .foregroundStyle(Palette.textPrimary)
                    Group {
                        if case .line(let t) = stage {
                            Text(verbatim: t.displayDigits)
                                .font(.w(16, .medium))
                                .foregroundStyle(.wText)
                                .lineLimit(2)
                                .truncationMode(.tail)
                                .multilineTextAlignment(.leading)
                                .transition(.opacity)
                        } else {
                            ShimmerText(text: tr("Looking at your numbers…"))
                                .transition(.opacity)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if stage != .working {
                        Image(systemName: "chevron.up")
                            .font(.w(15, .semibold))
                            .foregroundStyle(.wText2)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, 10)
                .frame(minHeight: 56)
                .modifier(GlassCapsule())
                .aiGlow(Capsule(), active: stage == .working)
                .contentShape(Capsule())
                .frame(maxWidth: stage == .working ? CGFloat(250) : CGFloat.infinity)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .transition(.scale(scale: 0.4, anchor: .bottomTrailing).combined(with: .opacity))
            }
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.55, dampingFraction: 0.86), value: stage)
        .accessibilityLabel(tr("Ask Coach"))
        .accessibilityValue({ if case .line(let t) = stage { return t }; return tr("Looking at your numbers…") }())
        .task(id: key) {
            guard analyses, openings.answer(key) == nil else { return }
            // A beat after the page appears, the key opens into the working bar.
            try? await Task.sleep(nanoseconds: 350_000_000)
            appeared = true
            openings.start(key: key, ask: CoachOpenings.ask(.page, page: page, past: past),
                           system: CoachOpenings.system(entries: entries, past: past))
        }
    }
}

/// Reports whether the page's scroll view has moved down from the top (iOS 18 and later;
/// on iOS 17 the bar simply stays full).
/// Dimmed first-visit card explaining the page.
struct CoachMark: View {
    let page: CoachPage
    let done: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture(perform: done)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "info.circle.fill").foregroundStyle(Palette.ai)
                    Text(tr(page.title)).font(.w(.headline)).foregroundStyle(.wText)
                }
                Text(tr(page.tip))
                    .font(.w(.subheadline)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true)
                if page.hasInfo {
                    Text("Tap the (i) button on this page any time to read more, with sources.")
                        .font(.w(.caption)).foregroundStyle(.wText3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(action: done) {
                    Text("Got it").frame(maxWidth: .infinity)
                }
                .buttonStyle(.wPrimary)
                .padding(.top, Spacing.xxs)
            }
            .padding(Spacing.l)
            .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .padding(.horizontal, Spacing.gutter)
            .padding(.top, 120)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}

/// What the Coach panel opens with.
enum CoachOpening: Equatable {
    /// A short opening about the page it was opened from.
    case page
    /// WHOOP's Daily Outlook, written in the panel.
    case outlook
    /// "Day In Review" for an earlier day (needs `past`).
    case review
}

/// Coach in a sheet, opened from any page: a personal opening about that
/// page (or the Daily Outlook), a follow-up question and quick replies. Laid out like
/// WHOOP's panel: a dark sheet with a violet glow, the mark top left, Memory top right,
/// answers streaming in under a thinking line.
struct CoachSheet: View {
    let page: CoachPage
    /// An earlier day the page shows: Coach talks about that day, not today.
    var past: PastDay? = nil
    var opening: CoachOpening = .page
    @AppStorage(SettingsKey.aiConnected) private var connected = false
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    @State private var messages: [AIMessage] = []
    @State private var replies: [String] = []
    @State private var commits: [String] = []
    @State private var committed: Set<String> = []
    @State private var draft = ""
    @State private var thinking = false
    /// The answer arriving now, and whether the model has finished it.
    @State private var liveID: UUID?
    @State private var liveDone = true
    @State private var error: String?
    @State private var request: Task<Void, Never>?
    @State private var showMemory = false
    @State private var showFull = false
    @StateObject private var dictation = Dictation()
    @ObservedObject private var openings = CoachOpenings.shared
    /// The opening is being written by `CoachOpenings` and shown as it arrives.
    @State private var waitingOpening = false
    @FocusState private var focused: Bool

    /// Seconds to wait for the first words before giving up.
    private static let timeout = CoachOpenings.timeout

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if connected {
                            if messages.isEmpty && opening == .page && !thinking { greeting }
                            ForEach(messages) { m in
                                CoachBubble(message: m, live: m.id == liveID, done: m.id != liveID || liveDone).id(m.id)
                            }
                            if thinking && liveID == nil {
                                ThinkingStatus(lines: opening == .page ? ThinkingStatus.standard : Self.outlookLines).id("thinking")
                            }
                            if let error {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text(error).font(.w(.footnote)).foregroundStyle(Palette.alert)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if opening != .page && messages.isEmpty {
                                        Button(tr("Try again")) { restart() }.buttonStyle(.wPrimary)
                                    }
                                }
                            }
                            if !thinking && liveDone {
                                if opening == .outlook && !commits.isEmpty {
                                    Text("Commit to today").homeCaps(12).padding(.top, 4)
                                    ForEach(commits, id: \.self) { commitCard($0) }
                                }
                                if !replies.isEmpty {
                                    FlowRow(items: replies) { text in
                                        Button { send(text) } label: {
                                            Text(verbatim: text.displayDigits).font(.w(.footnote, .semibold)).foregroundStyle(.wText)
                                                .padding(.horizontal, 12).padding(.vertical, 8)
                                                .background(CategoryGradient.ai[1].opacity(0.16), in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                if opening != .page && !messages.isEmpty {
                                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                                        ClaimChip(kind: .estimate)
                                        Text("Written by your AI from your own numbers. It isn't medical advice.")
                                            .font(.w(.caption)).foregroundStyle(.wText3)
                                    }
                                }
                            }
                        } else {
                            Text(verbatim: (opening == .page ? page.teaser : tr("Connect your AI and it will write your outlook each morning from your recovery, sleep and plans.")).displayDigits)
                                .font(.w(.subheadline)).foregroundStyle(.wText)
                                .fixedSize(horizontal: false, vertical: true)
                            if opening == .page {
                                Text("Connect your AI and Coach will talk you through this page using your own numbers.")
                                    .font(.w(.footnote)).foregroundStyle(.wText2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            NavigationLink { AISettingsView() } label: { Text("Connect AI").frame(maxWidth: .infinity) }
                                .buttonStyle(.wPrimary)
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(.horizontal, Spacing.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, Spacing.gutter)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.count) { withAnimation { proxy.scrollTo("bottom") } }
            }
            .safeAreaInset(edge: .bottom) {
                if connected { inputBar.padding(.horizontal, Spacing.gutter).padding(.bottom, Spacing.xs) }
            }
            .background { CoachPanelBackground() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    WateenMarkView(size: 26, gradient: true)
                        .foregroundStyle(Palette.textPrimary)
                        .accessibilityLabel(tr("Coach"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showMemory = true } label: {
                        HStack(spacing: 6) {
                            Text(tr("Memory")).font(.w(15, .semibold))
                            Image(systemName: "lightbulb.max").font(.w(17)).accessibilityHidden(true)
                        }
                        .foregroundStyle(.wText)
                    }
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showMemory) { CoachMemoryView() }
            .navigationDestination(isPresented: $showFull) { CoachView() }
            .onAppear {
                if opening == .outlook {
                    committed = Set(UserDefaults.standard.stringArray(forKey: commitKey) ?? [])
                    OutlookRow.markSeen()
                }
                start()
            }
            .onDisappear { request?.cancel() }
            .onChange(of: openings.jobs[openingKey]) { syncOpening() }
            .onChange(of: dictation.text) { _, t in if dictation.listening || !t.isEmpty { draft = t } }
        }
        // WHOOP: the outlook opens tall; a page's Coach part way up (about 60 %).
        .presentationDetents(opening == .page ? [.fraction(0.62), .large] : [.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    /// The lines shown while the outlook is being written.
    private static let outlookLines = [
        "Reviewing your latest numbers…",
        "Sifting for relevant signals…",
        "Bringing in what I remember about you…",
        "Checking your sleep and recovery…",
        "Writing your outlook…",
    ]

    /// WHOOP's panel opening: a greeting by name, and questions to tap.
    private var greeting: some View {
        let first = (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "").split(separator: " ").first.map(String.init)
        let h = Fmt.calendar.component(.hour, from: .now)
        let part = h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"
        return VStack(alignment: .leading, spacing: 14) {
            Text(first.map { tr(part + ", %@", $0) } ?? tr(part))
                .font(.w(26, .semibold)).foregroundStyle(.wText)
            Text(verbatim: page.teaser.displayDigits).font(.w(15)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(page.suggestions, id: \.self) { q in
                    Button { send(tr(q)) } label: {
                        Text(tr(q)).font(.w(14, .medium)).foregroundStyle(.wText)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .background(Color(light: 0xE9EBED, dark: 0x2A2E31), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 4)
    }

    private var inputBar: some View {
        HStack(spacing: Spacing.xs) {
            Menu {
                Button { showFull = true } label: { Label(tr("Open full Coach"), systemImage: "bubble.left.and.bubble.right") }
                Button { showMemory = true } label: { Label { Text(tr("What Coach remembers")) } icon: { Image(systemName: "brain").accessibilityHidden(true) } }
                Button { restart() } label: {
                    Label(tr("New conversation"), systemImage: "square.and.pencil")
                }
            } label: {
                Image(systemName: "plus").font(.w(.body, .bold)).foregroundStyle(.wText)
                    .frame(width: 44, height: 44).background(.wRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .accessibilityLabel(tr("More"))
            TextField("Ask Coach anything", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($focused)
                .padding(.horizontal, Spacing.m).padding(.vertical, 10)
                .frame(minHeight: 44)
                .modifier(GlassCapsule())
                // WHOOP's field: a thin violet-to-blue edge.
                .overlay(Capsule().strokeBorder(LinearGradient(colors: [CategoryGradient.ai[2].opacity(0.7), Palette.brand.opacity(0.35)],
                                                               startPoint: .leading, endPoint: .trailing), lineWidth: 1))
            if draft.isEmpty && !thinking {
                Button {
                    if dictation.listening { dictation.stop() } else { dictation.text = ""; dictation.start() }
                } label: {
                    Image(systemName: dictation.listening ? "waveform" : "mic.fill")
                        .font(.w(.body, .bold))
                        .foregroundStyle(dictation.listening ? Palette.onInk : Palette.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(dictation.listening ? Palette.ai : Palette.raised, in: Circle())
                }
                .accessibilityLabel(tr(dictation.listening ? "Stop listening" : "Talk"))
            } else {
                Button {
                    if thinking { request?.cancel(); if waitingOpening { openings.cancel(openingKey) } } else { send(draft) }
                } label: {
                    Image(systemName: thinking ? "stop.fill" : "arrow.up")
                        .font(.w(.body, .bold)).foregroundStyle(Palette.onInk)
                        .frame(width: 44, height: 44).background(Palette.ink, in: Circle())
                }
                .accessibilityLabel(tr(thinking ? "Stop" : "Send"))
            }
        }
    }

    private func commitCard(_ text: String) -> some View {
        let on = committed.contains(text)
        return HStack(spacing: 12) {
            Text(verbatim: text.displayDigits).font(.w(15)).foregroundStyle(.wText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                if on { committed.remove(text) } else { committed.insert(text) }
                UserDefaults.standard.set(Array(committed), forKey: commitKey)
            } label: {
                Text(on ? tr("Committed") : tr("Commit")).homeCaps(10.5, color: on ? Palette.onInk : Palette.textPrimary)
                    .padding(.horizontal, 12).frame(height: 32)
                    .background(on ? AnyShapeStyle(Palette.recoveryHigh) : AnyShapeStyle(Palette.textPrimary.opacity(0.1)), in: Capsule())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: on)
        }
        .padding(16)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Opening

    /// The day the outlook or review is about.
    private var outlookDay: Date { past?.label ?? BandInsights.shared.dayLabel }
    private var commitKey: String { "outlook.commits.\(Int(outlookDay.timeIntervalSince1970))" }
    private var openingKey: String { CoachOpenings.key(opening, page: page, past: past) }

    private func restart() {
        request?.cancel()
        openings.reset(openingKey)
        messages = []; replies = []; commits = []; liveID = nil; liveDone = true; error = nil
        waitingOpening = false; thinking = false
        start()
    }

    /// One opening per page (and one outlook) per day: if it is written it is shown at
    /// once; if it is being written (the page's bar started it) it is shown arriving.
    private func start() {
        guard connected, messages.isEmpty, !thinking else { return }
        if let done = openings.answer(openingKey) {
            apply(done, animated: false)
            return
        }
        openings.start(key: openingKey, ask: CoachOpenings.ask(opening, page: page, past: past),
                       system: CoachOpenings.system(entries: entries, past: past))
        waitingOpening = true
        thinking = true
        syncOpening()
    }

    /// Follows the opening as it arrives.
    private func syncOpening() {
        guard waitingOpening, let job = openings.jobs[openingKey] else { return }
        let shown = Self.visible(job.raw)
        if !shown.isEmpty {
            if let i = messages.firstIndex(where: { $0.id == job.id }) {
                messages[i].text = shown
            } else {
                var m = AIMessage(role: .assistant, text: shown)
                m.id = job.id
                messages.append(m)
                liveID = job.id
            }
            liveDone = job.done
        }
        guard job.done else { return }
        waitingOpening = false
        thinking = false
        liveDone = true
        if let e = job.error {
            error = e
            if !job.raw.isEmpty, let i = messages.firstIndex(where: { $0.id == job.id }) {
                messages[i].text = Self.split(CoachMemory.extract(job.raw)).body
            }
        } else {
            apply(job.raw, animated: true)
        }
    }

    /// Splits a finished answer into the text, tap-to-send replies and things to commit to.
    private func apply(_ reply: String, animated: Bool) {
        let parts = Self.split(reply)
        if animated, let id = liveID, let i = messages.firstIndex(where: { $0.id == id }) {
            if parts.body.isEmpty { messages.remove(at: i); liveID = nil } else { messages[i].text = parts.body }
        } else if !parts.body.isEmpty {
            messages.append(AIMessage(role: .assistant, text: parts.body))
        }
        replies = Array(parts.replies.prefix(3))
        commits = Array(parts.commits.prefix(3))
    }

    static func split(_ reply: String) -> (body: String, replies: [String], commits: [String]) {
        var text: [String] = []
        var chips: [String] = []
        var commits: [String] = []
        for line in reply.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            func tag(_ name: String) -> String? {
                guard t.lowercased().hasPrefix("[" + name + ":"), t.hasSuffix("]") else { return nil }
                return String(t.dropFirst(name.count + 2).dropLast()).trimmingCharacters(in: .whitespaces)
            }
            if let r = tag("reply") { chips.append(r) }
            else if let c = tag("commit") { commits.append(c) }
            else { text.append(line) }
        }
        return (text.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), chips, commits)
    }

    /// While text arrives: everything but the [tag: …] lines, including one still being written.
    static func visible(_ raw: String) -> String {
        raw.components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("[") }
            .joined(separator: "\n")
            .trimmingCharacters(in: .newlines)
    }

    private func send(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !thinking else { return }
        draft = ""
        focused = false
        messages.append(AIMessage(role: .user, text: text))
        run(history: messages)
    }

    private func run(history: [AIMessage]) {
        guard let client = AIStore.client else { error = aiErrorText(AIError.notConfigured); return }
        error = nil
        replies = []
        commits = []
        liveID = nil
        liveDone = true
        thinking = true
        let system = CoachOpenings.system(entries: entries, past: past)
        request = Task {
            let got = CoachOpenings.Received()
            let reader = Task { @MainActor () throws -> Void in
                for try await piece in client.stream(system: system, messages: history, maxTokens: 16000) {
                    got.raw += piece
                    let shown = Self.visible(got.raw.latinDigits)
                    guard !shown.isEmpty else { continue }
                    got.heard = true
                    if let id = liveID, let i = messages.firstIndex(where: { $0.id == id }) {
                        messages[i].text = shown
                    } else {
                        let m = AIMessage(role: .assistant, text: shown)
                        liveDone = false
                        liveID = m.id
                        messages.append(m)
                    }
                }
            }
            // No words at all within the time limit: stop waiting.
            let watchdog = Task {
                try? await Task.sleep(nanoseconds: Self.timeout * 1_000_000_000)
                if !Task.isCancelled && !got.heard { reader.cancel() }
            }
            defer { watchdog.cancel(); thinking = false; liveDone = true; request = nil }
            do {
                try await withTaskCancellationHandler { try await reader.value } onCancel: { reader.cancel() }
                apply(CoachMemory.extract(got.raw).latinDigits, animated: true)
            } catch {
                self.error = CoachOpenings.errorText(error, heard: got.heard)
                if !got.raw.isEmpty, let id = liveID, let i = messages.firstIndex(where: { $0.id == id }) {
                    messages[i].text = Self.split(CoachMemory.extract(got.raw).latinDigits).body
                }
            }
        }
    }
}

/// WHOOP's panel: near-black with a soft violet light from the top left (light mode: a pale wash).
struct CoachPanelBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(light: 0xF3F2F8, dark: 0x171A24), Color(light: 0xF7F8F9, dark: 0x080A0C)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(light: 0xDCD3F4, dark: 0x3B2F70).opacity(0.75), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 460)
        }
        .ignoresSafeArea()
    }
}
