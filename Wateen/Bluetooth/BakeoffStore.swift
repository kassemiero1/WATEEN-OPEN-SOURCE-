import Foundation
import WateenCore

/// Reference numbers (Whoop's), the versions in use, and the scoreboard run
/// over every recorded night in the band store.
enum BakeoffStore {
    private static let d = UserDefaults.standard
    private static var folder: URL { BandStore.shared.folder }
    /// Demo mode keeps its own picks, so it never changes the real ones.
    private static var prefix: String { DemoMode.isOn ? "demo.bakeoff." : "bakeoff." }
    private static var screenshotsURL: URL { folder.appendingPathComponent("reference-stages.json") }

    // MARK: Versions in use

    /// Manual picks per metric; "auto" or missing means the scoreboard decides.
    static func manual(_ m: BakeoffMetric) -> String? {
        let v = d.string(forKey: prefix + "manual." + m.rawValue)
        return v == "auto" ? nil : v
    }
    static func setManual(_ id: String?, for m: BakeoffMetric) {
        d.set(id ?? "auto", forKey: prefix + "manual." + m.rawValue)
    }

    /// What the live analytics use. Written after each scoreboard run.
    static var choice: BakeoffChoice {
        get {
            var c = d.data(forKey: prefix + "choice").flatMap { try? JSONDecoder().decode(BakeoffChoice.self, from: $0) } ?? BakeoffChoice()
            // A pick saved (or locked in) before a metric became manual-only gives way to Wateen's own.
            for m in MetricBoard.manualOnly where manual(m) == nil { c.ids[m] = nil; c.cal[m] = nil; c.blend[m] = nil }
            return c
        }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: prefix + "choice") }
    }

    // MARK: Lock-in

    /// After the Whoop month there are no new Whoop numbers to check against, so
    /// the picks are frozen as they stood. Manual picks still apply on top.
    static var lockedOn: Date? { d.object(forKey: prefix + "lockedOn") as? Date }
    private static var locked: BakeoffChoice? {
        d.data(forKey: prefix + "locked").flatMap { try? JSONDecoder().decode(BakeoffChoice.self, from: $0) }
    }

    static func lock(_ c: BakeoffChoice, on day: Date = .now) {
        d.set(try? JSONEncoder().encode(c), forKey: prefix + "locked")
        d.set(day, forKey: prefix + "lockedOn")
    }

    static func unlock() {
        d.removeObject(forKey: prefix + "locked")
        d.removeObject(forKey: prefix + "lockedOn")
    }

    /// Three days after the membership ends, which leaves time to import the final export.
    static var shouldAutoLock: Bool {
        guard !DemoMode.isOn, lockedOn == nil, !d.bool(forKey: "bakeoff.autoLockDone"),
              let end = UnlockWindow.membershipEnd else { return false }
        return Date.now >= end.addingTimeInterval(3 * 86_400)
    }

    // MARK: Screenshot stages

    static func screenshots() -> [ReferenceStages] {
        SafeFile.list(of: ReferenceStages.self, at: screenshotsURL)
    }

    static func save(_ r: ReferenceStages) {
        guard let saved = SafeFile.listToChange(of: ReferenceStages.self, at: screenshotsURL) else { return }
        var all = saved.filter { !Fmt.calendar.isDate($0.wakeDay, inSameDayAs: r.wakeDay) }
        all.append(r)
        all.sort { $0.wakeDay < $1.wakeDay }
        SafeFile.save(all, to: screenshotsURL)
    }

    static func remove(_ day: Date) {
        guard let saved = SafeFile.listToChange(of: ReferenceStages.self, at: screenshotsURL) else { return }
        let all = saved.filter { !Fmt.calendar.isDate($0.wakeDay, inSameDayAs: day) }
        SafeFile.save(all, to: screenshotsURL)
    }

    // MARK: References and replay

    static func references() -> [Date: ReferenceDay] {
        let store = BandStore.shared
        let shots = screenshots().map { s in
            ReferenceDay(wakeDay: s.wakeDay, values: [.sleepTime: s.asleepMinutes], stages: s, sources: ["screenshot"])
        }
        let whoop = store.savedImport().map { ReferenceDay.from(whoop: $0) } ?? []
        let apple = store.savedAppleImport()?.whoopReference ?? []
        // Screenshots first: the person checked them.
        return ReferenceDay.merge([shots, whoop, apple])
    }

    /// Recorded nights in the store, from the earliest record to today.
    static func recordedNights(days: Int = 60) -> [BakeoffNight] {
        let store = BandStore.shared
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: .now)
        var out: [BakeoffNight] = []
        for i in (0..<days).reversed() {
            guard let day = cal.date(byAdding: .day, value: -i, to: today) else { continue }
            let from = day.addingTimeInterval(-6 * 3600), to = day.addingTimeInterval(14 * 3600)
            let window = Epoch.build(from: store.records(from: from, to: to))
            guard window.count >= 360 else { continue }
            let dayEpochs = Epoch.build(from: store.records(from: day, to: day.addingTimeInterval(86400)))
            out.append(BakeoffNight(wakeDay: day, sleepWindow: window, dayEpochs: dayEpochs))
        }
        return out
    }

    /// Runs the whole bake-off and updates the versions in use.
    static func run() -> [MetricBoard] {
        let profile = BakeoffProfile(age: SettingsKey.age,
                                     female: (d.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue,
                                     weightKg: d.object(forKey: SettingsKey.weightKg) as? Double,
                                     heightCm: d.object(forKey: SettingsKey.heightCm) as? Double)
        let need = d.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8
        let boards = Bakeoff.run(nights: recordedNights(), references: references(), profile: profile, needHours: need)
        var ids: [BakeoffMetric: String] = [:]
        var cal: [BakeoffMetric: [Double]] = [:]
        var blend: [BakeoffMetric: [String]] = [:]
        func take(_ b: MetricBoard, _ id: String?) {
            ids[b.metric] = id
            cal[b.metric] = nil; blend[b.metric] = nil
            guard let id else { return }
            if let c = b.calibration[id] { cal[b.metric] = c }
            let base = id.hasSuffix(Calibration.suffix) ? String(id.dropLast(Calibration.suffix.count)) : id
            if let parts = b.blends[base] { blend[b.metric] = parts }
        }
        if let frozen = locked {
            ids = frozen.ids; cal = frozen.cal; blend = frozen.blend
            for b in boards where manual(b.metric) != nil { take(b, b.inUse(manual: manual(b.metric))?.id) }
        } else {
            for b in boards { take(b, b.inUse(manual: manual(b.metric))?.id) }
        }
        // Sleep time and stages come from one detector: stages lead when scored.
        if locked == nil, let st = boards.first(where: { $0.metric == .stages }), st.winner != nil || manual(.stages) != nil {
            ids[.sleepTime] = st.inUse(manual: manual(.stages))?.id
        }
        let next = BakeoffChoice(ids: ids, cal: cal, blend: blend)
        choice = next
        if shouldAutoLock && boards.contains(where: { $0.winner != nil }) {
            lock(next)
            d.set(true, forKey: "bakeoff.autoLockDone")
        }
        return boards
    }
}
