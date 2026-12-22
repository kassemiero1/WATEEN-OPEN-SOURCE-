import XCTest

/// These tests flood the app with "new band data"
/// and check it still answers taps quickly, and that a notification tap opens its page.
final class ResponsivenessTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-wateen.ui.screen", "tabs", "-wateen.ui.demo", "1", "-onboarding.done", "YES",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    /// The dock's own tab buttons (Home's date pill also reads "Today").
    private func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(identifier: "dock." + name).firstMatch
    }

    /// Switch tabs 12 times under a flood of band updates; none may take 5 s or more.
    func testTabsAnswerDuringDataFlood() {
        let app = launch(["-wateen.ui.flood", "1"])
        // The first launch makes three weeks of demo data and runs the bake-off before the dock shows.
        XCTAssertTrue(tab(app, "Nutrition").waitForExistence(timeout: 240), "The dock never appeared")
        let tabs = ["Nutrition", "Health", "Lab", "Today"]
        var slowest = 0.0
        for i in 0..<12 {
            let name = tabs[i % tabs.count]
            let start = Date()
            // XCUITest waits for the app to go idle before and after a tap, so a busy
            // main thread shows up as a slow tap.
            tab(app, name).tap()
            XCTAssertTrue(tab(app, name).waitForExistence(timeout: 3), "Tab \(name) didn't answer")
            let took = Date().timeIntervalSince(start)
            print("took \(String(format: "%.2f", took)) s: \(name)")
            slowest = max(slowest, took)
        }
        // A frozen main thread makes each tap wait for the app to go idle.
        XCTAssertLessThan(slowest, 5, "A tab switch took \(slowest) s during the flood")
        app.swipeUp(); app.swipeDown()
        XCTAssertTrue(tab(app, "Today").isHittable)
    }

    /// Tapping "Recovery ready" opens the Recovery page.
    func testNotificationTapOpensItsPage() {
        // A plain launch first makes the demo data (three weeks and the bake-off, slow under a flood),
        // then a cold start from the tap, with band data pouring in.
        let first = launch([])
        XCTAssertTrue(tab(first, "Nutrition").waitForExistence(timeout: 240), "The dock never appeared")
        first.terminate()
        let app = launch(["-wateen.ui.route", "recovery.ready", "-wateen.ui.flood", "1"])
        let page = app.descendants(matching: .any)["page.recovery"]
        if !page.waitForExistence(timeout: 60) {
            // What was on screen instead, for the CI log.
            for line in app.debugDescription.split(separator: "\n").prefix(80) { print("TREE: " + line) }
            XCTFail("Recovery didn't open from the notification")
        }
        // WHOOP: a deeper page hides the tab pill; the page's own long Coach bar replaces the dock.
        XCTAssertFalse(tab(app, "Nutrition").exists, "The tab pill still shows on a deeper page")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(tab(app, "Nutrition").waitForExistence(timeout: 5), "The tab pill didn't come back on Today")
    }
}
