import Foundation

// MARK: - Stress (0-3, estimate)
//
// Wateen's own open method. Every minute, over the 5 minutes before it:
//   with beat-to-beat data:
//     stress = 0.5 + (heart rate - resting heart rate) / 30
//                  + (usual ln RMSSD - ln RMSSD now)
//   without it (often during exercise):
//     stress = 0.5 + (heart rate - resting heart rate) / 33
//   kept between 0 and 3.
// "Usual" is the sleeping baseline and resting heart rate is the usual
// sleeping one, the same for every minute, asleep or awake, moving or not.
// Direction from the literature (stress raises HR and lowers HRV: Kim et al.
// 2018). Moving minutes are still marked active so
// alerts and notices can leave them out.
// Bands: 0-0.9 low, 1-1.9 medium, 2-3 high.

public struct StressPoint: Hashable, Sendable, Identifiable, Codable {
    /// The minute this reading belongs to (scored over the 5 minutes ending with it).
    public let time: Date
    /// nil without enough heart-rate data.
    public let value: Double?
    /// You were moving (walking, exercise) in this window.
    public let active: Bool
    public var id: Date { time }
    public init(time: Date, value: Double?, active: Bool) { self.time = time; self.value = value; self.active = active }
    /// When the reading was taken: the minute's end, or now while it is still filling.
    public func readAt(now: Date = .now) -> Date { min(now, time.addingTimeInterval(StressMonitor.step)) }
}

public struct StressDay: Sendable, Equatable, Codable {
    public let points: [StressPoint]
    public init(points: [StressPoint]) { self.points = points }
    public var latest: StressPoint? { points.last { $0.value != nil } }
    /// Minutes with stress 2 or more.
    public var highMinutes: Double { Double(points.filter { ($0.value ?? 0) >= 2 }.count) * StressMonitor.step / 60 }
    public var mediumMinutes: Double { Double(points.filter { ($0.value ?? 0) >= 1 && ($0.value ?? 0) < 2 }.count) * StressMonitor.step / 60 }
    public var lowMinutes: Double { Double(points.filter { ($0.value.map { $0 < 1 } ?? false) }.count) * StressMonitor.step / 60 }
    public var average: Double? { Stats.mean(points.compactMap(\.value)) }
}

public enum StressMonitor {
    /// Each reading looks back this far.
    public static let window: TimeInterval = 300
    /// A reading every minute.
    public static let step: TimeInterval = 60

    public enum Level: String, Sendable { case low, medium, high }
    public static func level(_ v: Double) -> Level { v >= 2 ? .high : v >= 1 ? .medium : .low }

    /// Heart rate this far above resting adds one point (with beat-to-beat data).
    public static let hrStep = 30.0
    /// The same without beat-to-beat data, when heart rate is all there is.
    public static let hrOnlyStep = 33.0
    /// Where a minute at your resting heart rate and usual HRV sits.
    public static let atRest = 0.5

    public static func value(hr: Double, rmssd: Double?, restingHR: Double, baselineLnRMSSD: Double) -> Double {
        let v: Double
        if let rmssd {
            v = atRest + (hr - restingHR) / hrStep + (baselineLnRMSSD - log(max(1, rmssd)))
        } else {
            v = atRest + (hr - restingHR) / hrOnlyStep
        }
        return min(3, max(0, v))
    }

    /// Minutes of high stress in a usual day: the mean of `days`, each one's points up to the
    /// same time of day. Nil until two of them have half an hour of readings.
    public static func typicalHigh(_ days: [[StressPoint]]) -> Double? {
        let read = days.map { StressDay(points: $0.filter { $0.value != nil }) }.filter { Double($0.points.count) * step >= 1800 }
        return read.count < 2 ? nil : Stats.mean(read.map(\.highMinutes))
    }

    /// Points for every minute with data in `epochs` (skip sleep: pass waking epochs only).
    /// Each minute is scored over the 5 minutes ending with it.
    public static func day(_ epochs: [Epoch], restingHR: Double, baselineLnRMSSD: Double) -> StressDay {
        let sorted = epochs.sorted { $0.start < $1.start }
        let minutes = Set(sorted.map { ($0.start.timeIntervalSince1970 / step).rounded(.down) * step }).sorted()
        var lo = 0, hi = 0
        let points = minutes.map { m -> StressPoint in
            let end = m + step, start = end - window
            while lo < sorted.count, sorted[lo].start.timeIntervalSince1970 < start { lo += 1 }
            while hi < sorted.count, sorted[hi].start.timeIntervalSince1970 < end { hi += 1 }
            let g = sorted[lo..<max(lo, hi)]
            let t = Date(timeIntervalSince1970: m)
            let moving = g.contains { ($0.movement ?? 0) > SleepAnalyzer.movementThreshold * 3 } || g.map(\.steps).reduce(0, +) > 30
            let hrs = g.compactMap(\.bpm)
            guard hrs.count >= 4, let hr = Stats.mean(hrs) else { return StressPoint(time: t, value: nil, active: moving) }
            let v = value(hr: hr, rmssd: HRV.rmssd(g.flatMap(\.rr)), restingHR: restingHR, baselineLnRMSSD: baselineLnRMSSD)
            return StressPoint(time: t, value: (v * 10).rounded() / 10, active: moving)
        }
        return StressDay(points: points)
    }
}
