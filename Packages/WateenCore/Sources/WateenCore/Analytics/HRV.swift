import Foundation

// MARK: - Heart-rate variability
//
// RMSSD (Task Force of the ESC/NASPE, 1996) on cleaned R-R intervals.
// Cleaning: keep 300-2000 ms, and drop any interval that differs from the
// previous kept one by more than 20 % (Malik et al. 1989).

public enum HRV {
    public static func clean(_ rr: [Double]) -> [Double] {
        var out: [Double] = []
        for v in rr where (300...2000).contains(v) {
            if let last = out.last, abs(v - last) / last > 0.2 { continue }
            out.append(v)
        }
        return out
    }

    /// Root mean square of successive differences, ms. Needs 20+ clean beats.
    public static func rmssd(_ rr: [Double]) -> Double? {
        let c = clean(rr)
        guard c.count >= 20 else { return nil }
        let diffs = zip(c, c.dropFirst()).map { ($1 - $0) * ($1 - $0) }
        return (diffs.reduce(0, +) / Double(diffs.count)).squareRoot()
    }
}

public enum Stats {
    public static func mean(_ x: [Double]) -> Double? { x.isEmpty ? nil : x.reduce(0, +) / Double(x.count) }
    public static func sd(_ x: [Double]) -> Double? {
        guard x.count >= 2, let m = mean(x) else { return nil }
        return (x.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(x.count - 1)).squareRoot()
    }
    public static func percentile(_ x: [Double], _ p: Double) -> Double? {
        guard !x.isEmpty else { return nil }
        let s = x.sorted()
        let i = min(s.count - 1, max(0, Int((p / 100 * Double(s.count - 1)).rounded())))
        return s[i]
    }
}
