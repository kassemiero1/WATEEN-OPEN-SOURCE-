import Foundation
import SwiftData
import WateenCore

/// A food the person saved (from a scan, an AI estimate or typed by hand), per serving.
@Model
final class SavedFood {
    var name: String
    var arabicName: String?
    var serving: String
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var barcode: String?
    var brand: String?
    var lastUsed: Date
    var uses: Int

    init(_ item: FoodItem) {
        name = item.name; arabicName = item.arabicName; serving = item.serving
        kcal = item.kcal; protein = item.protein; carbs = item.carbs; fat = item.fat
        barcode = item.barcode; brand = item.brand
        lastUsed = .now; uses = 0
    }

    var item: FoodItem {
        FoodItem(name: name, arabicName: arabicName, serving: serving, kcal: kcal, protein: protein,
                 carbs: carbs, fat: fat, barcode: barcode, brand: brand)
    }
}
