import Foundation
import SwiftData
import WateenCore

/// One logged drink. Stored on device with SwiftData.
@Model
final class IntakeEntry {
    enum Kind: String, Codable { case caffeine, water, meal }

    var kindRaw: String
    /// Milligrams for caffeine, millilitres for water, kilocalories for a meal.
    var amount: Double
    var date: Date
    var label: String
    /// Grams, meals only. Optional so older stores migrate automatically.
    var protein: Double?
    var carbs: Double?
    var fat: Double?
    /// Links the entry to its Apple Health samples (sync identifier).
    var syncID: String?

    var kind: Kind { Kind(rawValue: kindRaw) ?? .water }

    init(kind: Kind, amount: Double, date: Date = .now, label: String,
         protein: Double? = nil, carbs: Double? = nil, fat: Double? = nil) {
        kindRaw = kind.rawValue
        self.amount = amount
        self.date = date
        self.label = label
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.syncID = UUID().uuidString
    }
}

extension Array where Element == IntakeEntry {
    var caffeineDoses: [CaffeineDose] {
        filter { $0.kind == .caffeine }.map { CaffeineDose(milligrams: $0.amount, time: $0.date) }
    }
    var waterEntries: [WaterEntry] {
        filter { $0.kind == .water }.map { WaterEntry(milliliters: $0.amount, time: $0.date) }
    }
}

// MARK: - Days, and meals eaten before (Meals.kt on Android)

extension Date {
    var minuteOfDay: Int { let c = Fmt.calendar.dateComponents([.hour, .minute], from: self); return (c.hour ?? 0) * 60 + (c.minute ?? 0) }
}

/// A meal eaten before, to log again in one tap.
struct MealAgain: Identifiable {
    let meal: IntakeEntry
    let caffeine: Double?
    let times: Int
    var id: String { meal.label }
}

/// Calories and protein of one day.
struct FoodDay {
    let day: Date
    let kcal: Double
    let protein: Double

    /// The first letter of a weekday: "W", "أ".
    static func letter(_ name: String) -> String { String(name.hasPrefix("ال") ? name.dropFirst(2).prefix(1) : name.prefix(1)) }
}

extension Array where Element == IntakeEntry {
    /// What was logged on the day that starts at `day`.
    func on(_ day: Date) -> [IntakeEntry] {
        let end = Fmt.calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
        return filter { $0.date >= day && $0.date < end }
    }

    /// The meals logged most over the last 30 days, each as it was last logged.
    func again(now: Date, most: Int = 6) -> [MealAgain] {
        let recent = filter { $0.date > now.addingTimeInterval(-30 * 86_400) && $0.date <= now }
        let groups = Dictionary(grouping: recent.filter { $0.kind == .meal && $0.label != "Meal" }) { $0.label.trimmingCharacters(in: .whitespaces).lowercased() }
        let all = groups.values.compactMap { same -> MealAgain? in
            guard let last = same.max(by: { $0.date < $1.date }) else { return nil }
            let drink = recent.first { $0.kind == .caffeine && $0.date == last.date && $0.label == last.label }
            return MealAgain(meal: last, caffeine: drink?.amount, times: same.count)
        }
        return [MealAgain](all.sorted { ($0.times, $0.meal.date) > ($1.times, $1.meal.date) }.prefix(most))
    }

    /// Calories and protein for the seven days ending on `last`, oldest first.
    func week(endingOn last: Date) -> [FoodDay] {
        let cal = Fmt.calendar
        return (0..<7).reversed().map { b in
            let d = cal.date(byAdding: .day, value: -b, to: last)!
            let meals = on(d).filter { $0.kind == .meal }
            return FoodDay(day: d, kcal: meals.reduce(0) { $0 + $1.amount }, protein: meals.reduce(0) { $0 + ($1.protein ?? 0) })
        }
    }
}

// MARK: - Names in the app's language

extension IntakeEntry {
    /// The entry's name in the app's language. Entries keep the name they were
    /// logged with, so a built-in food logged in English shows its Arabic name
    /// in Arabic (and the other way round), and presets go through the catalog.
    var displayName: String { FoodNames.display(label).displayDigits }
}

enum FoodNames {
    private static let pairs: [(en: String, ar: String)] =
        FoodLibrary.saudi.compactMap { f in f.arabicName.map { (f.name, $0) } }
    private static let toArabic = Dictionary(pairs.map { ($0.en, $0.ar) }, uniquingKeysWith: { a, _ in a })
    private static let toEnglish = Dictionary(pairs.map { ($0.ar, $0.en) }, uniquingKeysWith: { a, _ in a })

    static func display(_ label: String) -> String {
        if label == "Caffeine" { return tr("Caffeine (logged)") }
        if AppLanguage.isArabic, let ar = toArabic[label] { return ar }
        if !AppLanguage.isArabic, let en = toEnglish[label] { return en }
        // Catalog lookup without formatting, so a "%" in a typed name is safe.
        return L10n.bundle.localizedString(forKey: label, value: label, table: nil).displayDigits
    }
}
