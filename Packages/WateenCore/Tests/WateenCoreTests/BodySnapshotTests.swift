import XCTest
@testable import WateenCore

final class BodySnapshotTests: XCTestCase {
    private func snap(_ change: (inout BodySnapshot) -> Void = { _ in }) -> BodySnapshot {
        var s = BodySnapshot(date: Date(timeIntervalSince1970: 1_780_000_000), recovery: 70, asleepMinutes: 420, strain: 8.42, hrv: 54, restingHR: 56,
                             notScored: false, sleepScore: 82, calories: 1500, streak: 12, battery: 80)
        change(&s); return s
    }

    /// One saved by an older version has none of the later fields.
    func testReadsAnOlderSnapshot() throws {
        let old = #"{"date":0,"recovery":70,"strain":8.4,"notScored":false}"#
        let s = try JSONDecoder().decode(BodySnapshot.self, from: Data(old.utf8))
        XCTAssertEqual(s.recovery, 70); XCTAssertNil(s.sleepScore); XCTAssertNil(s.battery)
        XCTAssertEqual(try JSONDecoder().decode(BodySnapshot.self, from: JSONEncoder().encode(snap())), snap())
    }

    func testRedrawsOnlyForWhatShows() {
        XCTAssertTrue(snap().looksDifferent(from: nil))
        XCTAssertFalse(snap().looksDifferent(from: snap()))
        XCTAssertFalse(snap { $0.battery = 78; $0.calories = 1530; $0.strain = 8.44 }.looksDifferent(from: snap()))
        XCTAssertTrue(snap { $0.battery = 74 }.looksDifferent(from: snap()))
        XCTAssertTrue(snap { $0.battery = nil }.looksDifferent(from: snap()))
        XCTAssertTrue(snap { $0.strain = 8.6 }.looksDifferent(from: snap()))
        XCTAssertTrue(snap { $0.streak = 13 }.looksDifferent(from: snap()))
        XCTAssertTrue(snap { $0.date += 86400 }.looksDifferent(from: snap()))
    }
}
