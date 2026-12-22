import Foundation

// MARK: - Whoop data export
//
// The Whoop app's data export is a ZIP of CSV files: physiological_cycles.csv
// (one row per day: recovery, resting HR, HRV, skin temp, SpO2, day strain,
// and the night's sleep), sleeps.csv, workouts.csv, journal_entries.csv.
// Columns are matched by name, loosely, so small header changes don't break it.
// Nothing here logs in to Whoop or calls any Whoop server.

public struct WhoopDay: Hashable, Sendable, Codable {
    public var cycleStart: Date
    public var recovery: Double?
    public var restingHR: Double?
    public var hrv: Double?
    public var skinTemp: Double?
    public var spo2: Double?
    public var strain: Double?
    public var kcal: Double?
    public var maxHR: Double?
    public var avgHR: Double?
    public var sleepOnset: Date?
    public var wakeOnset: Date?
    public var asleepMin: Double?
    public var inBedMin: Double?
    public var lightMin: Double?
    public var deepMin: Double?
    public var remMin: Double?
    public var awakeMin: Double?
    public var sleepNeedMin: Double?
    public var efficiency: Double?
    public var respiratoryRate: Double?
    public var sleepPerformance: Double?
    public var sleepDebtMin: Double?
    public var sleepConsistency: Double?
}

/// A nap from sleeps.csv, kept apart from the main night.
public struct WhoopNap: Hashable, Sendable, Codable {
    public var onset: Date
    public var wake: Date?
    public var asleepMin: Double?
    public var inBedMin: Double?
    public var lightMin: Double?
    public var deepMin: Double?
    public var remMin: Double?
    public var awakeMin: Double?
}

public struct WhoopWorkout: Hashable, Sendable, Codable {
    public var start: Date
    public var end: Date?
    public var name: String
    public var strain: Double?
    public var kcal: Double?
    public var avgHR: Double?
    public var maxHR: Double?
    public var durationMin: Double?
    /// Minutes in Whoop's HR zones 1-5 (from the zone % columns and duration).
    public var zoneMinutes: [Double]?
}

public struct WhoopImport: Sendable, Codable {
    public var days: [WhoopDay]
    public var workouts: [WhoopWorkout]
    public var journalRows: Int
    public var naps: [WhoopNap]?

    public var first: Date? { days.map(\.cycleStart).min() }
    public var last: Date? { days.map(\.cycleStart).max() }

    /// Nights for baselines: needs HRV, resting HR and a sleep window.
    public var nights: [SleepNight] {
        days.compactMap { d in
            guard let onset = d.sleepOnset, let wake = d.wakeOnset, wake > onset else { return nil }
            let inBed = d.inBedMin ?? wake.timeIntervalSince(onset) / 60
            let asleep = d.asleepMin ?? inBed
            var minutes: [SleepStage: Double] = [:]
            minutes[.light] = d.lightMin; minutes[.deep] = d.deepMin; minutes[.rem] = d.remMin; minutes[.awake] = d.awakeMin
            let eff = d.efficiency.map { $0 > 1 ? $0 / 100 : $0 } ?? (inBed > 0 ? asleep / inBed : 0)
            return SleepNight(inBed: onset, outOfBed: wake, stages: [], asleepMinutes: asleep, efficiency: eff,
                              latencyMinutes: 0, wakeups: 0, minutes: minutes, rmssd: d.hrv, restingHR: d.restingHR,
                              skinTemp: d.skinTemp, source: "whoop", respiratoryRate: d.respiratoryRate)
        }
        .sorted { $0.outOfBed < $1.outOfBed }
    }
}

public enum WhoopExport {
    public enum ImportError: Error, Equatable { case noWhoopFiles }

    /// `files`: file name (any folder) -> contents. Pass the unzipped files.
    public static func parse(files: [String: Data]) throws -> WhoopImport {
        func file(_ key: String) -> String? {
            files.first { ($0.key as NSString).lastPathComponent.lowercased().contains(key) }
                .map { String(decoding: $0.value, as: UTF8.self) }
        }
        let cycles = file("physiological_cycles").map(CSV.parse) ?? []
        let sleeps = file("sleeps").map(CSV.parse) ?? []
        let workouts = file("workouts").map(CSV.parse) ?? []
        let journal = file("journal").map(CSV.parse) ?? []
        guard !cycles.isEmpty || !sleeps.isEmpty || !workouts.isEmpty else { throw ImportError.noWhoopFiles }

        var days: [Date: WhoopDay] = [:]
        for r in cycles {
            guard let start = r.date("cycle start") else { continue }
            days[start] = WhoopDay(
                cycleStart: start, recovery: r.num("recovery score"), restingHR: r.num("resting heart rate"),
                hrv: r.num("heart rate variability"), skinTemp: r.num("skin temp"), spo2: r.num("blood oxygen"),
                strain: r.num("day strain"), kcal: r.num("energy burned"), maxHR: r.num("max hr"), avgHR: r.num("average hr"),
                sleepOnset: r.date("sleep onset"), wakeOnset: r.date("wake onset"), asleepMin: r.num("asleep duration"),
                inBedMin: r.num("in bed duration"), lightMin: r.num("light sleep"), deepMin: r.num("deep"),
                remMin: r.num("rem duration"), awakeMin: r.num("awake duration"), sleepNeedMin: r.num("sleep need"),
                efficiency: r.num("sleep efficiency"), respiratoryRate: r.num("respiratory rate"),
                sleepPerformance: r.num("sleep performance"), sleepDebtMin: r.num("sleep debt"),
                sleepConsistency: r.num("sleep consistency"))
        }
        // Fill sleep from sleeps.csv (main sleeps only, not naps) where cycles lacked it.
        var naps: [WhoopNap] = []
        for r in sleeps {
            guard let onset = r.date("sleep onset") else { continue }
            if r.text("nap")?.lowercased() == "true" {
                naps.append(WhoopNap(onset: onset, wake: r.date("wake onset"), asleepMin: r.num("asleep duration"),
                                     inBedMin: r.num("in bed duration"), lightMin: r.num("light sleep"), deepMin: r.num("deep"),
                                     remMin: r.num("rem duration"), awakeMin: r.num("awake duration")))
                continue
            }
            guard let start = r.date("cycle start") else { continue }
            var d = days[start] ?? WhoopDay(cycleStart: start)
            d.sleepPerformance = d.sleepPerformance ?? r.num("sleep performance")
            d.sleepDebtMin = d.sleepDebtMin ?? r.num("sleep debt")
            d.sleepConsistency = d.sleepConsistency ?? r.num("sleep consistency")
            if d.sleepOnset == nil {
                d.sleepOnset = onset; d.wakeOnset = r.date("wake onset")
                d.asleepMin = r.num("asleep duration"); d.inBedMin = r.num("in bed duration")
                d.lightMin = r.num("light sleep"); d.deepMin = r.num("deep"); d.remMin = r.num("rem duration")
                d.awakeMin = r.num("awake duration"); d.efficiency = r.num("sleep efficiency")
                d.respiratoryRate = r.num("respiratory rate"); d.sleepNeedMin = r.num("sleep need")
            }
            days[start] = d
        }
        let w: [WhoopWorkout] = workouts.compactMap { r in
            guard let start = r.date("workout start") else { return nil }
            let end = r.date("workout end")
            let duration = r.num("duration") ?? end.map { $0.timeIntervalSince(start) / 60 }
            let pcts = (1...5).map { r.num("hr zone \($0)") }
            let zones: [Double]? = duration.flatMap { dur in
                pcts.allSatisfy({ $0 == nil }) ? nil : pcts.map { ($0 ?? 0) / 100 * dur }
            }
            return WhoopWorkout(start: start, end: end, name: r.text("activity name") ?? "Workout",
                                strain: r.num("activity strain"), kcal: r.num("energy burned"),
                                avgHR: r.num("average hr"), maxHR: r.num("max hr"), durationMin: duration, zoneMinutes: zones)
        }
        return WhoopImport(days: days.values.sorted { $0.cycleStart < $1.cycleStart },
                           workouts: w.sorted { $0.start < $1.start }, journalRows: journal.count,
                           naps: naps.isEmpty ? nil : naps.sorted { $0.onset < $1.onset })
    }
}

// MARK: - CSV

struct CSVRow {
    let fields: [String: String]   // lowercased header -> value

    func text(_ key: String) -> String? {
        // Exact header first, then the first header that contains the key.
        let v = fields[key] ?? fields.first(where: { $0.key.contains(key) })?.value
        return v.flatMap { $0.isEmpty ? nil : $0 }
    }

    func num(_ key: String) -> Double? {
        text(key).flatMap { Double($0.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)) }
    }

    func date(_ key: String) -> Date? { text(key).flatMap(CSV.date) }
}

enum CSV {
    static func parse(_ text: String) -> [CSVRow] {
        let rows = split(text)
        guard let header = rows.first else { return [] }
        let keys = header.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        return rows.dropFirst().filter { $0.count > 1 }.map { r in
            var f: [String: String] = [:]
            for (i, k) in keys.enumerated() where i < r.count { f[k] = r[i].trimmingCharacters(in: .whitespaces) }
            return CSVRow(fields: f)
        }
    }

    /// RFC 4180: quoted fields, doubled quotes, newlines inside quotes.
    static func split(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = ""
        var quoted = false
        var it = text.unicodeScalars.makeIterator()
        var pending: Unicode.Scalar? = nil
        while let c = pending ?? it.next() {
            pending = nil
            if quoted {
                if c == "\"" {
                    if let n = it.next() { if n == "\"" { field.unicodeScalars.append("\"") } else { quoted = false; pending = n } }
                    else { quoted = false }
                } else { field.unicodeScalars.append(c) }
            } else if c == "\"" { quoted = true }
            else if c == "," { row.append(field); field = "" }
            else if c == "\n" || c == "\r" {
                if c == "\r", let n = it.next(), n != "\n" { pending = n }
                row.append(field); field = ""
                rows.append(row); row = []
            } else { field.unicodeScalars.append(c) }
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        // Strip a UTF-8 BOM from the first header.
        if var first = rows.first, let h = first.first, h.hasPrefix("\u{FEFF}") {
            first[0] = String(h.dropFirst()); rows[0] = first
        }
        return rows
    }

    private static let formats: [DateFormatter] = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
                                                   "yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"].map {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = $0
        return f
    }

    /// Export times are local wall-clock times; they're read in this iPhone's time zone.
    static func date(_ s: String) -> Date? {
        for f in formats { f.timeZone = .current; if let d = f.date(from: s) { return d } }
        return nil
    }
}
