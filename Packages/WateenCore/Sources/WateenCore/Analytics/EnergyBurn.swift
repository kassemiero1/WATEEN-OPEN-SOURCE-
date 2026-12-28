import Foundation

// MARK: - Calories burned
//
// Resting burn: Harris-Benedict (1918), spread evenly over the day.
//
// Active burn: a share of the most the body can burn, (VO₂max − 3.5) × weight × 5 kcal/L.
// VO₂max is the person's own when known, else the ACSM norm for age and sex. The share
// comes from heart-rate reserve above the usual resting heart rate: nothing under 30 % of
// it, faded in by 40 %, and 1.72 × reserve^2.5, never over 1. Below moderate effort heart
// rate also rises from posture, food, heat and stress, so it counts for less than exercise
// tables (Swain & Leutholtz 1997) would give.
//
// When WHOOP's own workouts have been imported, the active part is scaled by
// the median ratio between WHOOP's calories and this model on those
// workouts, so Wateen lands where WHOOP does for this person. Estimate.

public struct BurnModel: Sendable, Equatable {
    /// Resting calories per minute (Harris-Benedict / 1440).
    public let bmrPerMin: Double
    /// The usual resting heart rate, as strain counts from.
    public let restingHR: Double
    public let maxHR: Double
    /// Active kcal per minute at 100 % of heart-rate reserve (after `scale`).
    public let perReserve: Double
    /// Personal factor from imported WHOOP workouts (1 when none).
    public let scale: Double

    /// - Parameters:
    ///   - restingHR: the usual resting HR (the baseline's, not last night's).
    ///   - vo2max: ml/kg/min when known; else the norm for age and sex.
    public init(restingHR: Double, maxHR: Double?, age: Int, female: Bool, weightKg: Double, heightCm: Double,
                vo2max: Double? = nil, scale: Double = 1) {
        bmrPerMin = Self.bmr(age: age, female: female, weightKg: weightKg, heightCm: heightCm) / 1440
        self.restingHR = restingHR
        self.maxHR = max(maxHR ?? HeartZones.ageMax(age: age), self.restingHR + 40)
        let vo2 = vo2max ?? Self.normVO2max(age: age, female: female)
        self.scale = scale
        perReserve = max(0, vo2 - 3.5) * weightKg * 5 / 1000 * scale
    }

    public static func bmr(age: Int, female: Bool, weightKg: Double, heightCm: Double) -> Double {
        female ? 655.0955 + 9.5634 * weightKg + 1.8496 * heightCm - 4.6756 * Double(age)
            : 66.473 + 13.7516 * weightKg + 5.0033 * heightCm - 6.755 * Double(age)
    }

    /// ACSM's median VO₂max by age and sex, as a straight line (ml/kg/min).
    public static func normVO2max(age: Int, female: Bool) -> Double {
        let a = Double(min(80, max(18, age)))
        return female ? 44.5 - 0.30 * a : 51.5 - 0.33 * a
    }

    /// Share of heart-rate reserve, 0-1.
    public func share(_ hr: Double) -> Double {
        min(1, max(0, (hr - restingHR) / (maxHR - restingHR)))
    }

    /// The share of the most the body can burn, for a share of heart-rate reserve.
    public static func effort(_ f: Double) -> Double {
        min(1, 1.72 * min(1, max(0, (f - 0.3) / 0.1)) * pow(max(0, f), 2.5))
    }

    public func activePerMin(hr: Double) -> Double { perReserve * Self.effort(share(hr)) }

    /// Calories for an activity from its average heart rate, resting share included
    /// (WHOOP's activity calories are the whole burn while it lasted).
    public func kcal(avgHR: Double, minutes: Double) -> Double {
        ((bmrPerMin + activePerMin(hr: avgHR)) * minutes).rounded()
    }

    /// How far the model reads under a workout's calories when it only has the average heart rate:
    /// an average hides the hard minutes, and WHOOP's averages sit about 4 beats under the band's.
    static let averageGap = 1.2

    /// The same model, scaled to WHOOP's calories on imported workouts.
    /// Needs 3+ workouts of 10+ minutes at 40 % of reserve or more; the factor is kept within 0.5-1.5.
    public func calibrated(to workouts: [WhoopWorkout]) -> BurnModel {
        let ratios: [Double] = workouts.compactMap { w in
            guard let kcal = w.kcal, let hr = w.avgHR,
                  let mins = w.durationMin ?? w.end.map({ $0.timeIntervalSince(w.start) / 60 }), mins >= 10 else { return nil }
            let predicted = activePerMin(hr: hr) / scale * mins * Self.averageGap
            let observed = kcal - bmrPerMin * mins
            guard share(hr) >= 0.4, predicted > 20, observed > 0 else { return nil }
            return observed / predicted
        }
        guard ratios.count >= 3 else { return self }
        let s = ratios.sorted()
        let median = s.count % 2 == 0 ? (s[s.count / 2 - 1] + s[s.count / 2]) / 2 : s[s.count / 2]
        return BurnModel(bmrPerMin: bmrPerMin, restingHR: restingHR, maxHR: maxHR,
                         perReserve: perReserve / scale * min(1.5, max(0.5, median)), scale: min(1.5, max(0.5, median)))
    }

    private init(bmrPerMin: Double, restingHR: Double, maxHR: Double, perReserve: Double, scale: Double) {
        self.bmrPerMin = bmrPerMin; self.restingHR = restingHR; self.maxHR = maxHR
        self.perReserve = perReserve; self.scale = scale
    }
}

public struct EnergyBurn: Sendable, Equatable, Codable {
    /// Calories above resting, from heart rate.
    public let activeKcal: Double
    /// Resting calories so far today.
    public let restingKcal: Double
    public var totalKcal: Double { activeKcal + restingKcal }

    /// - Parameters:
    ///   - epochs: the day's epochs so far.
    ///   - elapsed: seconds since the day began, for the resting share.
    public init(epochs: [Epoch], elapsed: TimeInterval, model: BurnModel) {
        let e = epochs.filter { $0.bpm != nil }.sorted { $0.start < $1.start }
        let minutes = Epoch.length / 60
        var active = 0.0
        for i in e.indices {
            // Median of three neighbouring epochs (within 90 s), so standing up or one bad
            // reading doesn't count as effort.
            let near = e[max(0, i - 1)...min(e.count - 1, i + 1)]
                .filter { abs($0.start.timeIntervalSince(e[i].start)) <= 60 }.compactMap(\.bpm).sorted()
            let hr = near[near.count / 2]
            active += model.activePerMin(hr: hr) * minutes
        }
        activeKcal = active.rounded()
        // A day runs from falling asleep to falling asleep, so it can be longer than 24 hours.
        restingKcal = (model.bmrPerMin * 1440 * min(2, max(0, elapsed / 86400))).rounded()
    }

    public init(epochs: [Epoch], elapsed: TimeInterval, restingHR: Double, age: Int, female: Bool,
                weightKg: Double, heightCm: Double, maxHR: Double? = nil) {
        self.init(epochs: epochs, elapsed: elapsed,
                  model: BurnModel(restingHR: restingHR, maxHR: maxHR, age: age, female: female, weightKg: weightKg, heightCm: heightCm))
    }

    /// Keytel 2005, kcal per minute. Kept for the comparison methods only.
    public static func keytel(hr: Double, weightKg: Double, age: Int, female: Bool) -> Double {
        let a = Double(age)
        let kj = female
            ? -20.4022 + 0.4472 * hr - 0.1263 * weightKg + 0.074 * a
            : -55.0969 + 0.6309 * hr + 0.1988 * weightKg + 0.2017 * a
        return max(0, kj / 4.184)
    }
}
