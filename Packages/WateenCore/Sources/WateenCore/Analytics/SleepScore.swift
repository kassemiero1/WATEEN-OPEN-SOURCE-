import Foundation

// MARK: - Sleep score (estimate)
//
// Three parts, each 0-100, shown separately so the score is never a black box:
//   Hours:       asleep / need, capped at 100.
//   Regularity:  WHOOP's sleep consistency: was
//                each minute of the day before waking spent the same way, asleep or
//                awake, as on each of the 4 days before it. Naps count.
//   Efficiency:  asleep / in bed.
// Score: WhoopTuning.sleepScore, an S-curve of hours against need plus a little for
// regularity and efficiency.
// The shape and weights are WhoopTuning.current's: these by default, retuned
// to each Whoop export the person imports.

public struct SleepScore: Sendable, Equatable {
    public let hours: Double
    public let regularity: Double?
    public let efficiency: Double
    public let score: Int?

    public enum Band: String, Sendable { case good, fair, low }

    /// - Parameters:
    ///   - previous: earlier sleeps; the last 4 days before this one count, more does no harm.
    ///   - naps: naps in those days and before this night.
    public init(night: SleepNight, previous: [SleepNight], needHours: Double, naps: [Nap] = []) {
        guard needHours > 0, night.asleepMinutes > 0 else {
            hours = 0; regularity = nil; efficiency = 0; score = nil; return
        }
        hours = min(100, night.asleepMinutes / 60 / needHours * 100)
        efficiency = min(100, max(0, night.efficiency * 100))
        regularity = SleepConsistency.percent(of: night, previous: previous, naps: naps)
        score = Int(Self.combine(hours: hours, regularity: regularity, efficiency: efficiency).rounded())
    }

    /// The score from its three parts (see the note at the top).
    public static func combine(hours h: Double, regularity r: Double?, efficiency e: Double) -> Double {
        WhoopTuning.current.sleepScore(hours: h, regularity: r, efficiency: e)
    }

    public var band: Band? {
        guard let score else { return nil }
        return score >= 85 ? .good : score >= 70 ? .fair : .low
    }

    /// Mean distance in minutes between a clock time and earlier clock times (wrapping at midnight).
    static func distance(_ t: Date, _ others: [Date], calendar: Calendar = .current) -> Double {
        func m(_ d: Date) -> Double {
            let c = calendar.dateComponents([.hour, .minute], from: d)
            return Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
        }
        let x = m(t)
        let diffs = others.map { o -> Double in
            let d = abs(x - m(o)).truncatingRemainder(dividingBy: 1440)
            return min(d, 1440 - d)
        }
        return diffs.reduce(0, +) / Double(max(1, diffs.count))
    }
}

// MARK: - Sleep consistency

/// How alike the days are, minute by minute: the 24 hours up to waking next to each of the
/// 4 days before them, as the share of minutes spent the same way (asleep or awake; naps
/// count as sleep). A day earlier counts 0.7 as much each step back, and the share is cubed.
///
/// The minute-by-minute comparison is the Sleep Regularity Index's (Phillips et al. 2017).
/// Real minutes, not clock times, so it needs
/// no time zone. A day with no sleep recorded is left out.
public enum SleepConsistency {
    public static let days = 4
    static let fade = 0.7, power = 3.0

    /// 0-100; nil when none of the 4 days before has a recorded sleep.
    public static func percent(of night: SleepNight, previous: [SleepNight], naps: [Nap] = []) -> Double? {
        percent(sleeps: (previous + [night]).map { ($0.fellAsleep, $0.outOfBed) } + naps.filter { $0.end <= night.outOfBed }.map { ($0.start, $0.end) },
                wake: night.outOfBed)
    }

    public static func percent(sleeps: [(from: Date, to: Date)], wake: Date) -> Double? {
        func minute(_ d: Date) -> Int { Int((d.timeIntervalSinceReferenceDate / 60).rounded(.down)) }
        let day = 1440, end = minute(wake), first = end - day * (days + 1)
        var asleep = [Bool](repeating: false, count: day * (days + 1))
        for s in sleeps {
            let a = max(0, minute(s.from) - first), b = min(asleep.count, minute(s.to) - first)
            if a < b { for i in a..<b { asleep[i] = true } }
        }
        let today = day * days
        var sum = 0.0, weights = 0.0, weight = 1.0
        for back in 1...days {
            let from = today - day * back
            var same = 0, any = false
            for i in 0..<day {
                if asleep[from + i] { any = true }
                if asleep[from + i] == asleep[today + i] { same += 1 }
            }
            if any { sum += weight * Double(same) / Double(day); weights += weight }
            weight *= fade
        }
        return weights > 0 ? 100 * pow(sum / weights, power) : nil
    }
}

// MARK: - Sleep debt

public enum SleepDebt {
    /// Sleep debt carried into tonight, in hours, counting naps.
    ///
    /// It doesn't pile up nights directly,
    /// but a short night raises the next night's need, so it carries a little.
    /// `strainOfDay` (start of day -> that
    /// day's strain) adds the strain part when known. `count` is kept for callers.
    public static func hours(nights: [SleepNight], needHours: Double, naps: [Nap] = [], count: Int = 7,
                             strainOfDay: ((Date) -> Double?)? = nil) -> Double {
        guard count > 0, !nights.isEmpty else { return 0 }
        let sorted = nights.sorted { $0.outOfBed < $1.outOfBed }
        let chain = sorted.suffix(4)
        var prevWake: Date? = sorted.dropLast(chain.count).last?.outOfBed
        var debt = 0.0
        for n in chain {
            let strainDay = Calendar.current.startOfDay(for: prevWake ?? n.inBed.addingTimeInterval(-12 * 3600))
            let strain = strainOfDay?(strainDay).map(SleepNeed.strainHours) ?? 0
            let from = prevWake ?? n.inBed.addingTimeInterval(-86400)
            let napHours = naps.filter { $0.start >= from && $0.end <= n.inBed }.map(\.asleepMinutes).reduce(0, +) / 60
            // Naps come off each night's need in full (as NightNeed.lessNap).
            let need = max(minNeedHours, needHours + strain + debt - napHours)
            debt = carried(need: need, slept: n.asleepMinutes / 60)
            prevWake = n.outOfBed
        }
        return debt
    }

    /// Nights of an extra hour needed to pay it back (rounded up).
    public static let maxHours = 127.0 / 60

    /// The debt one night leaves, hours: part of the shortfall, less of it after a very short night.
    public static func carried(need: Double, slept: Double) -> Double {
        let short = max(0, need - slept)
        return min(maxHours, short * (slept < 0.57 * need ? 0.5 : 9.0 / 14))
    }
    /// The lowest a night's need goes, however long the naps before it.
    public static let minNeedHours = 1.0

    public static func nightsToRepay(_ debt: Double, extraPerNight: Double = 1) -> Int {
        debt <= 0.25 ? 0 : Int((debt / extraPerNight).rounded(.up))
    }
}

// MARK: - Naps

public struct Nap: Codable, Hashable, Sendable {
    public let start: Date
    public let end: Date
    /// Minutes asleep between the two; nil: all of them.
    public let asleep: Double?
    public var minutes: Double { end.timeIntervalSince(start) / 60 }
    /// What comes off the sleep need: WHOOP takes a nap's minutes asleep, not its length.
    public var asleepMinutes: Double { asleep ?? minutes }
    public init(start: Date, end: Date, asleep: Double? = nil) { self.start = start; self.end = end; self.asleep = asleep }
}

public enum NapDetector {
    /// A daytime sleep of `minMinutes` to 4.5 hours in bed in `epochs` (after the main night), if any.
    ///
    /// 45 minutes (was 20 for the day's longest): shorter still spells were never naps in the
    /// WHOOP export this was checked against.
    public static func detect(_ epochs: [Epoch], minMinutes: Double = 45) -> Nap? {
        guard let n = SleepAnalyzer.analyze(epochs, minHours: 1.0 / 3) else { return nil }
        let asleep = n.asleepMinutes
        // Up to 4.5 h in bed.
        guard asleep >= minMinutes, n.outOfBed.timeIntervalSince(n.inBed) <= 4.5 * 3600 else { return nil }
        return Nap(start: n.fellAsleep, end: n.outOfBed, asleep: asleep)
    }

    /// Epochs the band sent movement for. Each second reaches the phone twice: at once as a
    /// live beat with no movement, and later in the band's history, with it. Until the history
    /// came, "no movement known" read as lying still, so sitting awake could show as a nap.
    static func measured(_ epochs: [Epoch]) -> [Epoch] {
        epochs.filter { $0.motion != nil || $0.movement != nil }
    }

    /// Every nap in `epochs`, oldest first: the longest, then more before and after it
    /// (half an hour clear of it). Only where the band sent movement (see `measured`).
    public static func all(_ epochs: [Epoch]) -> [Nap] { search(measured(epochs), depth: 0) }

    private static func search(_ epochs: [Epoch], depth: Int) -> [Nap] {
        guard depth <= 3, epochs.count >= 40, let n = detect(epochs) else { return [] }
        let before = epochs.filter { $0.start < n.start.addingTimeInterval(-1800) }
        let after = epochs.filter { $0.start > n.end.addingTimeInterval(1800) }
        return search(before, depth: depth + 1) + [n] + search(after, depth: depth + 1)
    }

    /// Minutes of band history needed after a nap before it is shown.
    public static let settleMinutes = 15.0

    /// The naps that are over: a nap shows once you're up, never while it may still be going.
    /// Checked by replaying records in the order they reached the phone.
    public static func finished(_ epochs: [Epoch]) -> [Nap] {
        let known = measured(epochs)
        guard let last = known.map(\.start).max()?.addingTimeInterval(Epoch.length) else { return [] }
        return search(known, depth: 0).filter { last.timeIntervalSince($0.end) >= settleMinutes * 60 }
    }
}

// MARK: - Main sleep or nap

/// Which saved sleeps are nights and which are long naps, for the sleep need.
///
/// WHOOP goes back and calls a long sleep a nap when a longer one comes soon before or after
/// it: its minutes come off the next need and it leaves no debt. Of two sleeps under 12 hours
/// apart, the shorter is the nap; any limit from 9.6 to 14 hours gave WHOOP's own labels in the
/// export it was checked against. Saved nights aren't changed and each day still shows its sleep.
public enum MainSleep {
    public static let apartHours = 12.0

    /// `mains` oldest first; `naps` the sleeps that count as naps instead.
    public static func split(_ nights: [SleepNight]) -> (mains: [SleepNight], naps: [SleepNight]) {
        var mains = nights.sorted { $0.outOfBed < $1.outOfBed }
        var naps: [SleepNight] = []
        while true {
            var shortest: Int?
            for i in mains.indices.dropFirst()
            where mains[i].inBed.timeIntervalSince(mains[i - 1].outOfBed) < apartHours * 3600 {
                for k in [i - 1, i] where shortest.map({ mains[k].asleepMinutes < mains[$0].asleepMinutes }) ?? true {
                    shortest = k
                }
            }
            guard let s = shortest else { break }
            naps.append(mains.remove(at: s))
        }
        return (mains, naps.sorted { $0.outOfBed < $1.outOfBed })
    }
}

extension SleepNight {
    /// This sleep as a nap: its minutes asleep, as WHOOP takes a nap off the need.
    public var asNap: Nap { Nap(start: fellAsleep, end: fellAsleep.addingTimeInterval(asleepMinutes * 60)) }
}
