import Foundation

// MARK: - Menstrual cycle (from logged period start dates)
//
// Calendar-based until the band adds skin temperature. Average cycle length
// from the last up-to-6 cycles (21-45 days kept, outside that is ignored),
// default 28, or the length you gave in setup. Ovulation estimated 14 days before the next period. Phases:
// menstrual (days 1-5 or the logged length), follicular, ovulation window
// (ovulation day -2...+1), luteal.

public struct CycleModel: Sendable {
    public enum Phase: String, Sendable { case menstrual, follicular, ovulation, luteal
        public var title: String {
            switch self {
            case .menstrual: "Period"
            case .follicular: "Follicular"
            case .ovulation: "Fertile window"
            case .luteal: "Luteal"
            }
        }
    }

    public let starts: [Date]
    public let periodLength: Int
    public let calendar: Calendar
    /// Used until two periods are logged: the length you gave in setup, else 28.
    public let typicalLength: Int

    public init(periodStarts: [Date], periodLength: Int = 5, typicalLength: Int = 28, calendar: Calendar = .current) {
        self.calendar = calendar
        self.typicalLength = min(45, max(21, typicalLength))
        starts = Array(Set(periodStarts.map { calendar.startOfDay(for: $0) })).sorted()
        self.periodLength = periodLength
    }

    public var averageLength: Int {
        let gaps = zip(starts, starts.dropFirst()).compactMap { a, b -> Int? in
            let d = calendar.dateComponents([.day], from: a, to: b).day ?? 0
            return (21...45).contains(d) ? d : nil
        }.suffix(6)
        guard !gaps.isEmpty else { return typicalLength }
        return Int((Double(gaps.reduce(0, +)) / Double(gaps.count)).rounded())
    }

    /// 1-based day of the current cycle, or nil with no logs / future-only logs.
    public func day(on date: Date) -> Int? {
        let d = calendar.startOfDay(for: date)
        guard let last = starts.last(where: { $0 <= d }) else { return nil }
        return (calendar.dateComponents([.day], from: last, to: d).day ?? 0) + 1
    }

    public func nextPeriod(after date: Date) -> Date? {
        guard let last = starts.last(where: { $0 <= calendar.startOfDay(for: date) }) else { return nil }
        // No rolling forward: a late period stays expected on its date (in the past)
        // until a new start is logged.
        return calendar.date(byAdding: .day, value: averageLength, to: last)
    }

    public func phase(on date: Date) -> Phase? {
        guard let day = day(on: date) else { return nil }
        // Past the usual length with no new start logged: still luteal, not "Period".
        if day > averageLength { return .luteal }
        let cycleDay = day
        let ovulation = averageLength - 14
        if cycleDay <= periodLength { return .menstrual }
        if (ovulation - 2)...(ovulation + 1) ~= cycleDay { return .ovulation }
        return cycleDay < ovulation ? .follicular : .luteal
    }
}
