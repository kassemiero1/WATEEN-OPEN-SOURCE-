import XCTest
@testable import WateenCore

final class HealthspanTests: XCTestCase {
    var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Riyadh")!; return c }()
    let today = Date(timeIntervalSince1970: 1_796_000_000)

    func days(_ n: Int, rhr: Double = 55, sleep: Double = 7.5, steps: Double = 9000, low: Double = 30, high: Double = 5,
              strength: Double? = 6, maxHR: Double? = nil) -> [HealthspanDay] {
        (0..<n).map { i in
            let d = cal.date(byAdding: .day, value: -i, to: today)!
            let onset = cal.date(bySettingHour: 23, minute: 30, second: 0, of: cal.date(byAdding: .day, value: -1, to: d)!)!
            return HealthspanDay(day: d, sleepHours: sleep, sleepOnset: onset, wake: onset.addingTimeInterval(sleep * 3600 + 1200),
                                 restingHR: rhr, steps: steps, zoneLowMin: low, zoneHighMin: high, strengthMin: strength,
                                 maxHR: i == 3 ? maxHR : nil)
        }
    }
    let man = HealthspanProfile(age: 30, sex: .male, heightCm: 178, weightKg: 75)

    func testNesWorkedExamples() {
        // Worked examples for Nes et al. 2011.
        XCTAssertEqual(VO2Max.nes(age: 24, sex: .male, bmi: 23.8, restingHR: 68, activityIndex: 8.5), 52.8, accuracy: 0.1)
        XCTAssertEqual(VO2Max.nes(age: 22, sex: .female, bmi: 22.0, restingHR: 58, activityIndex: 14.5), 45.8, accuracy: 0.1)
        XCTAssertEqual(VO2Max.nes(age: 55, sex: .male, bmi: 30.0, restingHR: 78, activityIndex: 1.0), 33.3, accuracy: 0.1)
        XCTAssertEqual(VO2Max.uth(maxHR: 190, restingHR: 50), 58.14, accuracy: 0.01)
    }

    func testActivityIndexFromZones() {
        XCTAssertEqual(VO2Max.activityIndex(days(28, low: 0, high: 0)), 1)              // never active
        XCTAssertEqual(VO2Max.activityIndex(days(28, low: 30, high: 5)), 3 + 10 + 1.5)  // daily, 35 min/wk hard
        XCTAssertEqual(VO2Max.activityIndex(days(28, low: 20, high: 0)), 3 + 5 + 1)
        XCTAssertNil(VO2Max.activityIndex(days(3)))
    }

    func testVO2BlendsUthOnlyAfterMaxEffort() {
        let noMax = VO2Max.estimate(profile: man, days: days(30), asOf: today, calendar: cal)!
        XCTAssertNil(noMax.uth)
        XCTAssertEqual(noMax.error, 5.8)
        let withMax = VO2Max.estimate(profile: man, days: days(30, maxHR: 192), asOf: today, calendar: cal)!
        XCTAssertNotNil(withMax.uth)
        XCTAssertLessThan(withMax.error, 5.8)
        XCTAssertNil(VO2Max.estimate(profile: man, days: days(5), asOf: today, calendar: cal))
    }

    func testCalibrationMovesTowardReference() {
        let base = VO2Max.estimate(profile: man, days: days(60), asOf: today, calendar: cal)!
        let ref = VO2Reference(date: cal.date(byAdding: .day, value: -10, to: today)!, value: base.value + 6, kind: .lab)
        let c = VO2Max.estimate(profile: man, days: days(60), asOf: today, refs: [ref], calendar: cal)!
        XCTAssertEqual(c.value - base.value, 3, accuracy: 0.01)  // 6 shrunk by 1/(1+1)
        XCTAssertEqual(c.error, 2.5)
    }

    func testNormInterpolates() {
        XCTAssertEqual(VO2Max.norm(age: 25, sex: .male), 48.0)
        XCTAssertEqual(VO2Max.norm(age: 30, sex: .male), 45.2, accuracy: 0.01)
        XCTAssertEqual(VO2Max.norm(age: 90, sex: .female), 18.3)
    }

    func testTargetsAreNeutral() {
        for i in HealthspanInput.allCases {
            let t = WateenAge.target(i, sex: .male, age: 30)
            XCTAssertEqual(WateenAge.rawYears(i, t, sex: .male, age: 30), 0, accuracy: 1e-9, "\(i)")
        }
        XCTAssertEqual(WateenAge.rawYears(.steps, 3000, sex: .male, age: 30), 50 * -log(0.85), accuracy: 1e-9)
        XCTAssertGreaterThan(WateenAge.rawYears(.sleepHours, 5.5, sex: .male, age: 30), 1.1)
        XCTAssertLessThan(WateenAge.rawYears(.zoneHigh, 150, sex: .male, age: 30), -1)
    }

    func testHealthyHabitsGiveYoungerAgeAndBadHabitsOlder() {
        let good = WateenAge.compute(days: days(90, rhr: 50, sleep: 7.8, steps: 11000, low: 40, high: 10, strength: 9),
                                     profile: man, asOf: today, calendar: cal)
        let bad = WateenAge.compute(days: days(90, rhr: 72, sleep: 5.5, steps: 3500, low: 2, high: 0, strength: 0),
                                    profile: man, asOf: today, calendar: cal)
        XCTAssertLessThan(good.age!.age, 30)
        XCTAssertGreaterThan(bad.age!.age, 33)
        XCTAssertEqual(good.age!.pace!, 1, accuracy: 0.01)   // same habits all along: steady
        let sum = good.age!.contributions.reduce(0) { $0 + $1.years }
        XCTAssertEqual(good.age!.gap, sum, accuracy: 1e-9)
    }

    func testPaceFollowsRecentChange() {
        // 150 days of poor habits, then the last 30 good: slowing or reversing.
        var d = days(30, rhr: 52, steps: 11000, low: 40, high: 10)
        d += days(180, rhr: 70, sleep: 6, steps: 4000, low: 5, high: 0).dropFirst(30)
        let r = WateenAge.compute(days: d, profile: man, asOf: today, calendar: cal).age!
        XCTAssertLessThan(r.pace!, 0.9)
        XCTAssertNotEqual(PaceBand(r.pace!), .accelerated)
    }

    func testNeedsEnoughDays() {
        XCTAssertNil(WateenAge.compute(days: days(10), profile: man, asOf: today, calendar: cal).age)
        let r = WateenAge.compute(days: days(30), profile: man, asOf: today, calendar: cal).age
        XCTAssertEqual(r!.pace!, 1, accuracy: 1e-9)   // opens with the age; the last 30 days are all there is
        // Six weeks in, a worse last month already moves it.
        let six = days(20, rhr: 75, sleep: 5) + days(45).dropFirst(20)
        XCTAssertGreaterThan(WateenAge.compute(days: six, profile: man, asOf: today, calendar: cal).age!.pace!, 1.1)
        // Enough history but the band left off lately: no pace.
        let off = WateenAge.compute(days: Array(days(90).dropFirst(15)), profile: man, asOf: today, calendar: cal).age
        XCTAssertNotNil(off); XCTAssertNil(off!.pace)
    }

    func testRegularity() {
        XCTAssertEqual(WateenAge.regularity(days(14))!, 100, accuracy: 0.01)
    }
}
