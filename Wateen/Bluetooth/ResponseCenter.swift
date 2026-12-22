import Foundation
import WateenCore

/// Heart-rate responses to today's caffeine and meals, from stored band data.
@MainActor
final class ResponseCenter: ObservableObject {
    static let shared = ResponseCenter()
    @Published private(set) var responses: [TimeInterval: InstantResponse] = [:]
    private var busy = false

    struct Event: Sendable { let time: Date }

    /// Evaluates events whose after-window (90 min) has passed.
    func evaluate(_ times: [Date], now: Date = .now) {
        let due = times.filter { now.timeIntervalSince($0) > InstantResponse.after.upperBound && responses[$0.timeIntervalSince1970] == nil }
        guard !due.isEmpty, !busy, BandStore.shared.totalBytes > 0 else { return }
        busy = true
        Task.detached(priority: .utility) {
            var found: [TimeInterval: InstantResponse] = [:]
            if let first = due.min(), let last = due.max() {
                let recs = BandStore.shared.records(from: first.addingTimeInterval(-3700), to: last.addingTimeInterval(5500))
                for t in due { if let r = InstantResponse.evaluate(at: t, records: recs) { found[t.timeIntervalSince1970] = r } }
            }
            await MainActor.run {
                self.responses.merge(found) { a, _ in a }
                self.busy = false
            }
        }
    }

    func response(for date: Date) -> InstantResponse? { responses[date.timeIntervalSince1970] }

    static func sentence(_ r: InstantResponse, label: String) -> String {
        let d = Int(abs(r.deltaBPM).rounded())
        var s = r.isNotable
            ? (r.deltaBPM > 0 ? tr("Resting heart rate rose %lld bpm in the 90 minutes after %@, compared with the hour before.", d, label)
                               : tr("Resting heart rate fell %lld bpm in the 90 minutes after %@, compared with the hour before.", d, label))
            : tr("No clear heart-rate change after %@ (within %lld bpm of the hour before).", label, max(d, 1))
        if let b = r.beforeRMSSD, let a = r.afterRMSSD, abs(a - b) / b >= 0.15 {
            s += " " + tr("HRV went from %lld to %lld ms.", Int(b), Int(a))
        }
        return s
    }
}
