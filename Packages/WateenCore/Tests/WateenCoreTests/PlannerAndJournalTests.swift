import XCTest
@testable import WateenCore

/// The same rules as TonightNeedTest.kt and PicksAndMealsTest.kt on Android.
final class PlannerAndJournalTests: XCTestCase {
    private let wake = Date(timeIntervalSince1970: 1_797_930_000)
    private func need(_ total: Double) -> TonightNeed.Parts { .init(base: 8, strain: 0.2, debt: total - 8.2, nap: 0, total: total) }

    func testNeedFollowsTheDayThenStaysFromBedtimeToWaking() {
        let first = TonightNeed.next(nil, need: need(9), now: wake.addingTimeInterval(-12 * 3600), wake: wake)!
        XCTAssertEqual(first.bed, wake.addingTimeInterval(-9 * 3600 - 900))
        let later = TonightNeed.next(first, need: need(9.5), now: wake.addingTimeInterval(-11 * 3600), wake: wake)!
        XCTAssertEqual(later.need.total, 9.5)
        XCTAssertEqual(TonightNeed.next(later, need: need(4), now: wake.addingTimeInterval(-3600), wake: wake.addingTimeInterval(86_400)), later)
        XCTAssertEqual(TonightNeed.next(later, need: nil, now: wake.addingTimeInterval(-3600), wake: wake), later)
        XCTAssertEqual(TonightNeed.next(later, need: need(8.4), now: wake.addingTimeInterval(1), wake: wake.addingTimeInterval(86_400))?.need.total, 8.4)
        XCTAssertNil(TonightNeed.next(later, need: nil, now: wake, wake: wake))
    }

    func testAnEarlyNightStillGoingDoesNotCountAsANap() {
        let old = TonightNeed(need: need(9), wake: wake), now = wake.addingTimeInterval(-10 * 3600)
        XCTAssertEqual(TonightNeed.next(old, need: need(6.5), now: now, wake: wake, slept: now.addingTimeInterval(-300)), old)
        XCTAssertEqual(TonightNeed.next(old, need: need(6.5), now: now, wake: wake, slept: now.addingTimeInterval(-3600))?.need.total, 6.5)
    }

    func testAChangedBaselineMovesItAndItEndsAtWaking() {
        let t = TonightNeed(need: need(9), wake: wake)
        XCTAssertEqual(t.at(wake.addingTimeInterval(-60), base: 7.5)!.total, 8.5, accuracy: 1e-9)
        XCTAssertEqual(TonightNeed(need: need(1), wake: wake).at(wake.addingTimeInterval(-60), base: 6)?.total, 1)
        XCTAssertNil(t.at(wake, base: 8))
    }

    func testMealsByTime() {
        func at(_ h: Int, _ fasting: Bool = false) -> MealTime { MealTime.of(minute: h * 60, fasting: fasting) }
        XCTAssertEqual([1, 4, 10, 11, 16, 17, 23].map { at($0) }, [.late, .breakfast, .breakfast, .lunch, .lunch, .dinner, .dinner])
        XCTAssertEqual([3, 6, 12, 18, 20, 22].map { at($0, true) }, [.suhoor, .suhoor, .lunch, .iftar, .iftar, .dinner])
        // Logged on another day, each meal lands in its own card.
        for m in MealTime.usual(fasting: false) + [.late] { XCTAssertEqual(MealTime.of(minute: m.minute, fasting: false), m) }
        for m in MealTime.usual(fasting: true) { XCTAssertEqual(MealTime.of(minute: m.minute, fasting: true), m) }
    }

    func testPicksFollowThePerson() {
        func ids(_ p: JournalPicks.About) -> [String] { JournalPicks.of(p).map(\.id) }
        let riyadh = ids(.init(age: 30, region: "SA", month: 12))
        XCTAssertEqual(riyadh, ["caffeine", "late-meal", "screens-bed", "stressful-day", "heavy-dinner", "fajr-sleep", "shisha", "work-late", "nap", "late-workout"])
        XCTAssertTrue(ids(.init(age: 30, region: "SA", month: 7)).contains("hot-day"))
        XCTAssertTrue(ids(.init(age: 30, region: "US")).contains("alcohol"))
        // Never tobacco or alcohol under 18, whatever the region.
        for r in ["SA", "EG", "US", ""] {
            let teen = ids(.init(age: 16, region: r))
            XCTAssertFalse(teen.contains("shisha") || teen.contains("alcohol")); XCTAssertTrue(teen.contains("exams"))
        }
        XCTAssertEqual(Array(ids(.init(age: 30, woman: true, region: "SA", cycle: true, ramadan: true)).prefix(4)), ["fasting", "qiyam", "period", "cramps"])
        XCTAssertFalse(ids(.init(age: 30, region: "SA", caffeine: false)).contains("caffeine"))
        XCTAssertTrue(ids(.init(age: 65)).contains("medication"))
        XCTAssertEqual(JournalPicks.region(zone: "Asia/Riyadh", country: "US"), "SA")
        XCTAssertEqual(JournalPicks.region(zone: "Europe/London", country: "GB"), "GB")
    }

    func testTheJournalOpensOnceAfterWaking() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let seven = cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 7))!
        func due(_ now: Date, woke: Date? = nil, asked: Date? = nil, answered: Bool = false, started: Bool = true) -> Bool {
            MorningJournal.due(now: now, woke: woke, asked: asked, answered: answered, started: started, calendar: cal)
        }
        XCTAssertTrue(due(seven.addingTimeInterval(600), woke: seven))
        XCTAssertTrue(due(seven.addingTimeInterval(600), woke: seven, asked: seven.addingTimeInterval(-86_400), started: false))
        XCTAssertFalse(due(seven.addingTimeInterval(1200), woke: seven, asked: seven.addingTimeInterval(600)))
        XCTAssertFalse(due(seven.addingTimeInterval(600), woke: seven, answered: true))
        XCTAssertFalse(due(seven.addingTimeInterval(9 * 3600), woke: seven))
        // No night from the band: mornings only, and only with a journal.
        XCTAssertTrue(due(seven)); XCTAssertFalse(due(seven, started: false)); XCTAssertFalse(due(seven.addingTimeInterval(6 * 3600)))
    }
}
