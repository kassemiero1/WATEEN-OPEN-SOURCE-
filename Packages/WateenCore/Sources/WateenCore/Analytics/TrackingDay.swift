import Foundation

/// WHOOP's day: it starts when you fall asleep and runs until you fall asleep
/// again, and carries the date you woke up on. Staying up past midnight keeps
/// you on the same day until you sleep.
///
/// With no sleep recorded (band off, or awake all night) the day falls back to
/// the calendar, so a missing night never makes one day run for days.
public enum TrackingDay {
    public struct Span: Sendable, Equatable, Hashable, Codable {
        /// The day it belongs to (start of the calendar day you woke on).
        public let label: Date
        /// When you fell asleep the night before (or midnight with no night).
        public let start: Date
        /// When you fell asleep the next night; nil while the day is still going.
        public let end: Date?

        public init(label: Date, start: Date, end: Date?) {
            self.label = label; self.start = start; self.end = end
        }

        /// The end, or now for the day still going.
        public func until(_ now: Date) -> Date { end.map { min($0, now) } ?? now }
    }

    /// Hours after waking before an unslept day falls back to the calendar.
    public static let maxAwakeHours: Double = 22

    /// The main sleep that ended on this calendar day (the longest, if two).
    public static func night(on day: Date, nights: [SleepNight], calendar: Calendar) -> SleepNight? {
        nights.filter { calendar.isDate($0.outOfBed, inSameDayAs: day) }
            .max { $0.asleepMinutes < $1.asleepMinutes }
    }

    /// When the day labelled `day` starts: falling asleep the night before, or midnight.
    public static func start(of day: Date, nights: [SleepNight], calendar: Calendar) -> Date {
        let label = calendar.startOfDay(for: day)
        guard let n = night(on: label, nights: nights, calendar: calendar) else { return label }
        return n.fellAsleep
    }

    /// The day `now` is in.
    public static func current(now: Date, nights: [SleepNight], calendar: Calendar) -> Span {
        let ended = nights.filter { $0.outOfBed <= now }
        let latest = ended.max { $0.outOfBed < $1.outOfBed }
        let label: Date
        if let n = latest, now.timeIntervalSince(n.outOfBed) < maxAwakeHours * 3600 {
            label = calendar.startOfDay(for: n.outOfBed)
        } else {
            label = calendar.startOfDay(for: now)
        }
        return Span(label: label, start: min(now, start(of: label, nights: ended, calendar: calendar)), end: nil)
    }

    /// Any day up to the current one. Days after the current one return nil.
    public static func span(label day: Date, nights: [SleepNight], calendar: Calendar, now: Date) -> Span? {
        let today = current(now: now, nights: nights, calendar: calendar)
        let label = calendar.startOfDay(for: day)
        if label == today.label { return today }
        guard label < today.label, let next = calendar.date(byAdding: .day, value: 1, to: label) else { return nil }
        let start = start(of: label, nights: nights, calendar: calendar)
        let nextStart = next == today.label ? today.start : self.start(of: next, nights: nights, calendar: calendar)
        // A night that started before this day did (a long nap logged as sleep) can't end it early.
        return Span(label: label, start: start, end: max(nextStart, start.addingTimeInterval(3600)))
    }
}
