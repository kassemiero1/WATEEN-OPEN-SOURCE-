import Foundation

/// Today's strain target and "what would this workout add?" (both estimates).
public enum StrainPlanner {
    /// Target range from recovery: higher recovery, harder day. Centre 6…18 on the 0-21 scale.
    public static func target(recovery: Int) -> ClosedRange<Double> {
        let c = 6 + 12 * Double(min(100, max(0, recovery))) / 100
        return max(0, c - 1.5)...min(21, c + 1.5)
    }

    private static func perMinute(_ zone: Int) -> Double {
        StrainScore.loadPerMinute(share: [0.55, 0.65, 0.75, 0.85, 0.95][min(4, max(0, zone))])
    }

    /// Strain after adding `minutes` at the middle of `zone` (0-4) to the load of today so far.
    public static func projected(currentLoad: Double, minutes: Double, zone: Int) -> Double {
        StrainScore.fromLoad(currentLoad + minutes * perMinute(zone))
    }

    /// Minutes in `zone` needed to reach `goal` strain (nil if already there or out of reach in 4 h).
    public static func minutesToReach(_ goal: Double, currentLoad: Double, zone: Int) -> Double? {
        guard goal < 21, StrainScore.fromLoad(currentLoad) < goal else { return nil }
        let m = (StrainScore.load(forStrain: goal) - currentLoad) / perMinute(zone)
        return m <= 240 ? m : nil
    }
}
