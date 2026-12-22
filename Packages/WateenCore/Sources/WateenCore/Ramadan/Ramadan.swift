import Foundation

// MARK: - Ramadan fasting day
//
// Times are set by the person (suhoor ends / iftar), so Wateen doesn't need
// location or prayer times. Given "now", tells whether the person is fasting,
// how long until iftar or until suhoor ends, and how far through the fast.

public struct FastingDay: Sendable, Equatable {
    public enum State: Sendable, Equatable { case fasting, eating }

    public let state: State
    public let fastStart: Date      // suhoor end for the current/next fast
    public let iftar: Date
    /// Next change: iftar while fasting, suhoor end while eating.
    public let nextChange: Date
    /// 0...1 through the fast; nil while eating.
    public let progress: Double?

    /// suhoorEnd/iftar are minutes after midnight, local time.
    public init(now: Date, suhoorEndMinutes: Int, iftarMinutes: Int, calendar: Calendar = .current) {
        let day = calendar.startOfDay(for: now)
        func at(_ minutes: Int, _ base: Date) -> Date { calendar.date(byAdding: .minute, value: minutes, to: base)! }
        let todayStart = at(suhoorEndMinutes, day)
        let todayIftar = at(iftarMinutes, day)
        if now >= todayStart && now < todayIftar {
            state = .fasting
            fastStart = todayStart
            iftar = todayIftar
            nextChange = todayIftar
            progress = now.timeIntervalSince(todayStart) / todayIftar.timeIntervalSince(todayStart)
        } else {
            state = .eating
            let base = now < todayStart ? day : calendar.date(byAdding: .day, value: 1, to: day)!
            fastStart = at(suhoorEndMinutes, base)
            iftar = at(iftarMinutes, base)
            nextChange = fastStart
            progress = nil
        }
    }

    public var fastLength: TimeInterval { iftar.timeIntervalSince(fastStart) }
}
