import Foundation

public struct CaffeineDose: Hashable, Sendable, Codable {
    public var milligrams: Double
    public var time: Date
    public init(milligrams: Double, time: Date) {
        self.milligrams = milligrams
        self.time = time
    }
}

/// Estimates how much caffeine is still in the body: each drink counts in full
/// from the moment it's logged, then halves every `halfLifeHours` (average
/// adult about 5 h, commonly 3 to 7 h). Absorption (the ~45 min rise) is left
/// out on purpose: "I just had 400 mg" should read 400, not 19. This is an
/// estimate, and the UI labels it that way.
public struct CaffeineModel: Sendable {
    public var halfLifeHours: Double

    public init(halfLifeHours: Double = 5) {
        self.halfLifeHours = halfLifeHours
    }

    var eliminationRate: Double { log(2) / halfLifeHours }

    /// How far back drinks still matter: 7 half-lives (under 1% left), at least 36 h.
    public var lookback: TimeInterval { max(36, halfLifeHours * 7) * 3600 }

    /// Milligrams of caffeine in the body at `date` from all doses taken at or before it.
    /// Drinks logged for a later time don't count yet.
    public func amount(at date: Date, doses: [CaffeineDose]) -> Double {
        let ke = eliminationRate
        return doses.reduce(0) { sum, dose in
            let t = date.timeIntervalSince(dose.time) / 3600
            guard t >= 0 else { return sum }
            return sum + dose.milligrams * exp(-ke * t)
        }
    }

    /// Sampled curve for charts.
    public func curve(from start: Date, to end: Date, step: TimeInterval = 600, doses: [CaffeineDose]) -> [CaffeinePoint] {
        guard end > start else { return [] }
        return stride(from: start.timeIntervalSinceReferenceDate, through: end.timeIntervalSinceReferenceDate, by: step).map {
            let t = Date(timeIntervalSinceReferenceDate: $0)
            return CaffeinePoint(time: t, milligrams: amount(at: t, doses: doses))
        }
    }

    /// First time at or after `date` when the level is below `threshold`, counting
    /// only drinks already taken. Returns `date` itself if it is already below.
    public func timeBelow(_ threshold: Double, after date: Date, doses: [CaffeineDose], horizonHours: Double = 48) -> Date? {
        let taken = doses.filter { $0.time <= date }
        let now = amount(at: date, doses: taken)
        if now < threshold { return date }
        // One exponential: solve exactly instead of stepping.
        let hours = log(now / threshold) / eliminationRate
        guard hours <= horizonHours else { return nil }
        return date.addingTimeInterval(hours * 3600 + 1)
    }
}

public struct CaffeinePoint: Hashable, Sendable, Identifiable {
    public let time: Date
    public let milligrams: Double
    public var id: Date { time }

    public init(time: Date, milligrams: Double) {
        self.time = time
        self.milligrams = milligrams
    }
}

/// Common drinks with typical caffeine content (milligrams per serving).
public struct CaffeinePreset: Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let milligrams: Double
    public let symbol: String

    public static let all: [CaffeinePreset] = [
        .init(id: "espresso", name: "Espresso", milligrams: 63, symbol: "cup.and.saucer.fill"),
        .init(id: "coffee", name: "Coffee", milligrams: 95, symbol: "mug.fill"),
        .init(id: "arabic", name: "Arabic coffee", milligrams: 30, symbol: "cup.and.saucer"),
        .init(id: "tea", name: "Tea", milligrams: 47, symbol: "leaf.fill"),
        .init(id: "energy", name: "Energy drink", milligrams: 80, symbol: "bolt.fill"),
        .init(id: "cola", name: "Cola", milligrams: 34, symbol: "takeoutbag.and.cup.and.straw.fill"),
    ]
}
