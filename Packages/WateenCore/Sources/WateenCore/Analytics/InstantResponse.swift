import Foundation

// MARK: - Instant response to a logged event
//
// After caffeine or a meal, compare heart rate in the window after it
// (20-90 min) with the hour before, using only resting seconds (no steps,
// band says still/sleep or no motion data) so a walk doesn't count as a
// reaction. Needs 15+ minutes of data in both windows. One event is a
// measurement, not a pattern: it's labelled as such.

public struct InstantResponse: Sendable, Equatable {
    public let eventTime: Date
    public let beforeBPM: Double
    public let afterBPM: Double
    public let beforeRMSSD: Double?
    public let afterRMSSD: Double?
    public let peakMinutes: Double?

    public var deltaBPM: Double { afterBPM - beforeBPM }
    /// Only changes of 4+ bpm are called out; smaller is within normal drift.
    public var isNotable: Bool { abs(deltaBPM) >= 4 }

    public static let before: ClosedRange<TimeInterval> = -3600 ... -60
    public static let after: ClosedRange<TimeInterval> = 1200 ... 5400

    public static func evaluate(at t: Date, records: [BandRecord]) -> InstantResponse? {
        func resting(_ r: BandRecord) -> Bool {
            guard r.bpm != nil else { return false }
            if let m = r.motion { return m == .still || m == .sleep }
            return (r.activity ?? 0) == 0
        }
        let pre = records.filter { let d = $0.time.timeIntervalSince(t); return before.contains(d) && resting($0) }
        let post = records.filter { let d = $0.time.timeIntervalSince(t); return after.contains(d) && resting($0) }
        guard pre.count >= 900, post.count >= 900,
              let b = Stats.mean(pre.compactMap(\.bpm).map(Double.init)),
              let a = Stats.mean(post.compactMap(\.bpm).map(Double.init)) else { return nil }
        // Minute of the highest 5-minute mean after the event.
        var peak: Double?
        var best = -Double.infinity
        let byMinute = Dictionary(grouping: post) { Int($0.time.timeIntervalSince(t) / 60) }
        for m in byMinute.keys.sorted() {
            let w = (m..<(m + 5)).flatMap { byMinute[$0] ?? [] }.compactMap(\.bpm)
            if w.count >= 120, let v = Stats.mean(w.map(Double.init)), v > best { best = v; peak = Double(m) }
        }
        return InstantResponse(eventTime: t, beforeBPM: b, afterBPM: a,
                               beforeRMSSD: HRV.rmssd(pre.flatMap(\.rr)), afterRMSSD: HRV.rmssd(post.flatMap(\.rr)),
                               peakMinutes: peak)
    }
}
