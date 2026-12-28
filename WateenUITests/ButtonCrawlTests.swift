import XCTest
import UIKit

/// Taps every button, switch and text field on every screen, in English or
/// Arabic, and reports what happened: crashes, alerts, controls that do
/// nothing visible, controls that leave the app, keyboards that won't close,
/// raw format strings ("%@", "nan"), and (in Arabic) English or Arabic-Indic
/// digits on the pages the taps open. Screenshots of every result are written
/// to $SIMULATOR_HOST_HOME/wateen-ui-crawl for review.
///
/// Env (via TEST_RUNNER_ prefix): WATEEN_CRAWL_LANG (en|ar), WATEEN_CRAWL_SHARD,
/// WATEEN_CRAWL_SHARDS, WATEEN_AUDIT_ONLY (comma-separated screen names).
final class ButtonCrawlTests: XCTestCase {

    struct Control {
        let type: XCUIElement.ElementType
        let label: String
        let key: String
        let frame: CGRect
    }

    static let destructive = ["Delete", "Erase", "Reset", "Remove", "Forget", "Unpair", "Sign out", "Disconnect",
                              "Clear", "حذف", "احذف", "امسح", "مسح", "إعادة ضبط", "إزالة", "شيل", "افصل", "فصل", "قطع", "نسيان", "انسَ"]
    static let closeWords = ["Cancel", "Done", "Close", "Not now", "OK", "Back", "إلغاء", "تم", "إغلاق", "ليس الآن", "حسنًا", "رجوع"]

    var lang = "ar"
    var outDir: URL {
        let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] ?? NSTemporaryDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("wateen-ui-crawl")
    }

    var report: [String] = []
    var serious = 0
    var shotIndex = 0

    func testTapEveryControl() throws {
        let env = ProcessInfo.processInfo.environment
        lang = env["WATEEN_CRAWL_LANG"].flatMap { $0.isEmpty ? nil : $0 } ?? "ar"
        let shards = max(1, Int(env["WATEEN_CRAWL_SHARDS"] ?? "") ?? 1)
        let shard = Int(env["WATEEN_CRAWL_SHARD"] ?? "") ?? 0
        let only = env["WATEEN_AUDIT_ONLY"].flatMap { $0.isEmpty ? nil : $0 }.map { Set($0.split(separator: ",").map(String.init)) }
        try? FileManager.default.createDirectory(at: outDir.appendingPathComponent("shots"), withIntermediateDirectories: true)

        // Pick the screens first, then deal them out, so a short list still splits evenly.
        let screens = ArabicAuditTests.screens.filter { only?.contains($0.0) ?? true }.enumerated()
            .filter { $0.offset % shards == shard }
            .map(\.element)
        for (name, args) in screens {
            crawl(name, args)
            flush()
        }
        flush()
        XCTAssertEqual(serious, 0, "Crashes or broken text found. See crawl-\(lang)-\(shard).md")
    }

    // MARK: Crawl one screen

    func crawl(_ name: String, _ args: [String]) {
        var lines: [String] = []
        var tapped = 0, noEffect: [String] = [], skipped: [String] = []

        // Dark first page, for visual review.
        let dark = launch(args, dark: true)
        shot(dark, "\(name)-dark")
        dark.terminate()

        var app = launch(args)
        var done = Set<String>()
        var page = 0
        var pageGuard = 0
        var shotPage = -1
        // Time budget per screen, so one huge screen (Settings) can't eat the whole run.
        let minutes = Double(ProcessInfo.processInfo.environment["WATEEN_CRAWL_SCREEN_MINUTES"] ?? "") ?? 10
        let stopAt = Date().addingTimeInterval(minutes * 60)
        while page < 8 && pageGuard < 400 {
            pageGuard += 1
            if Date() > stopAt {
                lines.append("  - ⏱ stopped after \(Int(minutes)) min (time budget)")
                break
            }
            if shotPage != page {
                shotPage = page
                shot(app, "\(name)-p\(page)")
                checkTexts(app, where: "\(name) p\(page)", into: &lines)
            }
            guard let next = visibleControls(app).first(where: { !done.contains($0.key) }) else {
                // Page finished: scroll on.
                let before = signature(app)
                app.swipeUp(velocity: .fast)
                usleep(700_000)
                if signature(app) == before { break }
                page += 1
                continue
            }
            done.insert(next.key)
            if Self.destructive.contains(where: { next.label.localizedCaseInsensitiveContains($0) }) {
                skipped.append(next.label); continue
            }
            tapped += 1
            let before = signature(app)
            let where_ = "\(name) › «\(next.label.isEmpty ? next.key : next.label)»"
            if next.type == .switch {
                // SwiftUI toggles fill the row; the switch itself is at the trailing end.
                let f = next.frame
                tap(app, CGRect(x: lang == "ar" ? f.minX + 10 : f.maxX - 50, y: f.minY, width: 40, height: f.height))
            } else {
                tap(app, next.frame)
            }
            if next.type == .textField || next.type == .secureTextField || next.type == .textView {
                usleep(500_000)
                if app.keyboards.count > 0 {
                    app.typeText("12")
                    // Tap outside: the top of the window, away from controls.
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 110)).tap()
                    usleep(600_000)
                    if app.keyboards.count > 0 {
                        lines.append("  - ⚠️ KEYBOARD STAYS OPEN after tapping outside: \(where_)")
                        app.keyboards.buttons.allElementsBoundByIndex.last?.tap()
                    }
                }
            } else {
                usleep(900_000)
            }
            dismissSystemAlert()

            switch app.state {
            case .notRunning, .unknown:
                serious += 1
                lines.append("  - ❌ CRASH: \(where_)")
                app = relaunch(args, page: page)
                continue
            case .runningBackground, .runningBackgroundSuspended:
                lines.append("  - ↗︎ left the app: \(where_)")
                app.activate()
                usleep(800_000)
            default: break
            }

            if app.alerts.count > 0 {
                let alert = app.alerts.firstMatch
                let text = ([alert.label] + alert.staticTexts.allElementsBoundByIndex.map(\.label)).filter { !$0.isEmpty }.joined(separator: " | ")
                lines.append("  - 💬 alert after \(where_): \(text)")
                shot(app, "\(name)-alert")
                checkTexts(app, where: where_ + " (alert)", into: &lines)
                let buttons = alert.buttons.allElementsBoundByIndex
                (buttons.first(where: { b in Self.closeWords.contains(where: { b.label.contains($0) }) }) ?? buttons.last)?.tap()
                usleep(600_000)
            }

            let after = signature(app)
            if after == before {
                noEffect.append(next.label.isEmpty ? next.key : next.label)
                continue
            }
            shot(app, "\(name)-tap")
            checkTexts(app, where: where_, into: &lines)
            if buttonsSignature(app) != buttonsSignature(before) {
                if !restore(app, to: before) {
                    app.terminate()
                    app = relaunch(args, page: page)
                }
            }
        }
        app.terminate()

        report.append("## \(name): tapped \(tapped)")
        report.append(contentsOf: lines)
        if !noEffect.isEmpty { report.append("  - no visible effect: " + noEffect.map { "«\($0)»" }.joined(separator: ", ")) }
        if !skipped.isEmpty { report.append("  - skipped (destructive): " + skipped.map { "«\($0)»" }.joined(separator: ", ")) }
    }

    // MARK: Launching

    func launch(_ args: [String], dark: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        let language = lang == "ar"
            ? ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA", "-app.language", "arabic", "-profile.name", "سارة"]
            : ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-app.language", "english", "-profile.name", "Sara"]
        // Pin the digits: a tapped digits picker must not carry ١٢٣ over to the next screens.
        app.launchArguments = language + ["-app.digits", "western", "-onboarding.done", "YES", "-wateen.ui.demo", "1",
                                          "-ui.appearance", dark ? "dark" : "light"] + args
        app.launch()
        let deadline = Date().addingTimeInterval(40)
        while app.activityIndicators.count > 0 && Date() < deadline { usleep(300_000) }
        sleep(1)
        return app
    }

    func relaunch(_ args: [String], page: Int) -> XCUIApplication {
        let app = launch(args)
        for _ in 0..<page { app.swipeUp(velocity: .fast); usleep(500_000) }
        return app
    }

    // MARK: Reading the screen

    func snapshot(_ app: XCUIApplication) -> XCUIElementSnapshot? { try? app.snapshot() }

    func flatten(_ s: XCUIElementSnapshot) -> [XCUIElementSnapshot] {
        [s] + s.children.flatMap { flatten($0) }
    }

    func visibleControls(_ app: XCUIApplication) -> [Control] {
        guard let root = snapshot(app) else { return [] }
        let window = app.windows.firstMatch.frame
        let bounds = window.isEmpty ? root.frame : window
        var seen: [String: Int] = [:]
        var out: [Control] = []
        for s in flatten(root) {
            // Steppers and segmented controls show up as their own buttons.
            guard [.button, .switch, .textField, .secureTextField, .textView, .link].contains(s.elementType) else { continue }
            let label = s.label.isEmpty ? s.identifier : s.label
            let base = "\(s.elementType.rawValue)|\(label)"
            let n = seen[base, default: 0]; seen[base] = n + 1
            let key = base + "|\(n)"
            let f = s.frame
            guard s.isEnabled, f.width > 4, f.height > 4,
                  f.midY > bounds.minY + 55, f.midY < bounds.maxY - 40,
                  f.midX > bounds.minX + 2, f.midX < bounds.maxX - 2 else { continue }
            // Keyboard keys aren't app controls.
            if s.elementType == .button && label.count == 1 && app.keyboards.count > 0 { continue }
            out.append(Control(type: s.elementType, label: label, key: key, frame: f))
        }
        return out
    }

    struct Signature: Equatable { let buttons: [String]; let texts: [String] }

    func signature(_ app: XCUIApplication) -> Signature {
        guard let root = snapshot(app) else { return Signature(buttons: [], texts: []) }
        let all = flatten(root)
        let buttons = all.filter { [.button, .switch, .textField, .navigationBar, .sheet, .alert].contains($0.elementType) }
            .map { "\($0.elementType.rawValue)|\($0.label)|\(($0.value as? String) ?? "")" }
        let texts = all.filter { $0.elementType == .staticText }.map(\.label)
        return Signature(buttons: buttons.sorted(), texts: texts.sorted())
    }

    func buttonsSignature(_ app: XCUIApplication) -> [String] { signature(app).buttons }
    func buttonsSignature(_ s: Signature) -> [String] { s.buttons }

    func tap(_ app: XCUIApplication, _ frame: CGRect) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
    }

    /// Back, Cancel or a swipe down, until the controls match what was there before.
    func restore(_ app: XCUIApplication, to before: Signature) -> Bool {
        func ok() -> Bool { usleep(700_000); return buttonsSignature(app) == before.buttons }
        if app.keyboards.count > 0 { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 110)).tap(); if ok() { return true } }
        for _ in 0..<3 {
            let back = app.navigationBars.buttons["BackButton"]
            if back.exists && back.isHittable { back.tap(); if ok() { return true }; continue }
            if let close = Self.closeWords.lazy.map({ app.buttons[$0] }).first(where: { $0.exists && $0.isHittable }) {
                close.tap(); if ok() { return true }; continue
            }
            app.swipeDown(velocity: .fast)
            if ok() { return true }
        }
        return false
    }

    func dismissSystemAlert() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        guard springboard.alerts.count > 0 else { return }
        let buttons = springboard.alerts.firstMatch.buttons.allElementsBoundByIndex
        let deny = buttons.first { ["Don’t Allow", "Don't Allow", "Cancel", "Not Now", "عدم السماح", "إلغاء"].contains($0.label) }
        (deny ?? buttons.first)?.tap()
        usleep(500_000)
    }

    // MARK: Checks on the text shown

    func checkTexts(_ app: XCUIApplication, where place: String, into lines: inout [String]) {
        let texts = Set(ArabicAuditTests.texts(in: app.debugDescription))
        for t in texts.sorted() {
            var problems: [String] = []
            let raw = ["%@", "%lld", "%d", "%.1f", "%1$", "Optional(", "\\(", "nan", "NaN", "inf", "-0 ", "−0 "]
            for r in raw where t.contains(r) {
                // "nan"/"inf" only as whole words.
                if ["nan", "inf"].contains(r), t.range(of: "\\b\(r)\\b", options: .regularExpression) == nil { continue }
                problems.append("raw “\(r)”")
            }
            if lang == "ar" {
                var found = ArabicAuditTests.problems(in: t)
                // iOS draws the open calendar with the device's own digits; Wateen can't change them.
                if place.contains("منتقي التاريخ") || place.contains("Date Picker") { found.removeAll { $0 == "Arabic-Indic digits" } }
                problems += found
            }
            if !problems.isEmpty {
                let line = "  - ⚠️ \(place): «\(t)» [\(problems.joined(separator: ", "))]"
                if !lines.contains(line) { lines.append(line); serious += 1 }
            }
        }
    }

    // MARK: Output

    func shot(_ app: XCUIApplication, _ name: String) {
        shotIndex += 1
        let image = app.screenshot().image
        let size = CGSize(width: image.size.width / 2, height: image.size.height / 2)
        let small = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        let file = String(format: "%04d-%@-%@.jpg", shotIndex, lang, name)
        try? small.jpegData(compressionQuality: 0.5)?.write(to: outDir.appendingPathComponent("shots/" + file))
    }

    func flush() {
        let env = ProcessInfo.processInfo.environment
        let shard = env["WATEEN_CRAWL_SHARD"] ?? "0"
        let text = "# Button crawl (\(lang), shard \(shard)): \(serious) serious\n\n" + report.joined(separator: "\n") + "\n"
        try? text.write(to: outDir.appendingPathComponent("crawl-\(lang)-\(shard).md"), atomically: true, encoding: .utf8)
    }
}
