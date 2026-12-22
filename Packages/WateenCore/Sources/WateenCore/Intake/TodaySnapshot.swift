import Foundation

// MARK: - Snapshot shared with the home-screen widget
//
// The app writes this to the shared App Group after every log; the widget only
// reads it, so it never touches the database.

public struct TodaySnapshot: Codable, Sendable, Equatable {
    public var day: Date
    public var kcal: Double
    public var kcalGoal: Double
    public var protein: Double
    public var proteinGoal: Double
    public var waterML: Double
    public var waterGoalML: Double
    /// Caffeine doses from the last 36 hours, so the widget can redraw the decay.
    public var caffeine: [CaffeineDose]
    public var caffeineHalfLife: Double
    public var ramadan: Bool
    public var suhoorEndMinutes: Int
    public var iftarMinutes: Int

    public init(day: Date, kcal: Double, kcalGoal: Double, protein: Double, proteinGoal: Double,
                waterML: Double, waterGoalML: Double, caffeine: [CaffeineDose], caffeineHalfLife: Double,
                ramadan: Bool, suhoorEndMinutes: Int, iftarMinutes: Int) {
        self.day = day; self.kcal = kcal; self.kcalGoal = kcalGoal; self.protein = protein
        self.proteinGoal = proteinGoal; self.waterML = waterML; self.waterGoalML = waterGoalML
        self.caffeine = caffeine; self.caffeineHalfLife = caffeineHalfLife; self.ramadan = ramadan
        self.suhoorEndMinutes = suhoorEndMinutes; self.iftarMinutes = iftarMinutes
    }

    public static var appGroup: String { AppGroup.identifier }
    public static let key = "today.snapshot"

    public static func load() -> TodaySnapshot? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(TodaySnapshot.self, from: data)
    }

    public func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: TodaySnapshot.appGroup)?.set(data, forKey: TodaySnapshot.key)
    }

    /// Totals reset when the widget renders on a later day than the snapshot.
    public func isToday(_ now: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(day, inSameDayAs: now)
    }
}
