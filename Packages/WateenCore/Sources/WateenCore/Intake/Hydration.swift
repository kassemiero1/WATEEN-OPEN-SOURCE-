import Foundation

public struct WaterEntry: Hashable, Sendable {
    public var milliliters: Double
    public var time: Date
    public init(milliliters: Double, time: Date) {
        self.milliliters = milliliters
        self.time = time
    }
}

public enum Hydration {
    public static let presets: [Double] = [250, 500, 750]

    /// Total per calendar day for the last `days` days, oldest first, ending with the day containing `today`.
    public static func dailyTotals(_ entries: [WaterEntry], endingOn today: Date, days: Int = 7,
                                   calendar: Calendar = .current) -> [(day: Date, milliliters: Double)] {
        let end = calendar.startOfDay(for: today)
        return (0..<days).reversed().map { offset in
            let start = calendar.date(byAdding: .day, value: -offset, to: end)!
            let next = calendar.date(byAdding: .day, value: 1, to: start)!
            let total = entries.filter { $0.time >= start && $0.time < next }.reduce(0) { $0 + $1.milliliters }
            return (start, total)
        }
    }

    public static func total(_ entries: [WaterEntry], on day: Date, calendar: Calendar = .current) -> Double {
        dailyTotals(entries, endingOn: day, days: 1, calendar: calendar).first?.milliliters ?? 0
    }

    /// Formats 1250 as "1.25 L" and 600 as "600 ml".
    public static func format(_ ml: Double) -> String {
        if ml >= 1000 {
            var s = String(format: "%.2f", ml / 1000)
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
            return s + " L"
        }
        return String(format: "%.0f ml", ml)
    }
}
