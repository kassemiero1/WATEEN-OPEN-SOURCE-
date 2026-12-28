import Foundation

// MARK: - Wear detection and data quality
//
// The band is treated as off the wrist when there is no heart rate, or when
// skin temperature drops below 28 °C (a band on a table cools to room
// temperature; on the wrist it stays around 31-35 °C). Missing time with no
// records at all (band off, out of range, flat battery) also counts as a gap.
//
// A night is "low quality" when less than 70 % of it has heart rate, or less
// than 25 % of its sleep has usable beat-to-beat data. Such nights are shown,
// but not scored, and do not feed baselines.

public struct WearGap: Hashable, Sendable {
    public let start: Date
    public let end: Date
    public var minutes: Double { end.timeIntervalSince(start) / 60 }
}

public enum Wear {
    public static let offWristTemp = 28.0

    public static func onWrist(_ e: Epoch) -> Bool {
        guard e.bpm != nil else { return false }
        if let t = e.skinTemp, t < offWristTemp { return false }
        return true
    }

    /// Stretches of at least `minMinutes` between `from` and `to` without on-wrist data.
    public static func gaps(_ epochs: [Epoch], from: Date, to: Date, minMinutes: Double = 10) -> [WearGap] {
        let worn = epochs.filter { onWrist($0) && $0.start >= from && $0.start < to }.map(\.start).sorted()
        var out: [WearGap] = []
        var cursor = from
        for t in worn {
            if t.timeIntervalSince(cursor) >= minMinutes * 60 { out.append(WearGap(start: cursor, end: t)) }
            cursor = t.addingTimeInterval(Epoch.length)
        }
        if to.timeIntervalSince(cursor) >= minMinutes * 60 { out.append(WearGap(start: cursor, end: to)) }
        return out
    }

    /// Minutes worn between `from` and `to`.
    public static func wornMinutes(_ epochs: [Epoch], from: Date, to: Date) -> Double {
        Double(epochs.filter { onWrist($0) && $0.start >= from && $0.start < to }.count) * Epoch.length / 60
    }
}

extension SleepNight {
    /// True when the night has too little data to score.
    public var lowQuality: Bool {
        (coverage ?? 1) < 0.7 || (hrvCoverage ?? 1) < 0.25
    }

    /// A short reason, or nil when the data is fine.
    public var qualityNote: String? {
        if let c = coverage, c < 0.7 {
            return "The band had a signal for only \(Int((c * 100).rounded())) % of the night, so this night is not scored."
        }
        if let h = hrvCoverage, h < 0.25 {
            return "Too little beat-to-beat data for HRV (a loose fit, or movement), so this night is not scored."
        }
        return nil
    }
}

extension SleepNight {
    /// A copy with other HRV and resting HR values (bake-off methods).
    public func with(rmssd newRMSSD: Double?, restingHR newRHR: Double?) -> SleepNight {
        SleepNight(inBed: inBed, outOfBed: outOfBed, stages: stages, asleepMinutes: asleepMinutes, efficiency: efficiency,
                   latencyMinutes: latencyMinutes, wakeups: wakeups, minutes: minutes, rmssd: newRMSSD, restingHR: newRHR,
                   skinTemp: skinTemp, source: source, liveOnly: liveOnly, coverage: coverage, hrvCoverage: hrvCoverage,
                   respiratoryRate: respiratoryRate, effortHR: effortHR, skinTempMean: skinTempMean)
    }
}
