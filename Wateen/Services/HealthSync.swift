import Foundation
import HealthKit

// MARK: - Apple Health
//
// Optional. Writes what you log (water, caffeine, meal calories and macros) to
// Apple Health, and reads your weight and height for calorie targets. Each
// sample carries the entry's sync identifier so deleting in Wateen deletes it
// in Health too. If the build has no HealthKit entitlement (the fallback IPA),
// isAvailable is false and everything here quietly does nothing.

enum HealthSync {
    static let store = HKHealthStore()

    static var isAvailable: Bool {
        guard HKHealthStore.isHealthDataAvailable(), !signingBlocked else { return false }
        // The fallback IPA is built without the entitlement; asking then would fail.
        return Bundle.main.object(forInfoDictionaryKey: "WateenHealthKit") as? Bool ?? true
    }

    static var enabled: Bool { isAvailable && UserDefaults.standard.bool(forKey: SettingsKey.healthSync) }

    private static let writeTypes: Set<HKSampleType> = [
        HKQuantityType(.dietaryWater), HKQuantityType(.dietaryCaffeine), HKQuantityType(.dietaryEnergyConsumed),
        HKQuantityType(.dietaryProtein), HKQuantityType(.dietaryCarbohydrates), HKQuantityType(.dietaryFatTotal),
    ]
    private static let readTypes: Set<HKObjectType> = [
        HKQuantityType(.bodyMass), HKQuantityType(.height),
        // Movement on Strain until the band is on (the iPhone counts these itself).
        HKQuantityType(.stepCount), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.flightsClimbed),
        HKQuantityType(.activeEnergyBurned), HKQuantityType(.basalEnergyBurned),
        HKQuantityType(.appleExerciseTime), HKQuantityType(.appleStandTime),
    ]

    /// Asks for permission. Returns false when Health isn't usable in this build.
    /// Set when iOS says this install has no HealthKit entitlement (the
    /// sideloading tool's signing dropped it). Health is then hidden.
    /// Tied to this build: installing a build signed with Health clears it.
    static var signingBlocked: Bool {
        get { UserDefaults.standard.string(forKey: "health.signingBlockedBuild") == build }
        set { UserDefaults.standard.set(newValue ? build : nil, forKey: "health.signingBlockedBuild") }
    }
    private static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?" }

    /// iOS only reveals write permission. True when any type Wateen saves is allowed.
    static var writeAuthorized: Bool {
        guard isAvailable else { return false }
        return writeTypes.contains { store.authorizationStatus(for: $0) == .sharingAuthorized }
    }

    /// Why the last request failed, in plain words (nil if it worked).
    static var lastProblem: String?

    static var signingMessage: String { tr("This copy of Wateen was signed without the Apple Health permission, so iOS won't let it ask. That comes from the free Apple ID signing in iLoader, not from your settings. Everything else works; Health sync stays off.") }

    static func requestAccess() async -> Bool {
        guard isAvailable else { return false }
        do {
            // On an install signed without the Health permission iOS may never
            // answer, so give up eventually. The call only returns once the
            // person closes the permission sheet, so allow plenty of time, and
            // don't treat a slow answer as a signing problem.
            let answered = try await withThrowingTaskGroup(of: Bool.self) { group in
                group.addTask {
                    try await store.requestAuthorization(toShare: writeTypes, read: readTypes)
                    return true
                }
                group.addTask {
                    try await Task.sleep(nanoseconds: 120_000_000_000)
                    return false
                }
                let first = try await group.next() ?? false
                group.cancelAll()
                return first
            }
            guard answered else {
                lastProblem = tr("Apple Health didn't answer.") + " " + signingMessage
                return false
            }
            lastProblem = nil
            return true
        } catch {
            let text = (error as NSError).localizedDescription
            if text.localizedCaseInsensitiveContains("entitlement") {
                signingBlocked = true
                lastProblem = signingMessage
            } else {
                lastProblem = tr("Apple Health didn't allow access (%@).", text)
            }
            return false
        }
    }

    static func save(_ entry: IntakeEntry) {
        guard enabled, entry.syncID != nil else { return }
        var samples: [HKQuantitySample] = []
        func add(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, _ value: Double?) {
            guard let value, value > 0 else { return }
            samples.append(HKQuantitySample(type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: value),
                                            start: entry.date, end: entry.date,
                                            metadata: [HKMetadataKeySyncIdentifier: "\(id.rawValue).\(entryID(entry))",
                                                       HKMetadataKeySyncVersion: 1,
                                                       HKMetadataKeyFoodType: entry.label]))
        }
        switch entry.kind {
        case .water: add(.dietaryWater, .literUnit(with: .milli), entry.amount)
        case .caffeine: add(.dietaryCaffeine, .gramUnit(with: .milli), entry.amount)
        case .meal:
            add(.dietaryEnergyConsumed, .kilocalorie(), entry.amount)
            add(.dietaryProtein, .gram(), entry.protein)
            add(.dietaryCarbohydrates, .gram(), entry.carbs)
            add(.dietaryFatTotal, .gram(), entry.fat)
        }
        guard !samples.isEmpty else { return }
        store.save(samples) { _, _ in }
    }

    static func delete(_ entry: IntakeEntry) {
        guard enabled, entry.syncID != nil else { return }
        let ids: [HKQuantityTypeIdentifier] = entry.kind == .water ? [.dietaryWater]
            : entry.kind == .caffeine ? [.dietaryCaffeine]
            : [.dietaryEnergyConsumed, .dietaryProtein, .dietaryCarbohydrates, .dietaryFatTotal]
        for id in ids {
            let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier,
                                                        allowedValues: ["\(id.rawValue).\(entryID(entry))"])
            store.deleteObjects(of: HKQuantityType(id), predicate: predicate) { _, _, _ in }
        }
    }

    private static func entryID(_ entry: IntakeEntry) -> String { entry.syncID ?? "" }

    /// Latest weight (kg) and height (cm) from Health, if any.
    static func latestBody() async -> (weightKg: Double?, heightCm: Double?) {
        guard isAvailable else { return (nil, nil) }
        async let w = latest(.bodyMass, unit: .gramUnit(with: .kilo))
        async let h = latest(.height, unit: .meterUnit(with: .centi))
        return await (w, h)
    }

    private static func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double? {
        await withCheckedContinuation { cont in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let q = HKSampleQuery(sampleType: HKQuantityType(id), predicate: nil, limit: 1, sortDescriptors: [sort]) { _, results, _ in
                cont.resume(returning: (results?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit))
            }
            store.execute(q)
        }
    }

    // MARK: Movement today

    /// Today's totals from Apple Health. Nil fields: no data (or not allowed;
    /// iOS doesn't say which for reading).
    struct Movement: Equatable {
        var steps: Double?
        var distanceKm: Double?
        var flights: Double?
        var activeKcal: Double?
        var restingKcal: Double?
        var exerciseMin: Double?
        var standMin: Double?
        var isEmpty: Bool { [steps, distanceKm, flights, activeKcal, restingKcal, exerciseMin, standMin].allSatisfy { $0 == nil } }
    }

    private static var askedForMovement = false

    /// Asks once per launch for the movement types (iOS only shows the sheet
    /// for types not decided yet), then sums today.
    static func movementToday(now: Date = .now) async -> Movement? {
        guard enabled else { return nil }
        if !askedForMovement {
            askedForMovement = true
            _ = await requestAccess()
        }
        let start = Calendar.current.startOfDay(for: now)
        async let steps = sum(.stepCount, .count(), from: start, to: now)
        async let km = sum(.distanceWalkingRunning, .meterUnit(with: .kilo), from: start, to: now)
        async let flights = sum(.flightsClimbed, .count(), from: start, to: now)
        async let active = sum(.activeEnergyBurned, .kilocalorie(), from: start, to: now)
        async let resting = sum(.basalEnergyBurned, .kilocalorie(), from: start, to: now)
        async let exercise = sum(.appleExerciseTime, .minute(), from: start, to: now)
        async let stand = sum(.appleStandTime, .minute(), from: start, to: now)
        return await Movement(steps: steps, distanceKm: km, flights: flights, activeKcal: active,
                              restingKcal: resting, exerciseMin: exercise, standMin: stand)
    }

    private static func sum(_ id: HKQuantityTypeIdentifier, _ unit: HKUnit, from: Date, to: Date) async -> Double? {
        await withCheckedContinuation { cont in
            let predicate = HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)
            let q = HKStatisticsQuery(quantityType: HKQuantityType(id), quantitySamplePredicate: predicate,
                                      options: .cumulativeSum) { _, stats, _ in
                let v = stats?.sumQuantity()?.doubleValue(for: unit)
                cont.resume(returning: v.flatMap { $0 > 0 ? $0 : nil })
            }
            store.execute(q)
        }
    }
}
