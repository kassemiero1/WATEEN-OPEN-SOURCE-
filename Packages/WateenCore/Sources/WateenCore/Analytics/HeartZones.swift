import Foundation

// MARK: - Heart-rate zones (Karvonen, heart-rate reserve)
//
// One method everywhere: a zone is a share of heart-rate reserve (max HR
// minus resting HR), added to resting HR (Karvonen et al. 1957). Zone 1 starts
// at 40 %, then 60, 70, 80 and 90 %: Whoop's published zones ("More
// personalized heart rate zones with WHOOP"). Max HR is the user's own number when set,
// otherwise the highest heart rate the band has seen if it's above the age
// formula, otherwise Tanaka et al. 2001 (208 - 0.7 x age).
// Manual zones: the user can set each zone's lowest bpm instead.

public struct HeartZones: Sendable, Equatable, Codable {
    public static let shares: [Double] = [0.4, 0.6, 0.7, 0.8, 0.9]

    public let restingHR: Double
    public let maxHR: Double
    /// Lowest bpm of zones 1-5, rising.
    public let lowerBounds: [Double]
    public let manual: Bool

    public init(restingHR: Double, maxHR: Double, manualLowerBounds: [Double]? = nil) {
        let rest = max(30, restingHR)
        let top = max(rest + 20, maxHR)
        self.restingHR = rest
        self.maxHR = top
        if let m = manualLowerBounds, m.count == 5, zip(m, m.dropFirst()).allSatisfy({ $0 < $1 }), m[0] > rest, m[4] < top {
            lowerBounds = m
            manual = true
        } else {
            lowerBounds = Self.shares.map { (rest + $0 * (top - rest)).rounded() }
            manual = false
        }
    }

    /// Tanaka 2001.
    public static func ageMax(age: Int) -> Double { (208 - 0.7 * Double(age)).rounded() }

    /// The max HR to use: the user's own, else the highest seen if above the formula, else the formula.
    public static func maxHR(age: Int, userSet: Double?, highestSeen: Double?) -> Double {
        if let u = userSet, u >= 120, u <= 230 { return u }
        let formula = ageMax(age: age)
        // A seen peak only raises max HR a little: single-beat spikes (night 1
        // showed 198) made zones and strain far too low.
        if let h = highestSeen, h > formula, h <= 230 { return min(h, formula + 8).rounded() }
        return formula
    }

    /// Zone index 0-4, or nil below zone 1.
    public func zone(for bpm: Double) -> Int? {
        guard bpm >= lowerBounds[0] else { return nil }
        return lowerBounds.lastIndex { bpm >= $0 }
    }

    /// Share of heart-rate reserve, 0-1.
    public func reserve(_ bpm: Double) -> Double {
        max(0, min(1, (bpm - restingHR) / max(1, maxHR - restingHR)))
    }

    /// Upper bpm of each zone (next zone's lower bound minus one; zone 5 ends at max).
    public var upperBounds: [Double] {
        (0..<5).map { $0 < 4 ? lowerBounds[$0 + 1] - 1 : maxHR }
    }
}
