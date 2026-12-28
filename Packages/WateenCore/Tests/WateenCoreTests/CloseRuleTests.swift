import XCTest
@testable import WateenCore

/// The same numbers as CloseRuleTest.kt.
final class CloseRuleTests: XCTestCase {
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }
    private func at(_ day: Int, _ hour: Double = 0) -> Date {
        cal.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)).addingTimeInterval(Double(day) * 86400 + hour * 3600)
    }
    private func night(_ day: Int, hrv: Double, asleep: Double, deep: Double, source: String? = nil) -> SleepNight {
        SleepNight(inBed: at(day, -1), outOfBed: at(day, 7), stages: [], asleepMinutes: asleep, efficiency: 0.9, latencyMinutes: 5, wakeups: 0,
                   minutes: [.deep: deep], rmssd: hrv, restingHR: 55, skinTemp: 34, source: source, respiratoryRate: 15)
    }
    private func whoop(_ day: Int) -> WhoopDay {
        var d = WhoopDay(cycleStart: at(day, -1))
        d.recovery = 60; d.restingHR = 55; d.hrv = 50; d.strain = 10; d.kcal = 2000; d.wakeOnset = at(day, 7)
        d.asleepMin = 400; d.deepMin = 90; d.respiratoryRate = 15.2
        return d
    }

    func testLimits() {
        XCTAssertEqual(CloseRule.of(.hrv, miss: 3), .very); XCTAssertEqual(CloseRule.of(.hrv, miss: 6), .near)
        XCTAssertEqual(CloseRule.of(.hrv, miss: 6.1), .apart); XCTAssertEqual(CloseRule.of(.hrv, miss: nil), .waiting)
        XCTAssertEqual(CloseRule.limits.filter(\.target).count, 9)
        XCTAssertEqual([0, 2.5, 5, 7.5, 10, 15, 20, 90].map { CloseRule.distance(.recovery, miss: $0) }, [0, 0.5, 1, 1.5, 2, 2.5, 3, 3])
    }

    func testComparesTheSameDaysOnly() throws {
        let nights = (0...5).map { night($0, hrv: $0 % 2 == 0 ? 52 : 46, asleep: 420, deep: 60) }
            + [night(6, hrv: 90, asleep: 100, deep: 0, source: "whoop"), night(9, hrv: 90, asleep: 100, deep: 0)]
        let days = (0...5).map { DaySummary(day: at($0), strain: 11, recovery: 57, kcal: 2300) }
        let list = CloseRule.compare(whoop: (0...6).map(whoop), nights: nights, days: days, today: at(5, 12), calendar: cal)
        let found = Dictionary(uniqueKeysWithValues: list.map { ($0.metric, $0) })
        let hrv = try XCTUnwrap(found[.hrv])
        XCTAssertEqual(hrv.days.count, 6); XCTAssertEqual(try XCTUnwrap(hrv.miss), 3, accuracy: 1e-9)
        XCTAssertEqual(hrv.closeness, .very); XCTAssertEqual(hrv.days.first?.day, at(0))
        XCTAssertEqual(try XCTUnwrap(found[.sleepTime]?.miss), 20, accuracy: 1e-9); XCTAssertEqual(found[.deepMin]?.closeness, .apart)
        XCTAssertEqual(try XCTUnwrap(found[.recovery]?.miss), 3, accuracy: 1e-9)
        // Today is still going, so its strain and calories wait.
        XCTAssertEqual(found[.strain]?.days.count, 5); XCTAssertEqual(try XCTUnwrap(found[.strain]?.miss), 1, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(found[.calories]?.miss), 300, accuracy: 1e-9)
        XCTAssertEqual(found[.skinTemp]?.closeness, .waiting)
    }

    func testFourDaysSayNothingYet() throws {
        let list = CloseRule.compare(whoop: (0...3).map(whoop), nights: (0...3).map { night($0, hrv: 50, asleep: 400, deep: 90) }, days: [], today: at(4), calendar: cal)
        let n = try XCTUnwrap(list.first { $0.metric == .hrv })
        XCTAssertEqual(n.days.count, 4); XCTAssertNil(n.miss); XCTAssertNil(n.distance); XCTAssertEqual(n.closeness, .waiting)
    }
}
