import Foundation
import SwiftData
import WateenCore

/// Your data for Claude: one record per day (sleep, recovery, strain, food,
/// workouts, journal), built on the phone. Used by Settings > Claude ("Ask
/// Claude"), the "Get Wateen summary" Shortcuts action, and the Claude
/// connector sync. Labels are English on purpose: Claude reads them reliably,
/// and the intro tells it which language to answer in.
@MainActor
enum ClaudeExport {
    struct Sleep: Codable {
        var inBed: String
        var outOfBed: String
        var asleepMin: Int
        var efficiencyPct: Int
        var deepMin: Int?
        var remMin: Int?
        var lightMin: Int?
        var awakeMin: Int?
        var hrvMs: Int?
        var lowestHR: Int?
        var breathsPerMin: Double?
        var source: String
    }

    struct Day: Codable {
        var date: String
        var weekday: String
        var sleep: Sleep?
        var recoveryPct: Int?
        var strain: Double?
        var steps: Int?
        var burnedKcal: Int?
        var scoresFrom: String?
        var foodKcal: Int?
        var proteinG: Int?
        var carbsG: Int?
        var fatG: Int?
        var waterMl: Int?
        var caffeineMg: Int?
        var lastCaffeine: String?
        var meals: [String]?
        var workouts: [String]?
        var journal: [String]?
        var notes: String?

        var isEmpty: Bool {
            sleep == nil && recoveryPct == nil && strain == nil && steps == nil && foodKcal == nil
                && waterMl == nil && caffeineMg == nil && workouts == nil && journal == nil && notes == nil
        }
    }

    struct Payload: Codable {
        var format = 1
        var generatedAt: String
        var timeZone: String
        var appVersion: String
        var replyLanguage: String
        var profile: [String]
        var baseline: [String]
        var days: [Day]
    }

    // MARK: Building

    static func payload(context: ModelContext, days count: Int, now: Date = .now) -> Payload {
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: now)
        let first = cal.date(byAdding: .day, value: -(count - 1), to: today) ?? today
        let dayKey = posix("yyyy-MM-dd")
        let clock = posix("HH:mm")
        let weekday = posix("EEE")
        func n(_ v: Double?) -> Int? { v.map { Int($0.rounded()) } }

        // Inputs, keyed by day.
        let store = BandStore.shared
        let allNights = store.nights()
        var nights: [Date: SleepNight] = [:]
        for x in allNights where x.outOfBed >= first { nights[cal.startOfDay(for: x.outOfBed)] = x }
        var scores: [Date: DaySummary] = [:]
        if let imported = store.savedImport() {
            for d in imported.days {
                let day = cal.startOfDay(for: d.wakeOnset ?? d.cycleStart.addingTimeInterval(86400))
                scores[day] = DaySummary(day: day, strain: d.strain, recovery: d.recovery.map { Int($0.rounded()) }, source: "whoop")
            }
        }
        for d in store.days() { scores[cal.startOfDay(for: d.day)] = d }
        let resp = RespStore.all()
        let workouts = Dictionary(grouping: ActivityStore.manual.filter { $0.start >= first }) { cal.startOfDay(for: $0.start) }
        let journal = JournalStore.shared
        journal.load()
        let entries = (try? context.fetch(FetchDescriptor<IntakeEntry>(predicate: #Predicate { $0.date >= first }))) ?? []
        let intake = Dictionary(grouping: entries) { cal.startOfDay(for: $0.date) }

        var out: [Day] = []
        for offset in 0..<count {
            guard let day = cal.date(byAdding: .day, value: offset, to: first), day <= now else { continue }
            var rec = Day(date: dayKey.string(from: day), weekday: weekday.string(from: day))
            if let x = nights[day] {
                rec.sleep = Sleep(inBed: clock.string(from: x.inBed), outOfBed: clock.string(from: x.outOfBed),
                                  asleepMin: Int(x.asleepMinutes.rounded()), efficiencyPct: Int((x.efficiency * 100).rounded()),
                                  deepMin: n(x.minutes[.deep]), remMin: n(x.minutes[.rem]), lightMin: n(x.minutes[.light]),
                                  awakeMin: n(x.minutes[.awake]), hrvMs: n(x.rmssd), lowestHR: n(x.restingHR),
                                  breathsPerMin: resp[day], source: x.source == nil ? "wateen estimate" : "whoop import")
            }
            if let s = scores[day] {
                rec.recoveryPct = s.recovery
                rec.strain = s.strain.map { ($0 * 10).rounded() / 10 }
                rec.steps = s.steps
                rec.burnedKcal = n(s.kcal)
                if s.recovery != nil || s.strain != nil { rec.scoresFrom = s.source == nil ? "wateen estimate" : "whoop import" }
            }
            if let list = intake[day] {
                let meals = list.filter { $0.kind == .meal }.sorted { $0.date < $1.date }
                let caffeine = list.filter { $0.kind == .caffeine }
                let water = list.filter { $0.kind == .water }
                if !meals.isEmpty {
                    rec.foodKcal = n(meals.reduce(0) { $0 + $1.amount })
                    rec.proteinG = n(meals.reduce(0) { $0 + ($1.protein ?? 0) })
                    rec.carbsG = n(meals.reduce(0) { $0 + ($1.carbs ?? 0) })
                    rec.fatG = n(meals.reduce(0) { $0 + ($1.fat ?? 0) })
                    rec.meals = meals.map { "\(clock.string(from: $0.date)) \($0.label) \(Int($0.amount)) kcal" + ($0.protein.map { ", \(Int($0)) g protein" } ?? "") }
                }
                if !water.isEmpty { rec.waterMl = n(water.reduce(0) { $0 + $1.amount }) }
                if !caffeine.isEmpty {
                    rec.caffeineMg = n(caffeine.reduce(0) { $0 + $1.amount })
                    rec.lastCaffeine = caffeine.map(\.date).max().map { clock.string(from: $0) }
                }
            }
            if let list = workouts[day] {
                rec.workouts = list.sorted { $0.start < $1.start }.map { a in
                    var s = "\(clock.string(from: a.start)) \(a.name) \(Int(a.minutes)) min"
                    if let x = a.strain { s += ", strain \(String(format: "%.1f", x))" }
                    if let x = a.avgHR { s += ", avg HR \(Int(x))" }
                    if let x = a.maxHR { s += ", max HR \(Int(x))" }
                    if let x = a.kcal { s += ", \(Int(x)) kcal" }
                    if let x = a.distanceKm { s += ", \(String(format: "%.2f", x)) km" }
                    return s
                }
            }
            if let j = journal.days[day] {
                let answers = j.answers.keys.sorted().compactMap { id -> String? in
                    guard let a = j.answers[id] else { return nil }
                    var s = "\(journal.habit(id)?.title ?? id): \(a.yes ? "yes" : "no")"
                    if let t = a.time { s += " at \(clock.string(from: t))" }
                    if let c = a.count { s += " (\(c))" }
                    return s
                }
                if !answers.isEmpty { rec.journal = answers }
                let note = j.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                if !note.isEmpty { rec.notes = note }
            }
            out.append(rec)
        }

        let base = Baseline(history: allNights)
        var baseline: [String] = []
        if let b = base.lnRMSSD { baseline.append("Usual HRV \(Int(exp(b.mean - b.sd)))-\(Int(exp(b.mean + b.sd))) ms") }
        if let r = base.restingHR { baseline.append("usual lowest HR \(Int(r.mean - r.sd))-\(Int(r.mean + r.sd)) bpm") }
        if !baseline.isEmpty { baseline = [baseline.joined(separator: ", ") + " (from \(base.nights) nights)."] }

        let iso = ISO8601DateFormatter()
        iso.timeZone = .current
        return Payload(generatedAt: iso.string(from: now), timeZone: TimeZone.current.identifier,
                       appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
                       replyLanguage: AppLanguage.isArabic ? "Saudi Arabic dialect" : "English",
                       profile: profile(), baseline: baseline, days: out)
    }

    private static func profile() -> [String] {
        let d = UserDefaults.standard
        let sex = Sex(rawValue: d.string(forKey: SettingsKey.sex) ?? "") ?? .unset
        let height = d.object(forKey: SettingsKey.heightCm) as? Double ?? 175
        let weight = d.object(forKey: SettingsKey.weightKg) as? Double ?? 75
        let kcal = d.object(forKey: SettingsKey.kcalGoal) as? Double ?? 2300
        let protein = d.object(forKey: SettingsKey.proteinGoal) as? Double ?? 140
        let water = d.object(forKey: SettingsKey.waterGoal) as? Double ?? 2500
        let sleep = d.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8
        let name = (d.string(forKey: SettingsKey.name) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var lines: [String] = []
        if !name.isEmpty { lines.append("Name: \(name)") }
        lines.append("\(sex == .unset ? "Sex not set" : (sex == .woman ? "Female" : "Male")), age \(SettingsKey.age), \(Int(height)) cm, \(Int(weight)) kg, lives in Saudi Arabia")
        lines.append("Goals: \(Int(kcal)) kcal, \(Int(protein)) g protein, \(Int(water)) ml water, \(String(format: "%g", sleep)) h sleep a night")
        return lines
    }

    private static func posix(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = format
        return f
    }

    // MARK: Text for the Claude app

    /// A plain-text summary to paste or share into a Claude chat.
    static func text(context: ModelContext, days count: Int, now: Date = .now) -> String {
        let p = payload(context: context, days: count, now: now)
        var lines: [String] = []
        lines.append("Here is my health data from Wateen, my personal app for my Whoop 5.0 band, for the last \(count) days. Please look at it like a sports scientist and nutrition coach: tell me what stands out, what is improving or getting worse, how my sleep, food, caffeine and training seem to affect my recovery, and 2 or 3 concrete things to try. Say when something is only a guess. You are not my doctor.")
        lines.append("Please reply in \(p.replyLanguage).")
        lines.append("")
        lines.append("About me: " + p.profile.joined(separator: ". ") + ".")
        lines += p.baseline
        lines.append("Sleep stages, recovery and strain are Wateen's estimates from open methods unless marked as Whoop imports. Times are \(p.timeZone).")
        lines.append("")

        let filled = p.days.filter { !$0.isEmpty }
        if filled.isEmpty {
            lines.append("Nothing recorded or logged in these days yet.")
        }
        for d in filled {
            var parts: [String] = []
            if let s = d.sleep {
                var t = "slept \(s.asleepMin / 60)h \(s.asleepMin % 60)m (\(s.inBed)-\(s.outOfBed), efficiency \(s.efficiencyPct)%"
                let stages = [("deep", s.deepMin), ("REM", s.remMin), ("light", s.lightMin), ("awake", s.awakeMin)]
                    .compactMap { name, v in v.map { "\(name) \($0) min" } }
                if !stages.isEmpty { t += ", " + stages.joined(separator: ", ") }
                t += ")"
                if let v = s.hrvMs { t += ", HRV \(v) ms" }
                if let v = s.lowestHR { t += ", lowest HR \(v) bpm" }
                if let v = s.breathsPerMin { t += ", \(String(format: "%.1f", v)) breaths/min" }
                if s.source != "wateen estimate" { t += " [\(s.source)]" }
                parts.append(t)
            }
            if let v = d.recoveryPct { parts.append("recovery \(v)%") }
            if let v = d.strain { parts.append("strain \(String(format: "%.1f", v))/21") }
            if let v = d.steps { parts.append("\(v) steps") }
            if let v = d.burnedKcal { parts.append("burned \(v) kcal") }
            if let v = d.foodKcal {
                parts.append("ate \(v) kcal (\(d.proteinG ?? 0) g protein, \(d.carbsG ?? 0) g carbs, \(d.fatG ?? 0) g fat)")
            }
            if let v = d.waterMl { parts.append("water \(v) ml") }
            if let v = d.caffeineMg { parts.append("caffeine \(v) mg" + (d.lastCaffeine.map { ", last at \($0)" } ?? "")) }
            lines.append("\(d.weekday) \(d.date): " + parts.joined(separator: "; ") + ".")
            if let m = d.meals { lines.append("  Meals: " + m.joined(separator: "; ")) }
            if let w = d.workouts { lines.append("  Workouts: " + w.joined(separator: "; ")) }
            if let j = d.journal { lines.append("  Journal: " + j.joined(separator: "; ")) }
            if let n = d.notes { lines.append("  Notes: " + n) }
        }
        return lines.joined(separator: "\n")
    }
}
