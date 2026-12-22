import XCTest

/// Drives the app the way a person does (scrolls Today, switches tabs, scrolls each page)
/// while CI records Apple's Time Profiler on it, to find what keeps the main thread busy. Run only by the "profile" CI job.
final class ProfileTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testScrollAndSwitchTabs() {
        let app = XCUIApplication()
        app.launchArguments = ["-wateen.ui.screen", "tabs", "-wateen.ui.demo", "1", "-onboarding.done", "YES",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        // The app's own main-thread recorder (MainThreadSampler) writes here.
        let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] ?? NSTemporaryDirectory()
        let dir = URL(fileURLWithPath: home).appendingPathComponent("wateen-profile")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("stop"))
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("stacks.txt"))
        app.launchEnvironment["WATEEN_PROFILE_DIR"] = dir.path
        app.launch()
        let today = app.buttons.matching(identifier: "dock.Today").firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 240), "The dock never appeared")
        print("PROFILE: ready")
        sleep(10)
        print("PROFILE: start")
        // When each step happened, to line up with the recorder's timeline.
        var marks = ""
        func mark(_ label: String) { marks += "\(Date().timeIntervalSince1970) \(label)\n" }
        for round in 0..<2 {
            for name in ["Today", "Health", "Lab", "Nutrition"] {
                let tab = app.buttons.matching(identifier: "dock." + name).firstMatch
                let start = Date()
                mark("\(name) tab")
                if tab.exists { tab.tap() }
                print("PROFILE: \(name) tab \(String(format: "%.2f", Date().timeIntervalSince(start))) s (round \(round))")
                for _ in 0..<3 {
                    let s = Date()
                    mark("\(name) swipe up")
                    app.swipeUp(velocity: .fast)
                    print("PROFILE: \(name) swipe \(String(format: "%.2f", Date().timeIntervalSince(s))) s")
                }
                mark("\(name) swipes down")
                for _ in 0..<3 { app.swipeDown(velocity: .fast) }
            }
        }
        mark("done")
        print("PROFILE: done")
        try? marks.write(to: dir.appendingPathComponent("marks.txt"), atomically: true, encoding: .utf8)
        try? Data().write(to: dir.appendingPathComponent("stop"))
        let stacks = dir.appendingPathComponent("stacks.txt")
        for _ in 0..<120 where !FileManager.default.fileExists(atPath: stacks.path) { sleep(1) }
        print("PROFILE: stacks \(FileManager.default.fileExists(atPath: stacks.path))")
    }

    /// Today alone, scrolled by the app itself (MainThreadSampler's AutoScroller), so the
    /// recording holds only the app's own work and every frame that came late.
    func testTodayAutoscroll() {
        let app = XCUIApplication()
        app.launchArguments = ["-wateen.ui.screen", "tabs", "-wateen.ui.demo", "1", "-onboarding.done", "YES",
                               "-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA", "-app.language", "arabic"]
        let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] ?? NSTemporaryDirectory()
        let dir = URL(fileURLWithPath: home).appendingPathComponent("wateen-profile")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for f in ["stop", "stacks.txt", "marks.txt"] { try? FileManager.default.removeItem(at: dir.appendingPathComponent(f)) }
        app.launchEnvironment["WATEEN_PROFILE_DIR"] = dir.path
        app.launchEnvironment["WATEEN_PROFILE_AUTOSCROLL"] = "1"
        app.launch()
        // No queries while it runs: the app scrolls itself and writes stacks.txt when done.
        let stacks = dir.appendingPathComponent("stacks.txt")
        for _ in 0..<240 where !FileManager.default.fileExists(atPath: stacks.path) { sleep(1) }
        print("PROFILE: stacks \(FileManager.default.fileExists(atPath: stacks.path))")
    }
}
