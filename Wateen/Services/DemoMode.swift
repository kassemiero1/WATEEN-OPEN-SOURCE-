import Foundation
import SwiftUI
import WateenCore

/// Settings > Demo mode: three weeks of made-up band data so every screen can
/// be reviewed before the band arrives. It lives in its own folder and its own
/// scoreboard picks; the real store, meals and logs are never touched, and
/// turning it off deletes it.
enum DemoMode {
    static let key = "demo.on"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    @MainActor
    static func turnOn() async {
        let age = SettingsKey.age
        let female = (UserDefaults.standard.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue
        let need = UserDefaults.standard.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8
        UserDefaults.standard.set(true, forKey: key)
        // The Journal has a file of its own in demo mode: never carry one's days into the other.
        JournalStore.shared.load()
        // UI tests and screenshots skip the bake-off: in a debug build it runs for many minutes,
        // longer than any test waits, and no screen they check needs its results.
        #if DEBUG
        let bakeoff = UITestHook.screen == nil
        #else
        let bakeoff = true
        #endif
        await Task.detached(priority: .userInitiated) {
            let store = BandStore.shared
            store.eraseDemo()
            let set = DemoData.make(end: .now, age: age, female: female)
            store.saveDemo(set.records)
            store.saveImport(set.whoop)
            for s in set.screenshots { BakeoffStore.save(s) }
            seedHistory(records: set.records, age: age, female: female, need: need)
            if bakeoff { _ = BakeoffStore.run() }
        }.value
        BandInsights.shared.refresh()
    }

    @MainActor
    static func turnOff() {
        UserDefaults.standard.set(false, forKey: key)
        JournalStore.shared.load()
        BandStore.shared.eraseDemo()
        for k in UserDefaults.standard.dictionaryRepresentation().keys where k.hasPrefix("demo.bakeoff.") {
            UserDefaults.standard.removeObject(forKey: k)
        }
        BandInsights.shared.refresh()
    }

    /// Nights and day summaries for the past days, as if the band had been worn.
    nonisolated private static func seedHistory(records: [BandRecord], age: Int, female: Bool, need: Double) {
        let store = BandStore.shared
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: .now)
        let byTime = records.sorted { $0.time < $1.time }
        var nights: [SleepNight] = []
        for i in (1...21).reversed() {
            guard let day = cal.date(byAdding: .day, value: -i, to: today) else { continue }
            let from = day.addingTimeInterval(-6 * 3600), to = day.addingTimeInterval(14 * 3600)
            let window = byTime.filter { $0.time >= from && $0.time < to }
            guard let n = SleepAnalyzer.analyze(Epoch.build(from: window)) else { continue }
            store.upsert(n); nights.append(n)
            let dayRecs = byTime.filter { $0.time >= n.outOfBed && $0.time < day.addingTimeInterval(86400) }
            let dayEpochs = Epoch.build(from: dayRecs)
            let s = StrainScore(epochs: dayEpochs, restingHR: n.effortRestHR ?? 60, age: age, female: female)
            let rec = RecoveryHistory.scores(nights: nights, sleepNeedHours: need).last { cal.isDate($0.night.outOfBed, inSameDayAs: day) }
            let burn = EnergyBurn(epochs: Epoch.build(from: byTime.filter { $0.time >= day && $0.time < day.addingTimeInterval(86400) }),
                                  elapsed: 86400, restingHR: n.effortRestHR ?? 60, age: age, female: female, weightKg: 75, heightCm: 175)
            store.upsert(day: DaySummary(day: day, strain: s.strain, recovery: rec?.score.score,
                                         steps: dayEpochs.reduce(0) { $0 + $1.steps }, kcal: burn.totalKcal))
        }
    }
}

/// A small tag shown on Today while demo mode is on.
struct DemoBadge: View {
    @AppStorage(DemoMode.key) private var on = false
    var body: some View {
        if on {
            // In the toolbar iOS shows only the icon, so tapping explains it and offers the way out.
            Menu {
                Text("Demo data is showing: these numbers are made up so you can see the app before the band arrives.")
                Button("Turn off demo data", systemImage: "xmark.circle", role: .destructive) { DemoMode.turnOff() }
            } label: {
                Label("Demo data", systemImage: "sparkles")
                    .font(.w(.caption, .semibold))
            }
            .accessibilityLabel(tr("Demo data is showing"))
        }
    }
}

/// Settings section.
struct DemoSection: View {
    @AppStorage(DemoMode.key) private var on = false
    @State private var busy = false

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { on }, set: { v in
                busy = true
                Task {
                    if v { await DemoMode.turnOn() } else { DemoMode.turnOff() }
                    busy = false
                }
            })) {
                HStack {
                    Text("Demo mode")
                    if busy { Spacer(); ProgressView() }
                }
            }
            .disabled(busy)
        } header: {
            Text("Preview")
        } footer: {
            Text("Fills Sleep, Recovery, Strain, Lab and the Scoreboard with three weeks of made-up band data, so you can look around before the band arrives. Your real data, meals and logs are kept apart and never changed. Turning it off deletes the demo data.")
        }
    }
}

/// Demo mode as a WHOOP-style switch row (Settings > About).
struct DemoToggleRow: View {
    @AppStorage(DemoMode.key) private var on = false
    @State private var busy = false

    var body: some View {
        WSettingsGroup(title: "Preview") {
            HStack {
                WToggleRow(title: "Demo mode", isOn: Binding(get: { on }, set: { v in
                    busy = true
                    Task {
                        if v { await DemoMode.turnOn() } else { DemoMode.turnOff() }
                        busy = false
                    }
                }))
                .disabled(busy)
                if busy { ProgressView() }
            }
            WSettingsNote(text: "Fills Sleep, Recovery, Strain, Lab and the Scoreboard with three weeks of made-up band data, so you can look around before the band arrives. Your real data, meals and logs are kept apart and never changed. Turning it off deletes the demo data.")
        }
    }
}
