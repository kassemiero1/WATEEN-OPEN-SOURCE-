import Foundation

// MARK: - Workout detection
//
// A workout is heart rate at or above 50 % of heart-rate reserve (Karvonen),
// allowing dips of up to 3 minutes; bouts up to 8 minutes apart are one session,
// and a session counts from 12 minutes with a TRIMP of 10 (minTRIMP). Walking vs running is guessed from step
// cadence when the band reports steps. A short session with a quiet stretch in it
// (a short walk, a stop, a walk back) counts only if a part does (active).

public struct DetectedWorkout: Codable, Hashable, Sendable, Identifiable {
    public var id: Date { start }
    public let start: Date
    public let end: Date
    public let avgHR: Double
    public let maxHR: Double
    public let strain: Double
    public let stepsPerMinute: Double?

    public var minutes: Double { end.timeIntervalSince(start) / 60 }

    public var guess: String {
        guard let spm = stepsPerMinute else { return "Workout" }
        return spm >= 140 ? "Run" : spm >= 70 ? "Walk" : "Workout"
    }
}

public enum WorkoutDetector {
    /// Bouts this close together are one session.
    public static let joinGap: TimeInterval = 8 * 60
    /// The least effort (Banister TRIMP) a session needs to be logged by itself, about 4.8 strain
    /// on the standard curve.
    public static let minTRIMP = 10.0

    /// Sessions under this long are checked for a quiet stretch (longer ones can have rests, as lifting does).
    public static let quietCheckMinutes = 30.0
    /// A quiet stretch: 4 minutes with heart rate under 40 % of reserve on average and under 15 steps a minute.
    static let quietEpochs = 8, quietShare = 0.40, quietSteps = 15.0

    /// The part of a short session that is an activity, nil when none is. Two short walks with a
    /// quiet stop between them were joined into one activity; split at the stop, neither is long
    /// enough. In the replay this lost none of WHOOP's activities, from 38 to 43 % of reserve.
    static func active(_ bout: [Epoch], restingHR: Double, maxHR: Double, counts: ([Epoch]) -> Bool) -> [Epoch]? {
        guard let first = bout.first, let last = bout.last else { return nil }
        guard last.start.timeIntervalSince(first.start) + Epoch.length < quietCheckMinutes * 60,
              bout.count >= quietEpochs else { return counts(bout) ? bout : nil }
        let limit = restingHR + quietShare * (maxHR - restingHR)
        var quiet = [Bool](repeating: false, count: bout.count)
        for i in 0...(bout.count - quietEpochs) {
            let w = bout[i..<(i + quietEpochs)]
            let steps = Double(w.reduce(0) { $0 + $1.steps }) / (Double(quietEpochs) * Epoch.length / 60)
            if let hr = Stats.mean(w.compactMap(\.bpm)), hr < limit, steps < quietSteps {
                for k in i..<(i + quietEpochs) { quiet[k] = true }
            }
        }
        guard quiet.contains(true) else { return counts(bout) ? bout : nil }
        var parts: [Range<Int>] = []
        var start: Int?
        for i in bout.indices {
            if quiet[i] {
                if let s = start { parts.append(s..<i); start = nil }
            } else if start == nil { start = i }
        }
        if let s = start { parts.append(s..<bout.count) }
        let good = parts.filter { counts(Array(bout[$0])) }
        guard let a = good.first, let b = good.last else { return nil }
        return Array(bout[a.lowerBound..<b.upperBound])
    }

    public static func detect(_ epochs: [Epoch], restingHR: Double, age: Int, female: Bool,
                              minMinutes: Double = 12, zones: HeartZones? = nil,
                              usualHR: Double? = nil) -> [DetectedWorkout] {
        let hrMax = zones?.maxHR ?? HeartZones.ageMax(age: age)
        let threshold = restingHR + 0.5 * (hrMax - restingHR)
        let e = epochs.sorted { $0.start < $1.start }
        var bouts: [ClosedRange<Int>] = []
        var i = 0
        while i < e.count {
            guard let hr = e[i].bpm, hr >= threshold else { i += 1; continue }
            var j = i, lastHigh = i, dip = 0
            while j + 1 < e.count {
                let next = e[j + 1]
                // A data gap over 3 minutes ends the bout.
                if next.start.timeIntervalSince(e[j].start) > 180 { break }
                if (next.bpm ?? 0) >= threshold { lastHigh = j + 1; dip = 0 } else { dip += 1; if dip > 6 { break } }
                j += 1
            }
            if let prev = bouts.last,
               e[i].start.timeIntervalSince(e[prev.upperBound].start.addingTimeInterval(Epoch.length)) <= joinGap {
                bouts[bouts.count - 1] = prev.lowerBound...lastHigh
            } else {
                bouts.append(i...lastHigh)
            }
            i = lastHigh + 1
        }
        return bouts.compactMap { r in
            func score(_ x: [Epoch]) -> StrainScore {
                StrainScore(epochs: x, restingHR: restingHR, age: age, female: female, zones: zones)
            }
            // Long enough, and hard enough.
            func counts(_ x: [Epoch]) -> Bool {
                guard let a = x.first, let b = x.last else { return false }
                return b.start.timeIntervalSince(a.start) + Epoch.length >= minMinutes * 60 && score(x).trimp >= minTRIMP
            }
            guard let bout = active(Array(e[r]), restingHR: restingHR, maxHR: hrMax, counts: counts) else { return nil }
            let start = bout[0].start, end = bout[bout.count - 1].start.addingTimeInterval(Epoch.length)
            let mins = end.timeIntervalSince(start) / 60
            let hrs = bout.compactMap(\.bpm)
            guard !hrs.isEmpty else { return nil }
            let steps = bout.reduce(0) { $0 + $1.steps }
            // Strain counts from the usual resting HR (see StrainScore.loadPerMinute).
            let s = StrainScore(epochs: bout, restingHR: usualHR ?? restingHR, age: age, female: female, zones: zones)
            return DetectedWorkout(start: start, end: end, avgHR: Epoch.averageHR(bout) ?? hrs.reduce(0, +) / Double(hrs.count),
                                   maxHR: bout.compactMap(\.topBPM).max() ?? hrs.max() ?? 0,
                                   strain: s.strain, stepsPerMinute: steps > 0 ? Double(steps) / mins : nil)
        }
    }
}
