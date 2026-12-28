import XCTest
@testable import WateenCore

/// The same rules as CoachAnswerTest.kt on Android.
final class CoachAnswerTests: XCTestCase {
    func testNumbersComeInTheOrderOfTheAnswer() {
        XCTAssertEqual(CoachAnswer.numbers("You slept **7 h 34 min** and your Recovery is **84%**. Sleep helped."), [.sleep, .recovery])
        XCTAssertEqual(CoachAnswer.numbers("HRV is up, resting heart rate is down."), [.hrv, .restingHR])
        XCTAssertEqual(CoachAnswer.numbers("The restraint and constraints are yours."), [])
        XCTAssertEqual(CoachAnswer.numbers("نمت 7 ساعات وتعافيك 84% لأن تقلّب النبض أعلى."), [.sleep, .recovery, .hrv])
        XCTAssertEqual(CoachAnswer.numbers("إجهادك اليوم 8.4"), [.strain])
    }

    func testAShortFirstSentenceIsTheHeadline() {
        XCTAssertEqual(CoachAnswer.headline("A good night. You slept 7.5 hours.")?.0, "A good night.")
        XCTAssertEqual(CoachAnswer.headline("A good night. You slept 7.5 hours.")?.1, "You slept 7.5 hours.")
        XCTAssertNil(CoachAnswer.headline("You slept 7.5 hours."))
        XCTAssertNil(CoachAnswer.headline("This first sentence is much too long to be a headline here. So it stays."))
        XCTAssertNil(CoachAnswer.headline("You **slept. Very** well today."))
        XCTAssertEqual(CoachAnswer.headline("ليلة جيدة. نمت 7 ساعات.")?.0, "ليلة جيدة.")
    }

    func testQuestionsFitTheDay() {
        XCTAssertEqual(CoachAnswer.topics(recovery: 84, stress: 1, asleep: 454).map(\.question),
                       ["How hard should I train today?", "When should I stop caffeine?", "What should I eat tonight?"])
        XCTAssertEqual(CoachAnswer.topics(recovery: 20, stress: 2.1, asleep: 200).map(\.question),
                       ["Why is my recovery low today?", "How can I calm my body down?", "I slept badly. What should I do today?"])
        XCTAssertEqual(CoachAnswer.topics(recovery: nil, stress: nil, asleep: nil, count: 4).count, 3)
        XCTAssertEqual(CoachAnswer.topics(recovery: 84, stress: 1, asleep: 454, count: 4).count, 4)
    }
}
