import Foundation
import UIKit
import WateenCore

/// A habit you answer yes or no about each day, with an optional follow-up.
struct Habit: Codable, Hashable, Identifiable {
    enum FollowUp: String, Codable { case none, time, count }
    enum Group: String, Codable, CaseIterable {
        case food = "Food and drink", sleep = "Sleep and evening", body = "Body and health", mind = "Mind and work", life = "Life and travel", custom = "Your own"
    }
    var id: String
    var title: String
    var question: String
    var group: Group
    var followUp: FollowUp = .none
    /// Shown only to women (cycle-related).
    var womenOnly = false

    static let library: [Habit] = [
        Habit(id: "caffeine", title: "Caffeine", question: "Did you have coffee, tea or energy drinks?", group: .food, followUp: .count),
        Habit(id: "late-meal", title: "Late meal", question: "Did you eat within 3 hours of bed?", group: .food, followUp: .time),
        Habit(id: "heavy-dinner", title: "Heavy dinner", question: "Was dinner big or heavy (kabsa, mandi, fast food)?", group: .food),
        Habit(id: "sweets-late", title: "Sweets at night", question: "Did you have sweets or sugary drinks in the evening?", group: .food),
        Habit(id: "shisha", title: "Shisha", question: "Did you smoke shisha?", group: .food, followUp: .time),
        Habit(id: "smoking", title: "Cigarettes", question: "Did you smoke cigarettes or vape?", group: .food, followUp: .count),
        Habit(id: "alcohol", title: "Alcohol", question: "Did you drink alcohol?", group: .food, followUp: .count),
        Habit(id: "water-goal", title: "Enough water", question: "Did you drink enough water?", group: .food),
        Habit(id: "fasting", title: "Fasting", question: "Did you fast?", group: .food),
        Habit(id: "screens-bed", title: "Phone in bed", question: "Did you use your phone or screen in bed?", group: .sleep),
        Habit(id: "nap", title: "Nap", question: "Did you nap during the day?", group: .sleep, followUp: .time),
        Habit(id: "qiyam", title: "Up at night", question: "Did you wake for Qiyam, suhoor or a late prayer?", group: .sleep),
        Habit(id: "late-sleep", title: "Late night", question: "Did you go to bed after 1 AM?", group: .sleep),
        Habit(id: "fajr-sleep", title: "Sleep after Fajr", question: "Did you go back to sleep after Fajr?", group: .sleep),
        Habit(id: "child-woke", title: "Woken by a child", question: "Did a child wake you at night?", group: .sleep),
        Habit(id: "read-bed", title: "Read in bed", question: "Did you read before sleep?", group: .sleep),
        Habit(id: "dark-room", title: "Dark, cool room", question: "Was your bedroom dark and cool?", group: .sleep),
        Habit(id: "late-workout", title: "Late workout", question: "Did you train within 3 hours of bed?", group: .body),
        Habit(id: "outdoors", title: "Time outdoors", question: "Did you spend time outside in daylight?", group: .body),
        Habit(id: "sick", title: "Feeling sick", question: "Did you feel ill or run down?", group: .body),
        Habit(id: "sore", title: "Sore muscles", question: "Were your muscles sore?", group: .body),
        Habit(id: "joint-pain", title: "Joint or back pain", question: "Did your joints or back hurt?", group: .body),
        Habit(id: "stretching", title: "Stretching", question: "Did you stretch?", group: .body),
        Habit(id: "headache", title: "Headache", question: "Did you have a headache?", group: .body),
        Habit(id: "medication", title: "Medication", question: "Did you take any medication?", group: .body),
        Habit(id: "supplements", title: "Supplements", question: "Did you take supplements (magnesium, vitamin D…)?", group: .body),
        Habit(id: "sauna", title: "Sauna or hot bath", question: "Did you use a sauna or have a hot bath?", group: .body),
        Habit(id: "stressful-day", title: "Stressful day", question: "Was it a stressful day?", group: .mind),
        Habit(id: "work-late", title: "Worked late", question: "Did you work late into the evening?", group: .mind),
        Habit(id: "exams", title: "Studying hard", question: "Did you have an exam or a long study day?", group: .mind),
        Habit(id: "meditation", title: "Breathing or meditation", question: "Did you do breathing or meditation?", group: .mind),
        Habit(id: "social", title: "Time with people", question: "Did you spend good time with family or friends?", group: .mind),
        Habit(id: "gaming", title: "Late gaming", question: "Did you play games late at night?", group: .mind),
        Habit(id: "travel", title: "Travel", question: "Did you travel?", group: .life),
        Habit(id: "long-drive", title: "Long drive", question: "Did you drive for more than an hour?", group: .life),
        Habit(id: "hot-day", title: "Very hot day", question: "Were you out in strong heat?", group: .life),
        Habit(id: "period", title: "Period", question: "Are you on your period?", group: .body, womenOnly: true),
        Habit(id: "cramps", title: "Cramps", question: "Did you have period cramps?", group: .body, womenOnly: true),
        Habit(id: "bloating", title: "Bloating", question: "Did you feel bloated?", group: .body, womenOnly: true),
        Habit(id: "mood-swings", title: "Mood swings", question: "Did you have mood swings?", group: .mind, womenOnly: true),
    ]

    static let defaults: [String] = ["caffeine", "late-meal", "screens-bed", "nap", "stressful-day", "late-workout"]
}

/// One day's answers.
struct JournalDay: Codable, Hashable {
    struct Answer: Codable, Hashable {
        var yes: Bool
        var time: Date?
        var count: Int?
    }
    var day: Date
    var answers: [String: Answer] = [:]
    var notes: String = ""
}

/// Saved as one JSON file (separate in demo mode), plus the chosen habits.
@MainActor
final class JournalStore: ObservableObject {
    static let shared = JournalStore()

    @Published private(set) var days: [Date: JournalDay] = [:]
    @Published var selected: [String] {
        didSet { UserDefaults.standard.set(selected, forKey: "journal.habits") }
    }
    @Published var custom: [Habit] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(custom), forKey: "journal.custom") }
    }

    private var url: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent(DemoMode.isOn ? "journal-demo.json" : "journal.json")
    }

    private init() {
        selected = UserDefaults.standard.stringArray(forKey: "journal.habits") ?? Habit.defaults
        custom = SafeDefaults.list(of: Habit.self, forKey: "journal.custom")
        load()
        // Opened while the phone was locked: read it once it's unlocked.
        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                               object: nil, queue: .main) { _ in
            Task { @MainActor in JournalStore.shared.retry() }
        }
    }

    /// False while the file is there but can't be read (the phone is locked): nothing is
    /// saved over it until it can be (see SafeFile).
    private var readable = false

    func load() {
        days = [:]
        readUnder([:])
    }

    /// Reads the file; days changed meanwhile (`mine`) win.
    private func readUnder(_ mine: [Date: JournalDay]) {
        let list = SafeFile.listToChange(of: JournalDay.self, at: url)
        readable = list != nil
        guard let list else { return }
        days = Dictionary(list.map { (Fmt.calendar.startOfDay(for: $0.day), $0) }, uniquingKeysWith: { a, _ in a })
            .merging(mine) { _, new in new }
    }

    private func retry() {
        guard !readable else { return }
        let mine = days
        readUnder(mine)
        if !mine.isEmpty { write() }
    }

    private func write() {
        guard readable else { return }
        SafeFile.save(days.values.sorted { $0.day < $1.day }, to: url)
    }

    var allHabits: [Habit] { Habit.library + custom }

    func habit(_ id: String) -> Habit? { allHabits.first { $0.id == id } }

    var active: [Habit] { selected.compactMap(habit) }

    func day(_ d: Date) -> JournalDay {
        let key = Fmt.calendar.startOfDay(for: d)
        return days[key] ?? JournalDay(day: key)
    }

    func save(_ day: JournalDay) {
        let key = Fmt.calendar.startOfDay(for: day.day)
        var d = day; d.day = key
        retry()
        days[key] = d
        write()
        Achievements.shared.refresh()
    }

    func toggle(_ id: String) {
        if let i = selected.firstIndex(of: id) { selected.remove(at: i) } else { selected.append(id) }
    }

    // MARK: The morning's journal

    static let morningKey = "journal.morning", askedKey = "journal.asked", pickedKey = "journal.picked"

    /// You've chosen habits yourself, or answered some, so what's there stays.
    var started: Bool {
        UserDefaults.standard.stringArray(forKey: "journal.habits") != nil || days.values.contains { !$0.answers.isEmpty }
    }

    /// Whether it opens by itself now, asking about yesterday.
    func due(now: Date = .now, woke: Date?) -> Bool {
        let d = UserDefaults.standard, cal = Fmt.calendar
        guard readable, d.object(forKey: Self.morningKey) as? Bool ?? true, !d.bool(forKey: TodaySection.journalKey) else { return false }
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: now))!
        return MorningJournal.due(now: now, woke: woke, asked: d.object(forKey: Self.askedKey) as? Date,
                                  answered: !(days[yesterday]?.answers.isEmpty ?? true), started: !days.isEmpty, calendar: cal)
    }
    func asked(_ now: Date = .now) { UserDefaults.standard.set(now, forKey: Self.askedKey) }

    /// The habits that suit this person. The region is the phone's own setting; Wateen doesn't look up where you are.
    var picks: [JournalPicks.Pick] {
        let d = UserDefaults.standard
        let woman = (d.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue
        let level = ActivityLevel(rawValue: d.string(forKey: SettingsKey.activity) ?? "")
        return JournalPicks.of(JournalPicks.About(
            age: SettingsKey.age, woman: woman,
            region: JournalPicks.region(zone: TimeZone.current.identifier, country: Locale.current.region?.identifier ?? ""),
            month: Fmt.calendar.component(.month, from: .now),
            cycle: d.bool(forKey: SettingsKey.featureCycle), ramadan: RamadanSchedule.isActive(),
            caffeine: d.object(forKey: SettingsKey.featureCaffeine) as? Bool ?? true,
            active: level == .active || level == .veryActive))
    }

    func addCustom(_ title: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let h = Habit(id: "custom-" + UUID().uuidString.prefix(8), title: t, question: t, group: .custom)
        custom.append(h)
        selected.append(h.id)
    }

    /// Answers by day for the pattern engine.
    var answersForPatterns: [Date: [String: Bool]] {
        days.mapValues { $0.answers.mapValues(\.yes) }
    }

    /// Days in a row (ending today or yesterday) with at least one answer.
    var streak: Int {
        let cal = Fmt.calendar
        var d = cal.startOfDay(for: .now)
        if days[d]?.answers.isEmpty ?? true { d = cal.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while let j = days[d], !j.answers.isEmpty { n += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }
        return n
    }

    /// Instructions for the AI quick log: return JSON {"habit-id": {"yes": true, "time": "HH:mm", "count": 2}}.
    func aiInstructions() -> String {
        let list = active.map { "- \($0.id): \($0.question)" }.joined(separator: "\n")
        return """
        You turn a short description of someone's day into journal answers. Habits (id: question):
        \(list)
        Reply with ONLY a JSON object. Keys are habit ids that the text clearly answers; leave out anything not mentioned.
        Each value: {"yes": true|false, "time": "HH:mm" (24 h, only if a time is given), "count": number (only if an amount is given)}.
        The text may be in English or Arabic (including Saudi dialect).
        """
    }

    /// Parses the AI reply onto a day.
    static func apply(reply: String, to day: inout JournalDay) -> Int {
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"),
              let data = String(reply[start...end]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return 0 }
        var n = 0
        for (id, v) in obj {
            guard let a = v as? [String: Any], let yes = a["yes"] as? Bool else { continue }
            var ans = JournalDay.Answer(yes: yes)
            if let t = a["time"] as? String {
                let p = t.split(separator: ":").compactMap { Int($0) }
                if p.count == 2 { ans.time = Fmt.calendar.date(bySettingHour: p[0], minute: p[1], second: 0, of: day.day) }
            }
            if let c = a["count"] as? Int { ans.count = c } else if let c = a["count"] as? Double { ans.count = Int(c) }
            day.answers[id] = ans
            n += 1
        }
        return n
    }
}
