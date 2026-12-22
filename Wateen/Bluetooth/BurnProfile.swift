import Foundation
import WateenCore

/// The person's calorie model: their body settings, scaled to WHOOP's own calories
/// when a WHOOP export has been imported. Safe off the main thread.
enum BurnProfile {
    private static let lock = NSLock()
    private static var cached: (stamp: Date?, workouts: [WhoopWorkout])?

    static func model(restingHR: Double, maxHR: Double?) -> BurnModel {
        let d = UserDefaults.standard
        let base = BurnModel(restingHR: restingHR, maxHR: maxHR, age: SettingsKey.age,
                             female: (d.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue,
                             weightKg: d.object(forKey: SettingsKey.weightKg) as? Double ?? 75,
                             heightCm: d.object(forKey: SettingsKey.heightCm) as? Double ?? 175)
        // Demo days are made up: never calibrate them against a real import.
        return DemoMode.isOn ? base : base.calibrated(to: whoopWorkouts())
    }

    /// The imported WHOOP workouts, read once per import.
    private static func whoopWorkouts() -> [WhoopWorkout] {
        let store = BandStore.shared
        let stamp = store.importDate
        lock.lock(); defer { lock.unlock() }
        if let c = cached, c.stamp == stamp { return c.workouts }
        let w = stamp == nil ? [] : (store.savedImport()?.workouts ?? [])
        cached = (stamp, w)
        return w
    }

    /// Calories for one activity from the band's epochs while it lasted (resting share included).
    static func kcal(_ w: DetectedWorkout, epochs: [Epoch], model: BurnModel) -> Double {
        let inside = epochs.filter { $0.start >= w.start && $0.start < w.end }
        guard inside.contains(where: { $0.bpm != nil }) else { return model.kcal(avgHR: w.avgHR, minutes: w.minutes) }
        return EnergyBurn(epochs: inside, elapsed: w.minutes * 60, model: model).totalKcal
    }
}
