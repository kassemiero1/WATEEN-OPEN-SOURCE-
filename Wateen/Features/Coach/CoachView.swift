import SwiftData
import SwiftUI
import WateenCore

/// Coach: chat with your own AI about your own data. Off until an AI is
/// connected; then every question carries the last 7 days of logs.
struct CoachView: View {
    @AppStorage(SettingsKey.aiConnected) private var connected = false
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    @State private var messages: [AIMessage] = []
    @State private var draft = ""
    @State private var thinking = false
    @State private var error: String?
    @FocusState private var focused: Bool
    @State private var request: Task<Void, Never>?
    @StateObject private var dictation = Dictation()
    @ObservedObject private var insights = BandInsights.shared
    /// Text to start with (e.g. from a lab result).
    var prefill: String? = nil
    /// A past chat to carry on (My memory > Chat history).
    var resume: ChatSession? = nil
    @State private var chatID = UUID()

    /// Free or busy models can hang; give up after this and say so.
    private static let timeout: UInt64 = 45

    private let suggestions = ["How was my week?", "Is my protein enough?", "When should I stop caffeine?", "What should I eat tonight?"]
    private let goals = ["Sleep better", "More energy", "Get fitter", "Lose weight", "Build muscle", "Feel less stressed"]

    private var isMorning: Bool { Fmt.calendar.component(.hour, from: .now) < 12 }

    private var openingQuestion: String {
        let name = (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "").trimmingCharacters(in: .whitespaces)
        if isMorning {
            if let n = insights.night {
                return name.isEmpty ? tr("Good morning. You slept %@ last night. How did you feel when you woke up?", (n.asleepMinutes / 60).hoursMinutes)
                                    : tr("Good morning, %@. You slept %@ last night. How did you feel when you woke up?", name, (n.asleepMinutes / 60).hoursMinutes)
            }
            return name.isEmpty ? tr("Good morning. How did you feel when you woke up?") : tr("Good morning, %@. How did you feel when you woke up?", name)
        }
        return name.isEmpty ? tr("How is your day going so far?") : tr("Hi %@. How is your day going so far?", name)
    }

    private var openingChips: [String] {
        isMorning ? ["Rested", "Okay", "Groggy", "Sore", "Stressed"] : ["Great", "Busy", "Tired", "Stressed", "Hungry"]
    }

    static let feelSentences = [
        "I woke up feeling %@. Look at last night and today's numbers and tell me what that means for my day, in a few short lines.",
        "Today I'm feeling %@. Look at my numbers so far and tell me what would help most for the rest of the day, in a few short lines.",
    ]
    private var openingSentence: String {
        Self.feelSentences[isMorning ? 0 : 1]
    }

    /// Questions that fit today's numbers.
    private var contextual: [String] {
        var out: [String] = []
        if let r = insights.recovery {
            out.append(r.score < 34 ? "Why is my recovery low today?" : r.score >= 67 ? "How hard should I train today?" : "What does my recovery mean today?")
        }
        if let s = insights.stress?.latest?.value, s >= 2 { out.append("How can I calm my body down?") }
        if let n = insights.night, n.asleepMinutes < 360 { out.append("I slept badly. What should I do today?") }
        return out
    }

    @AppStorage(NewDesign.key) private var newDesign = true
    @AppStorage(HiddenMetrics.recoveryKey) private var hideRecovery = false
    @ObservedObject private var chats = ChatStore.shared
    /// A past chat's answers were about another day: only this visit's show today's numbers.
    @State private var old: Set<UUID> = []

    var body: some View {
        Group { if newDesign { newCore } else { bodyCore } }.featureIntro(.co)
    }

    /// WHOOP-002: a navy-to-black gradient, the mark and model name top left and
    /// Memory top right; answers as plain large text with copy and thumbs under them,
    /// your messages as dark bubbles; white reply chips above a gradient-edged input.
    @ViewBuilder private var bodyCore: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    WeeklySummaryCard(entries: entries, busy: thinking) {
                        send(tr(CoachContext.weeklyReportPrompt))
                    }

                    if connected {
                        if messages.isEmpty {
                            // Opening question, like a coach checking in.
                            CoachBubble(message: AIMessage(role: .assistant, text: openingQuestion))
                        }
                        if messages.isEmpty && CoachMemory.all.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("What's your main goal?").homeCaps(13)
                                Text("Tell Coach once and it will keep it in mind in every answer.").font(.w(15)).foregroundStyle(.wText2)
                                FlowRow(items: goals) { text in
                                    Button { send(tr("My main goal is: %@. Remember it, and ask me one short question about what's driving it.", tr(text))) } label: {
                                        Text(tr(text)).font(.w(15, .medium)).foregroundStyle(.wText)
                                            .padding(.horizontal, 14).padding(.vertical, 9)
                                            .overlay(Capsule().stroke(Palette.textPrimary.opacity(0.35), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if messages.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Try asking").homeCaps(13)
                                FlowRow(items: contextual + suggestions) { text in
                                    Button { send(tr(text)) } label: {
                                        Text(tr(text)).font(.w(15, .medium)).foregroundStyle(.wText)
                                            .padding(.horizontal, 14).padding(.vertical, 9)
                                            .background(Palette.textPrimary.opacity(0.10), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        ForEach(messages) { m in
                            CoachBubble(message: m).id(m.id)
                        }
                        if thinking {
                            ThinkingRow().id("thinking")
                        }
                        if let error {
                            Text(error).font(.w(.footnote)).foregroundStyle(Palette.alert)
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    } else {
                        howItAnswers
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Connect your AI to switch Coach on").font(.w(19, .semibold)).foregroundStyle(.wText)
                            Text("Use your own Claude, ChatGPT or Gemini key. It stays on this iPhone.")
                                .font(.w(15)).foregroundStyle(.wText2)
                                .fixedSize(horizontal: false, vertical: true)
                            NavigationLink { AISettingsView() } label: {
                                Text("Connect AI").homeCaps(14, color: .black)
                                    .frame(maxWidth: .infinity, minHeight: 52)
                                    .background(Color.white, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(20).background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(
                LinearGradient(colors: [Color(light: 0xDCDDF5, dark: 0x262A5C), Color(light: 0xF4F4F8, dark: 0x0B0C12), Color(light: 0xF4F4F8, dark: 0x050507)],
                               startPoint: .topLeading, endPoint: .bottom).ignoresSafeArea()
            )
            // No tap gesture on the whole page: it competed with the buttons
            // inside (the weekly report button could miss taps). The app-wide
            // KeyboardDismissTap already closes the keyboard on a tap outside.
            .safeAreaInset(edge: .bottom) {
                if connected {
                    VStack(spacing: 10) {
                        if messages.isEmpty && !thinking { replyChips }
                        inputBar.padding(.horizontal, 16)
                    }
                    .padding(.bottom, 8)
                }
            }
            .onChange(of: messages.count) { withAnimation { proxy.scrollTo("bottom") } }
            .onAppear {
                if let resume, messages.isEmpty { messages = resume.messages; chatID = resume.id }
                if let prefill, draft.isEmpty, messages.isEmpty { draft = prefill }
            }
            .onChange(of: dictation.text) { _, t in if dictation.listening || !t.isEmpty { draft = t } }
            .onChange(of: dictation.listening) { _, on in if !on && !dictation.text.isEmpty { draft = dictation.text } }
            // Show the "Thinking…" line as soon as a question is sent.
            .onChange(of: thinking) { if thinking { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } } }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 8) {
                        WateenMarkView(size: 26)
                        Text(verbatim: connected ? assistantName : tr("Coach"))
                            .font(.w(13, .semibold)).foregroundStyle(.wText)
                            .padding(.horizontal, 10).frame(height: 28)
                            .background(Palette.textPrimary.opacity(0.12), in: Capsule())
                    }
                    .accessibilityElement(children: .combine)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 4) {
                        if connected && !messages.isEmpty {
                            Button { request?.cancel(); request = nil; messages = []; error = nil; chatID = UUID() } label: { Image(systemName: "square.and.pencil") }
                                .accessibilityLabel(tr("New conversation"))
                        }
                        NavigationLink { CoachMemoryView() } label: {
                            HStack(spacing: 6) {
                                Text("Memory").font(.w(15, .medium))
                                Image(systemName: "lightbulb")
                            }
                        }
                    }
                    .tint(.wText)
                }
            }
        }
    }

    private var howItAnswers: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How Coach answers").homeCaps(13)
            Text("Every answer is built from numbers Wateen computed on your iPhone, and each claim carries a tag:")
                .font(.w(16)).foregroundStyle(.wText)
            claim(.measured, "straight from the band or your logs.")
            claim(.estimate, "a model's best guess, like caffeine in your body.")
            claim(.pattern, "something that repeated in your data. Likely related, not proven.")
        }
        .font(.w(15)).foregroundStyle(.wText2)
        .padding(20).background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// The opening's reply chips: white pills you can scroll sideways.
    private var replyChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(openingChips, id: \.self) { chip in
                    Button { send(tr(openingSentence, tr(chip).lowercased())) } label: {
                        Text(tr(chip)).font(.w(15, .medium)).foregroundStyle(.black)
                            .padding(.horizontal, 16).frame(height: 40)
                            .background(Color.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var inputBar: some View {
        let shape = RoundedRectangle(cornerRadius: newDesign ? 28 : 18, style: .continuous)
        return HStack(spacing: 8) {
            TextField(tr(newDesign ? "Ask about your body" : "Ask Wateen anything"), text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($focused)
                .font(.w(16))
            if !thinking && draft.isEmpty {
                Button {
                    if dictation.listening { dictation.stop() } else { dictation.text = ""; dictation.start() }
                } label: {
                    Image(systemName: dictation.listening ? "waveform" : "mic")
                        .font(.w(18, .medium))
                        .foregroundStyle(dictation.listening ? Palette.ai : Palette.textPrimary)
                        .frame(width: 40, height: 40)
                        .symbolEffect(.variableColor, isActive: dictation.listening)
                }
                .accessibilityLabel(tr(dictation.listening ? "Stop listening" : "Talk"))
            }
            if thinking {
                Button { request?.cancel() } label: {
                    Image(systemName: "stop.fill").font(.w(15, .bold)).foregroundStyle(newDesign ? Palette.onInk : .black)
                        .frame(width: 36, height: 36).background(newDesign ? Palette.ink : .white, in: Circle())
                }
                .accessibilityLabel(tr("Stop"))
            } else if !draft.isEmpty {
                Button { send(draft) } label: {
                    Image(systemName: "arrow.up").font(.w(15, .bold))
                        .foregroundStyle(!canSend ? Palette.textTertiary : newDesign ? Palette.onInk : .black)
                        .frame(width: 36, height: 36).background(!canSend ? Palette.raised : newDesign ? Palette.ink : .white, in: Circle())
                }
                .disabled(!canSend)
                .accessibilityLabel(tr("Send"))
            }
        }
        .padding(.leading, newDesign ? 20 : 16).padding(.trailing, 6).padding(.vertical, 6)
        .frame(minHeight: newDesign ? 56 : 54)
        .background(Color(light: 0xFFFFFF, dark: 0x15161C), in: shape)
        .overlay(shape
            .stroke(LinearGradient(colors: newDesign ? [Color(hex: 0x7B6CF6), Color(hex: 0xE45BD0), Color(hex: 0x4FA3F7)] : [Color(hex: 0x7B6CF6), Color(hex: 0x4FA3F7)], startPoint: .leading, endPoint: .trailing), lineWidth: 1.5))
    }

    /// Claude, ChatGPT or Gemini by name; for "Other", a friendly name from the
    /// model id ("nvidia/nemotron-3.5-super-vl:free" → Nemotron).
    private var assistantName: String {
        let p = AIStore.provider
        guard p == .compatible else { return p.title }
        return Self.friendlyName(AIStore.model(for: p)) ?? tr(p.title)
    }

    static func friendlyName(_ id: String) -> String? {
        let tail = id.split(separator: "/").last.map(String.init) ?? id
        let base = tail.split(separator: ":").first.map(String.init) ?? tail
        guard var word = base.split(whereSeparator: { $0 == "-" || $0 == "_" || $0 == "." || $0 == " " }).first.map(String.init),
              !word.isEmpty else { return nil }
        while let last = word.last, last.isNumber, word.count > 2 { word.removeLast() }
        let known: [String: String] = ["gpt": "ChatGPT", "chatgpt": "ChatGPT", "o": "ChatGPT", "claude": "Claude", "gemini": "Gemini",
                                       "gemma": "Gemma", "deepseek": "DeepSeek", "llama": "Llama", "qwen": "Qwen", "glm": "GLM",
                                       "mistral": "Mistral", "kimi": "Kimi", "grok": "Grok", "phi": "Phi", "nemotron": "Nemotron"]
        let key = word.lowercased()
        return known[key] ?? (key.prefix(1).uppercased() + key.dropFirst())
    }

    private var canSend: Bool { !thinking && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func send(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !thinking else { return }
        guard let client = AIStore.client else { error = aiErrorText(AIError.notConfigured); return }
        focused = false
        draft = ""
        error = nil
        messages.append(AIMessage(role: .user, text: text))
        ChatStore.shared.save(id: chatID, messages: messages)
        thinking = true
        let history = messages
        let system = CoachContext.systemPrompt(entries: entries) + "\n\n" + CoachMemory.promptLines
        request = Task {
            defer { thinking = false; request = nil }
            do {
                let reply = try await withThrowingTaskGroup(of: String.self) { group -> String in
                    group.addTask { try await client.complete(system: system, messages: history, maxTokens: 12000) }
                    group.addTask {
                        try await Task.sleep(nanoseconds: Self.timeout * 1_000_000_000)
                        throw CancellationError()
                    }
                    defer { group.cancelAll() }
                    guard let first = try await group.next() else { throw CancellationError() }
                    return first
                }
                messages.append(AIMessage(role: .assistant, text: CoachMemory.extract(reply).latinDigits))
                ChatStore.shared.save(id: chatID, messages: messages)
            } catch {
                if Task.isCancelled { if !messages.isEmpty { self.error = tr("Stopped.") } }
                else if error is CancellationError || (error as? URLError)?.code == .timedOut {
                    self.error = tr("No answer after %lld seconds. The model may be busy or slow; try again, or pick another model in Settings > AI.", Int(Self.timeout))
                } else { self.error = aiErrorText(error) }
            }
        }
    }

    private func claim(_ kind: ClaimChip.Kind, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            ClaimChip(kind: kind)
            Text(tr(text))
        }
    }
}

// MARK: - The new design, as NewCoachPage on Android

extension CoachView {
    private var loggedThisWeek: Bool {
        let start = Fmt.calendar.date(byAdding: .day, value: -6, to: Fmt.calendar.startOfDay(for: .now))!
        return entries.contains { $0.date >= start }
    }

    private var newCore: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if !connected { connectPart } else {
                        if messages.isEmpty && !thinking { openingPart }
                        talkPart
                        if thinking { thinkingPart }
                        if let error {
                            Text(error).font(.w(14)).foregroundStyle(Palette.alert)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, 14)
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                }
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { CoachGround() }
            .safeAreaInset(edge: .bottom) {
                if connected {
                    VStack(spacing: 10) {
                        if let last = messages.last, last.role == .assistant, !thinking {
                            NextChips(items: NextChips.after(last.text, asked: messages.filter { $0.role == .user }.map(\.text)), tap: send)
                        }
                        inputBar.padding(.horizontal, 16)
                    }
                    .padding(.top, 14).padding(.bottom, 8)
                    // The page fades out behind the questions, so its words don't show through them.
                    .background {
                        let ground = Color(light: 0xF5F6F7, dark: 0x080A0C)
                        LinearGradient(stops: [.init(color: ground.opacity(0), location: 0), .init(color: ground, location: 0.16)],
                                       startPoint: .top, endPoint: .bottom).ignoresSafeArea(edges: .bottom)
                    }
                }
            }
            .onChange(of: messages.count) { withAnimation { proxy.scrollTo("bottom") } }
            .onChange(of: thinking) { if thinking { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } } }
            .onAppear {
                if let resume, messages.isEmpty { messages = resume.messages; chatID = resume.id; old = Set(resume.messages.map(\.id)) }
                if let prefill, draft.isEmpty, messages.isEmpty { draft = prefill }
                #if DEBUG
                if let say = UITestHook.arg("coachSay"), messages.isEmpty {
                    messages = [AIMessage(role: .user, text: tr("How was my week?"))]
                    if say == "thinking" { thinking = true } else { messages.append(AIMessage(role: .assistant, text: UITestHook.markdownSample)) }
                }
                #endif
            }
            .onChange(of: dictation.text) { _, t in if dictation.listening || !t.isEmpty { draft = t } }
            .onChange(of: dictation.listening) { _, on in if !on && !dictation.text.isEmpty { draft = dictation.text } }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 2) {
                        Text(tr("Coach")).homeCaps(14)
                        if connected { Text(verbatim: assistantName).font(.w(12)).foregroundStyle(.wText2) }
                    }
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !messages.isEmpty {
                        Button { request?.cancel(); request = nil; messages = []; error = nil; chatID = UUID() } label: { Image(systemName: "square.and.pencil") }
                            .tint(.wText).accessibilityLabel(tr("New conversation"))
                    } else if !chats.sessions.isEmpty {
                        NavigationLink { ChatHistoryView() } label: { Image(systemName: "clock") }
                            .tint(.wText).accessibilityLabel(tr("Chat history"))
                    }
                    NavigationLink { CoachMemoryView() } label: { Image(systemName: "lightbulb") }
                        .tint(.wText).accessibilityLabel(tr("Memory"))
                }
            }
        }
    }

    private var openingPart: some View {
        VStack(spacing: 0) {
            MarkOnVein()
            Text(verbatim: hello).font(.w(27, .semibold)).foregroundStyle(.wText)
                .padding(.horizontal, 20).accessibilityAddTraits(.isHeader)
            Text(verbatim: helloLine).font(.w(16)).lineSpacing(3).foregroundStyle(.wText2)
                .padding(.top, 6).padding(.horizontal, 48)
            feelings.padding(.top, 14).padding(.horizontal, 14)
            if CoachMemory.all.isEmpty { goalPart }
            Text(tr("Ask about today")).homeCaps(12.5).accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 10)
            questions.padding(.horizontal, 16)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var hello: String {
        let first = (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "").split(separator: " ").first.map(String.init)
        let h = Fmt.calendar.component(.hour, from: .now)
        let part = h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening"
        return first.map { tr(part + ", %@", $0) } ?? tr(part)
    }

    private var helloLine: String {
        guard isMorning else { return tr("How is your day going so far?") }
        guard let n = insights.night else { return tr("How did you feel when you woke up?") }
        return tr("You slept %@. How did you feel when you woke up?", Fmt.duration(minutes: n.asleepMinutes))
    }

    private var feelings: some View {
        FlowLayout(spacing: 7, centred: true) {
            ForEach(openingChips, id: \.self) { chip in
                Button { send(tr(openingSentence, tr(chip).lowercased())) } label: {
                    Text(tr(chip)).font(.w(14, .semibold)).foregroundStyle(Palette.onInk).lineLimit(1)
                        .padding(.horizontal, 12.5).frame(height: 40)
                        .background(Palette.ink, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var goalPart: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What's your main goal?").homeCaps(12.5)
            Text("Tell Coach once and it will keep it in mind in every answer.").font(.w(14)).foregroundStyle(.wText2)
            FlowRow(items: goals) { text in
                Button { send(tr(Self.goalSentence, tr(text))) } label: { OutlinedChip(text: tr(text)) }.buttonStyle(.plain)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.top, 24)
    }

    private var questions: some View {
        let score = hideRecovery ? nil : insights.recovery?.score
        let report = loggedThisWeek
        let topics = CoachAnswer.topics(recovery: score, stress: insights.stress?.latest?.value,
                                        asleep: hideRecovery ? nil : insights.night?.asleepMinutes, count: report ? 3 : 4)
        return VStack(spacing: 0) {
            ForEach(topics, id: \.self) { t in
                AskRow(title: t.question, note: t.note, first: t == topics.first, tap: { send(tr(t.question)) }) {
                    TopicPicture(kind: t.picture, recovery: score)
                }
            }
            if report {
                AskRow(title: "Write my weekly report", note: "The last 7 days, in short", first: false, tap: { send(tr(CoachContext.weeklyReportPrompt)) }) {
                    TopicPicture(kind: .week)
                }
            }
        }
        .askCard()
    }

    private var talkPart: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(messages) { m in
                if m.role == .user {
                    CoachBubble(message: shortly(m)).id(m.id)
                    if m.text == tr(CoachContext.weeklyReportPrompt), loggedThisWeek { WeeklySummaryCard(entries: entries, button: false) {} }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        CoachLine()
                        CoachBubble(message: m, numbers: !old.contains(m.id))
                    }
                    .id(m.id)
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, messages.isEmpty ? 0 : 10)
    }

    private var thinkingPart: some View {
        VStack(spacing: 0) {
            MarkOnVein(fast: true)
            ThinkingRow(centred: true).padding(.horizontal, 24)
            CoachReading().padding(.top, 30)
        }
        .padding(.top, 28)
        .id("thinking")
    }

    private var connectPart: some View {
        VStack(spacing: 8) {
            MarkOnVein()
            Text("Connect your AI to switch Coach on").font(.w(24, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 24)
            Text("Use your own Claude, ChatGPT or Gemini key. It stays on this iPhone.").font(.w(15.5)).lineSpacing(3).foregroundStyle(.wText2)
                .padding(.horizontal, 24)
            NavigationLink { AISettingsView() } label: {
                Text("Connect AI").homeCaps(14, color: Palette.onInk)
                    .frame(maxWidth: .infinity, minHeight: 52).background(Palette.ink, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 20)
            VStack(spacing: 12) {
                howItAnswers
                WeeklySummaryCard(entries: entries, button: false) {}
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    static let goalSentence = "My main goal is: %@. Remember it, and ask me one short question about what's driving it."

    /// What was sent, said shortly: the feeling, the goal or the report, without the wording meant for the AI.
    private func shortly(_ m: AIMessage) -> AIMessage {
        var out = m
        if m.text == tr(CoachContext.weeklyReportPrompt) { out.text = tr("Write my weekly report"); return out }
        for key in Self.feelSentences + [Self.goalSentence] {
            let parts = tr(key).components(separatedBy: "%@")
            if parts.count == 2, m.text.hasPrefix(parts[0]), m.text.hasSuffix(parts[1]) { out.text = String(m.text.dropLast(parts[1].count)) + "."; return out }
        }
        return out
    }
}

struct CoachBubble: View {
    let message: AIMessage
    /// Show today's numbers with the answer (the new design).
    var numbers = false
    @AppStorage(NewDesign.key) private var newDesign = true
    /// The answer is still arriving (Coach panel): shown as it streams.
    var live = false
    /// The model has finished the answer that is arriving.
    var done = true
    var body: some View {
        let mine = message.role == .user
        HStack {
            if mine { Spacer(minLength: 48) }
            VStack(alignment: .leading, spacing: 10) {
                if mine {
                    Text(verbatim: message.text.displayDigits)
                        .font(.w(16)).foregroundStyle(.wText)
                        .textSelection(.enabled)
                        .padding(.horizontal, 16).padding(.vertical, 11)
                        .background(Palette.textPrimary.opacity(0.12), in: UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 20, bottomTrailingRadius: newDesign ? 6 : 20, topTrailingRadius: 20, style: .continuous))
                } else {
                    if live {
                        StreamingReply(text: message.text, done: done)
                        if numbers && done { AnswerNumbers(text: message.text) }
                    } else if newDesign {
                        NewAnswer(text: message.text, numbers: numbers)
                    } else {
                        CoachMarkdown(text: message.text)
                    }
                    if !live || done {
                        HStack(spacing: 20) {
                            Button { UIPasteboard.general.string = message.text } label: { Image(systemName: "doc.on.doc") }
                                .accessibilityLabel(tr("Copy"))
                            Button { CoachFeedback.rate(message, good: true) } label: { Image(systemName: "hand.thumbsup") }
                                .accessibilityLabel(tr("Good answer"))
                            Button { CoachFeedback.rate(message, good: false) } label: { Image(systemName: "hand.thumbsdown") }
                                .accessibilityLabel(tr("Bad answer"))
                        }
                        .font(.w(15))
                        .foregroundStyle(.wText2)
                        .buttonStyle(.plain)
                    }
                    if message.text.hasForeignScript {
                        Label("This model mixed in another language. For better Arabic, pick another model in Settings > AI.", systemImage: "character.bubble")
                            .font(.w(.caption)).foregroundStyle(Palette.caution)
                    }
                }
            }
            if !mine { Spacer(minLength: 0) }
        }
    }
}

/// Seven-day numbers, computed locally. Works without any AI.
struct WeeklySummaryCard: View {
    let entries: [IntakeEntry]
    /// True while Coach is answering: the button shows that it's working.
    var busy = false
    var button = true
    let onAskCoach: () -> Void
    @AppStorage(SettingsKey.aiConnected) private var connected = false
    @AppStorage(SettingsKey.kcalGoal) private var kcalGoal = 2300.0
    @AppStorage(SettingsKey.proteinGoal) private var proteinGoal = 140.0
    @AppStorage(SettingsKey.waterGoal) private var waterGoal = 2500.0

    var body: some View {
        let cal = Fmt.calendar
        let start = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: .now))!
        let week = entries.filter { $0.date >= start }
        let loggedDays = Set(week.filter { $0.kind == .meal }.map { cal.startOfDay(for: $0.date) }).count
        let meals = week.filter { $0.kind == .meal }
        let kcal = loggedDays > 0 ? meals.reduce(0) { $0 + $1.amount } / Double(loggedDays) : 0
        let protein = loggedDays > 0 ? meals.reduce(0) { $0 + ($1.protein ?? 0) } / Double(loggedDays) : 0
        let water = week.filter { $0.kind == .water }.reduce(0) { $0 + $1.amount } / 7
        let caffeine = week.filter { $0.kind == .caffeine }.reduce(0) { $0 + $1.amount } / 7

        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    CardTitle(title: "This week", symbol: "calendar", color: Palette.ai)
                    Spacer()
                    ClaimChip(kind: .measured)
                }
                if week.isEmpty {
                    PendingNote(text: "Log meals, water and caffeine and your weekly averages show up here.")
                } else {
                    HStack(spacing: Spacing.xs) {
                        StatTile(value: loggedDays > 0 ? Fmt.number(kcal) : nil, label: "kcal / day")
                        StatTile(value: loggedDays > 0 ? Fmt.grams(protein) : nil, label: "protein / day")
                        StatTile(value: Fmt.water(water), label: "water / day")
                    }
                    Text(summary(kcal: kcal, protein: protein, water: water, caffeine: caffeine, days: loggedDays))
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if button && connected && !week.isEmpty {
                    Button(action: onAskCoach) {
                        HStack(spacing: Spacing.xs) {
                            if busy { WateenSpinner(size: 18) } else { Image(systemName: "sparkles") }
                            Text(tr(busy ? "Writing your report…" : "Write my weekly report"))
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.wSecondary)
                    .disabled(busy)
                    .padding(.top, Spacing.xxs)
                }
            }
        }
    }

    private func summary(kcal: Double, protein: Double, water: Double, caffeine: Double, days: Int) -> String {
        var parts: [String] = []
        if days > 0 {
            parts.append(tr("Meals logged on %lld of 7 days.", days))
            let diff = Int(kcal - kcalGoal)
            parts.append(abs(diff) < 100 ? tr("Calories on target.") : diff > 0 ? tr("Calories %lld over your goal on average.", abs(diff)) : tr("Calories %lld under your goal on average.", abs(diff)))
            if protein < proteinGoal * 0.85 { parts.append(tr("Protein below goal.")) }
        }
        parts.append(water >= waterGoal * 0.9 ? tr("Water on track.") : tr("Water %lld%% of goal.", Int(water / max(waterGoal, 1) * 100)))
        if caffeine > 0 { parts.append(tr("Caffeine about %lld mg a day.", Int(caffeine))) }
        return parts.joined(separator: " ")
    }
}

/// Simple wrapping row for chips.
struct FlowRow<Item: Hashable, Content: View>: View {
    let items: [Item]
    @ViewBuilder var content: (Item) -> Content

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { content($0) }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var centred = false

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [(ids: [Int], width: CGFloat, height: CGFloat)] {
        var out: [(ids: [Int], width: CGFloat, height: CGFloat)] = []
        for (i, v) in subviews.enumerated() {
            let s = v.sizeThatFits(.unspecified)
            if let last = out.last, last.width + spacing + s.width <= width {
                out[out.count - 1] = (last.ids + [i], last.width + spacing + s.width, max(last.height, s.height))
            } else { out.append(([i], s.width, s.height)) }
        }
        return out
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = rows(width, subviews)
        return CGSize(width: min(rows.map(\.width).max() ?? 0, width), height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.minX + (centred ? max(0, (bounds.width - row.width) / 2) : 0)
            for i in row.ids {
                let s = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
                x += s.width + spacing
            }
            y += row.height + spacing
        }
    }
}

extension String {
    /// Chinese, Japanese, Korean, Hebrew or Cyrillic letters: signs a weak model drifted.
    var hasForeignScript: Bool {
        unicodeScalars.contains { u in
            switch u.value {
            case 0x0400...0x04FF, 0x0590...0x05FF, 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF: true
            default: false
            }
        }
    }
}


/// Thumbs up/down on answers, kept locally to tell which model works best for you.
enum CoachFeedback {
    static func rate(_ m: AIMessage, good: Bool) {
        UISelectionFeedbackGenerator().selectionChanged()
        let key = good ? "coach.feedback.good" : "coach.feedback.bad"
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: key) + 1, forKey: key)
        if !good { CoachMemory.add(tr("Prefers shorter, more specific answers")) }
    }
}

/// "Thinking… 12 s" with a note once the model is slow, so a long wait never
/// looks frozen (night 3: Coach sat on "Thinking…" for a minute).
struct ThinkingRow: View {
    var centred = false
    @State private var start = Date.now
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let secs = Int(ctx.date.timeIntervalSince(start))
            VStack(alignment: centred ? .center : .leading, spacing: 4) {
                // WHOOP: dots, then what it's doing, typed in with a sheen.
                ThinkingStatus(centred: centred)
                if secs >= 15 {
                    Text("The model is slow right now. It stops by itself after 45 seconds, or tap stop and try a faster model in Settings > AI.")
                        .font(.w(.caption)).foregroundStyle(.wText3).multilineTextAlignment(centred ? .center : .leading).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
