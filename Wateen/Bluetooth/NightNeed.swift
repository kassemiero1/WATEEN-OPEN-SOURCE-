import Foundation
import WateenCore

/// One night's sleep need, worked out the way Whoop does (see SleepNeed):
/// your baseline, plus the strain of the day before, plus the sleep debt carried
/// in (chained over the nights before), minus any nap that day. Today's sleep %
/// and every past day use the need of the night being scored, never tonight's.
struct NightNeed: Sendable, Equatable {
    let base: Double
    /// Hours each part adds (strain, debt) or takes off (nap).
    let strain: Double
    let debt: Double
    let nap: Double
    /// The need, naps taken off.
    let total: Double

    /// - Parameters:
    ///   - strain: the day before's strain.
    ///   - before: nights before this one (the debt chains through the last 4).
    ///   - strainOfDay: start of a day -> that day's strain, for the debt chain.
    ///   - napMinutes: minutes napped between the night before and this one.
    ///   - chainNaps: naps between the nights before (see `chainNaps`).
    init(base: Double, strain: Double?, before: [SleepNight], strainOfDay: ((Date) -> Double?)?, napMinutes: Double,
         chainNaps: [Nap] = []) {
        let p = SleepNeed.parts(base: base, strain: strain, recentNights: before, strainOfDay: strainOfDay, naps: chainNaps)
        self.base = base
        self.strain = p.strain
        self.debt = p.debt
        let raw = SleepNeed.hours(base: base, strain: strain, recentNights: before, strainOfDay: strainOfDay, naps: chainNaps)
        total = Self.lessNap(raw, base: base, napMinutes: napMinutes)
        nap = max(0, raw - total)
    }

    /// A nap lowers the need by its whole length.
    static func lessNap(_ need: Double, base: Double, napMinutes: Double) -> Double {
        max(SleepDebt.minNeedHours, need - max(0, napMinutes) / 60)
    }

    /// The need for `night`, from saved nights, saved day strain and the band's records.
    static func of(_ night: SleepNight, nights: [SleepNight], base: Double,
                   store: BandStore = .shared, calendar cal: Calendar = Fmt.calendar) -> NightNeed {
        let earlier = nights.filter { $0.outOfBed <= night.inBed && !cal.isDate($0.outOfBed, inSameDayAs: night.outOfBed) }
            .sorted { $0.outOfBed < $1.outOfBed }
        // A long sleep close to a longer one is a nap, as in WHOOP (see MainSleep).
        let split = MainSleep.split(earlier + [night])
        let before = split.mains.filter { $0 != night }
        let napped = split.naps.filter { $0 != night }
        // Debt counts only when the last sleep ended within 30 hours.
        let recent = earlier.last.map { night.inBed.timeIntervalSince($0.outOfBed) < 30 * 3600 } ?? false
        let previous = recent ? before.last : nil
        let summaries = store.days()
        let strainOfDay: (Date) -> Double? = { d in summaries.first { cal.isDate($0.day, inSameDayAs: d) }?.strain }
        let dayBefore = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: night.outOfBed))
        let strain = dayBefore.flatMap(strainOfDay)
        // Naps: after the night before (half an hour on, so its tail isn't read as one) until bed.
        let from = (previous?.outOfBed ?? night.inBed.addingTimeInterval(-16 * 3600)).addingTimeInterval(1800)
        let nap = naps(from: from, to: night.inBed, sleeps: napped, store: store).map(\.minutes).reduce(0, +)
        return NightNeed(base: base, strain: strain, before: previous == nil ? [] : before,
                         strainOfDay: strainOfDay, napMinutes: nap, chainNaps: previous == nil ? [] : chainNaps(before, sleeps: napped, store: store))
    }

    /// Naps between each of the last 4 nights and the night before it (half an hour after
    /// waking until bed), for the sleep debt chain: Whoop takes them off each night's need.
    /// `sleeps`: saved sleeps that count as naps (MainSleep.split).
    static func chainNaps(_ nights: [SleepNight], sleeps: [SleepNight] = [], store: BandStore = .shared) -> [Nap] {
        let sorted = nights.sorted { $0.outOfBed < $1.outOfBed }
        return sorted.indices.suffix(4).flatMap { i -> [Nap] in
            let n = sorted[i]
            let from = (i > 0 ? sorted[i - 1].outOfBed : n.inBed.addingTimeInterval(-16 * 3600)).addingTimeInterval(1800)
            return naps(from: from, to: n.inBed, sleeps: sleeps, store: store)
        }
    }

    // A day's records take a while to decode: keep each window's answer while its records don't change.
    private static var napCache: [String: [Nap]] = [:]
    private static let lock = NSLock()

    /// Every nap in the window: the saved sleeps in it that count as naps, and what the
    /// detector finds in the time around them.
    static func naps(from: Date, to: Date, sleeps: [SleepNight], store: BandStore = .shared) -> [Nap] {
        var out: [Nap] = []
        var start = from
        for s in sleeps.sorted(by: { $0.inBed < $1.inBed })
        where s.inBed >= from.addingTimeInterval(-1800) && s.outOfBed <= to {
            if start < s.inBed { out += naps(from: start, to: s.inBed, store: store) }
            out.append(s.asNap)
            start = s.outOfBed.addingTimeInterval(1800)
        }
        if start < to { out += naps(from: start, to: to, store: store) }
        return out
    }

    /// Every nap in the window (see NapDetector.all).
    static func naps(from: Date, to: Date, store: BandStore = .shared) -> [Nap] {
        let key = "\(from.timeIntervalSince1970)-\(to.timeIntervalSince1970)|" + store.recordsStamp(from: from, to: to)
        lock.lock()
        if let hit = napCache[key] { lock.unlock(); return hit }
        lock.unlock()
        let found = NapDetector.all(Epoch.build(from: store.records(from: from, to: to)))
        lock.lock()
        if napCache.count > 64 { napCache.removeAll() }
        napCache[key] = found
        lock.unlock()
        return found
    }
}
