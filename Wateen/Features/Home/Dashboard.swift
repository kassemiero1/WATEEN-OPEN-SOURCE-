import SwiftData
import SwiftUI
import WateenCore

// MARK: - My dashboard
//
// Rows of today's value over your 30-day normal, with an arrow when it moved.
// Customize: reorder with the handle, remove with minus, add from the list,
// then Save (like Whoop's Customize dashboard).

enum DashMetric: String, CaseIterable, Identifiable, Codable {
    case hrv, restingHR, steps, zones13, zones45, strengthTime, vo2max, calories, stressChart, strainRecoveryChart, sleepDebt
    // Addable
    case avgHR, dayStrain, hoursOfSleep, zonesAll, recovery, respiratoryRate, restorativePct, restorativeHours
    case sleepConsistency, sleepEfficiency, sleepNeeded, sleepPerformance, timeInBed, weight, water, caffeine, protein, skinTemp

    var id: String { rawValue }

    static let defaults: [DashMetric] = [.hrv, .restingHR, .steps, .zones13, .zones45, .strengthTime, .vo2max, .calories, .stressChart, .strainRecoveryChart, .sleepDebt]

    var title: String {
        switch self {
        case .hrv: "Heart rate variability"
        case .restingHR: "Resting heart rate"
        case .steps: "Steps"
        case .zones13: "HR zones 1-3 (weekly)"
        case .zones45: "HR zones 4-5 (weekly)"
        case .strengthTime: "Strength activity time"
        case .vo2max: "VO₂ max"
        case .calories: "Calories"
        case .stressChart: "Stress monitor"
        case .strainRecoveryChart: "Strain & recovery"
        case .sleepDebt: "Sleep debt"
        case .avgHR: "Average heart rate"
        case .dayStrain: "Day strain"
        case .hoursOfSleep: "Hours of sleep"
        case .zonesAll: "HR zones all (weekly)"
        case .recovery: "Recovery"
        case .respiratoryRate: "Respiratory rate"
        case .restorativePct: "Restorative sleep (%)"
        case .restorativeHours: "Restorative sleep (hours)"
        case .sleepConsistency: "Sleep consistency"
        case .sleepEfficiency: "Sleep efficiency"
        case .sleepNeeded: "Sleep needed"
        case .sleepPerformance: "Sleep performance"
        case .timeInBed: "Time in bed"
        case .weight: "Weight"
        case .water: "Water"
        case .caffeine: "Caffeine"
        case .protein: "Protein"
        case .skinTemp: "Skin temperature"
        }
    }

    var symbol: String {
        switch self {
        case .hrv: "waveform.path.ecg"
        case .restingHR, .avgHR: "heart"
        case .steps: "shoeprints.fill"
        case .zones13, .zones45, .zonesAll: "heart.text.square"
        case .strengthTime: "dumbbell"
        case .vo2max, .respiratoryRate: "lungs"
        case .calories: "flame"
        case .stressChart: "waveform"
        case .strainRecoveryChart: "chart.xyaxis.line"
        case .sleepDebt: "moon.zzz"
        case .dayStrain: "bolt"
        case .hoursOfSleep, .sleepNeeded, .timeInBed: "bed.double"
        case .recovery: "arrow.triangle.2.circlepath"
        case .restorativePct, .restorativeHours, .sleepPerformance: "moon"
        case .sleepConsistency: "clock.arrow.circlepath"
        case .sleepEfficiency: "chart.bar"
        case .weight: "scalemass"
        case .water: "drop"
        case .caffeine: "cup.and.saucer"
        case .protein: "fork.knife"
        case .skinTemp: "thermometer.medium"
        }
    }

    var isChart: Bool { self == .stressChart || self == .strainRecoveryChart }
}

enum DashStore {
    static let key = "dashboard.metrics"
    static var metrics: [DashMetric] {
        get {
            guard let raw = UserDefaults.standard.string(forKey: key) else { return DashMetric.defaults }
            return raw.split(separator: ",").compactMap { DashMetric(rawValue: String($0)) }
        }
        set { UserDefaults.standard.set(newValue.map(\.rawValue).joined(separator: ","), forKey: key) }
    }
}

/// Heart-rate zone minutes per day, so the dashboard can show weekly sums.
enum ZoneLog {
    static let key = "dashboard.zoneLog"   // [dayStamp: [z1..z5]]
    static func record(_ minutes: [Double], day: Date = .now) {
        guard minutes.count == 5 else { return }
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: [Double]] ?? [:]
        guard all[stamp(day)] != minutes else { return }
        all[stamp(day)] = minutes
        // Keep two weeks.
        let cutoff = Fmt.calendar.startOfDay(for: .now).timeIntervalSince1970 - 14 * 86_400
        all = all.filter { (Double($0.key) ?? 0) >= cutoff }
        UserDefaults.standard.set(all, forKey: key)
    }
    /// Minutes in the zones (0-based) over the last 7 days, today included.
    static func week(_ zones: [Int]) -> Double {
        let all = UserDefaults.standard.dictionary(forKey: key) as? [String: [Double]] ?? [:]
        let start = Fmt.calendar.startOfDay(for: .now).timeIntervalSince1970 - 6 * 86_400
        return all.filter { (Double($0.key) ?? 0) >= start }.values.reduce(0) { sum, z in sum + zones.reduce(0) { $0 + (z.indices.contains($1) ? z[$1] : 0) } }
    }
    private static func stamp(_ d: Date) -> String { String(Int(Fmt.calendar.startOfDay(for: d).timeIntervalSince1970)) }
}

/// One dashboard value: today, the normal under it, and which way is good.
struct DashValue {
    var today: String?
    var normal: String?
    var dir: TrendArrow.Dir = .flat
    var good: Bool? = nil

    static func compare(_ v: Double?, _ n: Double?, higherIsGood: Bool?, fmt: (Double) -> String, tolerance: Double = 0.03) -> DashValue {
        var out = DashValue(today: v.map(fmt), normal: n.map(fmt))
        if let v, let n, n != 0 {
            let change = (v - n) / abs(n)
            if change > tolerance { out.dir = .up } else if change < -tolerance { out.dir = .down }
            if let h = higherIsGood, out.dir != .flat { out.good = (out.dir == .up) == h }
        }
        return out
    }
}

@MainActor
enum DashValues {
    /// Everything a band row is worked out from. While it is the same, so is the row.
    private struct Basis: Equatable {
        let updated: Date?, night: Date?, nights: Int, steps: Int?, kcal: Double?, strain: Double?, recovery: Int?
        let breathing: Double?, need: Double?, usualNeed: Double, vo2: Double?, day: Date, arabic: Bool, digits: String?
    }
    private static var basis: Basis?
    private static var kept: [DashMetric: DashValue] = [:]

    /// The row's value. Home asks for every row each time it draws; reading the saved days again
    /// for each was the biggest part of Home's own work while scrolling, so rows
    /// from the band are kept until something they come from changes.
    static func value(_ m: DashMetric, entries: [IntakeEntry]) -> DashValue {
        switch m {
        case .water, .caffeine, .protein, .weight, .avgHR, .strengthTime, .zones13, .zones45, .zonesAll, .stressChart, .strainRecoveryChart:
            return workOut(m, entries: entries)
        default: break
        }
        let i = BandInsights.shared, d = UserDefaults.standard
        let now = Basis(updated: i.updated, night: i.night?.outOfBed, nights: i.monthNights.count, steps: i.steps, kcal: i.burn?.totalKcal,
                        strain: i.strain?.strain, recovery: i.recovery?.score, breathing: i.respiratoryRate, need: i.sleepNeedHours,
                        usualNeed: d.double(forKey: SettingsKey.sleepNeed), vo2: HealthspanModel.shared.vo2?.value,
                        day: Fmt.calendar.startOfDay(for: .now), arabic: AppLanguage.isArabic, digits: d.string(forKey: AppDigits.key))
        if now != basis { basis = now; kept = [:] }
        if let v = kept[m] { return v }
        let v = workOut(m, entries: entries)
        kept[m] = v
        return v
    }

    private static func workOut(_ m: DashMetric, entries: [IntakeEntry]) -> DashValue {
        let i = BandInsights.shared
        let n = i.night
        let month = i.monthNights.filter { !$0.lowQuality }
        func avg(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }
        // Read only by the rows that need them.
        lazy var days = BandStore.shared.days().filter { !Fmt.calendar.isDateInToday($0.day) && $0.day > Date.now.addingTimeInterval(-31 * 86_400) }
        let hm: (Double) -> String = { Fmt.clock(minutes: $0) }   // WHOOP shows weekly time as 0:46
        let dayStart = Fmt.calendar.startOfDay(for: .now)
        lazy var today = entries.filter { $0.date >= dayStart }
        switch m {
        case .hrv:
            return .compare(n?.rmssd, i.baseline.lnRMSSD.map { exp($0.mean) }, higherIsGood: true, fmt: { "\(Int($0.rounded()))" })
        case .restingHR:
            return .compare(n?.restingHR, i.baseline.restingHR?.mean, higherIsGood: false, fmt: { "\(Int($0.rounded()))" })
        case .steps:
            return .compare(i.steps.map(Double.init), avg(days.compactMap { $0.steps.map(Double.init) }), higherIsGood: true, fmt: { Fmt.number($0) })
        case .zones13:
            let w = ZoneLog.week([0, 1, 2]); return DashValue(today: hm(w), normal: hm(w))
        case .zones45:
            let w = ZoneLog.week([3, 4]); return DashValue(today: hm(w), normal: hm(w))
        case .zonesAll:
            let w = ZoneLog.week([0, 1, 2, 3, 4]); return DashValue(today: hm(w), normal: hm(w))
        case .strengthTime:
            let start = Date.now.addingTimeInterval(-7 * 86_400)
            let mins = ActivityStore.manual.filter { $0.start >= start && isStrength($0) }.reduce(0) { $0 + $1.minutes }
            return DashValue(today: hm(mins), normal: hm(mins))
        case .vo2max:
            return DashValue(today: HealthspanModel.shared.vo2.map { "\(Int($0.value.rounded()))" }, normal: nil)
        case .calories:
            return .compare(i.burn?.totalKcal, avg(days.compactMap(\.kcal)), higherIsGood: nil, fmt: { Fmt.number($0) })
        case .sleepDebt:
            let need = UserDefaults.standard.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8
            let nights = month
            let now_ = SleepDebt.hours(nights: nights, needHours: need, count: 1)
            let week = SleepDebt.hours(nights: nights, needHours: need, count: 7) / 7
            var v = DashValue.compare(nights.isEmpty ? nil : now_ * 60, nights.isEmpty ? nil : week * 60, higherIsGood: false, fmt: hm, tolerance: 0.05)
            if nights.isEmpty { v.today = nil }
            return v
        case .avgHR:
            return DashValue(today: BandHub.ble.liveBPM.map { "\($0)" }, normal: nil)
        case .dayStrain:
            return .compare(i.strain?.strain, avg(days.compactMap(\.strain)), higherIsGood: nil, fmt: { Fmt.decimal($0) })
        case .hoursOfSleep:
            return .compare(n.map { $0.asleepMinutes }, avg(month.map(\.asleepMinutes)), higherIsGood: true, fmt: hm)
        case .recovery:
            return .compare(i.recovery.map { Double($0.score) }, avg(i.recoveryHistory.map { Double($0.score) }), higherIsGood: true, fmt: { "\(Int($0.rounded()))%" })
        case .respiratoryRate:
            return DashValue(today: i.respiratoryRate.map { Fmt.decimal($0) }, normal: nil)
        case .restorativePct:
            func pct(_ x: SleepNight) -> Double? { x.asleepMinutes > 0 ? ((x.minutes[.deep] ?? 0) + (x.minutes[.rem] ?? 0)) / x.asleepMinutes * 100 : nil }
            return .compare(n.flatMap(pct), avg(month.compactMap(pct)), higherIsGood: true, fmt: { "\(Int($0.rounded()))%" })
        case .restorativeHours:
            func mins(_ x: SleepNight) -> Double { (x.minutes[.deep] ?? 0) + (x.minutes[.rem] ?? 0) }
            return .compare(n.map(mins), avg(month.map(mins)), higherIsGood: true, fmt: hm)
        case .sleepConsistency, .sleepPerformance:
            guard let n else { return DashValue() }
            let s = SleepScore(night: n, previous: Array(month.dropLast().suffix(8)), needHours: SleepNumbers.need(i), naps: i.nightNaps)
            if m == .sleepConsistency { return DashValue(today: s.regularity.map { "\(Int($0.rounded()))%" }, normal: nil) }
            return DashValue(today: s.score.map { "\($0)%" }, normal: nil)
        case .sleepEfficiency:
            return .compare(n.map { $0.efficiency * 100 }, avg(month.map { $0.efficiency * 100 }), higherIsGood: true, fmt: { "\(Int($0.rounded()))%" })
        case .sleepNeeded:
            return DashValue(today: i.sleepNeedHours.map { Fmt.duration(hours: $0) }, normal: nil)
        case .timeInBed:
            func tib(_ x: SleepNight) -> Double { x.outOfBed.timeIntervalSince(x.inBed) / 60 }
            return .compare(n.map(tib), avg(month.map(tib)), higherIsGood: nil, fmt: hm)
        case .weight:
            return DashValue(today: (UserDefaults.standard.object(forKey: SettingsKey.weightKg) as? Double).map { tr("%@ kg", Fmt.decimal($0)) }, normal: nil)
        case .water:
            return DashValue(today: Fmt.water(today.filter { $0.kind == .water }.reduce(0) { $0 + $1.amount }), normal: nil)
        case .caffeine:
            return DashValue(today: Fmt.mg(today.filter { $0.kind == .caffeine }.reduce(0) { $0 + $1.amount }), normal: nil)
        case .protein:
            return DashValue(today: Fmt.grams(today.filter { $0.kind == .meal }.reduce(0) { $0 + ($1.protein ?? 0) }), normal: nil)
        case .skinTemp:
            // Only nights with band history carry skin temperature (not live-only nights).
            let t = (n?.liveOnly == true) ? nil : n?.skinTemp
            return .compare(t, i.baseline.skinTemp, higherIsGood: nil, fmt: { "\(Fmt.decimal($0))°" }, tolerance: 0.01)
        case .stressChart, .strainRecoveryChart:
            return DashValue()
        }
    }

    private static func isStrength(_ m: ActivityStore.Manual) -> Bool {
        guard let t = m.type else { return false }
        return ActivityType.find(t)?.group == .strength || t == "gym"
    }
}

/// One dashboard row.
/// Where a dashboard row goes when tapped (WHOOP: each row opens its Trend view).
extension DashMetric {
    var trend: TrendMetric? {
        switch self {
        case .hrv: .hrv
        case .restingHR: .restingHR
        case .steps: .steps
        case .calories: .calories
        case .sleepDebt: .sleepDebt
        case .hoursOfSleep: .sleepHours
        case .recovery: .recovery
        case .dayStrain: .strain
        case .respiratoryRate: .respiratoryRate
        case .sleepEfficiency: .efficiency
        case .sleepPerformance: .sleepScore
        case .sleepConsistency: .sleepConsistency
        case .timeInBed: .timeInBed
        case .restorativeHours: .restorative
        case .skinTemp: .skinTemp
        case .vo2max: .vo2max
        default: nil
        }
    }

    var zoneKind: ZoneTrendView.Kind? {
        switch self {
        case .zones13: .low
        case .zones45: .high
        case .strengthTime: .strength
        default: nil
        }
    }
}

struct DashRow: View {
    let metric: DashMetric
    let value: DashValue

    var body: some View {
        // WHOOP dashboard row: 58 pt, radius 12, 20 pt icon, 11 pt caps,
        // 19 pt value over an 11 pt grey normal, 14 pt between rows.
        HStack(spacing: 9) {
            Image(systemName: metric.symbol).font(.w(17)).foregroundStyle(.wText2).frame(width: 20).accessibilityHidden(true)
            Text(tr(metric.title)).homeCaps(11.3).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            if metric == .vo2max && value.today == nil {
                Image(systemName: "chevron.forward").font(.w(14, .semibold)).foregroundStyle(.wText2)
            } else {
                VStack(alignment: .trailing, spacing: 0) {
                    HStack(alignment: .center, spacing: 6) {
                        Text((value.today ?? "—").displayDigits)
                            .font(.wNum(19, .bold)).monospacedDigit()
                            .foregroundStyle(value.today == nil ? Palette.textTertiary : Palette.textPrimary)
                        TrendArrow(dir: value.dir, good: value.good)
                    }
                    if let n = value.normal {
                        Text(n.displayDigits).font(.wNum(11, .semibold)).monospacedDigit().foregroundStyle(.wText2)
                            .padding(.trailing, 15)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Customize dashboard: reorder, remove, add, save.
struct CustomizeDashboardView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var chosen = DashStore.metrics
    var onSave: () -> Void = {}

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(chosen) { m in
                        HStack(spacing: 12) {
                            Button {
                                withAnimation { chosen.removeAll { $0 == m } }
                            } label: {
                                Image(systemName: "minus.circle.fill").font(.w(22)).foregroundStyle(.white, Palette.recoveryLow)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(tr("Remove %@", tr(m.title)))
                            Image(systemName: m.symbol).foregroundStyle(.wText2).frame(width: 24).accessibilityHidden(true)
                            Text(tr(m.title)).trackedCaps(12)
                            Spacer()
                            if m.isChart { Image(systemName: "chart.bar").font(.w(.caption)).foregroundStyle(.wText3) }
                        }
                        .listRowBackground(Rectangle().fill(WCardFill()))
                    }
                    .onMove { chosen.move(fromOffsets: $0, toOffset: $1) }
                }
                let rest = DashMetric.allCases.filter { !chosen.contains($0) }
                if !rest.isEmpty {
                    Section {
                        ForEach(rest) { m in
                            Button {
                                withAnimation { chosen.append(m) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: m.symbol).foregroundStyle(.wText2).frame(width: 24).accessibilityHidden(true)
                                    Text(tr(m.title)).trackedCaps(12)
                                    Spacer()
                                    Image(systemName: "plus.circle").font(.w(22)).foregroundStyle(.wText2)
                                }
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(Rectangle().fill(WCardFill()))
                            .accessibilityLabel(tr("Add %@", tr(m.title)))
                        }
                    } header: {
                        Text(tr("Add to my dashboard")).trackedCaps(11, color: Palette.textSecondary)
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background { PageBackground() }
            .navigationTitle(tr("Customize dashboard"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    DashStore.metrics = chosen
                    onSave()
                    dismiss()
                } label: {
                    Text(tr("Save")).trackedCaps(13)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(Capsule().stroke(Palette.activity, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
                .background(LinearGradient(colors: [.clear, Palette.pageBottom], startPoint: .top, endPoint: .center))
            }
        }
    }
}
