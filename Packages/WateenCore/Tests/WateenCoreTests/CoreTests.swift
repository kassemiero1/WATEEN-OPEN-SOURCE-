import XCTest
@testable import WateenCore

final class SunTimesTests: XCTestCase {
    private func hm(_ date: Date?, _ tz: String) -> String {
        guard let date else { return "nil" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: tz)
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    private func assertClose(_ date: Date?, _ expected: String, _ tz: String, tolerance: Int = 2,
                             file: StaticString = #filePath, line: UInt = #line) {
        let got = hm(date, tz)
        let toMin: (String) -> Int = { s in
            let p = s.split(separator: ":").compactMap { Int($0) }
            return p.count == 2 ? p[0] * 60 + p[1] : -9999
        }
        XCTAssertLessThanOrEqual(abs(toMin(got) - toMin(expected)), tolerance,
                                 "got \(got), expected \(expected)", file: file, line: line)
    }

    /// NOAA solar calculator: London, 21 June 2024, sunrise 04:43, sunset 21:21 BST.
    func testLondonSolstice() {
        let s = SunTimes(coordinates: .init(latitude: 51.5072, longitude: -0.1276),
                         date: DateComponents(year: 2024, month: 6, day: 21))
        assertClose(s.sunrise, "04:43", "Europe/London")
        assertClose(s.sunset, "21:21", "Europe/London")
        assertClose(s.solarNoon, "13:02", "Europe/London")
    }

    /// Raleigh NC, 12 July 2015: sunrise 06:08, sunset 20:32 EDT.
    func testRaleighSummer() {
        let s = SunTimes(coordinates: .init(latitude: 35.7750, longitude: -78.6336),
                         date: DateComponents(year: 2015, month: 7, day: 12))
        assertClose(s.sunrise, "06:08", "America/New_York")
        assertClose(s.sunset, "20:32", "America/New_York")
    }

    func testOrderingAndProgress() {
        let s = SunTimes(coordinates: .init(latitude: 24.7136, longitude: 46.6753),
                         date: DateComponents(year: 2026, month: 11, day: 27))
        let times = [s.firstLight, s.sunrise, s.morningGoldenHourEnd, s.solarNoon,
                     s.eveningGoldenHourStart, s.sunset, s.lastLight].compactMap { $0 }
        XCTAssertEqual(times.count, 7)
        XCTAssertEqual(times, times.sorted())
        XCTAssertEqual(s.dayProgress(at: s.sunrise!)!, 0, accuracy: 0.001)
        XCTAssertEqual(s.dayProgress(at: s.sunset!)!, 1, accuracy: 0.001)
    }

    /// Above the Arctic Circle in December the sun never rises.
    func testPolarNightHasNoSunrise() {
        let s = SunTimes(coordinates: .init(latitude: 78.22, longitude: 15.65),
                         date: DateComponents(year: 2026, month: 12, day: 21))
        XCTAssertNil(s.sunrise)
        XCTAssertNil(s.sunset)
    }
}

final class HijriTests: XCTestCase {
    func testKnownDate() {
        // 1 Ramadan 1447 in Umm al-Qura is 18 February 2026.
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let noon = cal.date(from: DateComponents(year: 2026, month: 2, day: 18, hour: 12))!
        let h = HijriDate(noon, timeZone: cal.timeZone)
        XCTAssertEqual(h.month, 9)
        XCTAssertEqual(h.year, 1447)
        XCTAssertEqual(h.day, 1)
        XCTAssertTrue(h.isRamadan)
        XCTAssertEqual(h.englishMonth, "Ramadan")
    }

    func testRollsOverAtSunset() {
        let now = Date()
        let before = HijriDate(now, sunset: now.addingTimeInterval(60))
        let after = HijriDate(now, sunset: now.addingTimeInterval(-60))
        XCTAssertFalse(before.isEvening)
        XCTAssertTrue(after.isEvening)
        XCTAssertNotEqual(before, after)
    }
}

final class IntakeTests: XCTestCase {
    func testCaffeineCountsInFullThenHalves() {
        let model = CaffeineModel(halfLifeHours: 5)
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        let doses = [CaffeineDose(milligrams: 100, time: t0)]
        XCTAssertEqual(model.amount(at: t0, doses: doses), 100, accuracy: 0.01)
        XCTAssertEqual(model.amount(at: t0.addingTimeInterval(-60), doses: doses), 0)
        XCTAssertEqual(model.amount(at: t0.addingTimeInterval(5 * 3600), doses: doses), 50, accuracy: 0.01)
        let at6h = model.amount(at: t0.addingTimeInterval(6 * 3600), doses: doses)
        let at11h = model.amount(at: t0.addingTimeInterval(11 * 3600), doses: doses)
        XCTAssertEqual(at11h / at6h, 0.5, accuracy: 0.01)
        let below = model.timeBelow(50, after: t0, doses: doses)!
        XCTAssertEqual(below.timeIntervalSince(t0) / 3600, 5, accuracy: 0.01)
        XCTAssertEqual(model.timeBelow(50, after: t0, doses: []), t0)
    }

    func testEveningCoffeesShowWhatYouDrank() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let at = { (h: Int, m: Int) in cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: h, minute: m))! }
        let doses = [0, 5, 10, 15].map { CaffeineDose(milligrams: 95, time: at(21, $0)) }
        let model = CaffeineModel(halfLifeHours: 5)
        let now = at(21, 22)
        let level = model.amount(at: now, doses: doses)
        XCTAssertGreaterThan(level, 360)   // not 19
        XCTAssertLessThan(level, 380)
        // A drink logged for later doesn't count yet.
        XCTAssertEqual(model.amount(at: now, doses: doses + [CaffeineDose(milligrams: 200, time: at(23, 0))]), level, accuracy: 0.001)
        // log2(~370/50) ≈ 2.9 half-lives ≈ 14.4 h: sleep-safe around 11:50 tomorrow.
        let clear = model.timeBelow(50, after: now, doses: doses)!
        let c = cal.dateComponents([.day, .hour], from: clear)
        XCTAssertEqual(c.day, 29)
        XCTAssertEqual(c.hour, 11)
        XCTAssertLessThan(model.amount(at: clear, doses: doses), 50)
        XCTAssertGreaterThan(model.amount(at: clear.addingTimeInterval(-120), doses: doses), 50)
    }

    func testLookbackCoversLongHalfLives() {
        XCTAssertEqual(CaffeineModel(halfLifeHours: 5).lookback, 36 * 3600)
        let slow = CaffeineModel(halfLifeHours: 8)
        XCTAssertEqual(slow.lookback, 56 * 3600)
        // 400 mg is under 1% left by the end of the window.
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertLessThan(slow.amount(at: t0.addingTimeInterval(slow.lookback), doses: [CaffeineDose(milligrams: 400, time: t0)]), 4)
    }

    func testQuickDosesReadInFull() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let at = { (h: Int, m: Int) in cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: h, minute: m))! }
        let doses = [(100.0, 20), (100, 20), (50, 20), (90, 21), (90, 21)].map { CaffeineDose(milligrams: $0.0, time: at(21, $0.1)) }
        let level = CaffeineModel(halfLifeHours: 5).amount(at: at(21, 24), doses: doses)
        XCTAssertEqual(level, 430, accuracy: 5)
    }

    func testWaterTotalsAndFormat() {
        let cal = Calendar(identifier: .gregorian)
        let today = cal.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 15))!
        let entries = [
            WaterEntry(milliliters: 500, time: today),
            WaterEntry(milliliters: 250, time: today.addingTimeInterval(-3600)),
            WaterEntry(milliliters: 750, time: today.addingTimeInterval(-86_400)),
        ]
        let totals = Hydration.dailyTotals(entries, endingOn: today, days: 7, calendar: cal)
        XCTAssertEqual(totals.count, 7)
        XCTAssertEqual(totals.last?.milliliters, 750)
        XCTAssertEqual(totals[5].milliliters, 750)
        XCTAssertEqual(Hydration.format(1250), "1.25 L")
        XCTAssertEqual(Hydration.format(2000), "2 L")
        XCTAssertEqual(Hydration.format(600), "600 ml")
    }
}

final class BandCommandTests: XCTestCase {
    /// The fixed CLIENT_HELLO used by NOOP / whoop-rs / OpenStrap.
    func testFramingMatchesClientHello() {
        let f = WhoopFrame.command(145, sequence: 1, body: [1])
        XCTAssertEqual(f, [0xAA, 0x01, 0x08, 0x00, 0x00, 0x01, 0xE6, 0x71, 0x23, 0x01, 0x91, 0x01, 0x36, 0x3E, 0x5C, 0x8D])
    }

    /// NOOP's observed single-notification haptic body.
    func testNotificationHapticBody() {
        XCTAssertTrue(BandAlarmRecord(fireAt: .now, pattern: .max, duration: 120).isValid)
        XCTAssertEqual(BandCommand.runHaptics(.notification).body,
                       [0x01, 0x2F, 0x98, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    }

    func testAlarmRecordLayout() {
        let a = BandAlarmRecord(id: 2, fireAt: Date(timeIntervalSince1970: 0x6750_1234), pattern: .strong, duration: 60)
        let b = BandCommand.setAlarm(a).body
        XCTAssertEqual(b.count, 21)
        XCTAssertEqual(Array(b[0...5]), [4, 2, 0x34, 0x12, 0x50, 0x67])
        XCTAssertEqual(Array(b[8...9]), [47, 152])
        XCTAssertEqual(Array(b[18...20]), [7, 60, 0])
        XCTAssertTrue(a.isValid)
        XCTAssertFalse(BandAlarmRecord(id: 1, fireAt: .now, pattern: .strong, duration: 10).isValid)
        XCTAssertEqual(BandCommand.setAlarm(a).frame(sequence: 3).count, 36)
    }

    func testNextOccurrence() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 22))!
        let once = WakeAlarm(hour: 6, minute: 30).nextOccurrence(after: now, calendar: cal)!
        XCTAssertEqual(cal.dateComponents([.day, .hour, .minute], from: once), DateComponents(day: 28, hour: 6, minute: 30))
        let sun = WakeAlarm(hour: 6, minute: 30, weekdays: [1]).nextOccurrence(after: now, calendar: cal)!
        XCTAssertEqual(cal.component(.day, from: sun), 29)
    }
}

final class NutritionTests: XCTestCase {
    /// Mifflin-St Jeor: man, 30, 180 cm, 80 kg -> BMR 1780; moderate x1.55 = 2759.
    func testEnergyTarget() {
        let t = EnergyTarget(sex: .male, age: 30, heightCm: 180, weightKg: 80, activity: .moderate, goal: .maintain)
        XCTAssertEqual(t.restingKcal, 1780, accuracy: 0.1)
        XCTAssertEqual(t.kcal, 2760)
        XCTAssertEqual(t.proteinG, 128)
        XCTAssertEqual(t.proteinG * 4 + t.carbsG * 4 + t.fatG * 9, t.kcal, accuracy: 10)
        let w = EnergyTarget(sex: .female, age: 30, heightCm: 165, weightKg: 60, activity: .sedentary, goal: .lose)
        XCTAssertEqual(w.restingKcal, 1320.25, accuracy: 0.1)
        XCTAssertEqual(w.kcal, 1270)
    }

    /// Same man: cut 2210 kcal with 176 g protein, gain muscle 2980, bulk 3170.
    func testTrainingGoals() {
        func t(_ g: WeightGoal) -> EnergyTarget {
            EnergyTarget(sex: .male, age: 30, heightCm: 180, weightKg: 80, activity: .moderate, goal: g)
        }
        XCTAssertEqual(t(.cut).kcal, 2210)
        XCTAssertEqual(t(.cut).proteinG, 176)
        XCTAssertEqual(t(.muscle).kcal, 2980)
        XCTAssertEqual(t(.gain).kcal, 3170)
        XCTAssertEqual(WeightGoal(rawValue: "gain"), .gain)   // saved "Gain" carries over as Bulk
    }

    func testFoodLibrary() {
        let all = FoodLibrary.all
        XCTAssertGreaterThan(all.count, 350)                      // every table row parsed
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)      // no duplicate name + serving
        XCTAssertTrue(all.allSatisfy { $0.arabicName != nil && $0.arabicServing != nil && $0.category != nil })
        XCTAssertTrue(all.allSatisfy { $0.kcal >= 0 && $0.protein >= 0 && $0.carbs >= 0 && $0.fat >= 0 })
        // Energy roughly matches the macros (4/4/9), so no typo'd row slips in.
        for f in all where f.kcal >= 60 {   // fibre-rich veg run high by 4/4/9
            let est = f.protein * 4 + f.carbs * 4 + f.fat * 9
            XCTAssertEqual(est / f.kcal, 1, accuracy: 0.3, "\(f.name) \(f.serving)")
        }
        XCTAssertEqual(all.first { $0.name == "Red Bull" }?.caffeine, 80)
        XCTAssertNil(all.first { $0.name == "Apple" }?.caffeine)
        XCTAssertEqual(FoodLibrary.search("بيض").first?.arabicName?.hasPrefix("بيض"), true)
        XCTAssertFalse(FoodLibrary.search("pizza").isEmpty)
    }

    func testArabicSearch() {
        let kabsa = FoodLibrary.all.first { $0.name == "Chicken kabsa" }!
        XCTAssertTrue(kabsa.matches("كبسة"))
        XCTAssertTrue(kabsa.matches("كبسه"))   // ta marbuta typed as ha
        XCTAssertTrue(kabsa.matches("KABSA"))
        XCTAssertTrue(FoodLibrary.all.first { $0.name == "Lamb mandi" }!.matches("مندي"))
        XCTAssertFalse(kabsa.matches("shawarma"))
    }

    func testOpenFoodFactsParse() {
        let json = """
        {"status":1,"product":{"product_name":"Fresh Milk","product_name_ar":"حليب طازج","brands":"Almarai, Al Marai",
         "serving_size":"200 ml","serving_quantity":200,
         "nutriments":{"energy-kcal_100g":62,"energy-kcal_serving":124,"proteins_serving":6.4,"carbohydrates_serving":9.6,"fat_serving":6.0}}}
        """
        let item = OpenFoodFacts.parse(Data(json.utf8), barcode: "6281007000000")!
        XCTAssertEqual(item.kcal, 124)
        XCTAssertEqual(item.arabicName, "حليب طازج")
        XCTAssertEqual(item.brand, "Almarai")
        XCTAssertEqual(item.serving, "200 ml")
        XCTAssertNil(OpenFoodFacts.parse(Data(#"{"status":0}"#.utf8), barcode: "1"))
        XCTAssertNil(OpenFoodFacts.productURL(barcode: "12"))
    }
}

final class CycleRamadanTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Riyadh")!; return c
    }()
    private func d(_ m: Int, _ day: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: h, minute: min))!
    }

    func testCycle() {
        let model = CycleModel(periodStarts: [d(9, 1), d(9, 29), d(10, 27)], calendar: cal)
        XCTAssertEqual(model.averageLength, 28)
        XCTAssertEqual(model.day(on: d(10, 27)), 1)
        XCTAssertEqual(model.phase(on: d(10, 28)), .menstrual)
        XCTAssertEqual(model.phase(on: d(11, 9)), .ovulation)   // day 14
        XCTAssertEqual(model.phase(on: d(11, 15)), .luteal)
        XCTAssertEqual(cal.component(.day, from: model.nextPeriod(after: d(11, 15))!), 24)
        XCTAssertNil(CycleModel(periodStarts: [], calendar: cal).day(on: d(11, 1)))
        // One logged period: the typical length from setup stands in for the average.
        XCTAssertEqual(CycleModel(periodStarts: [d(10, 27)], typicalLength: 32, calendar: cal).averageLength, 32)
        XCTAssertEqual(CycleModel(periodStarts: [d(10, 27)], typicalLength: 60, calendar: cal).averageLength, 45)
        // Two or more logged periods win over it.
        XCTAssertEqual(CycleModel(periodStarts: [d(9, 1), d(9, 29), d(10, 27)], typicalLength: 32, calendar: cal).averageLength, 28)
    }

    func testFastingDay() {
        let suhoor = 4 * 60 + 50, iftar = 17 * 60 + 40
        let midday = FastingDay(now: d(2, 20, 12), suhoorEndMinutes: suhoor, iftarMinutes: iftar, calendar: cal)
        XCTAssertEqual(midday.state, .fasting)
        XCTAssertEqual(midday.nextChange, d(2, 20, 17, 40))
        let expected: Double = 430.0 / 770.0
        XCTAssertEqual(midday.progress ?? -1, expected, accuracy: 0.001)
        let night = FastingDay(now: d(2, 20, 21), suhoorEndMinutes: suhoor, iftarMinutes: iftar, calendar: cal)
        XCTAssertEqual(night.state, .eating)
        XCTAssertEqual(night.nextChange, d(2, 21, 4, 50))
        let early = FastingDay(now: d(2, 20, 3), suhoorEndMinutes: suhoor, iftarMinutes: iftar, calendar: cal)
        XCTAssertEqual(early.nextChange, d(2, 20, 4, 50))
    }
}

final class AITests: XCTestCase {
    func testAnthropicRequestAndParse() throws {
        let c = AIClient(config: AIConfig(provider: .anthropic, apiKey: "k", model: "claude-opus-5-5"))
        let r = try c.makeRequest(system: "s", messages: [AIMessage(role: .user, text: "hi")], maxTokens: 100)
        XCTAssertEqual(r.value(forHTTPHeaderField: "x-api-key"), "k")
        XCTAssertEqual(r.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        let body = try JSONSerialization.jsonObject(with: r.httpBody!) as! [String: Any]
        XCTAssertEqual(body["model"] as? String, "claude-opus-5-5")
        XCTAssertNil(body["temperature"])
        let reply = #"{"content":[{"type":"thinking","thinking":""},{"type":"text","text":"Hello"}],"stop_reason":"end_turn"}"#
        XCTAssertEqual(try AIClient.parseReply(provider: .anthropic, data: Data(reply.utf8)), "Hello")
        XCTAssertThrowsError(try AIClient.parseReply(provider: .anthropic, data: Data(#"{"content":[],"stop_reason":"refusal"}"#.utf8)))
    }

    func testOpenAIAndGeminiParse() throws {
        let o = #"{"choices":[{"message":{"role":"assistant","content":"Hi"}}]}"#
        XCTAssertEqual(try AIClient.parseReply(provider: .openAI, data: Data(o.utf8)), "Hi")
        let g = #"{"candidates":[{"content":{"parts":[{"text":"Hey"}]}}]}"#
        XCTAssertEqual(try AIClient.parseReply(provider: .gemini, data: Data(g.utf8)), "Hey")
        let compat = AIClient(config: AIConfig(provider: .compatible, apiKey: "k", model: "m", baseURL: "https://openrouter.ai/api/v1/"))
        XCTAssertEqual(try compat.makeRequest(system: "", messages: [], maxTokens: 1).url?.absoluteString,
                       "https://openrouter.ai/api/v1/chat/completions")
    }

    func testRanOutOfRoom() {
        let cut = #"{"content":[{"type":"thinking","thinking":""}],"stop_reason":"max_tokens"}"#
        XCTAssertThrowsError(try AIClient.parseReply(provider: .anthropic, data: Data(cut.utf8))) {
            XCTAssertEqual($0 as? AIError, .ranOutOfRoom)
        }
        let o = #"{"choices":[{"message":{"content":""},"finish_reason":"length"}]}"#
        XCTAssertThrowsError(try AIClient.parseReply(provider: .openAI, data: Data(o.utf8))) {
            XCTAssertEqual($0 as? AIError, .ranOutOfRoom)
        }
    }

    func testStreamParsing() throws {
        var a = AIStreamParser(provider: .anthropic)
        let lines = [
            "event: message_start", #"data: {"type":"message_start","message":{}}"#,
            #"data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}"#,
            #"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":""}}"#,
            #"data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Steady "}}"#,
            #"data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"start"}}"#,
            #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#,
        ]
        var pieces: [String] = []
        for l in lines { if let p = try a.feed(l), !p.isEmpty { pieces.append(p) } }
        XCTAssertEqual(pieces, ["Steady ", "start"])
        XCTAssertEqual(a.text, "Steady start")
        XCTAssertNoThrow(try a.finish())

        var cut = AIStreamParser(provider: .anthropic)
        _ = try cut.feed(#"data: {"type":"message_delta","delta":{"stop_reason":"max_tokens"}}"#)
        XCTAssertThrowsError(try cut.finish()) { XCTAssertEqual($0 as? AIError, .ranOutOfRoom) }

        var o = AIStreamParser(provider: .openAI)
        _ = try o.feed(#"data: {"choices":[{"delta":{"content":"Hi"}}]}"#)
        _ = try o.feed("data: [DONE]")
        XCTAssertEqual(o.text, "Hi")

        var g = AIStreamParser(provider: .gemini)
        _ = try g.feed(#"data: {"candidates":[{"content":{"parts":[{"text":"plan","thought":true},{"text":"Hey"}]}}]}"#)
        XCTAssertEqual(g.text, "Hey")

        let s = try AIClient(config: AIConfig(provider: .anthropic, apiKey: "k", model: "m"))
            .makeRequest(system: "", messages: [], maxTokens: 1, stream: true)
        XCTAssertEqual((try JSONSerialization.jsonObject(with: s.httpBody!) as! [String: Any])["stream"] as? Bool, true)
        let gs = try AIClient(config: AIConfig(provider: .gemini, apiKey: "k", model: "gemini-2.5-pro"))
            .makeRequest(system: "", messages: [], maxTokens: 1, stream: true)
        XCTAssertTrue(gs.url!.absoluteString.hasSuffix(":streamGenerateContent?alt=sse"))
    }

    func testMealEstimateParse() {
        let e = MealEstimate.parse("Sure! {\"name\":\"Chicken kabsa\",\"kcal\":650.4,\"protein\":38,\"carbs\":\"80 g\",\"fat\":19,\"note\":\"One plate\"}")!
        XCTAssertEqual(e.kcal, 650)
        XCTAssertEqual(e.carbs, 80)
        XCTAssertNil(MealEstimate.parse("no json"))
    }
}

final class SleepPlanTests: XCTestCase {
    func testPlan() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 12))!
        let model = CaffeineModel(halfLifeHours: 5)
        let plan = SleepPlan(now: now, wakeMinutes: 7 * 60, needHours: 8, caffeine: model, doses: [], threshold: 50, calendar: cal)
        XCTAssertEqual(cal.dateComponents([.day, .hour, .minute], from: plan.bedtime), DateComponents(day: 27, hour: 22, minute: 45))
        XCTAssertEqual(cal.dateComponents([.hour, .minute], from: plan.windDown), DateComponents(hour: 22, minute: 15))
        XCTAssertEqual(plan.caffeineAtBedtime, 0, accuracy: 0.01)
        // 95 mg needs about one half-life (5 h) to reach ~50 mg: cut-off near 17:30-18:00.
        let cut = plan.coffeeCutoff!
        let hours = plan.bedtime.timeIntervalSince(cut) / 3600
        XCTAssertGreaterThan(hours, 4.5)
        XCTAssertLessThan(hours, 5.5)
        // Lots of caffeine already: no more coffee today.
        let heavy = SleepPlan(now: now, wakeMinutes: 7 * 60, needHours: 8, caffeine: model,
                              doses: [CaffeineDose(milligrams: 400, time: now)], threshold: 50, calendar: cal)
        XCTAssertNil(heavy.coffeeCutoff)
        // At 02:00 the wake time is this morning.
        let late = cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 2))!
        let p2 = SleepPlan(now: late, wakeMinutes: 7 * 60, needHours: 8, caffeine: model, doses: [], threshold: 50, calendar: cal)
        XCTAssertEqual(cal.component(.day, from: p2.wake), 28)
    }
}

final class EnergyBurnTests: XCTestCase {
    private func epochs(_ bpm: Double, from: TimeInterval, count: Int, steps: Int = 0, movement: Double? = nil) -> [Epoch] {
        (0..<count).map { Epoch(start: Date(timeIntervalSince1970: from + Double($0) * 30), bpm: bpm, rr: [],
                                movement: movement, steps: steps, skinTemp: nil, motion: nil) }
    }

    /// Man, 30, 180 cm, 80 kg: 1865 kcal a day at rest. Resting 60, max 187.
    /// VO₂max norm 41.6 -> 15.24 kcal/min at most. 30 min at 150 bpm is 70.9 % of reserve,
    /// 1.72 x 0.709^2.5 of that: about 332 active kcal. 70 bpm is under 30 %: none.
    func testReserveModelAndResting() {
        let b = EnergyBurn(epochs: epochs(150, from: 0, count: 60) + epochs(70, from: 3600, count: 60), elapsed: 43200,
                           restingHR: 60, age: 30, female: false, weightKg: 80, heightCm: 180)
        XCTAssertEqual(b.activeKcal, 332, accuracy: 2)
        XCTAssertEqual(b.restingKcal, 932)
        // A day can run past 24 hours: resting calories go on.
        XCTAssertEqual(EnergyBurn(epochs: [], elapsed: 27 * 3600, restingHR: 60, age: 30, female: false, weightKg: 80, heightCm: 180).restingKcal, 2098)
        XCTAssertEqual(b.totalKcal, b.activeKcal + b.restingKcal)
    }

    /// Light effort counts little: nothing under 30 % of reserve, never more than all of it.
    func testLightEffortFades() {
        XCTAssertEqual(BurnModel.effort(0.3), 0)
        XCTAssertEqual(BurnModel.effort(0.35), 0.0623, accuracy: 0.001)
        XCTAssertEqual(BurnModel.effort(0.5), 0.3041, accuracy: 0.001)
        XCTAssertEqual(BurnModel.effort(0.9), 1)
    }

    /// One reading spike between calm epochs isn't counted (median of neighbours).
    func testSpikeIgnored() {
        var e = epochs(70, from: 0, count: 10)
        e[5].bpm = 170
        let b = EnergyBurn(epochs: e, elapsed: 300, restingHR: 60, age: 30, female: false, weightKg: 80, heightCm: 180)
        XCTAssertEqual(b.activeKcal, 0)
    }

    /// With three made-up workouts of 300 kcal, where the model says about 325 (averageGap included),
    /// the model scales toward it.
    func testCalibratesToImportedWhoopWorkouts() {
        let base = BurnModel(restingHR: 55, maxHR: nil, age: 25, female: false, weightKg: 75, heightCm: 180)
        XCTAssertEqual(base.kcal(avgHR: 140, minutes: 30), 276, accuracy: 1)
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        let whoop = (0..<3).map { i in
            WhoopWorkout(start: t.addingTimeInterval(Double(i) * 86400), end: nil, name: "Activity", strain: 8, kcal: 300,
                         avgHR: 140, maxHR: 165, durationMin: 30, zoneMinutes: nil)
        }
        let fitted = base.calibrated(to: whoop)
        XCTAssertEqual(fitted.kcal(avgHR: 140, minutes: 30), 256, accuracy: 1)
        XCTAssertEqual(fitted.scale, 0.919, accuracy: 0.002)
        // Fewer than three workouts: unchanged.
        XCTAssertEqual(base.calibrated(to: Array(whoop.prefix(2))), base)
    }
}

final class StepCountTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    /// The counter moves every 4 s by 8 (2 steps a second): all of them count.
    func testJumpsEveryFewSecondsAllCount() {
        let recs = (0..<120).map { BandRecord(time: t0.addingTimeInterval(Double($0)), bpm: 90, rr: [], steps: 1000 + ($0 / 4) * 8) }
        let total = Epoch.build(from: recs).reduce(0) { $0 + $1.steps }
        XCTAssertEqual(total, 29 * 8)
    }

    /// A glitch that jumps thousands in a second is held to 4 steps a second.
    func testGlitchIsCapped() {
        let recs = [BandRecord(time: t0, bpm: 90, rr: [], steps: 100),
                    BandRecord(time: t0.addingTimeInterval(1), bpm: 90, rr: [], steps: 9_000)]
        XCTAssertEqual(Epoch.build(from: recs).reduce(0) { $0 + $1.steps }, 4)
    }

    /// The u16 counter wraps past 65,535, and a restarted band counts from zero.
    func testWrapAndRestart() {
        let recs = [BandRecord(time: t0, bpm: 90, rr: [], steps: 65_530),
                    BandRecord(time: t0.addingTimeInterval(4), bpm: 90, rr: [], steps: 4),
                    BandRecord(time: t0.addingTimeInterval(8), bpm: 90, rr: [], steps: 12),
                    BandRecord(time: t0.addingTimeInterval(12), bpm: 90, rr: [], steps: 3)]
        XCTAssertEqual(Epoch.build(from: recs).reduce(0) { $0 + $1.steps }, 10 + 8 + 3)
    }
}

final class HeartZonesTests: XCTestCase {
    /// Rest 57, max 187 (reserve 130): Whoop's zones (40, 60, 70, 80, 90 % of
    /// reserve) start at 109, 135, 148, 161, 174.
    func testKarvonen() {
        let z = HeartZones(restingHR: 57, maxHR: 187)
        XCTAssertEqual(z.lowerBounds, [109, 135, 148, 161, 174])
        XCTAssertEqual(z.upperBounds, [134, 147, 160, 173, 187])
        XCTAssertNil(z.zone(for: 105))
        XCTAssertEqual(z.zone(for: 110), 0)
        XCTAssertEqual(z.zone(for: 150), 2)
        XCTAssertEqual(z.zone(for: 200), 4)
        XCTAssertFalse(z.manual)
    }

    func testManualAndMaxChoice() {
        let m = HeartZones(restingHR: 57, maxHR: 187, manualLowerBounds: [109, 136, 149, 162, 175])
        XCTAssertTrue(m.manual)
        XCTAssertEqual(m.zone(for: 120), 0)
        // Bounds out of order fall back to Karvonen.
        XCTAssertFalse(HeartZones(restingHR: 57, maxHR: 187, manualLowerBounds: [140, 130, 149, 162, 175]).manual)
        XCTAssertEqual(HeartZones.maxHR(age: 30, userSet: 195, highestSeen: 201), 195)
        XCTAssertEqual(HeartZones.maxHR(age: 30, userSet: nil, highestSeen: 192), 192)
        XCTAssertEqual(HeartZones.maxHR(age: 30, userSet: nil, highestSeen: 150), 187)
    }
}

final class RecoveryDriverTests: XCTestCase {
    func testDriversAddUp() throws {
        let start = Date(timeIntervalSince1970: 0)
        func night(_ i: Int, rmssd: Double, rhr: Double, hours: Double) -> SleepNight {
            let bed = start.addingTimeInterval(Double(i) * 86400)
            return SleepNight(inBed: bed, outOfBed: bed.addingTimeInterval(hours * 3600 + 600), stages: [],
                              asleepMinutes: hours * 60, efficiency: 0.9, latencyMinutes: 10, wakeups: 1,
                              minutes: [:], rmssd: rmssd, restingHR: rhr, skinTemp: nil)
        }
        let history = [night(0, rmssd: 50, rhr: 55, hours: 8), night(1, rmssd: 60, rhr: 53, hours: 7.5),
                       night(2, rmssd: 55, rhr: 54, hours: 8), night(3, rmssd: 45, rhr: 56, hours: 7)]
        let r = try XCTUnwrap(RecoveryScore(night: night(4, rmssd: 40, rhr: 58, hours: 6), baseline: Baseline(history: history), sleepNeedHours: 8))
        let sum = r.drivers.map(\.points).reduce(0, +) + (r.breathingPoints ?? 0)
        XCTAssertEqual(RecoveryScore.curve(0) + sum, Double(r.ownScore), accuracy: 0.6)
        XCTAssertLessThan(r.drivers.first { $0.kind == .hrv }!.points, 0)
        XCTAssertTrue(r.isOwnMethod)
        XCTAssertFalse(r.overriding(score: r.score + 10).isOwnMethod)
    }
}

final class SleepScoreTests: XCTestCase {
    func testScoreParts() throws {
        let cal = Calendar.current
        func night(_ day: Int, bedHour: Int, hours: Double, eff: Double = 0.9) -> SleepNight {
            let bed = cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: bedHour))!
            return SleepNight(inBed: bed, outOfBed: bed.addingTimeInterval(hours / eff * 3600), stages: [],
                              asleepMinutes: hours * 60, efficiency: eff, latencyMinutes: 0, wakeups: 0,
                              minutes: [:], rmssd: nil, restingHR: nil, skinTemp: nil)
        }
        let prev = [night(1, bedHour: 23, hours: 8), night(2, bedHour: 23, hours: 8)]
        let same = SleepScore(night: night(3, bedHour: 23, hours: 8), previous: prev, needHours: 8)
        XCTAssertEqual(same.hours, 100, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(same.regularity), 100, accuracy: 0.1)
        // The S-curve: a full night at perfectly regular times, 90 % efficient,
        // reads 89;
        XCTAssertEqual(same.score, 89)
        let late = SleepScore(night: night(4, bedHour: 1, hours: 4.5), previous: prev, needHours: 8)
        XCTAssertLessThan(try XCTUnwrap(late.score), try XCTUnwrap(same.score))
        XCTAssertEqual(late.band, .low)
        XCTAssertNil(SleepScore(night: night(3, bedHour: 23, hours: 8), previous: [], needHours: 8).regularity)
        // Whoop's rule: 9/14 of last night's shortfall against last night's full
        // need (SleepDebt.carried). 6 h on an 8 h need leaves 1:17 of debt, so the next
        // need is 9:17; 7 h against it is 2:17 short -> 1:28.
        XCTAssertEqual(SleepDebt.hours(nights: [night(1, bedHour: 23, hours: 6), night(2, bedHour: 23, hours: 7)], needHours: 8), 1.469, accuracy: 0.001)
        // With the day's strain known (13.3 -> about 26 min more need).
        let strained = SleepDebt.hours(nights: [night(1, bedHour: 23, hours: 6), night(2, bedHour: 23, hours: 7)], needHours: 8,
                                       strainOfDay: { _ in 13.3 })
        // Night 1: need 8:27, 2:27 short -> 1:34 debt. Night 2: need 10:01, 3:01 short -> 1:56.
        XCTAssertEqual(strained * 60, 116.4, accuracy: 0.5)
        // Under 57 % of the need slept: half of the shortfall. Never over WHOOP's 2:07.
        XCTAssertEqual(SleepDebt.carried(need: 8, slept: 4.5), 1.75, accuracy: 1e-9)
        XCTAssertEqual(SleepDebt.carried(need: 10, slept: 2), 127.0 / 60, accuracy: 1e-9)
        XCTAssertEqual(SleepDebt.carried(need: 8, slept: 9), 0)
        // A nap between the nights comes off that night's need:
        // night 2's need is 9:17 - 1:30 nap = 7:47, 0:47 short -> 0:30.
        let n1 = night(1, bedHour: 23, hours: 6), n2 = night(2, bedHour: 23, hours: 7)
        let between = Nap(start: n1.outOfBed.addingTimeInterval(4 * 3600), end: n1.outOfBed.addingTimeInterval(5.5 * 3600))
        XCTAssertEqual(SleepDebt.hours(nights: [n1, n2], needHours: 8, naps: [between]) * 60, 30.3, accuracy: 0.2)
        // WHOOP takes off a nap's minutes asleep: 60 of these 90.
        let light = Nap(start: between.start, end: between.end, asleep: 60)
        XCTAssertEqual(light.minutes, 90)
        XCTAssertEqual(SleepDebt.hours(nights: [n1, n2], needHours: 8, naps: [light]) * 60, 49.6, accuracy: 0.2)
        // A 3 h nap comes off in full: a 6:17 need, nothing short.
        let long = Nap(start: n1.outOfBed.addingTimeInterval(3 * 3600), end: n1.outOfBed.addingTimeInterval(6 * 3600))
        XCTAssertEqual(SleepDebt.hours(nights: [n1, n2], needHours: 8, naps: [long]), 0, accuracy: 0.001)
        XCTAssertEqual(SleepDebt.hours(nights: [night(7, bedHour: 2, hours: 4)], needHours: 8) * 60, 120, accuracy: 0.01)
        // Sleep performance weights fitted to Whoop:
        XCTAssertEqual(0.55 * 100 + 0.30 * 25 + 0.15 * 96, 76, accuracy: 1.5)
        XCTAssertEqual(SleepDebt.hours(nights: [night(5, bedHour: 3, hours: 4.5)], needHours: 8) * 60, 105, accuracy: 0.01)
        // Consistency, minute by minute: 22:00-02:00 one night, 00:00-04:00 the next differ in
        // 4 of 24 hours -> (20 / 24)^3 = 57.9 %.
        let early = night(1, bedHour: 22, hours: 4, eff: 1), later = night(3, bedHour: 0, hours: 4, eff: 1)
        XCTAssertEqual(try XCTUnwrap(SleepScore(night: later, previous: [early], needHours: 8).regularity), 57.87, accuracy: 0.05)
        // Naps count as sleep: with one 22:00-23:00 the evening before, 3 hours differ.
        let napStart = cal.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 22))!
        let nap = Nap(start: napStart, end: napStart.addingTimeInterval(3600))
        XCTAssertEqual(try XCTUnwrap(SleepScore(night: later, previous: [early], needHours: 8, naps: [nap]).regularity), 66.99, accuracy: 0.05)
        // Nearer days count more, and a day with no sleep recorded is left out.
        let steady = night(5, bedHour: 0, hours: 4, eff: 1)
        XCTAssertEqual(try XCTUnwrap(SleepScore(night: steady, previous: [early, later], needHours: 8).regularity),
                       100 * pow((0.7 + 0.49 * 20 / 24) / (0.7 + 0.49), 3), accuracy: 0.05)
        // Over 4 days ago: nothing to compare with.
        XCTAssertNil(SleepScore(night: night(9, bedHour: 0, hours: 4, eff: 1), previous: [early, later], needHours: 8).regularity)
        XCTAssertEqual(SleepDebt.nightsToRepay(3), 3)
    }
}

final class StressTests: XCTestCase {
    func testScale() {
        let base = log(60.0)
        // At your resting heart rate and usual HRV: low, a little above 0 (as WHOOP's line sits).
        XCTAssertEqual(StressMonitor.value(hr: 60, rmssd: 60, restingHR: 60, baselineLnRMSSD: base), 0.5, accuracy: 0.01)
        let calm = StressMonitor.value(hr: 65, rmssd: 55, restingHR: 60, baselineLnRMSSD: base)
        XCTAssertEqual(StressMonitor.level(calm), .low)
        let high = StressMonitor.value(hr: 90, rmssd: 20, restingHR: 60, baselineLnRMSSD: base)
        XCTAssertEqual(StressMonitor.level(high), .high)
        XCTAssertEqual(StressMonitor.value(hr: 180, rmssd: 5, restingHR: 60, baselineLnRMSSD: base), 3)
        XCTAssertEqual(StressMonitor.value(hr: 40, rmssd: 200, restingHR: 60, baselineLnRMSSD: base), 0)
        // No beat-to-beat data: heart rate alone, one point per 33 bpm.
        XCTAssertEqual(StressMonitor.value(hr: 93, rmssd: nil, restingHR: 60, baselineLnRMSSD: base), 1.5, accuracy: 0.01)
        // Lower HRV at the same heart rate reads higher.
        XCTAssertGreaterThan(StressMonitor.value(hr: 75, rmssd: 25, restingHR: 60, baselineLnRMSSD: base),
                             StressMonitor.value(hr: 75, rmssd: 50, restingHR: 60, baselineLnRMSSD: base))
    }

    /// Heart rate over resting, plus how far HRV is under its usual, on made-up minutes.
    func testFormula() {
        let base = log(60.0)
        XCTAssertEqual(StressMonitor.value(hr: 75, rmssd: 40, restingHR: 60, baselineLnRMSSD: base), 1.0 + log(1.5), accuracy: 0.001)
        XCTAssertEqual(StressMonitor.value(hr: 66, rmssd: 60, restingHR: 60, baselineLnRMSSD: base), 0.7, accuracy: 0.001)
        XCTAssertEqual(StressMonitor.value(hr: 76.5, rmssd: nil, restingHR: 60, baselineLnRMSSD: base), 1.0, accuracy: 0.001)
    }

    func testActiveWindows() {
        let start = Date(timeIntervalSince1970: 0)
        let still = (0..<10).map { Epoch(start: start.addingTimeInterval(Double($0) * 30), bpm: 70, rr: [], movement: 0, steps: 0, skinTemp: nil, motion: .still) }
        let walk = (10..<20).map { Epoch(start: start.addingTimeInterval(Double($0) * 30), bpm: 110, rr: [], movement: 0.5, steps: 50, skinTemp: nil, motion: .wake) }
        let d = StressMonitor.day(still + walk, restingHR: 60, baselineLnRMSSD: log(60))
        // A reading every minute, each over the 5 minutes ending with it.
        XCTAssertEqual(d.points.count, 10)
        XCTAssertEqual(d.points[1].time.timeIntervalSince(d.points[0].time), 60)
        XCTAssertNil(d.points[0].value)                // 2 epochs: not enough yet
        XCTAssertNotNil(d.points[4].value)             // 0:00-5:00, all still
        XCTAssertFalse(d.points[4].active)
        // Moving minutes are scored too (WHOOP's line runs through activity), and marked.
        XCTAssertTrue(d.points[9].active)
        XCTAssertGreaterThan(d.points[9].value ?? 0, d.points[4].value ?? 0)
        XCTAssertEqual(d.points[9].readAt(now: start.addingTimeInterval(590)), start.addingTimeInterval(590))
        XCTAssertEqual(d.points[4].readAt(now: start.addingTimeInterval(4000)), start.addingTimeInterval(300))
        XCTAssertEqual(d.highMinutes + d.mediumMinutes + d.lowMinutes, 9)
    }
}

final class StrainPlannerTests: XCTestCase {
    func testTargetGrowsWithRecovery() {
        XCTAssertLessThan(StrainPlanner.target(recovery: 20).upperBound, StrainPlanner.target(recovery: 90).lowerBound)
    }
    func testProjectionAddsStrain() {
        let easy = StrainPlanner.projected(currentLoad: 0, minutes: 30, zone: 1)
        let hard = StrainPlanner.projected(currentLoad: 0, minutes: 30, zone: 3)
        XCTAssertGreaterThan(hard, easy)
        XCTAssertGreaterThan(easy, 0)
    }
    func testMinutesToReachRoundTrips() {
        let m = StrainPlanner.minutesToReach(10, currentLoad: 0, zone: 2)!
        let s = StrainPlanner.projected(currentLoad: 0, minutes: m, zone: 2)
        XCTAssertEqual(s, 10, accuracy: 0.1)
    }
}

final class NotifyOnceTests: XCTestCase {
    /// A workout whose edges move with every refresh is still one workout.
    func testStretchMovesWithoutRepeating() {
        var last = 0.0
        var sent = 0
        // Refresh 1: workout 1000-1600. Refreshes 2-4: the same one, edges moving.
        for (s, e) in [(1000.0, 1600.0), (990, 1650), (1010, 1700), (1005, 1720)] {
            let r = NotifyOnce.stretch(start: s, end: e, lastEnd: last)
            if r.send { sent += 1 }
            last = r.lastEnd
        }
        XCTAssertEqual(sent, 1)
        XCTAssertEqual(last, 1720)
        // A later workout is new.
        let r = NotifyOnce.stretch(start: 5000, end: 5600, lastEnd: last)
        XCTAssertTrue(r.send)
    }

    /// Recovery ready: the night's end moves by seconds each refresh, one notification a day.
    func testDailyOncePerDay() {
        let day = 86_400.0 * 20_000
        XCTAssertTrue(NotifyOnce.daily(day: day, last: 0))
        // Already sent today (old installs stored the night's exact end time).
        XCTAssertFalse(NotifyOnce.daily(day: day, last: day))
        XCTAssertFalse(NotifyOnce.daily(day: day, last: day + 41_000))
        XCTAssertTrue(NotifyOnce.daily(day: day + 86_400, last: day + 41_000))
    }
}

final class TrackingDayTests: XCTestCase {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Riyadh")!; return c
    }
    private func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!
    }
    private func night(_ inBed: Date, _ out: Date) -> SleepNight {
        SleepNight(inBed: inBed, outOfBed: out, stages: [], asleepMinutes: out.timeIntervalSince(inBed) / 60 - 20,
                   efficiency: 0.9, latencyMinutes: 10, wakeups: 1, minutes: [:], rmssd: 50, restingHR: 55, skinTemp: nil)
    }

    /// The day starts when you fall asleep and is labelled with the day you woke.
    func testDayStartsAtSleep() {
        let nights = [night(at(11, 23, 30), at(12, 7, 0)), night(at(12, 23, 50), at(13, 6, 33))]
        let span = TrackingDay.current(now: at(13, 9), nights: nights, calendar: cal)
        XCTAssertEqual(span.label, cal.startOfDay(for: at(13, 9)))
        XCTAssertEqual(span.start, at(13, 0, 0))    // fell asleep 23:50 + 10 min
        XCTAssertNil(span.end)
    }

    /// Staying up past midnight keeps you on the day you woke.
    func testUpLateStaysOnSameDay() {
        let nights = [night(at(11, 23, 30), at(12, 11, 35))]
        let span = TrackingDay.current(now: at(13, 2), nights: nights, calendar: cal)
        XCTAssertEqual(span.label, cal.startOfDay(for: at(12, 12)))
        XCTAssertEqual(span.start, at(11, 23, 40))
    }

    /// No sleep for a day (band off): back to the calendar.
    func testNoSleepFallsBackToCalendar() {
        let nights = [night(at(10, 23, 0), at(11, 7, 0))]
        let span = TrackingDay.current(now: at(13, 9), nights: nights, calendar: cal)
        XCTAssertEqual(span.label, cal.startOfDay(for: at(13, 9)))
        XCTAssertEqual(span.start, cal.startOfDay(for: at(13, 9)))
    }

    /// A past day runs from its sleep to the next sleep, and the days meet.
    func testPastDaysMeet() {
        let nights = [night(at(10, 23, 0), at(11, 7, 0)), night(at(11, 22, 0), at(12, 6, 0)), night(at(13, 0, 30), at(13, 8, 0))]
        let now = at(13, 12)
        let d11 = TrackingDay.span(label: at(11, 12), nights: nights, calendar: cal, now: now)!
        let d12 = TrackingDay.span(label: at(12, 12), nights: nights, calendar: cal, now: now)!
        let d13 = TrackingDay.span(label: at(13, 12), nights: nights, calendar: cal, now: now)!
        XCTAssertEqual(d11.start, at(10, 23, 10))
        XCTAssertEqual(d11.end, d12.start)
        XCTAssertEqual(d12.end, d13.start)
        XCTAssertEqual(d13.start, at(13, 0, 40))
        XCTAssertNil(d13.end)
        XCTAssertNil(TrackingDay.span(label: at(14, 12), nights: nights, calendar: cal, now: now))
    }
}
