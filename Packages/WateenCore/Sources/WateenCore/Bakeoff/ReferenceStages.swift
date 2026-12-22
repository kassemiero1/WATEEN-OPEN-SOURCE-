import Foundation

// MARK: - Reference sleep stages (Whoop's, from a screenshot or Apple Health)
//
// A stage timeline that Wateen's staging is scored against. From a screenshot,
// the person's own AI reads the segments off Whoop's chart; the person then
// checks and corrects them. Agreement is scored per 30 s epoch, as percent
// agreement and Cohen's kappa (chance-corrected, the usual measure for
// comparing sleep staging, e.g. against polysomnography).

public struct StageSegment: Codable, Hashable, Sendable, Identifiable {
    public var id = UUID()
    public var stage: SleepStage
    public var start: Date
    public var end: Date

    public init(stage: SleepStage, start: Date, end: Date) {
        self.stage = stage; self.start = start; self.end = end
    }

    enum CodingKeys: String, CodingKey { case stage, start, end }
}

public struct ReferenceStages: Codable, Hashable, Sendable, Identifiable {
    public var id: Date { wakeDay }
    /// Start of the day the person woke up on.
    public var wakeDay: Date
    public var segments: [StageSegment]
    /// "screenshot" or "apple-health".
    public var source: String
    public var checked: Bool

    public init(wakeDay: Date, segments: [StageSegment], source: String, checked: Bool = false) {
        self.wakeDay = wakeDay; self.segments = segments.sorted { $0.start < $1.start }
        self.source = source; self.checked = checked
    }

    public var start: Date? { segments.map(\.start).min() }
    public var end: Date? { segments.map(\.end).max() }

    public func minutes(_ s: SleepStage) -> Double {
        segments.filter { $0.stage == s }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) / 60 }
    }
    public var asleepMinutes: Double { minutes(.light) + minutes(.deep) + minutes(.rem) }

    /// The stage at a time, nil outside the timeline.
    public func stage(at t: Date) -> SleepStage? {
        segments.last { $0.start <= t && t < $0.end }?.stage
    }

    /// Instructions for the AI reading a screenshot.
    public static let instructions = """
    You read sleep stage charts (hypnograms) from screenshots of a sleep app. Reply with JSON only, no prose:
    {"segments":[{"stage":"awake|light|deep|rem","start":"HH:mm","end":"HH:mm"}]}
    Rules: list every segment from the first to the last, in time order, with no gaps or overlaps. Use the
    time axis labels to place each segment; estimate to the nearest 5 minutes. Use 24-hour times. "Light"
    may be labelled Light or Core, "deep" may be SWS or Slow wave. If the image is not a sleep stage chart,
    reply {"segments":[]}.
    """

    /// Parses the AI reply. Times after 15:00 belong to the evening before `wakeDay`.
    public static func parse(_ reply: String, wakeDay: Date, calendar: Calendar = .current) -> ReferenceStages? {
        guard let a = reply.firstIndex(of: "{"), let b = reply.lastIndex(of: "}"), a < b,
              let obj = try? JSONSerialization.jsonObject(with: Data(reply[a...b].utf8)) as? [String: Any],
              let list = obj["segments"] as? [[String: Any]] else { return nil }
        let day = calendar.startOfDay(for: wakeDay)
        func time(_ s: String) -> Date? {
            let p = s.split(separator: ":").compactMap { Int($0) }
            guard p.count == 2, (0..<24).contains(p[0]), (0..<60).contains(p[1]) else { return nil }
            let base = p[0] >= 15 ? calendar.date(byAdding: .day, value: -1, to: day)! : day
            return calendar.date(bySettingHour: p[0], minute: p[1], second: 0, of: base)
        }
        func stage(_ s: String) -> SleepStage? {
            switch s.lowercased() {
            case "awake", "wake", "w": .awake
            case "light", "core", "n1", "n2": .light
            case "deep", "sws", "slow wave", "n3": .deep
            case "rem", "r": .rem
            default: nil
            }
        }
        var segs: [StageSegment] = []
        for item in list {
            guard let st = (item["stage"] as? String).flatMap(stage), let s = (item["start"] as? String).flatMap(time),
                  var e = (item["end"] as? String).flatMap(time) else { continue }
            if e <= s { e = e.addingTimeInterval(86400) }
            guard e.timeIntervalSince(s) <= 4 * 3600 else { continue }
            segs.append(StageSegment(stage: st, start: s, end: e))
        }
        guard !segs.isEmpty else { return nil }
        return ReferenceStages(wakeDay: day, segments: segs, source: "screenshot")
    }

    /// From Whoop's own samples in an Apple Health export.
    public static func from(night: SleepNight, calendar: Calendar = .current) -> ReferenceStages {
        var segs: [StageSegment] = []
        for (i, s) in night.stages.enumerated() {
            let t = night.inBed.addingTimeInterval(Double(i) * 30)
            if let last = segs.last, last.stage == s, last.end == t { segs[segs.count - 1].end = t.addingTimeInterval(30) }
            else { segs.append(StageSegment(stage: s, start: t, end: t.addingTimeInterval(30))) }
        }
        return ReferenceStages(wakeDay: calendar.startOfDay(for: night.outOfBed), segments: segs, source: "apple-health", checked: true)
    }
}

public struct StageAgreement: Hashable, Sendable {
    public let epochs: Int
    /// Share of epochs with the same stage (0-1).
    public let agreement: Double
    /// Cohen's kappa (-1 to 1); 0.6+ is usually called substantial.
    public let kappa: Double?

    /// Compares a night's epochs with the reference, where both have a stage.
    public static func score(night: SleepNight, reference: ReferenceStages) -> StageAgreement? {
        var pairs: [(SleepStage, SleepStage)] = []
        for (i, s) in night.stages.enumerated() {
            let t = night.inBed.addingTimeInterval(Double(i) * 30 + 15)
            if let r = reference.stage(at: t) { pairs.append((s, r)) }
        }
        return score(pairs)
    }

    public static func score(_ pairs: [(SleepStage, SleepStage)]) -> StageAgreement? {
        guard pairs.count >= 20 else { return nil }
        let n = Double(pairs.count)
        let same = Double(pairs.filter { $0.0 == $0.1 }.count)
        var expected = 0.0
        for s in SleepStage.allCases {
            let a = Double(pairs.filter { $0.0 == s }.count) / n
            let b = Double(pairs.filter { $0.1 == s }.count) / n
            expected += a * b
        }
        let po = same / n
        let kappa: Double? = expected < 1 ? (po - expected) / (1 - expected) : nil
        return StageAgreement(epochs: pairs.count, agreement: po, kappa: kappa)
    }
}
