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
