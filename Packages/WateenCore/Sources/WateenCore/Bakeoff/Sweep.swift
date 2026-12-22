import Foundation

// MARK: - The big batch
//
// Besides Wateen's own versions, every metric gets a
// sweep of candidates: published methods and their common settings (window
// length, which part of the night, how windows are combined, filters, baseline
// length, mapping curves, HR max formulas). All of them run on the same
// recorded nights and are scored against Whoop's numbers together, so the
// month with Whoop finds the closest ones as fast as possible. Ids look like
// "<metric>.sweep.<settings>" and stay stable so manual picks survive updates.

extension HRVMethods {
    public static let all: [(MethodInfo, Fn)] = core + sweep

    enum Scope: String, CaseIterable { case sleep, nonREM, deep, rem, first4h, last4h }
    enum Combine: String, CaseIterable { case mean, median, lnMean, trimmed }

    static func scoped(_ n: SleepNight, _ e: [Epoch], _ s: Scope) -> [Epoch] {
        let p = BK.sleepEpochs(n, e).filter { $0.1 != .awake }
        switch s {
        case .sleep: return p.map(\.0)
        case .nonREM: return p.filter { $0.1 == .light || $0.1 == .deep }.map(\.0)
        case .deep: return p.filter { $0.1 == .deep }.map(\.0)
        case .rem: return p.filter { $0.1 == .rem }.map(\.0)
        case .first4h: return p.filter { $0.0.start < n.fellAsleep.addingTimeInterval(4 * 3600) }.map(\.0)
        case .last4h: return p.filter { $0.0.start >= n.outOfBed.addingTimeInterval(-4 * 3600) }.map(\.0)
        }
    }

    static func combine(_ v: [Double], _ c: Combine) -> Double? {
        guard !v.isEmpty else { return nil }
        switch c {
        case .mean: return Stats.mean(v)
        case .median: return BK.median(v)
        case .lnMean: return Stats.mean(v.filter { $0 > 0 }.map { log($0) }).map { exp($0) }
        case .trimmed:
            let s = v.sorted(), k = Int(Double(s.count) * 0.1)
            return Stats.mean(Array(s[k..<(s.count - k)]))
        }
    }

    /// Step filter: drop beats more than `pct` from the previous kept beat.
    static func stepFilter(_ rr: [Double], pct: Double) -> [Double] {
        var out: [Double] = []
        for x in rr where (300...2000).contains(x) {
            if let l = out.last, abs(x - l) / l > pct { continue }
            out.append(x)
        }
        return out
    }

    static var sweep: [(MethodInfo, Fn)] {
        var out: [(MethodInfo, Fn)] = []
        let scopeNames: [Scope: String] = [.sleep: "all sleep", .nonREM: "light + deep", .deep: "deep only",
                                           .rem: "REM only", .first4h: "first 4 h", .last4h: "last 4 h"]
        for s in Scope.allCases {
            for w in [60.0, 180, 300] {
                for c in Combine.allCases {
                    let info = MethodInfo(id: "hrv.sweep.\(s.rawValue).\(Int(w)).\(c.rawValue)",
                                          name: "\(scopeNames[s]!.capitalizedFirst), \(Int(w / 60))-min \(c.rawValue == "lnMean" ? "log-mean" : c.rawValue)",
                                          version: "1",
                                          note: "RMSSD per \(Int(w / 60))-minute window over \(scopeNames[s]!), Malik 20 % filter, windows combined by \(c.rawValue == "lnMean" ? "the mean of ln RMSSD (Plews 2012)" : c.rawValue == "trimmed" ? "a 10 % trimmed mean" : "the " + c.rawValue).")
                    out.append((info, { n, e in
                        let ep = scoped(n, e, s)
                        let v = BK.windows(ep, seconds: w).compactMap { BK.rmssd(clean: BK.malik($0.flatMap(\.rr)), minDiffs: max(5, Int(w / 12))) }
                        return combine(v, c)
                    }))
                }
            }
            out.append((MethodInfo(id: "hrv.sweep.\(s.rawValue).pooled", name: "\(scopeNames[s]!.capitalizedFirst), pooled",
                                   version: "1", note: "One RMSSD over every clean beat in \(scopeNames[s]!), Malik 20 % filter."),
                        { n, e in BK.rmssd(clean: BK.malik(scoped(n, e, s).flatMap(\.rr)), minDiffs: 50) }))
        }
        for (pct, label) in [(0.10, "10"), (0.15, "15"), (0.25, "25"), (0.30, "30")] {
            out.append((MethodInfo(id: "hrv.sweep.malik\(label)", name: "All sleep, 5-min, Malik \(label) %", version: "1",
                                   note: "Mean of 5-min RMSSDs over sleep with a \(label) % local-median artefact filter."),
                        { n, e in
                            let v = BK.windows(scoped(n, e, .sleep), seconds: 300).compactMap { w -> Double? in
                                let rr = w.flatMap(\.rr).filter { (300...2000).contains($0) }
                                guard rr.count > 2 else { return nil }
                                let kept = rr.indices.compactMap { i -> Double? in
                                    let nb = (max(0, i - 2)...min(rr.count - 1, i + 2)).filter { $0 != i }.map { rr[$0] }
                                    guard let m = BK.median(nb), m > 0 else { return nil }
                                    return abs(rr[i] - m) / m <= pct ? rr[i] : nil
                                }
                                return BK.rmssd(clean: kept, minDiffs: 19)
                            }
                            return Stats.mean(v)
                        }))
            out.append((MethodInfo(id: "hrv.sweep.step\(label)", name: "All sleep, 5-min, step \(label) %", version: "1",
                                   note: "Mean of 5-min RMSSDs over sleep, dropping beats more than \(label) % from the previous beat."),
                        { n, e in Stats.mean(BK.windows(scoped(n, e, .sleep), seconds: 300).compactMap { BK.rmssd(clean: stepFilter($0.flatMap(\.rr), pct: pct), minDiffs: 19) }) }))
        }
        out.append((MethodInfo(id: "hrv.sweep.lowesthr", name: "At lowest heart rate", version: "1",
                               note: "RMSSD of the 5 minutes around the night's lowest heart rate."),
                    { n, e in
                        let ep = scoped(n, e, .sleep)
                        guard ep.count >= 10 else { return nil }
                        var best = 0, bestHR = Double.infinity
                        for i in 0...(ep.count - 10) {
                            if let m = Stats.mean(ep[i..<(i + 10)].compactMap(\.bpm)), m < bestHR { bestHR = m; best = i }
                        }
                        return BK.rmssd(clean: BK.malik(ep[best..<(best + 10)].flatMap(\.rr)), minDiffs: 19)
                    }))
        out.append((MethodInfo(id: "hrv.sweep.waking", name: "Waking 5 minutes", version: "1",
                               note: "RMSSD of the last 5 minutes before waking, like a morning HRV check."),
                    { n, e in
                        let ep = scoped(n, e, .sleep).suffix(10)
                        return BK.rmssd(clean: BK.malik(ep.flatMap(\.rr)), minDiffs: 19)
                    }))
        return out
    }
}

extension RHRMethods {
    public static let all: [(MethodInfo, Fn)] = core + sweep

    static var sweep: [(MethodInfo, Fn)] {
        var out: [(MethodInfo, Fn)] = []
        for m in [1, 2, 3, 10, 15, 20, 60] {
            out.append((MethodInfo(id: "rhr.sweep.low\(m)", name: "Lowest \(m)-min mean", version: "1",
                                   note: "Lowest rolling \(m)-minute mean heart rate while asleep."),
                        { n, e in lowestRolling(BK.sleepEpochs(n, e).map { $0.1 == .awake ? nil : $0.0.bpm }, epochs: 2 * m, minValid: max(1, 2 * m * 8 / 10)) }))
        }
        for p in [1.0, 5, 10, 20] {
            out.append((MethodInfo(id: "rhr.sweep.p\(Int(p))", name: "\(Int(p))th percentile", version: "1",
                                   note: "The \(Int(p))th percentile of sleep heart rate, a floor that ignores single dips."),
                        { n, e in Stats.percentile(BK.sleepEpochs(n, e).filter { $0.1 != .awake }.compactMap { $0.0.bpm }, p) }))
        }
        let parts: [(String, String, (SleepStage) -> Bool)] = [
            ("deep", "Deep sleep mean", { $0 == .deep }), ("nonrem", "Light + deep mean", { $0 == .light || $0 == .deep }),
            ("sleepmedian", "Sleep median", { $0 != .awake }),
        ]
        for (id, name, keep) in parts {
            out.append((MethodInfo(id: "rhr.sweep.\(id)", name: name, version: "1", note: "\(name) of heart rate."),
                        { n, e in
                            let v = BK.sleepEpochs(n, e).filter { keep($0.1) }.compactMap { $0.0.bpm }
                            return id == "sleepmedian" ? BK.median(v) : Stats.mean(v)
                        }))
        }
        out.append((MethodInfo(id: "rhr.sweep.last3h", name: "Last 3 h mean", version: "1",
                               note: "Mean sleep heart rate over the last 3 hours before waking."),
                    { n, e in Stats.mean(BK.sleepEpochs(n, e).filter { $0.1 != .awake && $0.0.start >= n.outOfBed.addingTimeInterval(-3 * 3600) }.compactMap { $0.0.bpm }) }))
        out.append((MethodInfo(id: "rhr.sweep.lastdeep", name: "Last deep sleep mean", version: "1",
                               note: "Mean heart rate in the night's last deep-sleep stretch."),
                    { n, e in
                        let p = BK.sleepEpochs(n, e)
                        guard let j = p.lastIndex(where: { $0.1 == .deep }) else { return nil }
                        var i = j
                        while i > 0 && p[i - 1].1 == .deep { i -= 1 }
                        return Stats.mean(p[i...j].compactMap { $0.0.bpm })
                    }))
        return out
    }
}

extension SleepMethods {
    public static let all: [(MethodInfo, Fn)] = core
}

extension RecoveryMethods {
    public static let all: [(MethodInfo, Fn)] = core + sweep

    /// Normal CDF via erf.
    static func phi(_ z: Double) -> Double { 0.5 * (1 + erf(z / 2.0.squareRoot())) }

    static var sweep: [(MethodInfo, Fn)] {
        var out: [(MethodInfo, Fn)] = []
        let weights: [(String, String, Double, Double, Double, Double)] = [
            ("hrv", "HRV only", 1, 0, 0, 0), ("hrvrhr", "HRV + resting HR", 0.7, 0.3, 0, 0),
            ("full", "HRV, resting HR, sleep", 0.55, 0.25, 0.20, 0), ("temp", "HRV, resting HR, sleep, temp", 0.5, 0.2, 0.2, 0.1),
            ("hrvheavy", "HRV-heavy blend", 0.75, 0.15, 0.10, 0),
        ]
        for (wid, wname, wh, wr, ws, wt) in weights {
            for days in [7, 14, 30, 60] {
                for robust in [false, true] {
                    for curve in ["linear", "cdf"] {
                        let id = "rec.sweep.\(wid).\(days)d.\(robust ? "robust" : "sd").\(curve)"
                        let note = "\(wname); last \(days) nights as baseline; z from \(robust ? "median and MAD" : "mean and SD") on ln HRV; mapped \(curve == "cdf" ? "by the normal curve (100 × Φ(z))" : "linearly (55 + 20 z)")."
                        out.append((MethodInfo(id: id, name: "\(wname), \(days) d, \(robust ? "robust" : "SD"), \(curve)", version: "1", note: note),
                                    { t, h, need in
                                        let hist = Array(h.suffix(days))
                                        guard hist.count >= min(days, 4) else { return nil }
                                        func z(_ x: Double, _ v: [Double], floor: Double) -> Double? {
                                            if robust {
                                                guard let m = BK.median(v), let s = BK.mad(v) else { return nil }
                                                return (x - m) / max(s, floor)
                                            }
                                            guard let m = Stats.mean(v), let s = Stats.sd(v) else { return nil }
                                            return (x - m) / max(s, floor)
                                        }
                                        guard let hz = z(log(t.hrv), hist.map { log($0.hrv) }, floor: 0.05),
                                              let rz = z(t.restingHR, hist.map(\.restingHR), floor: 1) else { return nil }
                                        let sleep = min(1, max(-2, (t.asleepHours / need - 0.85) / 0.15))
                                        var tz = 0.0
                                        let temps = hist.compactMap(\.skinTemp)
                                        if wt > 0, let st = t.skinTemp, temps.count >= 4, let m = Stats.mean(temps) { tz = -abs(st - m) / 0.3 }
                                        let s = wh * hz - wr * rz + ws * sleep + wt * tz
                                        let v = curve == "cdf" ? 100 * phi(s) : 55 + 20 * s
                                        return min(99, max(1, v))
                                    }))
                    }
                }
            }
        }
        return out
    }
}

extension StrainMethods {
    public static let all: [(MethodInfo, Fn)] = core + sweep

    static func hrr(_ e: [Epoch], rest: Double, hrMax: Double) -> [Double] {
        let byMin = Dictionary(grouping: e.filter { $0.bpm != nil }) { Int($0.start.timeIntervalSince1970 / 60) }
        return byMin.keys.sorted().compactMap { k in
            Stats.mean(byMin[k]!.compactMap(\.bpm)).map { min(1, max(0, ($0 - rest) / max(1, hrMax - rest))) }
        }
    }

    static func edwards(_ p: Double) -> Double {
        if p < 0.5 { return 0 }
        return min(5, ((p - 0.5) / 0.1).rounded(.down) + 1)
    }

    static func lucia(_ p: Double) -> Double {
        if p < 0.5 { return 0 }
        if p < 0.7 { return 1 }
        return p < 0.85 ? 2 : 3
    }

    static var sweep: [(MethodInfo, Fn)] {
        var out: [(MethodInfo, Fn)] = []
        let maxes: [(String, String, (Int) -> Double)] = [
            ("tanaka", "Tanaka", { 208 - 0.7 * Double($0) }), ("fox", "Fox 220 − age", { 220 - Double($0) }),
            ("gellish", "Gellish", { 207 - 0.7 * Double($0) }), ("nes", "Nes", { 211 - 0.64 * Double($0) }),
        ]
        for (mid, mname, hm) in maxes {
            for k in [150.0, 200, 300, 400] {
                out.append((MethodInfo(id: "strain.sweep.banister.\(mid).\(Int(k))", name: "Banister, \(mname), scale \(Int(k))", version: "1",
                                       note: "Banister TRIMP per minute with HR max by \(mname); 21 × (1 − e^(−TRIMP/\(Int(k))))."),
                            { e, rest, age, female in
                                let x = hrr(e, rest: rest, hrMax: hm(age))
                                guard x.count >= 10 else { return nil }
                                let (a, b) = female ? (0.86, 1.67) : (0.64, 1.92)
                                let t = x.reduce(0) { $0 + $1 * a * exp(b * $1) }
                                return 21 * (1 - exp(-t / k))
                            }))
            }
            for big in [1000.0, 3000] {
                out.append((MethodInfo(id: "strain.sweep.banisterlog.\(mid).\(Int(big))", name: "Banister log, \(mname), \(Int(big))", version: "1",
                                       note: "Banister TRIMP with HR max by \(mname); 21 × ln(TRIMP + 1) / ln(\(Int(big)))."),
                            { e, rest, age, female in
                                let x = hrr(e, rest: rest, hrMax: hm(age))
                                guard x.count >= 10 else { return nil }
                                let (a, b) = female ? (0.86, 1.67) : (0.64, 1.92)
                                let t = x.reduce(0) { $0 + $1 * a * exp(b * $1) }
                                return min(21, 21 * log(t + 1) / log(big))
                            }))
            }
        }
        // Zone methods on % of HR max (not reserve).
        out.append((MethodInfo(id: "strain.sweep.edwardsmax", name: "Edwards on % HR max", version: "1",
                               note: "Edwards 1993 zones (50-60 … 90-100 % of HR max weigh 1-5) × minutes; 21 × ln(TRIMP+1)/ln 7201."),
                    { e, rest, age, _ in
                        let hm = 208 - 0.7 * Double(age)
                        let byMin = Dictionary(grouping: e.filter { $0.bpm != nil }) { Int($0.start.timeIntervalSince1970 / 60) }
                        let pct = byMin.values.compactMap { Stats.mean($0.compactMap(\.bpm)) }.map { $0 / hm }
                        guard pct.count >= 10 else { return nil }
                        let t: Double = pct.map(edwards).reduce(0, +)
                        return min(21, 21 * log(t + 1) / log(7201))
                    }))
        out.append((MethodInfo(id: "strain.sweep.lucia", name: "Lucia 3-zone", version: "1",
                               note: "Lucia 2003 TRIMP: minutes below / between / above about 70 % and 85 % of HR max weigh 1, 2, 3 (only minutes above 50 %); 21 × ln(TRIMP+1)/ln 4321."),
                    { e, rest, age, _ in
                        let hm = 208 - 0.7 * Double(age)
                        let byMin = Dictionary(grouping: e.filter { $0.bpm != nil }) { Int($0.start.timeIntervalSince1970 / 60) }
                        let pct = byMin.values.compactMap { Stats.mean($0.compactMap(\.bpm)) }.map { $0 / hm }
                        guard pct.count >= 10 else { return nil }
                        let t: Double = pct.map(lucia).reduce(0, +)
                        return min(21, 21 * log(t + 1) / log(4321))
                    }))
        return out
    }
}

extension RespMethods {
    public static let all: [(MethodInfo, Fn)] = core + sweep

    static func rsa(_ n: SleepNight, _ e: [Epoch], window: Double, detrend: Int, deepOnly: Bool, combine: ([Double]) -> Double?) -> Double? {
        let sleep = BK.sleepEpochs(n, e).filter { deepOnly ? ($0.1 == .deep || $0.1 == .light) : $0.1 != .awake }.map(\.0)
        let h = detrend / 2
        let rates: [Double] = BK.windows(sleep, seconds: window).compactMap { w in
            let rr = BK.malik(w.flatMap(\.rr))
            guard rr.count >= Int(window / 2.5), rr.count > detrend else { return nil }
            var d: [Double] = []
            for i in h..<(rr.count - h) { d.append(rr[i] - rr[(i - h)...(i + h)].reduce(0, +) / Double(detrend)) }
            var count = 0
            for i in 1..<max(1, d.count - 1) where d[i] > d[i - 1] && d[i] >= d[i + 1] && d[i] > 2 { count += 1 }
            let r = Double(count) / max(0.1, rr.reduce(0, +) / 60000)
            return (6...30).contains(r) ? r : nil
        }
        return combine(rates)
    }

    static var sweep: [(MethodInfo, Fn)] {
        var out: [(MethodInfo, Fn)] = []
        for w in [120.0, 600] {
            for k in [5, 9] {
                out.append((MethodInfo(id: "resp.sweep.\(Int(w)).\(k)", name: "Peaks, \(Int(w / 60))-min, \(k)-beat", version: "1",
                                       note: "RSA peaks per \(Int(w / 60))-minute window with a \(k)-beat detrend; median of windows."),
                            { n, e in rsa(n, e, window: w, detrend: k, deepOnly: false, combine: BK.median) }))
            }
        }
        out.append((MethodInfo(id: "resp.sweep.nonrem", name: "Peaks, light + deep only", version: "1",
                               note: "RSA peaks over light and deep sleep only, where breathing is steadiest."),
                    { n, e in rsa(n, e, window: 300, detrend: 7, deepOnly: true, combine: BK.median) }))
        out.append((MethodInfo(id: "resp.sweep.mean", name: "Peaks, mean of windows", version: "1",
                               note: "RSA peaks per 5-minute window, mean instead of median."),
                    { n, e in rsa(n, e, window: 300, detrend: 7, deepOnly: false, combine: Stats.mean) }))
        return out
    }
}

extension TempMethods {
    public static let all: [(MethodInfo, Fn)] = core + sweep

    static var sweep: [(MethodInfo, Fn)] {
        func vals(_ n: SleepNight, _ e: [Epoch], _ keep: ((Epoch, SleepStage)) -> Bool) -> [Double] {
            BK.sleepEpochs(n, e).filter(keep).compactMap { $0.0.skinTemp }.filter { $0 >= Wear.offWristTemp }
        }
        return [
            (MethodInfo(id: "temp.sweep.median", name: "Sleep median", version: "1", note: "Median skin temperature while asleep."),
             { n, e in BK.median(vals(n, e) { $0.1 != .awake }) }),
            (MethodInfo(id: "temp.sweep.p90", name: "90th percentile", version: "1", note: "Upper skin temperature while asleep (the warm plateau)."),
             { n, e in Stats.percentile(vals(n, e) { $0.1 != .awake }, 90) }),
            (MethodInfo(id: "temp.sweep.last3h", name: "Last 3 h", version: "1", note: "Mean over the last 3 hours of sleep."),
             { n, e in Stats.mean(vals(n, e) { $0.1 != .awake && $0.0.start >= n.outOfBed.addingTimeInterval(-3 * 3600) }) }),
            (MethodInfo(id: "temp.sweep.deep", name: "Deep sleep", version: "1", note: "Mean over deep sleep."),
             { n, e in Stats.mean(vals(n, e) { $0.1 == .deep }) }),
        ]
    }
}

extension CalorieMethods {
    public static let all: [(MethodInfo, Fn)] = core + sweep

    /// Harris-Benedict (Roza and Shizgal 1984), kcal per day.
    static func harris(_ p: BakeoffProfile) -> Double? {
        guard let w = p.weightKg, let h = p.heightCm else { return nil }
        let a = Double(p.age)
        return p.female ? 447.593 + 9.247 * w + 3.098 * h - 4.330 * a : 88.362 + 13.397 * w + 4.799 * h - 5.677 * a
    }

    static func total(_ e: [Epoch], _ minutes: Double, _ rest: Double, _ p: BakeoffProfile, bmr: Double?, activeFrom: Double, scale: Double) -> Double? {
        guard let bmr, e.compactMap(\.bpm).count >= 120 else { return nil }
        let perMin = bmr / 1440
        let hrMax = 208 - 0.7 * Double(p.age)
        var kcal = minutes * perMin
        for x in StrainMethods.minutes(e, rest, p.age) where x >= activeFrom {
            if let k = p.keytel(rest + x * (hrMax - rest)), k > perMin { kcal += (k - perMin) * scale }
        }
        return kcal
    }

    static var sweep: [(MethodInfo, Fn)] {
        var out: [(MethodInfo, Fn)] = []
        for (bid, bname) in [("mifflin", "Mifflin"), ("harris", "Harris-Benedict")] {
            for from in [0.20, 0.25, 0.35, 0.50] {
                out.append((MethodInfo(id: "kcal.sweep.\(bid).\(Int(from * 100))", name: "Keytel from \(Int(from * 100)) %, \(bname)", version: "1",
                                       note: "Resting burn from \(bname); minutes at \(Int(from * 100)) %+ of heart-rate reserve use Keytel 2005."),
                            { e, mins, rest, p in total(e, mins, rest, p, bmr: bid == "mifflin" ? p.bmr : harris(p), activeFrom: from, scale: 1) }))
            }
        }
        for s in [0.8, 1.2] {
            out.append((MethodInfo(id: "kcal.sweep.scale\(Int(s * 100))", name: "Keytel ×\(String(format: "%.1f", s))", version: "1",
                                   note: "Keytel from 30 % with active calories scaled by \(String(format: "%.1f", s))."),
                        { e, mins, rest, p in total(e, mins, rest, p, bmr: p.bmr, activeFrom: 0.30, scale: s) }))
        }
        return out
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
