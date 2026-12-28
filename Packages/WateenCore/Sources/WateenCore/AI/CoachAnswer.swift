import Foundation

// How the new Coach reads an answer and what it offers to ask (CoachAnswer.kt on Android). Nothing here is sent to the AI.

/// A number of today's that an answer can speak about, and the words that name it.
public enum CoachNumber: CaseIterable, Sendable {
    case sleep, recovery, hrv, restingHR, strain

    // English words stand alone; Arabic ones take prefixes and endings.
    private static let finders: [CoachNumber: NSRegularExpression] = {
        func words(_ english: String, _ arabic: String) -> NSRegularExpression {
            try! NSRegularExpression(pattern: "(?<![a-z])(?:\(english))(?![a-z])|\(arabic)")
        }
        return [.sleep: words("slept|sleep|asleep", "نوم|نمت"),
                .recovery: words("recovery|recovered", "تعاف"),
                .hrv: words("hrv|heart rate variability", "تقلب النبض|تقلب نبضك"),
                .restingHR: words("resting heart rate|resting hr", "نبض الراحة|نبضك وقت الراحة"),
                .strain: words("strain", "إجهاد")]
    }()

    func place(in text: String) -> Int? {
        Self.finders[self]?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.range.location
    }
}

/// A question the opening offers, why it is offered, and the picture beside it.
public struct CoachTopic: Hashable, Sendable {
    public enum Picture: Sendable { case recovery, sleep, stress, caffeine, food, week }
    public let question: String
    public let note: String
    public let picture: Picture
}

public enum CoachAnswer {
    /// The numbers an answer speaks about, in the order it does.
    public static func numbers(_ text: String) -> [CoachNumber] {
        var plain = String.UnicodeScalarView()
        // Without the Arabic vowel marks: تقلّب is تقلب.
        plain.append(contentsOf: text.lowercased().unicodeScalars.filter { !(0x064B...0x0652).contains($0.value) })
        let t = String(plain)
        return CoachNumber.allCases.compactMap { n in n.place(in: t).map { (n, $0) } }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    private static let first = try! NSRegularExpression(pattern: "^([^.!?؟\\n]{3,42}[.!?؟])\\s+(\\S[\\s\\S]*)$")

    /// A short first sentence is the answer's headline; the rest follows it.
    public static func headline(_ paragraph: String) -> (String, String)? {
        guard let m = first.firstMatch(in: paragraph, range: NSRange(paragraph.startIndex..., in: paragraph)),
              let a = Range(m.range(at: 1), in: paragraph), let b = Range(m.range(at: 2), in: paragraph) else { return nil }
        let head = String(paragraph[a])
        guard head.components(separatedBy: "**").count % 2 == 1, !head.contains("(") else { return nil }
        return (head, String(paragraph[b]))
    }

    /// Questions that fit today.
    public static func topics(recovery: Int?, stress: Double?, asleep: Double?, count: Int = 3) -> [CoachTopic] {
        var out: [CoachTopic] = []
        if let r = recovery {
            out.append(r < 34 ? .init(question: "Why is my recovery low today?", note: "Your recovery is low", picture: .recovery)
                : r >= 67 ? .init(question: "How hard should I train today?", note: "Your recovery is high", picture: .recovery)
                : .init(question: "What does my recovery mean today?", note: "Your recovery is in the middle", picture: .recovery))
        }
        if let s = stress, s >= 2 { out.append(.init(question: "How can I calm my body down?", note: "Your stress is high right now", picture: .stress)) }
        if let a = asleep, a < 360 { out.append(.init(question: "I slept badly. What should I do today?", note: "You had a short night", picture: .sleep)) }
        out.append(.init(question: "When should I stop caffeine?", note: "To protect tonight's sleep", picture: .caffeine))
        out.append(.init(question: "What should I eat tonight?", note: "From what you logged today", picture: .food))
        out.append(.init(question: "How was my week?", note: "Your last 7 days", picture: .week))
        return Array(out.prefix(count))
    }
}
