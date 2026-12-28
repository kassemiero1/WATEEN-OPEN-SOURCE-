import Foundation
import SwiftData
import WateenCore
import WidgetKit

/// Writes today's totals for the home-screen widget and asks it to redraw.
enum WidgetSync {
    @MainActor
    static func update(_ context: ModelContext, now: Date = .now) {
        let start = Fmt.calendar.startOfDay(for: now)
        let halfLife = UserDefaults.standard.object(forKey: SettingsKey.caffeineHalfLife) as? Double ?? 5
        let since = min(start, now.addingTimeInterval(-CaffeineModel(halfLifeHours: halfLife).lookback))
        let descriptor = FetchDescriptor<IntakeEntry>(predicate: #Predicate { $0.date >= since })
        let entries = (try? context.fetch(descriptor)) ?? []
        let today = entries.filter { $0.date >= start }
        let meals = today.filter { $0.kind == .meal }
        let d = UserDefaults.standard
        let snapshot = TodaySnapshot(
            day: now,
            kcal: meals.reduce(0) { $0 + $1.amount },
            kcalGoal: d.object(forKey: SettingsKey.kcalGoal) as? Double ?? 2300,
            protein: meals.reduce(0) { $0 + ($1.protein ?? 0) },
            proteinGoal: d.object(forKey: SettingsKey.proteinGoal) as? Double ?? 140,
            waterML: today.filter { $0.kind == .water }.reduce(0) { $0 + $1.amount },
            waterGoalML: d.object(forKey: SettingsKey.waterGoal) as? Double ?? 2500,
            caffeine: entries.caffeineDoses,
            caffeineHalfLife: d.object(forKey: SettingsKey.caffeineHalfLife) as? Double ?? 5,
            ramadan: RamadanSchedule.isActive(now: now),
            suhoorEndMinutes: RamadanSchedule.suhoorEnd,
            iftarMinutes: RamadanSchedule.iftar(on: now))
        snapshot.save()
        UserDefaults(suiteName: TodaySnapshot.appGroup)?.set(AppLanguage.isArabic, forKey: "widget.arabic")
        UserDefaults(suiteName: TodaySnapshot.appGroup)?.set(AppDigits.useArabic, forKey: "widget.arabicDigits")
        body(now: now, reload: false)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// The scores for the Overview, Sleep, Recovery, Strain, rings and Wateen Age widgets.
    @MainActor
    static func body(now: Date = .now, reload: Bool = true) {
        // Demo numbers never reach the widgets.
        guard !DemoMode.isOn else { return }
        let i = BandInsights.shared
        guard i.settled else { return }
        let old = BodySnapshot.load()
        let target = StrainTarget.range(recovery: i.recovery?.score)
        // The age is worked out only when its pages open, so the last one stays until then.
        let result = HealthspanModel.shared.age, revealed = UserDefaults.standard.bool(forKey: AgeReveal.key)
        let new = BodySnapshot(date: now, recovery: i.recovery?.score, asleepMinutes: i.night?.asleepMinutes, strain: i.strain?.strain,
                               hrv: i.night?.rmssd, restingHR: i.night?.restingHR, notScored: i.night?.lowQuality ?? false,
                               sleepScore: SleepNumbers.percent(i), calories: i.burn?.totalKcal, streak: Achievements.shared.streak,
                               battery: BandHub.ble.battery.map { Int($0.rounded()) },
                               targetLow: target?.lowerBound, targetHigh: target?.upperBound,
                               age: revealed ? result?.age ?? old?.age : nil, ageGap: revealed ? result?.gap ?? old?.ageGap : nil)
        guard new.looksDifferent(from: old, calendar: Fmt.calendar) else { return }
        new.save()
        if reload { for kind in ["WateenBody", "WateenSleep", "WateenRecovery", "WateenStrain", "WateenRings", "WateenAge"] { WidgetCenter.shared.reloadTimelines(ofKind: kind) } }
    }
}
