import Foundation
import WateenCore

/// The last numbers Home showed, kept so it opens on them, as WHOOP does, while today is worked
/// out again.
/// Only a copy: it lives in the phone's Caches, never in backups, and deleting it loses nothing.
struct LastInsights: Codable {
    struct Recovery: Codable { let day: Date; let score: Int }
    let saved: Date
    let span: TrackingDay.Span
    let night: SleepNight?
    let recovery: RecoveryScore?
    let strain: StrainScore?
    let baseline: Baseline
    let steps: Int?
    let burn: EnergyBurn?
    let zones: HeartZones?
    let stress: StressDay?
    let nap: Nap?
    let need: Double?
    let lastNightNeed: NightNeed?
    let nightNaps: [Nap]?
    let cycleMatched: Bool
    let workouts: [DetectedWorkout]
    let resp: Double?
    let recoveries: [Recovery]
    let week: [DaySummary]

    private static var url: URL { AppCache.url(DemoMode.isOn ? "last-insights-demo.json" : "last-insights.json") }

    /// Only for the day still going: yesterday's numbers must never look like today's.
    static func load(now: Date = .now) -> LastInsights? {
        guard let last = AppCache.read(LastInsights.self, from: url), last.saved <= now, now.timeIntervalSince(last.saved) < 86400,
              last.span.label == TrackingDay.current(now: now, nights: BandStore.shared.nights(), calendar: Fmt.calendar).label else { return nil }
        return last
    }

    /// At most once a minute: new band data can work today out again every few seconds.
    func save() {
        guard Self.written.map({ saved.timeIntervalSince($0) > 60 }) ?? true else { return }
        Self.written = saved
        AppCache.write(self, to: Self.url)
    }
    /// Only one refresh runs at a time.
    private static var written: Date?

    static func erase() { written = nil; AppCache.remove(url) }
}

/// Files the app can always make again.
enum AppCache {
    static func url(_ name: String) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
    }

    /// The app version that wrote a file: another version may calculate differently.
    private struct Kept<T: Codable>: Codable { let build: String; let value: T }
    private static var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "" }

    static func read<T: Codable>(_ type: T.Type, from url: URL) -> T? {
        guard let d = try? Data(contentsOf: url), let k = try? JSONDecoder().decode(Kept<T>.self, from: d), k.build == build else { return nil }
        return k.value
    }

    static func write<T: Codable>(_ value: T, to url: URL) {
        guard let d = try? JSONEncoder().encode(Kept(build: build, value: value)) else { return }
        try? d.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func remove(_ url: URL) { try? FileManager.default.removeItem(at: url) }
}
