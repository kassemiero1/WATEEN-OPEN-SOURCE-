import Foundation

/// Tonight's sleep need in its parts, for the planner and the alarm. It follows the day until
/// bedtime, then stays until `wake`: what the band sees of a night still going can't move the alarm.
/// (TonightNeed.kt on Android.)
public struct TonightNeed: Codable, Equatable, Sendable {
    public struct Parts: Codable, Equatable, Sendable {
        public var base: Double
        /// Hours each part adds (strain, debt) or takes off (nap).
        public var strain: Double, debt: Double, nap: Double
        public var total: Double
        public init(base: Double, strain: Double, debt: Double, nap: Double, total: Double) {
            self.base = base; self.strain = strain; self.debt = debt; self.nap = nap; self.total = total
        }
    }

    public var need: Parts
    public var wake: Date
    public init(need: Parts, wake: Date) { self.need = need; self.wake = wake }

    public var bed: Date { wake.addingTimeInterval(-(need.total * 3600 + 900)) }

    /// With the baseline set now, which may have been changed since. Nil once the night is over.
    public func at(_ now: Date, base: Double) -> Parts? {
        guard now < wake else { return nil }
        var p = need
        p.total = max(SleepDebt.minNeedHours, need.total - need.base + base)
        p.base = base
        return p
    }

    /// `slept`: when the last sleep the band has ended. Less than half an hour ago, it may
    /// still be going (an early night).
    public static func next(_ old: TonightNeed?, need: Parts?, now: Date, wake: Date, slept: Date? = nil) -> TonightNeed? {
        if let old, now < old.wake, now >= old.bed || slept.map({ now.timeIntervalSince($0) < 1800 }) ?? false { return old }
        return need.map { TonightNeed(need: $0, wake: wake) }
    }

    /// Strain, debt and naps say nothing about tonight when the last sleep the band has is more than this old.
    public static let fresh: TimeInterval = 30 * 3600
}
