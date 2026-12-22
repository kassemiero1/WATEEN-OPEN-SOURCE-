import Foundation

// MARK: - Band alerts (buzz the band for Wateen's own alerts)
//
// Pure rules, no Bluetooth: which alert is due right now, given today's data
// and what already buzzed. The app feeds this from the live heart-rate ticks
// and plays the result on the band (cmd 19, always followed by stop, cmd 122).
//
// Patterns only vary the repeat count of the one effect pair seen so far
// ([47, 152]); the band's effect vocabulary isn't public. The band test screen
// lets other effect bytes be tried on the wrist before any become a style.

/// A buzz shape the person can pick per alert.
public enum BuzzStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case single, double, triple, long

    public var id: String { rawValue }

    public var pattern: HapticPattern {
        switch self {
        case .single: HapticPattern(effects: [47, 152], repeats: 0)
        case .double: HapticPattern(effects: [47, 152], repeats: 1)
        case .triple: HapticPattern(effects: [47, 152], repeats: 2)
        case .long: HapticPattern(effects: [47, 152], repeats: 5)
        }
    }

    /// How long to let it play before sending stop (the band can loop
    /// forever on 50.44 if it isn't stopped).
    public var seconds: Double { Double(pattern.repeats) * 0.8 + 1.5 }
}

public enum BandAlertKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case bedtime, stress, strainTarget, workout, lowBattery

    public var id: String { rawValue }

    /// Default buzz, all different so each can be told apart on the wrist.
    public var defaultStyle: BuzzStyle {
        switch self {
        case .bedtime: .long
        case .stress: .double
        case .strainTarget: .triple
        case .workout: .single
        case .lowBattery: .double
        }
    }

    /// The order used when two are due at once (only one buzzes per check).
    static let priority: [BandAlertKind] = [.lowBattery, .bedtime, .stress, .strainTarget, .workout]
}

/// Everything the rules look at, sampled at `now`.
public struct BandAlertInputs: Sendable {
    public var now: Date
    /// Minutes after midnight of tonight's wind-down (30 min before bed).
    public var windDownMinutes: Int?
    /// Today's stress points, oldest first.
    public var stress: [StressPoint]
    public var strain: Double?
    public var strainTarget: ClosedRange<Double>?
    public var workouts: [DetectedWorkout]
    public var battery: Double?
    public var charging: Bool
    /// Inside the person's quiet hours (asleep): nothing buzzes but low battery is held back too.
    public var quiet: Bool

    public init(now: Date, windDownMinutes: Int?, stress: [StressPoint], strain: Double?,
                strainTarget: ClosedRange<Double>?, workouts: [DetectedWorkout],
                battery: Double?, charging: Bool, quiet: Bool) {
        self.now = now; self.windDownMinutes = windDownMinutes; self.stress = stress
        self.strain = strain; self.strainTarget = strainTarget; self.workouts = workouts
        self.battery = battery; self.charging = charging; self.quiet = quiet
    }
}

/// What has already buzzed, so nothing repeats. Saved between launches.
public struct BandAlertMemory: Codable, Equatable, Sendable {
    public var lastFired: [String: Date] = [:]
    /// Start times of workouts already announced.
    public var workoutStarts: [Date] = []
    /// Low battery re-arms once the band is charged above `BandAlertRules.batteryRearm`.
    public var batteryArmed = true
    public var lastAny: Date?

    public init() {}

    func fired(_ k: BandAlertKind) -> Date? { lastFired[k.rawValue] }
}

public enum BandAlertRules {
    public static let stressLevel = 2.0
    /// Every still reading this far back from the latest must be high. Each reading looks 5
    /// minutes back, so this is 10 minutes of high stress, as with the old two 5-minute windows.
    public static let stressSpan: TimeInterval = 5 * 60
    public static let stressCooldown: TimeInterval = 2 * 3600
    public static let batteryLow = 20.0
    public static let batteryRearm = 30.0
    /// A workout is announced only while it's fresh.
    public static let workoutFresh: TimeInterval = 30 * 60
    /// Never two buzzes closer than this.
    public static let spacing: TimeInterval = 60

    /// The one alert to buzz now, if any; updates `memory` when it returns one.
    public static func due(_ x: BandAlertInputs, enabled: Set<BandAlertKind>,
                           memory: inout BandAlertMemory, calendar: Calendar = .current) -> BandAlertKind? {
        // Battery re-arm happens even when nothing may buzz.
        if let b = x.battery, b >= batteryRearm || x.charging { memory.batteryArmed = true }
        guard !x.quiet else { return nil }
        if let last = memory.lastAny, x.now.timeIntervalSince(last) < spacing { return nil }

        for kind in BandAlertKind.priority where enabled.contains(kind) && isDue(kind, x, memory, calendar) {
            memory.lastFired[kind.rawValue] = x.now
            memory.lastAny = x.now
            switch kind {
            case .lowBattery: memory.batteryArmed = false
            case .workout:
                if let w = freshWorkout(x, memory) { memory.workoutStarts = Array((memory.workoutStarts + [w.start]).suffix(20)) }
            default: break
            }
            return kind
        }
        return nil
    }

    static func isDue(_ kind: BandAlertKind, _ x: BandAlertInputs, _ m: BandAlertMemory, _ cal: Calendar) -> Bool {
        let firedToday = m.fired(kind).map { cal.isDate($0, inSameDayAs: x.now) } ?? false
        switch kind {
        case .bedtime:
            guard let wd = x.windDownMinutes, !firedToday else { return false }
            let minute = cal.component(.hour, from: x.now) * 60 + cal.component(.minute, from: x.now)
            // Due during the 15 minutes after wind-down (a late tick still counts).
            let delta = (minute - wd + 1440) % 1440
            return delta < 15
        case .stress:
            if let last = m.fired(.stress), x.now.timeIntervalSince(last) < stressCooldown { return false }
            // Exercise raises it on purpose: only still windows count.
            let scored = x.stress.filter { $0.value != nil && !$0.active }
            guard let latest = scored.last, x.now.timeIntervalSince(latest.time) < 15 * 60 else { return false }
            // A reading a minute: the still ones of the last 5 minutes must reach back that far
            // (a missing minute or two is fine) and all be high.
            let recent = scored.filter { latest.time.timeIntervalSince($0.time) <= stressSpan }
            guard let first = recent.first, latest.time.timeIntervalSince(first.time) >= stressSpan - StressMonitor.step,
                  recent.count >= 4 else { return false }
            return recent.allSatisfy { ($0.value ?? 0) >= stressLevel }
        case .strainTarget:
            guard !firedToday, let s = x.strain, let t = x.strainTarget else { return false }
            return s >= t.lowerBound
        case .workout:
            return freshWorkout(x, m) != nil
        case .lowBattery:
            guard m.batteryArmed, !x.charging, let b = x.battery, b > 0 else { return false }
            return b <= batteryLow
        }
    }

    static func freshWorkout(_ x: BandAlertInputs, _ m: BandAlertMemory) -> DetectedWorkout? {
        x.workouts.last { w in
            x.now.timeIntervalSince(w.end) < workoutFresh
                && !m.workoutStarts.contains { abs($0.timeIntervalSince(w.start)) < 60 }
        }
    }

    /// True when `minute` (after midnight) is inside [start, end), wrapping past midnight.
    public static func inQuietHours(minute: Int, start: Int, end: Int) -> Bool {
        start == end ? false : start < end ? (minute >= start && minute < end) : (minute >= start || minute < end)
    }
}

// MARK: - Learning the band's double-tap

public enum TapLearner {
    /// Event ids that are never a tap (3 = battery report).
    static let ignoredEvents: Set<UInt8> = [3]

    /// A short name for an event or console frame: "event 17", or
    /// "console tap" when the band's console log mentions a tap.
    public static func signature(_ p: WhoopPacket) -> String? {
        switch p.kind {
        case .event:
            return ignoredEvents.contains(p.byte10) ? nil : "event \(p.byte10)"
        case .console:
            guard let text = ConsoleDecoder.text(p)?.lowercased(), text.contains("tap") else { return nil }
            return "console tap"
        default:
            return nil
        }
    }

    /// The signature that showed up at least twice while tapping and never
    /// while still (the most frequent one if several), else nil.
    public static func learn(still: [String], tapping: [String]) -> String? {
        let quiet = Set(still)
        let counts = Dictionary(tapping.filter { !quiet.contains($0) }.map { ($0, 1) }, uniquingKeysWith: +)
        return counts.filter { $0.value >= 2 }.max { a, b in a.value == b.value ? a.key > b.key : a.value < b.value }?.key
    }
}
