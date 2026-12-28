import XCTest

/// Renders every screen in Arabic with demo data and fails on English left in
/// the UI (Latin letters that aren't a brand or an allowed unit) and on digits
/// in the wrong form: Arabic-Indic with the default Western digits, Western
/// with Arabic digits chosen. WATEEN_AUDIT_VARIANT picks the run:
/// "arabic-western" (default, the gate), "arabic-arabic", or
/// "english-western" (screenshots only, no checks).
/// Screenshots (light and dark) and a findings report are written to
/// $SIMULATOR_HOST_HOME/wateen-ui-audit for CI to publish.
final class ArabicAuditTests: XCTestCase {

    /// name, extra launch arguments
    static let screens: [(String, [String])] = [
        ("onboarding-0", ["-wateen.ui.screen", "onboarding", "-wateen.ui.step", "0"]),
        ("onboarding-1", ["-wateen.ui.screen", "onboarding", "-wateen.ui.step", "1"]),
        ("onboarding-2", ["-wateen.ui.screen", "onboarding", "-wateen.ui.step", "2", "-profile.sex", "woman"]),
        ("onboarding-3", ["-wateen.ui.screen", "onboarding", "-wateen.ui.step", "3"]),
        ("onboarding-4", ["-wateen.ui.screen", "onboarding", "-wateen.ui.step", "4"]),
        ("onboarding-5", ["-wateen.ui.screen", "onboarding", "-wateen.ui.step", "5"]),
        ("onboarding-6", ["-wateen.ui.screen", "onboarding", "-wateen.ui.step", "6"]),
        ("onboarding-8", ["-wateen.ui.screen", "onboarding", "-wateen.ui.step", "8"]),
        ("onboarding-9", ["-wateen.ui.screen", "onboarding", "-wateen.ui.step", "9"]),
        ("pairing-0", ["-wateen.ui.screen", "pairing", "-wateen.ui.page", "0"]),
        ("pairing-1", ["-wateen.ui.screen", "pairing", "-wateen.ui.page", "1"]),
        ("pairing-2", ["-wateen.ui.screen", "pairing", "-wateen.ui.page", "2"]),
        ("pairing-3", ["-wateen.ui.screen", "pairing", "-wateen.ui.page", "3"]),
        ("pairing-4", ["-wateen.ui.screen", "pairing", "-wateen.ui.page", "4"]),
        ("today", ["-wateen.ui.screen", "today"]),
        ("todayWhoop", ["-wateen.ui.screen", "today", "-wateen.ui.pin", "whoop", "-ui.newDesign", "NO"]),
        ("todayBefore", ["-wateen.ui.screen", "today", "-ui.newDesign", "NO"]),
        // After 8 in the evening: the crescent on black, and "Now" for a bedtime that has passed.
        ("todayNight", ["-wateen.ui.screen", "today", "-wateen.ui.night", "1", "-alarm.on", "YES"]),
        ("todayNightBefore", ["-wateen.ui.screen", "today", "-wateen.ui.night", "1", "-ui.newDesign", "NO"]),
        ("trendConsistency", ["-wateen.ui.screen", "trends", "-wateen.ui.metric", "sleepConsistency"]),
        ("trendNeeded", ["-wateen.ui.screen", "trends", "-wateen.ui.metric", "hoursNeeded"]),
        ("trendStress", ["-wateen.ui.screen", "trends", "-wateen.ui.metric", "sleepStress"]),
        ("trendRestorative", ["-wateen.ui.screen", "trends", "-wateen.ui.metric", "restorative"]),
        // Pull to refresh as WHOOP's: the arrow, the logo drawn by the pull, loading, the banner.
        ("todayPull", ["-wateen.ui.screen", "today", "-wateen.ui.pull", "45"]),
        ("todayPullLogo", ["-wateen.ui.screen", "today", "-wateen.ui.pull", "90"]),
        ("todayRefreshing", ["-wateen.ui.screen", "today", "-wateen.ui.pull", "70", "-wateen.ui.refreshing", "1"]),
        ("todayCaughtUp", ["-wateen.ui.screen", "today", "-wateen.ui.caughtUp", "1"]),
        ("todayPast", ["-wateen.ui.screen", "today", "-wateen.ui.daysBack", "1"]),
        ("tabsDeep", ["-wateen.ui.screen", "tabs", "-wateen.ui.route", "recovery.ready"]),
        ("pastSleep", ["-wateen.ui.screen", "pastSleep"]),
        ("pastRecovery", ["-wateen.ui.screen", "pastRecovery"]),
        ("pastStrain", ["-wateen.ui.screen", "pastStrain"]),
        ("activityDetail", ["-wateen.ui.screen", "activityDetail"]),
        ("today-ramadan-woman", ["-wateen.ui.screen", "today", "-ramadan.mode", "on", "-profile.sex", "woman", "-feature.cycle", "YES"]),
        ("sleep", ["-wateen.ui.screen", "sleep"]),
        ("sleepBefore", ["-wateen.ui.screen", "sleep", "-ui.newDesign", "NO"]),
        ("strain", ["-wateen.ui.screen", "strain"]),
        ("strainBefore", ["-wateen.ui.screen", "strain", "-ui.newDesign", "NO"]),
        ("nutrition", ["-wateen.ui.screen", "nutrition"]),
        ("nutrition-logged", ["-wateen.ui.screen", "nutrition", "-wateen.ui.intake", "1"]),
        ("addFood", ["-wateen.ui.screen", "addFood"]),
        ("meal", ["-wateen.ui.screen", "meal"]),
        ("caffeine", ["-wateen.ui.screen", "caffeine"]),
        ("health", ["-wateen.ui.screen", "health", "-wateenAge.revealed", "<true/>"]),
        ("band", ["-wateen.ui.screen", "band"]),
        ("alarm", ["-wateen.ui.screen", "alarm"]),
        ("alarmFull", ["-wateen.ui.screen", "alarm", "-alarm.on", "YES", "-alarm.phoneOn", "YES", "-band.benchmark", "YES"]),
        ("insightCards", ["-wateen.ui.screen", "insightCards"]),
        ("sinkScan", ["-wateen.ui.screen", "sinkScan"]),
        ("activity", ["-wateen.ui.screen", "activity"]),
        ("cycleLog", ["-wateen.ui.screen", "cycleLog"]),
        ("breathing", ["-wateen.ui.screen", "breathing"]),
        ("breathingSink", ["-wateen.ui.screen", "breathing", "-alarm.sinkCode", "6281234567890"]),
        ("replay", ["-wateen.ui.screen", "replay"]),
        ("lab", ["-wateen.ui.screen", "lab"]),
        ("labClose", ["-wateen.ui.screen", "labClose"]),
        ("labRule", ["-wateen.ui.screen", "labRule"]),
        ("lab-trends", ["-wateen.ui.screen", "lab", "-wateen.ui.segment", "Trends", "-ui.newDesign", "NO"]),
        ("lab-patterns", ["-wateen.ui.screen", "lab", "-wateen.ui.segment", "Patterns", "-ui.newDesign", "NO"]),
        ("lab-scores", ["-wateen.ui.screen", "lab", "-wateen.ui.segment", "Scores", "-ui.newDesign", "NO"]),
        ("lab-data", ["-wateen.ui.screen", "lab", "-wateen.ui.segment", "Data", "-ui.newDesign", "NO"]),
        ("experiment", ["-wateen.ui.screen", "experiment"]),
        ("comparison", ["-wateen.ui.screen", "comparison"]),
        ("screenshotImport", ["-wateen.ui.screen", "screenshotImport"]),
        ("coach", ["-wateen.ui.screen", "coach"]),
        ("coach-week", ["-wateen.ui.screen", "coach", "-wateen.ui.intake", "1", "-ai.connected", "YES"]),
        ("coachAnswer", ["-wateen.ui.screen", "coach", "-wateen.ui.coachSay", "answer", "-ai.connected", "YES"]),
        ("coachThinking", ["-wateen.ui.screen", "coach", "-wateen.ui.coachSay", "thinking", "-ai.connected", "YES"]),
        ("coachBefore", ["-wateen.ui.screen", "coach", "-wateen.ui.intake", "1", "-ai.connected", "YES", "-ui.newDesign", "NO"]),
        ("coachSheetBefore", ["-wateen.ui.screen", "coachSheet", "-ui.newDesign", "NO"]),
        ("settings", ["-wateen.ui.screen", "settings"]),
        ("ai", ["-wateen.ui.screen", "ai"]),
        ("whoopImport", ["-wateen.ui.screen", "whoopImport"]),
        ("healthImport", ["-wateen.ui.screen", "healthImport"]),
        ("tabs", ["-wateen.ui.screen", "tabs"]),
        ("recovery", ["-wateen.ui.screen", "recovery"]),
        ("recoveryBefore", ["-wateen.ui.screen", "recovery", "-ui.newDesign", "NO"]),
        ("stress", ["-wateen.ui.screen", "stress"]),
        ("stressBefore", ["-wateen.ui.screen", "stress", "-ui.newDesign", "NO"]),
        ("stressInfo", ["-wateen.ui.screen", "stressInfo"]),
        ("stressSettings", ["-wateen.ui.screen", "stressSettings"]),
        ("stressTrends", ["-wateen.ui.screen", "stressTrends"]),
        ("stressTrendsBefore", ["-wateen.ui.screen", "stressTrends", "-ui.newDesign", "NO"]),
        ("intro-sm", ["-wateen.ui.screen", "intro-sm"]),
        ("vitals", ["-wateen.ui.screen", "vitals"]),
        ("vitalsBefore", ["-wateen.ui.screen", "vitals", "-ui.newDesign", "NO"]),
        ("trends", ["-wateen.ui.screen", "trends"]),
        ("trendsBefore", ["-wateen.ui.screen", "trends", "-ui.newDesign", "NO"]),
        ("zones", ["-wateen.ui.screen", "zones"]),
        ("zonesBefore", ["-wateen.ui.screen", "zones", "-ui.newDesign", "NO"]),
        ("strainGuide", ["-wateen.ui.screen", "strainGuide"]),
        ("learn", ["-wateen.ui.screen", "learn"]),
        ("infoSheet", ["-wateen.ui.screen", "infoSheet"]),
        ("coachSheet", ["-wateen.ui.screen", "coachSheet"]),
        ("outlookSheet", ["-wateen.ui.screen", "outlookSheet"]),
        ("coachMarkdown", ["-wateen.ui.screen", "coachMarkdown"]),
        ("sleepPlanner", ["-wateen.ui.screen", "sleepPlanner"]),
        ("breathSession", ["-wateen.ui.screen", "breathSession"]),
        ("breathLive", ["-wateen.ui.screen", "breathLive", "-wateen.ui.breathAt", "3"]),
        ("breathLiveOut", ["-wateen.ui.screen", "breathLive", "-wateen.ui.breathKind", "sigh", "-wateen.ui.breathAt", "6"]),
        ("breathAlert", ["-wateen.ui.screen", "breathLive", "-wateen.ui.breathKind", "energise", "-wateen.ui.breathAt", "20.5"]),
        ("breathHold", ["-wateen.ui.screen", "breathLive", "-wateen.ui.breathKind", "energise", "-wateen.ui.breathAt", "60"]),
        ("breathFinish", ["-wateen.ui.screen", "breathLive", "-wateen.ui.breathAt", "3", "-wateen.ui.breathCard", "1"]),
        ("breathSafety", ["-wateen.ui.screen", "breathSafety"]),
        ("wateenAge", ["-wateen.ui.screen", "wateenAge", "-wateenAge.revealed", "<true/>"]),
        ("sleepSchedule", ["-wateen.ui.screen", "sleepSchedule"]),
        ("streak", ["-wateen.ui.screen", "streak"]),
        ("streakPopup", ["-wateen.ui.screen", "streakPopup"]),
        ("customize", ["-wateen.ui.screen", "customize"]),
        ("article", ["-wateen.ui.screen", "article"]),
        ("intro-sp", ["-wateen.ui.screen", "intro-sp"]),
        ("intro-co", ["-wateen.ui.screen", "intro-co"]),
        ("intro-sv", ["-wateen.ui.screen", "intro-sv"]),
        ("intro-jr", ["-wateen.ui.screen", "intro-jr"]),
        ("intro-cm", ["-wateen.ui.screen", "intro-cm"]),
        ("intro-hc", ["-wateen.ui.screen", "intro-hc"]),
        ("intro-lb", ["-wateen.ui.screen", "intro-lb"]),
        ("intro-nu", ["-wateen.ui.screen", "intro-nu"]),
        ("intro-ra", ["-wateen.ui.screen", "intro-ra"]),
        ("intro-ix", ["-wateen.ui.screen", "intro-ix"]),
        ("intro-td", ["-wateen.ui.screen", "intro-td"]),
        ("intro-rc", ["-wateen.ui.screen", "intro-rc"]),
        ("intro-sl", ["-wateen.ui.screen", "intro-sl"]),
        ("intro-vi", ["-wateen.ui.screen", "intro-vi"]),
        ("intro-tr", ["-wateen.ui.screen", "intro-tr"]),
        ("intro-he", ["-wateen.ui.screen", "intro-he"]),
        ("launch-1", ["-wateen.ui.screen", "launch", "-wateen.ui.at", "0.55"]),
        ("launch-2", ["-wateen.ui.screen", "launch", "-wateen.ui.at", "1.08"]),
        ("launch-3", ["-wateen.ui.screen", "launch", "-wateen.ui.at", "1.5"]),
        ("launch-4", ["-wateen.ui.screen", "launch", "-wateen.ui.at", "3"]),
        ("intro-wa", ["-wateen.ui.screen", "intro-wa"]),
        ("introOrb", ["-wateen.ui.screen", "intro-wa", "-wateen.ui.introPage", "4"]),
        ("introLast", ["-wateen.ui.screen", "intro-wa", "-wateen.ui.introPage", "8"]),
        ("wateenAgeLong", ["-wateen.ui.screen", "wateenAgeLong", "-wateenAge.revealed", "<true/>"]),
        ("introGallery", ["-wateen.ui.screen", "introGallery"]),
        ("wateenAgeReveal", ["-wateen.ui.screen", "wateenAge"]),
        ("ageRevealed", ["-wateen.ui.screen", "ageRevealed"]),
        ("articles", ["-wateen.ui.screen", "articles"]),
        ("bandAlerts", ["-wateen.ui.screen", "bandAlerts"]),
        ("hideMetrics", ["-wateen.ui.screen", "hideMetrics"]),
        ("strength", ["-wateen.ui.screen", "strength", "-intro3.seen.st", "YES"]),
        ("strengthIntro", ["-wateen.ui.screen", "strengthIntro"]),
        ("strainTarget", ["-wateen.ui.screen", "strainTarget"]),
        ("widgets", ["-wateen.ui.screen", "widgets"]),
        ("exercisePicker", ["-wateen.ui.screen", "exercisePicker"]),
        ("strengthSession", ["-wateen.ui.screen", "strengthSession"]),
        ("journal", ["-wateen.ui.screen", "journal"]),
        ("journalStart", ["-wateen.ui.screen", "journalStart"]),
        ("journalMorning", ["-wateen.ui.screen", "journalMorning", "-journal.picked", "YES"]),
        ("sleepPlannerAlarm", ["-wateen.ui.screen", "sleepPlanner", "-alarm.on", "YES", "-alarm.mode", "sleepGoal", "-sleep.goal", "peak"]),
        ("memory", ["-wateen.ui.screen", "memory"]),
        ("chatHistory", ["-wateen.ui.screen", "chatHistory"]),
        ("addActivity", ["-wateen.ui.screen", "addActivity"]),
        ("labResults", ["-wateen.ui.screen", "labResults"]),
        ("labResultsBefore", ["-wateen.ui.screen", "labResults", "-ui.newDesign", "NO"]),
        ("labsSample", ["-wateen.ui.screen", "labsSample"]),
        ("biomarkers", ["-wateen.ui.screen", "biomarkers"]),
        ("biomarkersSample", ["-wateen.ui.screen", "biomarkersSample"]),
        ("biomarkerNew", ["-wateen.ui.screen", "biomarkerNew"]),
        ("healthLong", ["-wateen.ui.screen", "healthLong", "-wateenAge.revealed", "<true/>"]),
        ("healthBefore", ["-wateen.ui.screen", "health", "-wateenAge.revealed", "<true/>", "-ui.newDesign", "NO"]),
        ("hormonalSetup", ["-wateen.ui.screen", "hormonalSetup"]),
        ("activityPicker", ["-wateen.ui.screen", "activityPicker"]),
        ("memorySnapshot", ["-wateen.ui.screen", "memorySnapshot"]),
        ("calibration", ["-wateen.ui.screen", "calibration"]),
        ("calibrationBefore", ["-wateen.ui.screen", "calibration", "-ui.newDesign", "NO"]),
        ("profile", ["-wateen.ui.screen", "profile", "-wateenAge.revealed", "<true/>"]),
        ("levels", ["-wateen.ui.screen", "levels"]),
        ("achievements", ["-wateen.ui.screen", "achievements"]),
        ("achievement", ["-wateen.ui.screen", "achievement"]),
        ("achievementEarned", ["-wateen.ui.screen", "achievementEarned"]),
        ("achievementGallery", ["-wateen.ui.screen", "achievementGallery"]),
        ("achievementUnlocked", ["-wateen.ui.screen", "achievementUnlocked"]),
        ("appSettings", ["-wateen.ui.screen", "appSettings"]),
        ("settingsAccount", ["-wateen.ui.screen", "settingsAccount"]),
        ("settingsPersonalise", ["-wateen.ui.screen", "settingsPersonalise"]),
        ("settingsIntegrations", ["-wateen.ui.screen", "settingsIntegrations"]),
        ("settingsNutrition", ["-wateen.ui.screen", "settingsNutrition"]),
        ("settingsAbout", ["-wateen.ui.screen", "settingsAbout"]),
        ("notificationsPage", ["-wateen.ui.screen", "notificationsPage"]),
        ("settingsLanguage", ["-wateen.ui.screen", "settingsLanguage"]),
        ("settingsRamadan", ["-wateen.ui.screen", "settingsRamadan"]),
        ("settingsBackup", ["-wateen.ui.screen", "settingsBackup"]),
        ("settingsClaude", ["-wateen.ui.screen", "settingsClaude"]),
        ("settingsAppleHealth", ["-wateen.ui.screen", "settingsAppleHealth"]),
        ("sleepGoal", ["-wateen.ui.screen", "sleepGoal"]),
        ("claudeConnector", ["-wateen.ui.screen", "claudeConnector"]),
        ("dataExport", ["-wateen.ui.screen", "dataExport"]),
        ("heartZones", ["-wateen.ui.screen", "heartZones"]),
        ("deviceGuide", ["-wateen.ui.screen", "deviceGuide"]),
        ("privacy", ["-wateen.ui.screen", "privacy"]),
        ("journalSettings", ["-wateen.ui.screen", "journalSettings"]),
        ("hormonal", ["-wateen.ui.screen", "hormonal", "-profile.sex", "woman", "-feature.cycle", "YES", "-cycle.setupDone", "YES"]),
        ("tutorials", ["-wateen.ui.screen", "tutorials"]),
    ]

    /// Screens shot all the way down in dark too (WHOOP is dark; these get side-by-sides).
    static let darkAll: Set<String> = ["calibration", "memory", "health", "profile", "levels", "achievements", "achievement", "achievementEarned", "achievementGallery", "settings", "appSettings", "strength", "strengthSession", "journal", "hideMetrics", "stress", "stressInfo", "stressSettings", "stressTrends", "intro-sm"]

    /// Latin words that may stay in Arabic UI: brands, product names, codes.
    static let allowed: Set<String> = [
        "Whoop", "WHOOP", "HRV", "REM", "Claude", "ChatGPT", "OpenAI", "Gemini",
        "OpenRouter", "Anthropic", "Google", "Apple", "Watch", "API", "CSV", "JSON", "URL", "Bluetooth",
        "iPhone", "iOS", "Siri", "Health", "Files", "Open", "Food", "Facts", "Strap", "Mac", "AI", "GPT", "Opus", "Sonnet",
        "Haiku", "Fable", "Llama", "Mistral", "DeepSeek", "Qwen", "Grok", "SpO", "VO", "max", "mini", "pro",
        "Pro", "Max", "English", "Mini", "Flash", "Lite", "Turbo", "o", "x", "ms",
        "Banister", "TRIMP", "ZIP", "export", "xml", "zip", "r", "sk", "ant", "IPA", "iLoader", "iloader", "health", "Mifflin", "St", "Jeor",
        "sparkle", "waveform",   // bare SF Symbol names VoiceOver reads for unlabeled icons
        "gearshape", "drop",      // icons of system menu items (VoiceOver reads the item title)
        "PDF", "GPS", "RMSSD", "ln", "i", "WATEEN", "Wateen", "csv", "key", "AIza", "Inc",
        "Nes", "Uth", "USB", "C", "https", "openrouter", "Cloudflare", "Worker", "WATEEN_KEY", "KEY", "workers", "dev", "yourname", "backup", "zip", "ai", "api", "v", "claude", "haiku", "opus", "sonnet", "openai", "gpt", "whoop", "com",
        // Names: a brand, a training type, a measure, a study and the people behind formulas.
        "CrossFit", "HIIT", "SDNN", "HUNT", "Harris", "Benedict", "Karvonen", "Keytel",
        // Blood tests keep their short names, and the lab's own words stay as printed.
        "A", "AA", "AG", "ALP", "ALT", "AMH", "AST", "Al", "ApoA", "ApoB", "B", "BUN", "Borg", "CK", "CRP", "D", "DHA", "DHEA", "DHT", "DPA", "EPA", "ESR", "FIB", "FSH", "Ferritin", "GGT", "HDL", "HbA", "IGF", "L", "LA", "LAR", "LDH", "LDL", "LH", "MCH", "MCHC", "MCV", "MMA", "MPV", "Non", "OH", "PSA", "PTH", "RBC", "RDW", "S", "SHBG", "T", "TIBC", "TPO", "TSH", "TgAb", "VLDL", "Vitamin", "WBC", "a", "c", "cholesterol", "dL", "eAG", "eGFR", "hs", "mIU", "mL", "mg", "ng",
    ]

    static let iconNames: Set<String> = ["lungs", "dumbbell", "drop", "target", "waveform", "gearshape", "scalemass",
        "brain", "lightbulb", "sparkle", "sparkles", "figure", "stopwatch", "hourglass", "powersleep", "flame", "bolt", "heart", "exclamationmark", "checkmark", "checklist"]

    /// Text drawn by iOS itself (emoji keyboard, share sheet), not by Wateen.
    static let systemUI = ["فئة ", "مثلًا طبق كبسة", "Search Emoji", "FREQUENTLY USED", "SMILEYS & PEOPLE", "Reminders", "Save to Files", "Save Password", "Securely store your password", "Vertical scroll bar", "Horizontal scroll bar", "App Explanation", "Allow “Wateen”", "Health Access"]

    var outDir: URL {
        let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] ?? NSTemporaryDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("wateen-ui-audit")
    }

    func testEveryScreenIsArabic() throws {
        try? FileManager.default.createDirectory(at: outDir.appendingPathComponent("shots"), withIntermediateDirectories: true)
        var report: [String] = []
        var total = 0
        let variant = ProcessInfo.processInfo.environment["WATEEN_AUDIT_VARIANT"].flatMap { $0.isEmpty ? nil : $0 } ?? "arabic-western"
        let english = variant.hasPrefix("english")
        let arabicDigits = variant.hasSuffix("-arabic")
        let langArgs = english
            ? ["-AppleLanguages", "(en)", "-AppleLocale", "en_SA", "-app.language", "english"]
            : ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA", "-app.language", "arabic"]
        let only = ProcessInfo.processInfo.environment["WATEEN_AUDIT_ONLY"].flatMap { $0.isEmpty ? nil : $0 }.map { Set($0.split(separator: ",").map(String.init)) }

        // Split over several Macs: every n-th screen.
        let env = ProcessInfo.processInfo.environment
        let shards = max(1, Int(env["WATEEN_AUDIT_SHARDS"] ?? "") ?? 1)
        let shard = Int(env["WATEEN_AUDIT_SHARD"] ?? "") ?? 0
        let chosen = Self.screens.filter { only?.contains($0.0) ?? true }.enumerated().filter { $0.offset % shards == shard }.map(\.element)
        XCTAssertFalse(chosen.isEmpty, "No screens to check")
        for (name, args) in chosen {
            for dark in [false, true] {
                let app = XCUIApplication()
                app.launchArguments = langArgs + ["-app.digits", arabicDigits ? "arabic" : "western",
                                       "-onboarding.done", "YES",
                                       "-wateen.ui.demo", "1", "-profile.name", english ? "Sara" : "سارة",
                                       "-ui.appearance", dark ? "dark" : "light"] + args
                app.launch()
                // Wait for demo data (spinner gone), then let animations settle.
                let deadline = Date().addingTimeInterval(40)
                while app.activityIndicators.count > 0 && Date() < deadline { usleep(300_000) }
                sleep(2)

                var labels = Set<String>()
                var lastTree = ""
                for page in 0..<6 {
                    let tree = app.debugDescription
                    if !dark { labels.formUnion(Self.texts(in: tree)) }
                    shot(app, "\(name)-\(dark ? "dark" : "light")-\(page)")
                    if (dark && !Self.darkAll.contains(name)) || tree == lastTree { break }   // dark: first page only, to save CI time
                    lastTree = tree
                    app.swipeUp(velocity: .fast)
                    usleep(600_000)
                    if app.debugDescription == tree { break }
                }
                app.terminate()

                if dark || english { continue }
                let bad = labels.compactMap { l -> String? in
                    let problems = Self.problems(in: l, arabicDigits: arabicDigits)
                    return problems.isEmpty ? nil : "  - «\(l)»  [\(problems.joined(separator: ", "))]"
                }.sorted()
                total += bad.count
                report.append("## \(name) (\(bad.count))")
                report.append(contentsOf: bad)
            }
        }
        let text = "# Audit \(variant): \(total) findings\n\n" + report.joined(separator: "\n") + "\n"
        try? text.write(to: outDir.appendingPathComponent("report.md"), atomically: true, encoding: .utf8)
        let attachment = XCTAttachment(string: text)
        attachment.lifetime = .keepAlways
        add(attachment)
        print(text)
        XCTAssertEqual(total, 0, "English or wrong-form digits left in Arabic UI. See report.md.\n" + text)
    }

    func shot(_ app: XCUIApplication, _ name: String) {
        let data = app.screenshot().pngRepresentation
        try? data.write(to: outDir.appendingPathComponent("shots/\(name).png"))
    }

    /// Labels, values and placeholders from the accessibility tree dump.
    static func texts(in tree: String) -> [String] {
        var out: [String] = []
        for key in ["label", "value", "placeholderValue", "title"] {
            let pattern = key + #": '((?:[^'\\]|\\.)*)'"#
            let regex = try! NSRegularExpression(pattern: pattern)
            let ns = tree as NSString
            for m in regex.matches(in: tree, range: NSRange(location: 0, length: ns.length)) {
                let s = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
                if !s.isEmpty { out.append(s) }
            }
        }
        return out
    }

    static func problems(in text: String, arabicDigits: Bool = false) -> [String] {
        var p: [String] = []
        // SF Symbol names (e.g. "cup.and.saucer.fill") that VoiceOver gets from
        // unlabeled icons, and the system's own scroll-bar label, aren't app text.
        if text.range(of: #"^[a-z0-9]+(\.[a-z0-9]+)+$"#, options: .regularExpression) != nil { return [] }
        if text.hasPrefix("شريط تمرير") { return [] }
        if systemUI.contains(where: { text.hasPrefix($0) }) { return [] }
        // Icon and image names: XCUITest still lists decorative images by name even when
        // they're hidden from VoiceOver, so they aren't text a person sees or hears.
        if text.hasSuffix(".csv") { return [] }   // file names
        // The file Sleep shares, and iOS's name for its icon in the share sheet (exact texts only).
        if text == "document" || text.range(of: #"^Wateen sleep [0-9]{4}-[0-9]{2}-[0-9]{2}\.txt$"#, options: .regularExpression) != nil { return [] }
        // iOS's own Apple Health permission prompt header, and web addresses (the Claude connector's example URL).
        if text.contains("would like to access and update your Health data") { return [] }
        if text.range(of: #"^https?://\S+$"#, options: .regularExpression) != nil { return [] }
        if ["Save", "Not Now", "copy", "More"].contains(text) { return [] }   // iOS password and share sheets
        // iOS keyboard's own first-use tip ("slide to type") and its Continue button.
        if text.hasPrefix("Speed up your typing by sliding") || text == "Continue" { return [] }
        // Rows of iOS's own Apple Health permission sheet (exact titles only).
        if ["Turn On All", "Don’t Allow", "Allow", "Weight", "Height", "Steps", "Water", "Protein", "Caffeine", "Carbohydrates",
            "Total Fat", "Dietary Energy", "Active Energy", "Resting Energy", "Exercise Minutes", "Stand Minutes",
            "Flights Climbed", "Walking + Running Distance", "Flame"].contains(text) { return [] }
        // Names two buttons of WHOOP's own app, which is in English; this exact sentence only.
        if text == "في تطبيق Whoop افتح App settings ثم Data export، وسيرسلون لك الملف بالبريد الإلكتروني." { return [] }
        // A generated key: one long run of letters and digits.
        if text.count >= 30, text.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil { return [] }
        if iconNames.contains(text.lowercased()) || text.hasPrefix("intro-") { return [] }
        // Day cells of iOS's own calendar popup ("الأحد، ١٢ جمادى الآخرة").
        if text.range(of: #"^(الأحد|الاثنين|الثلاثاء|الأربعاء|الخميس|الجمعة|السبت)، [٠-٩]+ "#, options: .regularExpression) != nil { return [] }
        // Swift Charts' own axis descriptions ("من ٠ إلى ١٠") use the system digits.
        if text.hasPrefix("من ⁨") && text.contains("إلى ⁨") && text.count < 60 { return [] }
        // Scientific sources ("Watson NF et al. Sleep, 2015") are cited in their original English.
        if text.range(of: #"\. .*, (19|20)[0-9]{2}$"#, options: .regularExpression) != nil || text.hasSuffix("BMC Women") { return [] }
        if text.range(of: #"\b(19|20)[0-9]{2}\b"#, options: .regularExpression) != nil
            && (text.contains("et al") || text.contains(" & ") || text.contains("white paper")) { return [] }
        if arabicDigits {
            // Western digits left over, ignoring ones inside Latin words
            // (model names like gpt-4o, SpO2, URLs), which aren't numbers.
            let stripped = text.replacingOccurrences(of: #"Whoop [0-9.]+|[A-Za-z][A-Za-z0-9._/:-]*"#, with: "", options: .regularExpression)
            if stripped.unicodeScalars.contains(where: { (48...57).contains($0.value) }) { p.append("Western digits") }
        } else if text.unicodeScalars.contains(where: { (0x0660...0x0669).contains($0.value) || (0x06F0...0x06F9).contains($0.value) }) {
            p.append("Arabic-Indic digits")
        }
        let words = text.split(whereSeparator: { !($0.isASCII && $0.isLetter) }).map(String.init)
        let english = words.filter { !allowed.contains($0) }
        if !english.isEmpty { p.append("Latin: " + english.joined(separator: " ")) }
        return p
    }
}
