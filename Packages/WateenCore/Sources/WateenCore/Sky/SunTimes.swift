import Foundation

/// Light across the day, for the sky arc and for circadian features later
/// (morning light, wind-down). All times are computed on device; any may be
/// nil near the poles when the sun never reaches that angle.
public struct SunTimes: Sendable, Equatable {
    /// Civil dawn: sun 6° below the horizon.
    public let firstLight: Date?
    public let sunrise: Date?
    /// Sun 6° above the horizon, morning: end of the soft morning light.
    public let morningGoldenHourEnd: Date?
    public let solarNoon: Date
    /// Sun 6° above the horizon, evening.
    public let eveningGoldenHourStart: Date?
    public let sunset: Date?
    /// Civil dusk: sun 6° below the horizon.
    public let lastLight: Date?

    public init(coordinates: Coordinates, date: DateComponents) {
        let day = SolarDay(coordinates: coordinates, year: date.year!, month: date.month!, day: date.day!)
        func solve(_ depression: Double, _ guess: Double, _ morning: Bool) -> Date? {
            var h: Double? = guess
            for _ in 0..<2 { h = day.time(depression: depression, guess: h ?? guess, beforeNoon: morning) }
            return h.map { day.date(fromLocalMeanHours: $0) }
        }
        var noonH = 12.0
        for _ in 0..<2 { noonH = day.noon(guess: noonH) }

        firstLight = solve(6, 5.5, true)
        sunrise = solve(day.horizonDepression, 6, true)
        morningGoldenHourEnd = solve(-6, 7, true)
        solarNoon = day.date(fromLocalMeanHours: noonH)
        eveningGoldenHourStart = solve(-6, 17, false)
        sunset = solve(day.horizonDepression, 18, false)
        lastLight = solve(6, 18.5, false)
    }

    public var dayLength: TimeInterval? {
        guard let r = sunrise, let s = sunset else { return nil }
        return s.timeIntervalSince(r)
    }

    /// 0 at sunrise, 1 at sunset, outside that range at night. Drives the sun dot on the arc.
    public func dayProgress(at date: Date) -> Double? {
        guard let r = sunrise, let len = dayLength, len > 0 else { return nil }
        return date.timeIntervalSince(r) / len
    }
}

public extension SunTimes {
    static func day(containing date: Date, in timeZone: TimeZone = .current, at coordinates: Coordinates) -> SunTimes {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return SunTimes(coordinates: coordinates, date: cal.dateComponents([.year, .month, .day], from: date))
    }
}
