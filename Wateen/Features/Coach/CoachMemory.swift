import AVFoundation
import Speech
import SwiftUI
import WateenCore

/// One thing Coach remembers: a goal, a supplement, or something about you.
struct MemoryItem: Codable, Identifiable, Hashable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case goal, supplement, about
        var id: Self { self }
        /// The chip and tab name.
        var title: String {
            switch self {
            case .goal: "Goals"
            case .supplement: "Supplements"
            case .about: "About you"
            }
        }
        /// The tag Coach writes at the end of a reply to save one.
        var tag: String {
            switch self {
            case .goal: "goal"
            case .supplement: "supplement"
            case .about: "remember"
            }
        }
    }

    var id = UUID()
    var title: String
    var detail: String = ""
    var kind: Kind = .about
    var start: Date = .now
    var active = true
}

/// What Coach remembers about you: goals, supplements and lasting facts, kept only on this
/// iPhone.
enum CoachMemory {
    /// The first version: plain lines. Read once to carry them over, never changed.
    static let key = "coach.memory"
    static let itemsKey = "coach.memory.v2"
    private static let keep = 60

    static var all: [MemoryItem] {
        get {
            if UserDefaults.standard.data(forKey: itemsKey) != nil {
                return SafeDefaults.list(of: MemoryItem.self, forKey: itemsKey)
            }
            // Carry over the old lines as "About you", dated today.
            return (UserDefaults.standard.stringArray(forKey: key) ?? []).map { MemoryItem(title: $0) }
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(Array(newValue.suffix(keep))), forKey: itemsKey) }
    }

    static func add(_ text: String, detail: String = "", kind: MemoryItem.Kind = .about) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let d = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !all.contains(where: { $0.title.caseInsensitiveCompare(t) == .orderedSame }) else { return }
        all.append(MemoryItem(title: t, detail: d, kind: kind))
    }

    static func update(_ item: MemoryItem) {
        var a = all
        guard let i = a.firstIndex(where: { $0.id == item.id }) else { return }
        a[i] = item; all = a
    }

    static func delete(_ id: UUID) {
        var a = all; a.removeAll { $0.id == id }; all = a
    }

    /// What Coach is told about you, in plain lines (also shown as My memory snapshot).
    static var summary: String {
        let items = all
        guard !items.isEmpty else { return "Nothing yet." }
        let day = Date.FormatStyle(date: .abbreviated, time: .omitted).locale(Locale(identifier: "en_US_POSIX"))
        var out: [String] = []
        for kind in MemoryItem.Kind.allCases {
            let list = items.filter { $0.kind == kind }
            guard !list.isEmpty else { continue }
            out.append(kind.title + ":")
            for m in list {
                let text = m.detail.isEmpty ? m.title : m.title + " (" + m.detail + ")"
                out.append("- " + text + (m.active ? ", since " : ", no longer, started ") + m.start.formatted(day))
            }
        }
        return out.joined(separator: "\n")
    }

    /// Lines for the system prompt.
    static var promptLines: String {
        """
        What you remember about this person (from earlier chats; they can edit it in Profile > My memory):
        \(summary)
        Memory rule: when the person tells you a lasting goal, a supplement they take, or a lasting preference or fact about themselves (not a one-off), end your reply with one line per item: [goal: short title | one sentence], [supplement: short title | one sentence with the dose and timing], or [remember: short fact]. Never repeat items already listed.
        """
    }

    /// Saves [goal: …], [supplement: …] and [remember: …] lines and returns the reply without them.
    static func extract(_ reply: String) -> String {
        var kept: [String] = []
        for line in reply.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            let kind = MemoryItem.Kind.allCases.first { t.lowercased().hasPrefix("[" + $0.tag + ":") }
            if let kind, t.hasSuffix("]") {
                let body = String(t.dropFirst(kind.tag.count + 2).dropLast())
                let parts = body.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                add(parts.first ?? "", detail: parts.count > 1 ? parts[1] : "", kind: kind)
            } else {
                kept.append(line)
            }
        }
        return kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The memory pages' colours (WHOOP-121/122): indigo-to-slate cards, a blue-violet accent.
enum MemoryStyle {
    static let card = LinearGradient(colors: [Color(light: 0xE6E7F5, dark: 0x262743), Color(light: 0xE3EBF0, dark: 0x1F2A36)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)
    static let accent = Color(light: 0x5B57C8, dark: 0x8C9BFF)
    static let chipFill = Color(light: 0xD5D8F2, dark: 0x2E3A66)
}

/// My memory, laid out like WHOOP's (WHOOP-121/122): intro, "Share something new" by typing
/// or talking, Chat history and My memory snapshot, then Timeline / Goals / Supplements.
struct CoachMemoryView: View {
    private enum Tab: String, CaseIterable { case timeline = "Timeline", goals = "Goals", supplements = "Supplements" }

    @State private var items = CoachMemory.all
    @State private var tab = Tab.timeline
    @State private var draft = ""
    @State private var kind = MemoryItem.Kind.about
    @State private var typing = false
    @StateObject private var dictation = Dictation()
    @FocusState private var focused: Bool

    var body: some View { bodyCore.featureIntro(.cm) }

    private var shown: [MemoryItem] {
        let list: [MemoryItem] = switch tab {
        case .timeline: items
        case .goals: items.filter { $0.kind == .goal }
        case .supplements: items.filter { $0.kind == .supplement }
        }
        return list.sorted { $0.start > $1.start }
    }

    @ViewBuilder private var bodyCore: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Shape your Wateen experience.").font(.w(26, .semibold)).foregroundStyle(.wText)
                Text("Help Coach understand you better.").font(.w(17)).foregroundStyle(.wText2).padding(.top, 6)

                shareCard.padding(.top, 24)

                VStack(spacing: 12) {
                    linkRow("Chat history", symbol: "clock.arrow.circlepath") { ChatHistoryView() }
                    linkRow("My memory snapshot", symbol: "lightbulb") { MemorySnapshotView() }
                }
                .padding(.top, 24)

                HStack(spacing: 12) {
                    ForEach(Tab.allCases, id: \.self) { t in
                        Button { tab = t } label: {
                            Text(tr(t.rawValue)).font(.w(17, .medium))
                                .foregroundStyle(tab == t ? Color.black : Palette.textPrimary)
                                .padding(.horizontal, 18).frame(minHeight: 44)
                                .background(tab == t ? Color.white : Palette.textPrimary.opacity(0.10),
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(tab == t ? .isSelected : [])
                    }
                }
                .padding(.top, 30)

                if shown.isEmpty {
                    Text(emptyText).font(.w(16)).foregroundStyle(.wText2).padding(.top, 18)
                }
                VStack(spacing: 14) {
                    ForEach(shown) { item in
                        NavigationLink { MemoryDetailView(item: item) { items = CoachMemory.all } } label: { card(item) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.top, 16)

                Text("Coach saves your goals, supplements and lasting facts you share in chat, and uses them in every answer. It stays on this iPhone and is sent only to your own AI. Tap a memory to edit it.")
                    .font(.w(.footnote)).foregroundStyle(.wText2).padding(.top, 20)
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("My memory").homeCaps(15) } }
        .onAppear { items = CoachMemory.all }
        .onChange(of: dictation.listening) { was, now in
            if was && !now { add(dictation.text) }
        }
        .onDisappear { dictation.stop() }
    }

    private var emptyText: String {
        switch tab {
        case .timeline: tr("Nothing yet. Tell Coach your goals and it will remember them.")
        case .goals: tr("No goals yet. Tell Coach what you're working towards.")
        case .supplements: tr("No supplements yet. Tell Coach what you take and when.")
        }
    }

    private var shareCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles").font(.w(19)).foregroundStyle(MemoryStyle.accent).accessibilityHidden(true)
                Text("Share something new").font(.w(18, .medium)).foregroundStyle(.wText)
            }
            if typing || !draft.isEmpty || dictation.listening {
                // What it is: Coach files it under that tab.
                HStack(spacing: 8) {
                    ForEach(MemoryItem.Kind.allCases) { k in
                        Button { kind = k } label: {
                            Text(tr(k.title)).font(.w(14, .medium))
                                .foregroundStyle(kind == k ? MemoryStyle.accent : Palette.textSecondary)
                                .padding(.horizontal, 12).frame(minHeight: 34)
                                .background(kind == k ? MemoryStyle.chipFill : .clear, in: Capsule())
                                .overlay(Capsule().stroke(kind == k ? .clear : Palette.textPrimary.opacity(0.25), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(kind == k ? .isSelected : [])
                    }
                }
            }
            if typing || !draft.isEmpty {
                HStack(spacing: 10) {
                    TextField(tr("Add something Coach should know"), text: $draft, axis: .vertical)
                        .lineLimit(1...4).focused($focused)
                        .padding(12)
                        .background(Palette.textPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button { add(draft) } label: { Text("Add").homeCaps(12, color: .black).padding(.horizontal, 14).frame(minHeight: 40).background(.white, in: Capsule()) }
                        .buttonStyle(.plain)
                        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            if dictation.listening {
                Text(dictation.text.isEmpty ? tr("Listening…") : dictation.text).font(.w(15)).foregroundStyle(.wText2)
            }
            if let f = dictation.failed { Text(f).font(.w(.footnote)).foregroundStyle(.wText2) }
            HStack(spacing: 12) {
                pill(typing ? "Hide" : "Text", "keyboard", lit: false) { typing.toggle(); focused = typing }
                pill(dictation.listening ? "Stop" : "Talk", dictation.listening ? "stop.fill" : "mic", lit: true) {
                    if dictation.listening { dictation.stop() } else { dictation.text = ""; dictation.start() }
                }
            }
        }
        .padding(20)
        .background(MemoryStyle.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(MemoryStyle.accent.opacity(0.5), lineWidth: 1.5))
    }

    private func linkRow<D: View>(_ title: String, symbol: String, @ViewBuilder _ dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.w(21)).foregroundStyle(.wText).frame(width: 30).accessibilityHidden(true)
                Text(tr(title)).font(.w(18, .medium)).foregroundStyle(.wText)
                Spacer()
                Image(systemName: "arrow.forward").font(.w(17, .medium)).foregroundStyle(MemoryStyle.accent)
                    .flipsForRightToLeftLayoutDirection(true)
            }
            .padding(.horizontal, 20).frame(minHeight: 64)
            .background(MemoryStyle.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func card(_ m: MemoryItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(m.title).font(.w(19, .semibold)).foregroundStyle(.wText)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward").font(.w(15, .semibold)).foregroundStyle(.wText2)
                    .flipsForRightToLeftLayoutDirection(true)
            }
            if !m.detail.isEmpty {
                Text(m.detail).font(.w(17)).foregroundStyle(.wText2).lineLimit(2).multilineTextAlignment(.leading)
            }
            MemoryChips(item: m)
            MemoryStartLine(date: m.start)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MemoryStyle.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func add(_ text: String) {
        CoachMemory.add(text, kind: kind); draft = ""; items = CoachMemory.all
        typing = false; focused = false
    }

    private func pill(_ title: String, _ symbol: String, lit: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.w(17)).foregroundStyle(lit ? MemoryStyle.accent : Palette.textPrimary)
                Text(tr(title)).homeCaps(14)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(lit ? MemoryStyle.chipFill.opacity(0.7) : Palette.textPrimary.opacity(0.10),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(lit ? MemoryStyle.accent.opacity(0.6) : Palette.textPrimary.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Active (or Past) and the memory's kind.
struct MemoryChips: View {
    let item: MemoryItem
    var body: some View {
        HStack(spacing: 10) {
            Text(tr(item.active ? "Active" : "Past")).font(.w(15, .medium))
                .foregroundStyle(item.active ? MemoryStyle.accent : Palette.textSecondary)
                .padding(.horizontal, 14).frame(minHeight: 32)
                .background(item.active ? MemoryStyle.chipFill : Palette.textPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(tr(item.kind.title)).font(.w(15, .medium)).foregroundStyle(.wText2)
                .padding(.horizontal, 12).frame(minHeight: 32)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Palette.textPrimary.opacity(0.3), lineWidth: 1.5))
        }
    }
}

/// "● Start date: Dec 2, 2026" in the violet-to-blue accent.
struct MemoryStartLine: View {
    let date: Date
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(MemoryStyle.accent).frame(width: 9, height: 9).accessibilityHidden(true)
            Text(tr("Start date: %@", date.wFormatted(.dateTime.month(.abbreviated).day().year())))
                .font(.w(16, .medium))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0x9B7BFF), Color(hex: 0x6FB7F0)], startPoint: .leading, endPoint: .trailing))
        }
    }
}

/// One memory: edit what it says and what it is, mark it past, or delete it.
struct MemoryDetailView: View {
    @State var item: MemoryItem
    var changed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    init(item: MemoryItem, changed: @escaping () -> Void) {
        _item = State(initialValue: item)
        self.changed = changed
    }

    var body: some View {
        WSettingsPage(title: "Memory") {
            VStack(alignment: .leading, spacing: 12) {
                MemoryChips(item: item)
                MemoryStartLine(date: item.start)
            }
            WFieldRow(title: "Title", text: $item.title)
            VStack(alignment: .leading, spacing: 8) {
                Text("Details").homeCaps(12, color: Palette.textSecondary)
                TextField(tr("Details"), text: $item.detail, axis: .vertical)
                    .lineLimit(2...8)
                    .font(.w(17)).foregroundStyle(.wText)
                    .padding(16)
                    .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            WMenuRow(title: "Kind", selection: $item.kind, options: MemoryItem.Kind.allCases.map { ($0, $0.title) })
            WToggleRow(title: "Active", isOn: $item.active,
                       note: "Turn off when it's no longer true, like a supplement you stopped. Coach keeps it as past.")
            WOutlinedPill(title: "Delete memory", color: Palette.alert) { confirmDelete = true }
        }
        .onChange(of: item) { _, new in
            guard !new.title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            CoachMemory.update(new); changed()
        }
        .confirmationDialog(tr("Delete this memory?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(tr("Delete"), role: .destructive) { CoachMemory.delete(item.id); changed(); dismiss() }
        } message: { Text("Coach won't know it any more.") }
    }
}

/// My memory snapshot: exactly what Coach is told about you at the start of every chat.
struct MemorySnapshotView: View {
    private var items: [MemoryItem] { CoachMemory.all }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("This is what Coach knows about you. It's added to every chat, so answers fit you.")
                    .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                if items.isEmpty {
                    Text("Nothing yet. Tell Coach your goals and it will remember them.").font(.w(16)).foregroundStyle(.wText2)
                }
                ForEach(MemoryItem.Kind.allCases) { kind in
                    let list = items.filter { $0.kind == kind }
                    if !list.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(tr(kind.title)).homeCaps(13, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
                            ForEach(list) { m in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Circle().fill(m.active ? MemoryStyle.accent : Palette.textTertiary).frame(width: 7, height: 7).accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(m.title).font(.w(17, .medium)).foregroundStyle(.wText)
                                        if !m.detail.isEmpty { Text(m.detail).font(.w(15)).foregroundStyle(.wText2) }
                                        if !m.active { Text("No longer true").font(.w(13)).foregroundStyle(.wText3) }
                                    }
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                        .background(MemoryStyle.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("My memory snapshot").homeCaps(15) } }
    }
}

/// Hold-to-talk dictation for Coach (on-device when the iPhone supports it).
@MainActor
final class Dictation: ObservableObject {
    @Published private(set) var listening = false
    @Published var text = ""
    @Published private(set) var failed: String?

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?

    func start() {
        failed = nil
        SFSpeechRecognizer.requestAuthorization { status in
            Task { @MainActor in
                guard status == .authorized else { self.failed = tr("Allow speech recognition in iPhone Settings to talk to Coach."); return }
                self.begin()
            }
        }
    }

    private func begin() {
        let locale = Locale(identifier: AppLanguage.isArabic ? "ar-SA" : "en-US")
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            failed = tr("Speech recognition isn't available right now."); return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
            request = req
            let input = engine.inputNode
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in req.append(buffer) }
            engine.prepare()
            try engine.start()
            listening = true
            task = recognizer.recognitionTask(with: req) { result, error in
                Task { @MainActor in
                    if let result { self.text = result.bestTranscription.formattedString }
                    if error != nil || (result?.isFinal ?? false) { self.stop() }
                }
            }
        } catch {
            failed = tr("The microphone couldn't start.")
            stop()
        }
    }

    func stop() {
        guard listening || task != nil else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        task = nil; request = nil
        listening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
