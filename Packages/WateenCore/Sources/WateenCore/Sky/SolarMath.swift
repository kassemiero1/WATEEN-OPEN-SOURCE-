import Foundation

/// A place on Earth. Elevation is optional and only nudges sunrise/sunset.
public struct Coordinates: Codable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var elevation: Double

    public init(latitude: Double, longitude: Double, elevation: Double = 0) {
        self.latitude = latitude
        self.longitude = longitude
        self.elevation = elevation
    }
}

/// Low-precision solar ephemeris (accurate to about a minute between 1950 and 2050),
/// the same model used by the NOAA low-precision formulas. Everything runs on device.
enum SolarMath {
    static func dtr(_ d: Double) -> Double { d * .pi / 180 }
    static func rtd(_ r: Double) -> Double { r * 180 / .pi }
    static func fixAngle(_ a: Double) -> Double { a - 360 * (a / 360).rounded(.down) }
    static func fixHour(_ h: Double) -> Double { h - 24 * (h / 24).rounded(.down) }

    /// Julian date at 0h UT for a civil (Gregorian) date.
    static func julianDate(year: Int, month: Int, day: Int) -> Double {
        var y = Double(year), m = Double(month)
        if m <= 2 { y -= 1; m += 12 }
        let a = (y / 100).rounded(.down)
        let b = 2 - a + (a / 4).rounded(.down)
        return (365.25 * (y + 4716)).rounded(.down) + (30.6001 * (m + 1)).rounded(.down) + Double(day) + b - 1524.5
    }

    /// Declination (degrees) and equation of time (hours) for a Julian date.
    static func sunPosition(_ jd: Double) -> (declination: Double, equationOfTime: Double) {
        let d = jd - 2451545.0
        let g = fixAngle(357.529 + 0.98560028 * d)
        let q = fixAngle(280.459 + 0.98564736 * d)
        let l = fixAngle(q + 1.915 * sin(dtr(g)) + 0.020 * sin(dtr(2 * g)))
        let e = 23.439 - 0.00000036 * d
        let ra = fixHour(rtd(atan2(cos(dtr(e)) * sin(dtr(l)), cos(dtr(l)))) / 15)
        let eqt = q / 15 - ra
        let decl = rtd(asin(sin(dtr(e)) * sin(dtr(l))))
        return (decl, eqt)
    }
}

/// Solves sun events for one civil date at one place. Times are hours of
/// local mean time (longitude-based), converted to absolute `Date`s at the end.
struct SolarDay {
    let coordinates: Coordinates
    let year: Int, month: Int, day: Int
    private let jd: Double

    init(coordinates: Coordinates, year: Int, month: Int, day: Int) {
        self.coordinates = coordinates
        self.year = year; self.month = month; self.day = day
        jd = SolarMath.julianDate(year: year, month: month, day: day) - coordinates.longitude / (15 * 24)
    }

    /// Solar noon, in local mean hours.
    func noon(guess: Double = 12) -> Double {
        let eqt = SolarMath.sunPosition(jd + guess / 24).equationOfTime
        return SolarMath.fixHour(12 - eqt)
    }

    /// Time when the sun is `depression` degrees below the horizon (negative = above).
    /// `beforeNoon` picks the morning event. Returns nil when the sun never gets there.
    func time(depression: Double, guess: Double, beforeNoon: Bool) -> Double? {
        let lat = SolarMath.dtr(coordinates.latitude)
        let decl = SolarMath.dtr(SolarMath.sunPosition(jd + guess / 24).declination)
        let x = (-sin(SolarMath.dtr(depression)) - sin(decl) * sin(lat)) / (cos(decl) * cos(lat))
        guard x >= -1, x <= 1 else { return nil }
        let t = SolarMath.rtd(acos(x)) / 15
        let n = noon(guess: guess)
        return beforeNoon ? n - t : n + t
    }

    /// Degrees below the horizon at which the sun's upper limb touches it,
    /// including refraction and a small elevation correction.
    var horizonDepression: Double { 0.833 + 0.0347 * max(0, coordinates.elevation).squareRoot() }

    /// Converts local mean hours into an absolute instant.
    func date(fromLocalMeanHours hours: Double) -> Date {
        var c = DateComponents()
        c.year = year; c.month = month; c.day = day
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let midnightUTC = cal.date(from: c)!
        let utcHours = hours - coordinates.longitude / 15
        return midnightUTC.addingTimeInterval(utcHours * 3600)
    }
}
