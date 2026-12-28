import Foundation

// MARK: - 30-second epochs
//
// Per-second band records (or live beats) are folded into 30 s epochs, the
// unit sleep scoring has used since Rechtschaffen & Kales. Each epoch keeps
// mean HR, all clean R-R intervals, movement and skin temperature.

public struct Epoch: Hashable, Sendable, Codable {
    public var start: Date
    public var bpm: Double?
    public var rr: [Double]
    /// Mean gravity-removed acceleration (g), nil if unknown.
    public var movement: Double?
    public var steps: Int
    public var skinTemp: Double?
    /// The band's own still/sleep/wake flag (most common in the epoch).
    public var motion: MotionState?
    /// Highest per-second heart rate in the epoch (nil in older files: use bpm).
    public var peakBPM: Double?

    public init(start: Date, bpm: Double?, rr: [Double], movement: Double?, steps: Int, skinTemp: Double?, motion: MotionState?,
                peakBPM: Double? = nil) {
        self.start = start; self.bpm = bpm; self.rr = rr; self.movement = movement
        self.steps = steps; self.skinTemp = skinTemp; self.motion = motion; self.peakBPM = peakBPM
    }

    /// The epoch's top heart rate: the per-second peak when known.
    public var topBPM: Double? { peakBPM ?? bpm }

    /// Average heart rate over epochs as beats per minute of time (harmonic
    /// mean, total beats / total time).
    public static func averageHR(_ epochs: [Epoch]) -> Double? {
        let b = epochs.compactMap(\.bpm).filter { $0 > 0 }
        guard !b.isEmpty else { return nil }
        return Double(b.count) / b.map { 1 / $0 }.reduce(0, +)
    }

    public static let length: TimeInterval = 30

    public static func bucket(_ t: Date) -> Date {
        Date(timeIntervalSince1970: (t.timeIntervalSince1970 / length).rounded(.down) * length)
    }

    /// Folds records into epochs, sorted by time.
    public static func build(from records: [BandRecord]) -> [Epoch] {
        let sorted = records.sorted { $0.time < $1.time }
        let stepsIn = stepIncrements(sorted)
        // In order, so each 30 seconds is one run of records.
        var groups: [(start: Date, records: ArraySlice<BandRecord>)] = []
        var from = 0
        while from < sorted.count {
            let start = bucket(sorted[from].time)
            var to = from + 1
            while to < sorted.count, bucket(sorted[to].time) == start { to += 1 }
            groups.append((start, sorted[from..<to]))
            from = to
        }
        return groups.map { start, g in
            let hrs = g.compactMap(\.bpm).map(Double.init)
            let acc = g.compactMap(\.accel)
            let temps = g.compactMap(\.skinTemp)
            let motions = g.compactMap(\.motion)
            let mode = Dictionary(grouping: motions, by: { $0 }).max { $0.value.count < $1.value.count }?.key
            let steps = stepsIn[start] ?? 0
            return Epoch(start: start,
                         bpm: hrs.isEmpty ? nil : hrs.reduce(0, +) / Double(hrs.count),
                         rr: g.flatMap(\.rr),
                         movement: acc.isEmpty ? nil : acc.reduce(0, +) / Double(acc.count),
                         steps: steps,
                         skinTemp: temps.isEmpty ? nil : temps.reduce(0, +) / Double(temps.count),
                         motion: mode, peakBPM: hrs.max())
        }
    }

    /// The band's step counter is a running u16 that moves in jumps (often several seconds'
    /// worth at once) and restarts when the band does. Each rise is credited to the epoch it
    /// lands in, limited to 4 steps a second since the counter last moved (at most a minute's
    /// worth), or since the last record across a gap in the data, so a glitch can't add
    /// thousands.
    static func stepIncrements(_ sorted: [BandRecord]) -> [Date: Int] {
        var out: [Date: Int] = [:]
        var last: Int?, lastTime: Date?, lastChange: Date?
        for r in sorted {
            guard let s = r.steps else { continue }
            defer { last = s; lastTime = r.time }
            guard let l = last, let lt = lastTime else { lastChange = r.time; continue }
            var rise = s - l
            if rise < 0 { rise = l > 60_000 && s < 5_536 ? s + 65_536 - l : s }   // wrapped, or the band restarted
            guard rise > 0 else { continue }
            let gap = r.time.timeIntervalSince(lt)
            let since = gap > 60 ? min(gap, 7_200) : min(60, max(1, r.time.timeIntervalSince(lastChange ?? lt)))
            out[bucket(r.time), default: 0] += min(rise, Int(4 * since))
            lastChange = r.time
        }
        return out
    }
}
