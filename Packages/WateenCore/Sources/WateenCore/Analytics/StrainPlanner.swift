import Foundation

/// Today's strain target and "what would this workout add?" (both estimates).
public enum StrainPlanner {
    /// Target range from recovery: higher recovery, harder day. Centre 6…18 on the 0-21 scale.
    public static func target(recovery: Int) -> ClosedRange<Double> {
        let c = 6 + 12 * Double(min(100, max(0, recovery))) / 100
        return max(0, c - 1.5)...min(21, c + 1.5)
    }

    /// Strain after adding `minutes` at the middle of `zone` (0-4) to what's already done today.
    public static func projected(currentTrimp: Double, minutes: Double, zone: Int,
                                 restingHR: Double, maxHR: Double, female: Bool) -> Double {
        let mid = [0.55, 0.65, 0.75, 0.85, 0.95][min(4, max(0, zone))]
        _ = restingHR; _ = maxHR   // TRIMP is per heart-rate reserve, so only the share matters
        let added = minutes * StrainScore.trimpPerMinute(share: mid, female: female)
        return strain(trimp: currentTrimp + added)
    }

    /// Minutes in `zone` needed to reach `goal` strain (nil if already there or out of reach in 4 h).
    public static func minutesToReach(_ goal: Double, currentTrimp: Double, zone: Int, female: Bool) -> Double? {
        guard goal < 21, strain(trimp: currentTrimp) < goal else { return nil }
        let targetTrimp = StrainScore.trimp(forStrain: goal)
        let mid = [0.55, 0.65, 0.75, 0.85, 0.95][min(4, max(0, zone))]
        let m = (targetTrimp - currentTrimp) / StrainScore.trimpPerMinute(share: mid, female: female)
        return m <= 240 ? m : nil
    }

    public static func strain(trimp: Double) -> Double { StrainScore.fromTrimp(trimp) }
}
