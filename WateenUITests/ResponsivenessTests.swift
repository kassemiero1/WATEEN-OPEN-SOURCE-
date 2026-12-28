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

    /// A plain card is tried too, to tell the chart from the page.
    func testSwipeOnAChartScrollsHome() {
        let app = launch([])
        XCTAssertTrue(tab(app, "Nutrition").waitForExistence(timeout: 240), "The dock never appeared")
        let height = app.frame.height
        var stuck: [String] = []
        // Brings a card to the middle by the page's edge, where there is no chart, a bit at a time.
        func toMiddle(_ card: XCUIElement) {
            for _ in 0..<40 {
                let off = card.frame.midY - height * 0.55
                if abs(off) < 70 { break }
                let d = max(-250, min(250, off))
                let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.012, dy: 0.5)).withOffset(CGVector(dx: 0, dy: d / 2))
                a.press(forDuration: 0.01, thenDragTo: a.withOffset(CGVector(dx: 0, dy: -d)), withVelocity: .default, thenHoldForDuration: 0.2)
            }
        }
        // Home's cards slide away sideways; up or down over them scrolls too.
        let tick = app.buttons["insight.check"]
        if tick.waitForExistence(timeout: 10) {
            for hold in [0.15, 0.05, 0.15] {
                toMiddle(tick)
                let y = tick.frame.midY
                let a = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 150, dy: y))
                a.press(forDuration: hold, thenDragTo: a.withOffset(CGVector(dx: 0, dy: -180)))
                let moved = tick.exists ? y - tick.frame.midY : -1
                print("took insight card, held \(hold) s: the page moved \(Int(moved)) pt from \(Int(y)) of \(Int(height))")
                if moved < 60 {
                    stuck.append("insight card after \(hold) s")
                    // What was on screen, for the CI log.
                    for line in app.debugDescription.split(separator: "\n").prefix(140) { print("TREE: " + line) }
                }
            }
        } else { print("took insight card: none shown") }
        for name in ["Calories", "Stress monitor", "This week"] {
            let same = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", name))
            XCTAssertTrue(same.firstMatch.waitForExistence(timeout: 10), "No \(name) card on Home")
            // The stress chart fills the page's width: Home also has a small Stress monitor tile without one.
            guard let at = (0..<same.count).first(where: { same.element(boundBy: $0).frame.width > (name == "Stress monitor" ? 300 : 100) }) else { XCTFail("No \(name) card"); continue }
            let card = same.element(boundBy: at)
            for hold in [0.05, 0.15] {
                toMiddle(card)
                if name == "Stress monitor", hold > 0.1, card.exists, card.frame.height < 180 {
                    // Soon after midnight there are no readings yet: a sentence, and no chart to read.
                    print("took \(name): no chart yet today, press and slide not tried")
                } else if name == "Stress monitor", hold > 0.1, card.exists {
                    // Held longer and slid sideways, it reads the chart: no scrolling, no page opened.
                    let y = card.frame.minY
                    let a = card.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.6))
                    a.press(forDuration: 0.8, thenDragTo: a.withOffset(CGVector(dx: 120, dy: 0)))
                    let stayed = card.exists && tab(app, "Today").isHittable && abs(card.frame.minY - y) < 3
                    print("took \(name), held 0.8 s and slid: \(stayed ? "read the chart" : "moved or opened something")")
                    if !stayed { stuck.append("\(name) press and slide") }
                }
                let before = card.frame
                let from = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                from.press(forDuration: hold, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -180)))
                let after = card.exists ? card.frame : .zero
                print("took \(name), held \(hold) s: card at \(before) then \(after), finger at \(from.screenPoint)")
                if !card.exists || before.minY - after.minY < 60 { stuck.append("\(name) after \(hold) s") }
            }
        }
        XCTAssertTrue(stuck.isEmpty, "A swipe didn't scroll Home: \(stuck)")
        XCTAssertTrue(tab(app, "Today").isHittable, "The swipe opened a page instead of scrolling")
    }

    /// A plain first
    /// start, as on a phone: Home's introduction slides up by itself and must move with no touch.
    func testIntroductionMovesWithoutATouch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-onboarding.done", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let skip = app.buttons["Skip"]
        for _ in 0..<30 where !skip.exists {
            // Bluetooth or notification questions of the iPhone itself.
            for answer in ["Allow", "OK"] where springboard.buttons[answer].exists { springboard.buttons[answer].tap() }
            _ = skip.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(skip.exists, "Home's introduction never opened")
        // The picture only, without the clock at the top.
        func picture() throws -> Data {
            let whole = try XCTUnwrap(app.screenshot().image.cgImage)
            let w = whole.width, h = whole.height
            let part = try XCTUnwrap(whole.cropping(to: CGRect(x: 0, y: h / 6, width: w, height: h / 2)))
            return try XCTUnwrap(UIImage(cgImage: part).pngData())
        }
        var different = 0
        var last = try picture()
        for _ in 0..<5 {
            Thread.sleep(forTimeInterval: 0.3)
            let next = try picture()
            if next != last { different += 1 }
            last = next
        }
        print("took introduction: \(different) of 5 pictures differ from the one before")
        XCTAssertGreaterThanOrEqual(different, 4, "The introduction stands still until it is touched")
    }
}
