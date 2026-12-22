import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

// MARK: - Apple Health export (export.zip / export.xml)
//
// Health app > profile > Export All Health Data gives a ZIP with export.xml.
// It is streamed with XMLParser and only these records are kept:
//   - Sleep analysis (stages on iOS 16+), as nights. When an iPhone and a
//     watch both logged a night, the source with the most sleep wins.
//   - Resting heart rate and HRV (Apple's HRV is SDNN, not RMSSD, so it is
//     kept apart and never mixed into Wateen's HRV baseline).
//   - Steps (per day, from the source with the most steps, to avoid counting
//     iPhone and watch twice), active energy, and body mass.
// Imported nights carry source "apple". They fill sleep history (sleep need,
// consistency); they have no RMSSD or resting HR, so they don't set the
// recovery baseline.

public struct AppleHealthDay: Codable, Hashable, Sendable {
    public var day: Date
    public var steps: Double?
    public var activeKcal: Double?
    public var restingHR: Double?
    public var sdnn: Double?
    public var weightKg: Double?
}

public struct AppleHealthImport: Codable, Sendable {
    public var nights: [SleepNight]
    public var days: [AppleHealthDay]
    public var recordsRead: Int
    /// Whoop's own numbers and stage timelines, when Whoop writes to Apple Health.
    public var whoopReference: [ReferenceDay]?

    public var first: Date? { days.map(\.day).min() }
    public var last: Date? { days.map(\.day).max() }
}

public enum AppleHealthExport {
    public enum ImportError: Error, Equatable { case notHealthExport }

    public static func parse(_ data: Data, calendar: Calendar = .current) throws -> AppleHealthImport {
        let parser = XMLParser(data: data)
        return try run(parser, calendar: calendar)
    }

    public static func parse(contentsOf url: URL, calendar: Calendar = .current) throws -> AppleHealthImport {
        guard let parser = XMLParser(contentsOf: url) else { throw ImportError.notHealthExport }
        return try run(parser, calendar: calendar)
    }

    private static func run(_ parser: XMLParser, calendar: Calendar) throws -> AppleHealthImport {
        let c = Collector(calendar: calendar)
        parser.delegate = c
        parser.shouldResolveExternalEntities = false
        _ = parser.parse()
        guard c.sawHealthData else { throw ImportError.notHealthExport }
        return c.result()
    }

    struct SleepSample { let start: Date, end: Date, value: String, source: String }

    final class Collector: NSObject, XMLParserDelegate {
        let cal: Calendar
        var sawHealthData = false
        var count = 0
        var sleep: [SleepSample] = []
        var steps: [Date: [String: Double]] = [:]
        var kcal: [Date: [String: Double]] = [:]
        var resting: [Date: [Double]] = [:]
        var sdnn: [Date: [Double]] = [:]
        var weight: [Date: Double] = [:]
        var whoopSleep: [SleepSample] = []
        var whoopRHR: [Date: Double] = [:]
        var whoopHRV: [Date: Double] = [:]
        let fmt: DateFormatter

        init(calendar: Calendar) {
            cal = calendar
            fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes a: [String: String] = [:]) {
            if name == "HealthData" { sawHealthData = true; return }
            guard name == "Record", let type = a["type"] else { return }
            let kept = ["HKCategoryTypeIdentifierSleepAnalysis", "HKQuantityTypeIdentifierStepCount",
                        "HKQuantityTypeIdentifierActiveEnergyBurned", "HKQuantityTypeIdentifierRestingHeartRate",
                        "HKQuantityTypeIdentifierHeartRateVariabilitySDNN", "HKQuantityTypeIdentifierBodyMass"]
            guard kept.contains(type), let s = a["startDate"].flatMap(fmt.date(from:)),
                  let e = a["endDate"].flatMap(fmt.date(from:)) else { return }
            count += 1
            let source = a["sourceName"] ?? "?"
            let value = a["value"] ?? ""
            let day = cal.startOfDay(for: s)
            if source.lowercased().contains("whoop") {
                switch type {
                case "HKCategoryTypeIdentifierSleepAnalysis":
                    whoopSleep.append(SleepSample(start: s, end: e, value: value, source: source))
                case "HKQuantityTypeIdentifierRestingHeartRate": whoopRHR[day] = Double(value)
                // Whoop's HRV (RMSSD) is filed under Health's SDNN type.
                case "HKQuantityTypeIdentifierHeartRateVariabilitySDNN": whoopHRV[day] = Double(value)
                default: break
                }
                // Whoop's RMSSD must not be averaged into Apple's SDNN.
                if type == "HKQuantityTypeIdentifierHeartRateVariabilitySDNN" { return }
            }
            switch type {
            case "HKCategoryTypeIdentifierSleepAnalysis":
                sleep.append(SleepSample(start: s, end: e, value: value, source: source))
            case "HKQuantityTypeIdentifierStepCount":
                if let v = Double(value) { steps[day, default: [:]][source, default: 0] += v }
            case "HKQuantityTypeIdentifierActiveEnergyBurned":
                if var v = Double(value) {
                    if a["unit"] == "kJ" { v /= 4.184 }
                    kcal[day, default: [:]][source, default: 0] += v
                }
            case "HKQuantityTypeIdentifierRestingHeartRate":
                if let v = Double(value) { resting[day, default: []].append(v) }
            case "HKQuantityTypeIdentifierHeartRateVariabilitySDNN":
                if let v = Double(value) { sdnn[day, default: []].append(v) }
            case "HKQuantityTypeIdentifierBodyMass":
                if var v = Double(value) {
                    if a["unit"] == "lb" { v *= 0.453592 }
                    weight[day] = v
                }
            default: break
            }
        }

        func result() -> AppleHealthImport {
            let keys = Set(steps.keys).union(kcal.keys).union(resting.keys).union(sdnn.keys).union(weight.keys)
            let days: [AppleHealthDay] = keys.sorted().map { d in
                AppleHealthDay(day: d, steps: steps[d]?.values.max(), activeKcal: kcal[d]?.values.max(),
                               restingHR: resting[d].flatMap(Stats.mean), sdnn: sdnn[d].flatMap(Stats.mean), weightKg: weight[d])
            }
            var refs: [Date: ReferenceDay] = [:]
            for n in AppleHealthExport.nights(from: whoopSleep, minAsleep: 60) {
                let d = cal.startOfDay(for: n.outOfBed)
                refs[d] = ReferenceDay(wakeDay: d, values: [.sleepTime: n.asleepMinutes],
                                       stages: ReferenceStages.from(night: n, calendar: cal), sources: ["apple-health"])
            }
            for (d, v) in whoopRHR { refs[d, default: ReferenceDay(wakeDay: d, sources: ["apple-health"])][.restingHR] = v }
            for (d, v) in whoopHRV { refs[d, default: ReferenceDay(wakeDay: d, sources: ["apple-health"])][.hrv] = v }
            return AppleHealthImport(nights: AppleHealthExport.nights(from: sleep), days: days, recordsRead: count,
                                     whoopReference: refs.isEmpty ? nil : refs.values.sorted { $0.wakeDay < $1.wakeDay })
        }
    }

    static func stage(_ v: String) -> SleepStage? {
        switch v {
        case "HKCategoryValueSleepAnalysisAsleepDeep": .deep
        case "HKCategoryValueSleepAnalysisAsleepREM": .rem
        case "HKCategoryValueSleepAnalysisAsleepCore", "HKCategoryValueSleepAnalysisAsleepUnspecified",
             "HKCategoryValueSleepAnalysisAsleep": .light
        case "HKCategoryValueSleepAnalysisAwake": .awake
        default: nil   // in bed
        }
    }

    /// Groups samples into nights (gaps over 3 h split them), one source per night.
    static func nights(from samples: [SleepSample], minAsleep: Double = 180) -> [SleepNight] {
        let sorted = samples.sorted { $0.start < $1.start }
        var groups: [[SleepSample]] = []
        var end = Date.distantPast
        for s in sorted {
            if groups.isEmpty || s.start.timeIntervalSince(end) > 3 * 3600 { groups.append([]) }
            groups[groups.count - 1].append(s)
            end = max(end, s.end)
        }
        return groups.compactMap { g in
            let bySource = Dictionary(grouping: g, by: \.source)
            func asleep(_ x: [SleepSample]) -> Double {
                x.filter { stage($0.value).map { $0 != .awake } ?? false }.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
            }
            guard let best = bySource.values.max(by: { asleep($0) < asleep($1) }) else { return nil }
            let asleepMin = asleep(best) / 60
            guard asleepMin >= minAsleep else { return nil }
            let inBed = best.map(\.start).min()!, out = best.map(\.end).max()!
            // One stage per 30 s epoch; the most specific sample wins (stages over "in bed").
            let n = Int(out.timeIntervalSince(inBed) / 30)
            var stages = [SleepStage](repeating: .awake, count: max(0, n))
            for s in best.sorted(by: { (stage($0.value) == nil ? 0 : 1) < (stage($1.value) == nil ? 0 : 1) }) {
                guard let st = stage(s.value) else { continue }
                let a = max(0, Int(s.start.timeIntervalSince(inBed) / 30))
                let b = min(n, Int(s.end.timeIntervalSince(inBed) / 30))
                if a < b { for i in a..<b { stages[i] = st } }
            }
            var minutes: [SleepStage: Double] = [:]
            for st in SleepStage.allCases { minutes[st] = Double(stages.filter { $0 == st }.count) / 2 }
            let onset = stages.firstIndex { $0 != .awake } ?? 0
            var wakeups = 0, run = 0
            for st in stages[onset...] { if st == .awake { run += 1 } else { if run >= 4 { wakeups += 1 }; run = 0 } }
            let total = max(1, Double(stages.count))
            return SleepNight(inBed: inBed, outOfBed: out, stages: stages, asleepMinutes: asleepMin,
                              efficiency: min(1, asleepMin * 2 / total), latencyMinutes: Double(onset) / 2,
                              wakeups: wakeups, minutes: minutes, rmssd: nil, restingHR: nil, skinTemp: nil, source: "apple")
        }
    }
}
