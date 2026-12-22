import Foundation

// MARK: - Open Food Facts
//
// Free, open barcode database with Saudi and Gulf products (628 is Saudi
// Arabia's GS1 prefix). Lookup: GET
//   https://world.openfoodfacts.org/api/v2/product/{barcode}.json?fields=...
// Parsing lives here so it's unit-tested; the network call is in the app.

public enum OpenFoodFacts {
    public static func productURL(barcode: String) -> URL? {
        let digits = barcode.filter(\.isNumber)
        guard (6...14).contains(digits.count) else { return nil }
        return URL(string: "https://world.openfoodfacts.org/api/v2/product/\(digits).json?fields=product_name,product_name_ar,product_name_en,brands,serving_size,serving_quantity,nutriments")
    }

    /// Per serving when the product gives one, otherwise per 100 g.
    public static func parse(_ data: Data, barcode: String) -> FoodItem? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["status"] as? Int) == 1 || root["status"] as? String == "success",
              let p = root["product"] as? [String: Any] else { return nil }
        let n = p["nutriments"] as? [String: Any] ?? [:]
        func num(_ key: String) -> Double? {
            if let d = n[key] as? Double { return d }
            if let i = n[key] as? Int { return Double(i) }
            if let s = n[key] as? String { return Double(s) }
            return nil
        }
        let servingQty: Double? = {
            if let d = p["serving_quantity"] as? Double { return d }
            if let s = p["serving_quantity"] as? String { return Double(s) }
            if let i = p["serving_quantity"] as? Int { return Double(i) }
            return nil
        }()
        let hasServing = num("energy-kcal_serving") != nil
        let suffix = hasServing ? "_serving" : "_100g"
        guard let kcal = num("energy-kcal" + suffix) ?? num("energy" + suffix).map({ $0 / 4.184 }) else { return nil }
        let en = (p["product_name_en"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let generic = (p["product_name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let ar = (p["product_name_ar"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let brand = (p["brands"] as? String)?.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) }
        let serving = hasServing ? ((p["serving_size"] as? String) ?? servingQty.map { "\(Int($0)) g" } ?? "1 serving") : "100 g"
        return FoodItem(name: en ?? generic ?? ar ?? "Product \(barcode)", arabicName: ar, serving: serving,
                        kcal: kcal.rounded(), protein: num("proteins" + suffix) ?? 0,
                        carbs: num("carbohydrates" + suffix) ?? 0, fat: num("fat" + suffix) ?? 0,
                        barcode: barcode, brand: brand)
    }
}
