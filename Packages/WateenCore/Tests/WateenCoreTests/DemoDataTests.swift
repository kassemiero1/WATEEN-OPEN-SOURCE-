import XCTest
@testable import WateenCore

final class DemoDataTests: XCTestCase {
    func testDemoNightsLookReal() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let end: Date = cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 21))!
        let set: DemoDataset = DemoData.make(end: end, days: 5, calendar: cal)
        XCTAssertEqual(set.whoop.days.count, 5)
        XCTAssertEqual(set.screenshots.count, 5)
        XCTAssertGreaterThan(set.records.count, 5 * 20_000)

        let wakeDay: Date = cal.startOfDay(for: end)
        let from: Date = wakeDay.addingTimeInterval(-6 * 3600)
        let to: Date = wakeDay.addingTimeInterval(14 * 3600)
        let recs: [BandRecord] = set.records.filter { $0.time >= from && $0.time < to }
        let night: SleepNight? = SleepAnalyzer.analyze(Epoch.build(from: recs))
        XCTAssertNotNil(night)
        if let n = night {
            XCTAssertGreaterThan(n.asleepMinutes, 280)
            XCTAssertLessThan(n.asleepMinutes, 560)
            XCTAssertNotNil(n.rmssd)
            XCTAssertNotNil(n.restingHR)
            XCTAssertFalse(n.lowQuality)
        }
        // Same seed, same data.
        let again: DemoDataset = DemoData.make(end: end, days: 5, calendar: cal)
        XCTAssertEqual(again.whoop.days.map { $0.recovery ?? -1 }, set.whoop.days.map { $0.recovery ?? -1 })
    }
}
