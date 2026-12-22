import Foundation
import WateenCore

/// One value per day for the Trends screen. Wateen's own numbers come first;
/// days from a Whoop export fill the gaps and are marked.
struct TrendPoint: Identifiable, Hashable {
    let day: Date
    let value: Double
    let imported: Bool
    var id: Date { day }
}

enum TrendMetric: String, CaseIterable, Identifiable {
    case recovery, hrv, restingHR, sleepHours, sleepScore, efficiency, strain, steps, calories, respiratoryRate, skinTemp, sleepDebt, vo2max
    var id: Self { self }

    var title: String {
        switch self {
        case .recovery: "Recovery"
        case .hrv: "HRV"
        case .restingHR: "Resting HR"
        case .sleepHours: "Hours asleep"
        case .sleepScore: "Sleep score"
        case .efficiency: "Sleep efficiency"
        case .strain: "Strain"
        case .steps: "Steps"
        case .calories: "Calories burned"
        case .respiratoryRate: "Breathing rate"
        case .skinTemp: "Skin temperature"
        case .sleepDebt: "Sleep debt"
        case .vo2max: "VO₂ max"
        }
    }

    var info: MetricID {
        switch self {
        case .recovery: .recovery
        case .hrv: .hrv
        case .restingHR: .restingHR
        case .sleepHours, .efficiency: .sleep
        case .sleepScore: .sleepScore
        case .strain: .strain
        case .steps: .steps
        case .calories: .calories
        case .respiratoryRate: .respiratoryRate
        case .skinTemp: .skinTemp
        case .sleepDebt: .sleepNeed
        case .vo2max: .vo2max
        }
    }

    /// True when a higher value is the better direction (for bests and lows).
    var higherIsBetter: Bool { self != .restingHR && self != .respiratoryRate && self != .sleepDebt }

    func format(_ v: Double) -> String {
        switch self {
        case .recovery, .efficiency, .sleepScore: Fmt.percent(v)
        case .hrv: Fmt.ms(v)
        case .restingHR: Fmt.bpm(v)
        case .sleepHours: Fmt.duration(hours: v)
        case .strain: Fmt.decimal(v)
        case .steps: Fmt.number(v)
        case .calories: Fmt.kcal(v)
        case .respiratoryRate: tr("%@ /min", Fmt.decimal(v))
        case .skinTemp: Fmt.signed(v) + "°"
        case .sleepDebt: Fmt.duration(hours: v)
        case .vo2max: tr("%@ ml/kg/min", Fmt.decimal(v, 0))
        }
    }
}

enum TrendData {
    /// Daily points, oldest first, from `days` days ago to today.
    static func series(_ metric: TrendMetric, days: Int, now: Date = .now) -> [TrendPoint] {
        let cal = Fmt.calendar
        let from = cal.date(byAdding: .day, value: -(days - 1), to: cal.startOfDay(for: now))!
        let store = BandStore.shared
        var out: [Date: TrendPoint] = [:]
        let need = UserDefaults.standard.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8

        // Whoop's numbers first, so Wateen's own overwrite them.
        if let imp = store.savedImport() {
            for d in imp.days {
                let day = cal.startOfDay(for: d.wakeOnset ?? d.cycleStart.addingTimeInterval(86400))
                guard day >= from else { continue }
                let v: Double? = switch metric {
                case .recovery: d.recovery
                case .hrv: d.hrv
                case .restingHR: d.restingHR
                case .sleepHours: d.asleepMin.map { $0 / 60 }
                case .sleepScore: d.sleepPerformance
                case .efficiency: d.efficiency
                case .strain: d.strain
                case .calories: d.kcal
                case .respiratoryRate: d.respiratoryRate
                // Same weighting as a measured night below: last night's shortfall counts half.
                case .sleepDebt: d.asleepMin.map { max(0, need - $0 / 60) * 0.5 }
                case .skinTemp, .steps, .vo2max: nil
                }
                if let v { out[day] = TrendPoint(day: day, value: v, imported: true) }
            }
        }

        let nights = store.nights()
        let measured = nights.filter { !$0.isImported && !$0.lowQuality }
        let tempMean = Stats.mean(measured.compactMap(\.skinTemp))
        for (i, n) in measured.enumerated() {
            let day = cal.startOfDay(for: n.outOfBed)
            guard day >= from else { continue }
            let v: Double? = switch metric {
            case .hrv: n.rmssd
            case .restingHR: n.restingHR
            case .sleepHours: n.asleepMinutes / 60
            case .efficiency: n.efficiency * 100
            case .sleepScore: SleepScore(night: n, previous: Array(measured[..<i].suffix(4)), needHours: need).score.map(Double.init)
            case .skinTemp: n.skinTemp.flatMap { t in tempMean.map { t - $0 } }
            // Same as Today's Sleep debt row: one night at a time, weighted as SleepDebt.hours weights last night.
            case .sleepDebt: SleepDebt.hours(nights: [n], needHours: need, count: 1)
            default: nil
            }
            if let v { out[day] = TrendPoint(day: day, value: v, imported: false) }
        }

        if [.recovery, .strain, .steps, .calories].contains(metric) {
            for d in store.days() {
                let day = cal.startOfDay(for: d.day)
                guard day >= from else { continue }
                let v: Double? = switch metric {
                case .recovery: d.recovery.map(Double.init)
                case .strain: d.strain
                case .steps: d.steps.map(Double.init)
                case .calories: d.kcal
                default: nil
                }
                if let v { out[day] = TrendPoint(day: day, value: v, imported: false) }
            }
        }
        if metric == .vo2max {
            for p in VO2History.all() where p.day >= from { out[p.day] = TrendPoint(day: p.day, value: p.value, imported: false) }
        }
        if metric == .respiratoryRate {
            for (day, v) in RespStore.all() where day >= from { out[day] = TrendPoint(day: day, value: v, imported: false) }
        }
        return out.values.sorted { $0.day < $1.day }
    }
}

/// Bests, lows and counts over a period (Trends > Highlights, Profile).
struct Highlights {
    var bestRecovery: TrendPoint?
    var lowestRecovery: TrendPoint?
    var longestSleep: TrendPoint?
    var maxStrain: TrendPoint?
    var highestHRV: TrendPoint?
    var lowestHRV: TrendPoint?
    var lowestRHR: TrendPoint?
    var highestRHR: TrendPoint?
    var sevenHourNights = 0
    var highRecoveryDays = 0
    var hardDays = 0

    init(days: Int) {
        let rec = TrendData.series(.recovery, days: days)
        let sleep = TrendData.series(.sleepHours, days: days)
        let strain = TrendData.series(.strain, days: days)
        let hrv = TrendData.series(.hrv, days: days)
        let rhr = TrendData.series(.restingHR, days: days)
        bestRecovery = rec.max { $0.value < $1.value }
        lowestRecovery = rec.min { $0.value < $1.value }
        longestSleep = sleep.max { $0.value < $1.value }
        maxStrain = strain.max { $0.value < $1.value }
        highestHRV = hrv.max { $0.value < $1.value }
        lowestHRV = hrv.min { $0.value < $1.value }
        lowestRHR = rhr.min { $0.value < $1.value }
        highestRHR = rhr.max { $0.value < $1.value }
        sevenHourNights = sleep.filter { $0.value >= 7 }.count
        highRecoveryDays = rec.filter { $0.value >= 67 }.count
        hardDays = strain.filter { $0.value >= 14 }.count
    }

    var isEmpty: Bool { bestRecovery == nil && longestSleep == nil && maxStrain == nil && highestHRV == nil }
}
