import Foundation

/// The meal an entry belongs to, from its time alone. (Meals.kt on Android.)
public enum MealTime: String, CaseIterable, Identifiable, Sendable {
    case suhoor, late, breakfast, lunch, iftar, dinner
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .suhoor: "Suhoor"
        case .late: "Late night"
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .iftar: "Iftar"
        case .dinner: "Dinner"
        }
    }

    /// Minutes after midnight it is logged at on another day.
    public var minute: Int {
        switch self {
        case .suhoor: 240
        case .late: 60
        case .breakfast: 510
        case .lunch: 810
        case .iftar: 1095
        case .dinner: 1200
        }
    }

    public static func of(minute: Int, fasting: Bool) -> MealTime {
        let h = minute / 60
        if fasting {
            switch h {
            case 0...6: return .suhoor
            case 7...15: return .lunch
            case 16...20: return .iftar
            default: return .dinner
            }
        }
        switch h {
        case 0...3: return .late
        case 4...10: return .breakfast
        case 11...16: return .lunch
        default: return .dinner
        }
    }

    /// The meals shown even when nothing is logged.
    public static func usual(fasting: Bool) -> [MealTime] { fasting ? [.suhoor, .iftar] : [.breakfast, .lunch, .dinner] }
}
