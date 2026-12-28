import SwiftUI
import WateenCore

/// Coach's openings (a page's opening, the Daily Outlook, Day In Review), written in the
/// background and kept for the day. WHOOP: the page's
/// Coach bar starts working by itself, glows while it does, then opens out showing the
/// first words of the answer; the panel then has the whole answer ready. If the panel is
/// opened while the answer is still arriving, it shows it arriving.
@MainActor
final class CoachOpenings: ObservableObject {
    static let shared = CoachOpenings()

    struct Job: Equatable {
        /// The message's id in the panel, so the answer keeps its place as it arrives.
        let id = UUID()
        /// Everything received so far (the finished, cleaned answer once `done`).
        var raw = ""
        var done = false
        var error: String?
    }

    @Published private(set) var jobs: [String: Job] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]

    /// Seconds to wait for the first words before giving up.
    nonisolated static let timeout: UInt64 = 45

    /// The finished answer kept from earlier today, if any.
    func saved(_ key: String) -> String? { UserDefaults.standard.string(forKey: key) }

    /// The finished answer, from a job or kept from earlier.
    func answer(_ key: String) -> String? {
        if let j = jobs[key], j.done, j.error == nil { return j.raw }
        return saved(key)
    }

    func isWorking(_ key: String) -> Bool { tasks[key] != nil }

    /// Starts writing unless it is already written or on its way.
    func start(key: String, ask: String, system: String) {
        guard saved(key) == nil, tasks[key] == nil else { return }
        guard let client = AIStore.client else { return }
        let job = Job()
        jobs[key] = job
        let id = job.id
        tasks[key] = Task { [weak self] in
            let got = Received()
            let reader = Task { @MainActor [weak self] () throws -> Void in
                for try await piece in client.stream(system: system, messages: [AIMessage(role: .user, text: ask)], maxTokens: 16000) {
                    got.raw += piece
                    got.heard = true
                    self?.update(key, id) { $0.raw = got.raw.latinDigits }
                }
            }
            let watchdog = Task {
                try? await Task.sleep(nanoseconds: Self.timeout * 1_000_000_000)
                if !Task.isCancelled && !got.heard { reader.cancel() }
            }
            defer { watchdog.cancel() }
            do {
                try await withTaskCancellationHandler { try await reader.value } onCancel: { reader.cancel() }
                let clean = CoachMemory.extract(got.raw).latinDigits
                if self?.jobs[key]?.id == id { UserDefaults.standard.set(clean, forKey: key) }
                self?.update(key, id) { $0.raw = clean; $0.done = true }
            } catch {
                let text = Self.errorText(error, heard: got.heard)
                self?.update(key, id) { $0.error = text; $0.done = true }
            }
            if self?.jobs[key]?.id == id { self?.tasks[key] = nil }
        }
    }

    /// Changes a job only if it is still the one this writing belongs to (not one started after a reset).
    private func update(_ key: String, _ id: UUID, _ change: (inout Job) -> Void) {
        guard var j = jobs[key], j.id == id else { return }
        change(&j)
        jobs[key] = j
    }

    /// What has come in so far, shared by the reader and the time limit.
    final class Received: @unchecked Sendable {
        var raw = ""
        var heard = false
    }

    nonisolated static func errorText(_ error: Error, heard: Bool) -> String {
        if error is CancellationError || Task.isCancelled {
            return heard || Task.isCancelled ? tr("Stopped.")
                : tr("No answer after %lld seconds. The model may be busy or slow; try again, or pick another model in Settings > AI.", Int(timeout))
        }
        return aiErrorText(error)
    }

    func cancel(_ key: String) { tasks[key]?.cancel() }

    /// Forgets the answer so the next start writes a new one.
    func reset(_ key: String) {
        tasks[key]?.cancel()
        tasks[key] = nil
        jobs[key] = nil
        UserDefaults.standard.removeObject(forKey: key)
    }

    // MARK: What is asked

    static func key(_ opening: CoachOpening, page: CoachPage, past: PastDay?) -> String {
        switch opening {
        case .page:
            return "coach.opening.v3.\(page.rawValue).\(Fmt.calendar.startOfDay(for: .now).timeIntervalSince1970)"
                + (past.map { ".day\($0.label.timeIntervalSince1970)" } ?? "")
        case .outlook: return "outlook.v2.today.\(Int(BandInsights.shared.dayLabel.timeIntervalSince1970))"
        // Tonight's look back is kept apart from the full day's, opened later from the day pager.
        case .review: return past.map { "outlook.v2.review.\(Int($0.label.timeIntervalSince1970))" }
            ?? "outlook.v2.review.tonight.\(Int(BandInsights.shared.dayLabel.timeIntervalSince1970))"
        }
    }

    static func system(entries: [IntakeEntry], past: PastDay?) -> String {
        CoachContext.systemPrompt(entries: entries) + "\n\n" + CoachMemory.promptLines
            + "\n\nWrite in Markdown when it helps: **bold** for key numbers, short bullets for options."
            + "\n\nWhen it helps, end with up to two lines [reply: text] the person might tap next."
            + (past.map { "\n\nThe person is looking at an earlier day, not today. That day, from the band:\n\($0.facts)\nAnswer about that day unless they ask about today." } ?? "")
    }

    static func ask(_ opening: CoachOpening, page: CoachPage, past: PastDay?) -> String {
        let lang = AppLanguage.isArabic ? "simple Modern Standard Arabic, with Western digits (0-9)" : "English"
        let first = (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "").split(separator: " ").first.map(String.init) ?? ""
        let name = first.isEmpty ? "" : " and their first name (\(first))"
        switch opening {
        case .outlook:
            return """
            Write today's Daily Outlook for this person from their numbers in your context, as a warm, sharp coach \
            opening their day. Reply in \(lang), in Markdown, in exactly this shape:
            # A short headline with one fitting emoji\(name)
            One paragraph of three or four sentences: how ready they came into today, with their key numbers in **bold** \
            (recovery %, HRV in ms, sleep performance or efficiency), what yesterday's load means for today, and what kind \
            of day their body is set up for.
            ## A short heading for today's movement (in \(lang))
            Two or three bullets, each "- **Activity** emoji – one sentence on why it fits today's recovery, strain target and their goals".
            One closing sentence inviting them to pick one so you can help shape the rest of the day.
            Then, on separate lines, two small things to commit to today, each as [commit: text], and two short answers \
            they might tap, each as [reply: text], written as the person speaking.
            Use only numbers that are in your context; never make one up.
            """
        case .review:
            let about = past.map { "this earlier day, using only these stored numbers:\n\($0.facts)" }
                ?? "today, which is ending, using only today's numbers in your context; never make one up. Close with one sentence on winding down for tonight's sleep."
            return """
            Write a short Day In Review of \(about)
            Reply in \(lang), in Markdown, in exactly this shape:
            # A short headline with one fitting emoji
            One paragraph of two or three sentences on how the day went, with the key numbers in **bold**.
            ## A short heading for how they moved (in \(lang))
            One bullet per activity, at most three, each "- **Activity** – one sentence on its load".
            Then, on separate lines, two short answers they might tap, each as [reply: text], written as the person speaking.
            """
        case .page:
            // The bar shows the first words, so they must say something real at once.
            let opener = "Start with one fitting emoji\(name), then go straight to what stands out."
            let avoid = page.offTopic.map {
                "Don't open with or dwell on other pages' numbers (" + $0 + "); mention one only in passing if it clearly explains this page's numbers. "
            } ?? ""
            return past != nil ? """
            The person opened the \(page.title) page of an earlier day (in your instructions), not today, \
            so focus on that day's \(page.title.lowercased()). Reply in \(lang). Write a short, warm analysis \
            (two to four sentences) of how that day went, with key numbers in **bold**, tied to their main goal if your memory has one. \
            \(opener) End with one short follow-up question. \
            Then, on separate lines, give two short answers they might tap, each as [reply: text], \
            written as the person speaking.
            """ : """
            The person opened the \(page.title) page, so talk only about \(page.focus). \
            \(avoid)\
            Reply in \(lang). \
            Write a short, warm analysis (two to four sentences) of their \(page.title.lowercased()) numbers for today, with key numbers in **bold**, \
            tied to their main goal if your memory has one. \(opener) End with one short follow-up question. \
            Then, on separate lines, give two short answers they might tap, each as [reply: text], \
            written as the person speaking.
            """
        }
    }

    /// The first words of an answer for the bar: plain text, no Markdown marks or tags.
    static func preview(_ raw: String) -> String {
        CoachSheet.visible(raw)
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "#-*• ").union(.whitespaces)) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
