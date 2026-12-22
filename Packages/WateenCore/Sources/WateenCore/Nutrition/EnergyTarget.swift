import Foundation

// MARK: - Daily calorie and macro targets from body stats
//
// Resting energy: Mifflin-St Jeor (1990), the equation most dietitians use.
//   men:   10 kg + 6.25 cm - 5 age + 5
//   women: 10 kg + 6.25 cm - 5 age - 161
// Daily energy = resting x activity factor, then a goal adjustment.
// Protein by body weight (1.6-2.2 g/kg by goal), fat 27 % of
// calories, carbs fill the rest. Metric only.

public enum BiologicalSex: String, Sendable, CaseIterable { case male, female }

public enum ActivityLevel: String, Sendable, CaseIterable, Identifiable {
    case sedentary, light, moderate, active, veryActive
    public var id: Self { self }
    public var factor: Double {
        switch self {
        case .sedentary: 1.2
        case .light: 1.375
        case .moderate: 1.55
        case .active: 1.725
        case .veryActive: 1.9
        }
    }
    public var title: String {
        switch self {
        case .sedentary: "Mostly sitting"
        case .light: "Light (1-3 workouts a week)"
        case .moderate: "Moderate (3-5 a week)"
        case .active: "Active (6-7 a week)"
        case .veryActive: "Very active (hard daily training)"
        }
    }
}

public enum WeightGoal: String, Sendable, CaseIterable, Identifiable {
    // Raw values "lose", "maintain" and "gain" are kept so saved choices carry over
    // ("gain" is now Bulk).
    case lose, cut, recomp, maintain, muscle, gain
    public var id: Self { self }
    /// Fraction of maintenance calories.
    public var multiplier: Double {
        switch self {
        case .lose: 0.8
        case .cut: 0.8
        case .recomp: 0.95
        case .maintain: 1.0
        case .muscle: 1.08
        case .gain: 1.15
        }
    }
    /// Protein in g per kg of body weight. Higher in a deficit to hold on to muscle.
    public var proteinPerKg: Double {
        switch self {
        case .lose: 2.0
        case .cut, .recomp: 2.2
        case .maintain: 1.6
        case .muscle: 2.0
        case .gain: 1.8
        }
    }
    public var title: String {
        switch self {
        case .lose: "Lose weight"
        case .cut: "Cut"
        case .recomp: "Recomp"
        case .maintain: "Maintain"
        case .muscle: "Gain muscle"
        case .gain: "Bulk"
        }
    }
    /// One line on what the goal does, shown under the picker.
    public var detail: String {
        switch self {
        case .lose: "About 20% under maintenance."
        case .cut: "About 20% under maintenance, high protein to keep muscle."
        case .recomp: "Slightly under maintenance, high protein. Lose fat and build muscle slowly."
        case .maintain: "Eat what you burn."
        case .muscle: "A small surplus (lean bulk) for muscle with little fat."
        case .gain: "A bigger surplus to gain size and strength faster."
        }
    }
}

public struct EnergyTarget: Equatable, Sendable {
    public let restingKcal: Double
    public let maintenanceKcal: Double
    public let kcal: Double
    public let proteinG: Double
    public let carbsG: Double
    public let fatG: Double

    public init(sex: BiologicalSex, age: Int, heightCm: Double, weightKg: Double,
                activity: ActivityLevel, goal: WeightGoal) {
        let base = 10 * weightKg + 6.25 * heightCm - 5 * Double(age)
        let bmr = base + (sex == .male ? 5 : -161)
        restingKcal = bmr
        maintenanceKcal = bmr * activity.factor
        let floor: Double = sex == .male ? 1500 : 1200
        let target = max(floor, maintenanceKcal * goal.multiplier)
        kcal = (target / 10).rounded() * 10
        proteinG = (weightKg * goal.proteinPerKg).rounded()
        fatG = (kcal * 0.27 / 9).rounded()
        carbsG = max(0, ((kcal - proteinG * 4 - fatG * 9) / 4).rounded())
    }
}
