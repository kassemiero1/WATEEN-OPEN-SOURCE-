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
        WidgetCenter.shared.reloadAllTimelines()
    }
}
