import XCTest
@testable import WateenCore

final class BandAlertsTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        return c
    }()

    private func at(_ h: Int, _ m: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: h, minute: m))!
    }

    private func inputs(_ now: Date, stress: [StressPoint] = [], strain: Double? = nil, target: ClosedRange<Double>? = nil,
                        workouts: [DetectedWorkout] = [], battery: Double? = 80, charging: Bool = false,
                        quiet: Bool = false, windDown: Int? = 22 * 60) -> BandAlertInputs {
        BandAlertInputs(now: now, windDownMinutes: windDown, stress: stress, strain: strain, strainTarget: target,
                        workouts: workouts, battery: battery, charging: charging, quiet: quiet)
    }

    func testBedtimeFiresOnceInWindow() {
        var m = BandAlertMemory()
        XCTAssertNil(BandAlertRules.due(inputs(at(21, 59)), enabled: [.bedtime], memory: &m, calendar: cal))
        XCTAssertEqual(BandAlertRules.due(inputs(at(22, 5)), enabled: [.bedtime], memory: &m, calendar: cal), .bedtime)
        XCTAssertNil(BandAlertRules.due(inputs(at(22, 8)), enabled: [.bedtime], memory: &m, calendar: cal))
        XCTAssertNil(BandAlertRules.due(inputs(at(22, 20)), enabled: [.bedtime], memory: &m, calendar: cal))
    }

    func testStressNeedsTenMinutesHighAndCoolsDown() {
        let now = at(15, 0)
        // A reading a minute, each looking 5 minutes back.
        func minutes(_ values: [Double], endingAt end: Date) -> [StressPoint] {
            values.enumerated().map { i, v in
                StressPoint(time: end.addingTimeInterval(Double(i - values.count) * 60), value: v, active: false)
            }
        }
        var m = BandAlertMemory()
        let dip = minutes([2.2, 2.3, 1.2, 2.4, 2.5, 2.4], endingAt: now)
        XCTAssertNil(BandAlertRules.due(inputs(now, stress: dip), enabled: [.stress], memory: &m, calendar: cal))
        let short = minutes([2.4, 2.5, 2.4], endingAt: now)    // only 3 minutes so far
        XCTAssertNil(BandAlertRules.due(inputs(now, stress: short), enabled: [.stress], memory: &m, calendar: cal))
        let high = minutes([1.0, 2.1, 2.2, 2.3, 2.4, 2.5, 2.4], endingAt: now)
        XCTAssertEqual(BandAlertRules.due(inputs(now, stress: high), enabled: [.stress], memory: &m, calendar: cal), .stress)
        let later = now.addingTimeInterval(3600)
        XCTAssertNil(BandAlertRules.due(inputs(later, stress: minutes([2.1, 2.2, 2.3, 2.4, 2.5, 2.4], endingAt: later)),
                                        enabled: [.stress], memory: &m, calendar: cal))
    }

    func testStrainTargetOncePerDay() {
        var m = BandAlertMemory()
        XCTAssertNil(BandAlertRules.due(inputs(at(12, 0), strain: 9, target: 11...14), enabled: [.strainTarget], memory: &m, calendar: cal))
        XCTAssertEqual(BandAlertRules.due(inputs(at(13, 0), strain: 11.2, target: 11...14), enabled: [.strainTarget], memory: &m, calendar: cal), .strainTarget)
        XCTAssertNil(BandAlertRules.due(inputs(at(18, 0), strain: 13, target: 11...14), enabled: [.strainTarget], memory: &m, calendar: cal))
    }

    func testWorkoutAnnouncedOnce() {
        let now = at(18, 0)
        let w = DetectedWorkout(start: now.addingTimeInterval(-40 * 60), end: now.addingTimeInterval(-5 * 60),
                                avgHR: 140, maxHR: 170, strain: 10, stepsPerMinute: 150)
        var m = BandAlertMemory()
        XCTAssertEqual(BandAlertRules.due(inputs(now, workouts: [w]), enabled: [.workout], memory: &m, calendar: cal), .workout)
        XCTAssertNil(BandAlertRules.due(inputs(now.addingTimeInterval(120), workouts: [w]), enabled: [.workout], memory: &m, calendar: cal))
    }

    func testLowBatteryRearmsAfterCharge() {
        var m = BandAlertMemory()
        XCTAssertEqual(BandAlertRules.due(inputs(at(10, 0), battery: 18), enabled: [.lowBattery], memory: &m, calendar: cal), .lowBattery)
        XCTAssertNil(BandAlertRules.due(inputs(at(11, 0), battery: 15), enabled: [.lowBattery], memory: &m, calendar: cal))
        _ = BandAlertRules.due(inputs(at(12, 0), battery: 90), enabled: [.lowBattery], memory: &m, calendar: cal)
        XCTAssertEqual(BandAlertRules.due(inputs(at(20, 0), battery: 19), enabled: [.lowBattery], memory: &m, calendar: cal), .lowBattery)
    }

    func testQuietHoursAndSpacing() {
        var m = BandAlertMemory()
        XCTAssertNil(BandAlertRules.due(inputs(at(2, 0), battery: 10, quiet: true), enabled: [.lowBattery], memory: &m, calendar: cal))
        XCTAssertTrue(BandAlertRules.inQuietHours(minute: 30, start: 23 * 60, end: 7 * 60))
        XCTAssertFalse(BandAlertRules.inQuietHours(minute: 12 * 60, start: 23 * 60, end: 7 * 60))
        // Two due at once: only one buzzes, the other waits past the spacing.
        XCTAssertEqual(BandAlertRules.due(inputs(at(13, 0), strain: 12, target: 11...14, battery: 10),
                                          enabled: [.lowBattery, .strainTarget], memory: &m, calendar: cal), .lowBattery)
        XCTAssertNil(BandAlertRules.due(inputs(at(13, 0).addingTimeInterval(30), strain: 12, target: 11...14, battery: 10),
                                        enabled: [.lowBattery, .strainTarget], memory: &m, calendar: cal))
        XCTAssertEqual(BandAlertRules.due(inputs(at(13, 2), strain: 12, target: 11...14, battery: 10),
                                          enabled: [.lowBattery, .strainTarget], memory: &m, calendar: cal), .strainTarget)
    }

    func testStylesAreValidAndDistinct() {
        XCTAssertTrue(BuzzStyle.allCases.allSatisfy { $0.pattern.isValid })
        XCTAssertEqual(Set(BuzzStyle.allCases.map(\.pattern)).count, BuzzStyle.allCases.count)
    }

    func testTapLearner() {
        XCTAssertEqual(TapLearner.learn(still: ["event 9"], tapping: ["event 9", "event 21", "event 21", "event 21"]), "event 21")
        XCTAssertNil(TapLearner.learn(still: [], tapping: ["event 21"]))
        XCTAssertNil(TapLearner.learn(still: ["event 21"], tapping: ["event 21", "event 21"]))
    }
}
