import Foundation

// MARK: - Foods
//
// A food is per serving. The built-in library (FoodLibraryData.swift) holds a
// few hundred everyday foods and drinks, international and Saudi, with typical
// portions (they vary, so the app marks them as estimates).

public struct FoodItem: Hashable, Sendable, Identifiable, Codable {
    public var id: String { barcode ?? "\(name)|\(serving)" }
    public var name: String
    public var arabicName: String?
    public var serving: String
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var barcode: String?
    public var brand: String?
    /// The serving in Arabic ("صحن (400 غ)"), for built-in foods.
    public var arabicServing: String?
    /// Caffeine in mg per serving, for coffees, teas, colas and energy drinks.
    public var caffeine: Double?
    /// Library section title (built-in foods only).
    public var category: String?

    public init(name: String, arabicName: String? = nil, serving: String, kcal: Double,
                protein: Double, carbs: Double, fat: Double, barcode: String? = nil, brand: String? = nil,
                arabicServing: String? = nil, caffeine: Double? = nil, category: String? = nil) {
        self.name = name; self.arabicName = arabicName; self.serving = serving
        self.kcal = kcal; self.protein = protein; self.carbs = carbs; self.fat = fat
        self.barcode = barcode; self.brand = brand
        self.arabicServing = arabicServing; self.caffeine = caffeine; self.category = category
    }

    /// Match English or Arabic names, ignoring case and Arabic letter variants.
    public func matches(_ query: String) -> Bool {
        let q = FoodItem.fold(query)
        guard !q.isEmpty else { return true }
        return [name, arabicName ?? "", brand ?? ""].contains { FoodItem.fold($0).contains(q) }
    }

    /// Lowercase, strip diacritics and tashkeel, unify alef/ya/ta marbuta forms.
    public static func fold(_ s: String) -> String {
        var t = s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let map: [Character: Character] = ["أ": "ا", "إ": "ا", "آ": "ا", "ى": "ي", "ة": "ه", "ؤ": "و", "ئ": "ي"]
        t = String(t.map { map[$0] ?? $0 })
        t = String(String.UnicodeScalarView(t.unicodeScalars.filter { !(0x064B...0x0652).contains($0.value) && $0.value != 0x0640 }))
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum FoodLibrary {
    /// Every built-in food and drink, in browse order.
    public static let all: [FoodItem] = table.split(separator: "\n").compactMap { line in
        let f = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count == 11, let c = Int(f[0]), categories.indices.contains(c),
              let kcal = Double(f[5]), let p = Double(f[6]), let carbs = Double(f[7]), let fat = Double(f[8])
        else { return nil }
        return FoodItem(name: f[1], arabicName: f[2], serving: f[3], kcal: kcal, protein: p, carbs: carbs, fat: fat,
                        brand: f[10].isEmpty ? nil : f[10], arabicServing: f[4],
                        caffeine: Double(f[9]), category: categories[c])
    }

    /// Search results: names that start with the query first, then the rest.
    public static func search(_ query: String) -> [FoodItem] {
        let q = FoodItem.fold(query)
        let hits = all.filter { $0.matches(query) }
        guard !q.isEmpty else { return hits }
        func starts(_ f: FoodItem) -> Bool {
            [f.name, f.arabicName ?? ""].contains { FoodItem.fold($0).hasPrefix(q) }
        }
        return hits.filter(starts) + hits.filter { !starts($0) }
    }

    @available(*, deprecated, renamed: "all")
    public static var saudi: [FoodItem] { all }
}
