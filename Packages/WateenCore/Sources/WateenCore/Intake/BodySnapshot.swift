import Foundation

// MARK: - Latest scores shared with the "Recovery & sleep" widget
//
// Written by the app after each refresh of the band's scores; the widget only
// reads it. Demo numbers are never written.

public struct BodySnapshot: Codable, Sendable, Equatable {
    /// When the scores were worked out; the widget hides them after a day.
    public var date: Date
    public var recovery: Int?
    public var asleepMinutes: Double?
    public var strain: Double?
    public var hrv: Double?
    public var restingHR: Double?
    /// Last night was too short or noisy to score.
    public var notScored: Bool
    public var sleepScore: Int?
    /// Burned today, in kcal.
    public var calories: Double?
    public var streak: Int?
    /// The band's battery in percent.
    public var battery: Int?
    /// Today's Strain target.
    public var targetLow: Double?
    public var targetHigh: Double?
    /// Wateen Age, once revealed, and its distance from the real age.
    public var age: Double?
    public var ageGap: Double?

    public init(date: Date, recovery: Int?, asleepMinutes: Double?, strain: Double?,
                hrv: Double?, restingHR: Double?, notScored: Bool,
                sleepScore: Int? = nil, calories: Double? = nil, streak: Int? = nil, battery: Int? = nil,
                targetLow: Double? = nil, targetHigh: Double? = nil, age: Double? = nil, ageGap: Double? = nil) {
        self.date = date; self.recovery = recovery; self.asleepMinutes = asleepMinutes
        self.strain = strain; self.hrv = hrv; self.restingHR = restingHR; self.notScored = notScored
        self.sleepScore = sleepScore; self.calories = calories; self.streak = streak; self.battery = battery
        self.targetLow = targetLow; self.targetHigh = targetHigh; self.age = age; self.ageGap = ageGap
    }

    public static let key = "body.snapshot"

    public static func load() -> BodySnapshot? {
        guard let data = UserDefaults(suiteName: TodaySnapshot.appGroup)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(BodySnapshot.self, from: data)
    }

    public func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: TodaySnapshot.appGroup)?.set(data, forKey: BodySnapshot.key)
    }

    /// Whether a widget drawn from `old` would look wrong now. Calories and battery move all day,
    /// and iOS allows only so many redraws, so small steps in those don't count.
    public func looksDifferent(from old: BodySnapshot?, calendar: Calendar = .current) -> Bool {
        guard let old, calendar.isDate(old.date, inSameDayAs: date) else { return true }
        func tenth(_ v: Double?) -> Int? { v.map { Int(($0 * 10).rounded()) } }
        func far(_ a: Double?, _ b: Double?, _ step: Double) -> Bool {
            guard let a, let b else { return (a == nil) != (b == nil) }
            return abs(a - b) >= step
        }
        return recovery != old.recovery || sleepScore != old.sleepScore || tenth(strain) != tenth(old.strain) || streak != old.streak
            || hrv?.rounded() != old.hrv?.rounded() || tenth(targetLow) != tenth(old.targetLow) || tenth(age) != tenth(old.age)
            || far(calories, old.calories, 50) || far(battery.map(Double.init), old.battery.map(Double.init), 5)
    }

    /// Scores from today; yesterday's recovery shouldn't read as this morning's.
    public func isToday(_ now: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(date, inSameDayAs: now)
    }

    /// Recovery bands like the app: 67+ high, 34+ medium, else low.
    public var level: RecoveryScore.Level? {
        recovery.map { $0 >= 67 ? .high : $0 >= 34 ? .medium : .low }
    }
}
