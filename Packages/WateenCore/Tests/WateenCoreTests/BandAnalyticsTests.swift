import XCTest
@testable import WateenCore

/// Builds a valid frame of any type: payload starts at frame byte 10.
func testFrame(type: UInt8, seq: UInt8, payload: [UInt8]) -> [UInt8] {
    var inner: [UInt8] = [type, seq] + payload
    while inner.count % 4 != 0 { inner.append(0) }
    let declared = UInt16(inner.count + 4)
    var f: [UInt8] = [0xAA, 0x01] + declared.littleEndianBytes + [0x00, 0x01]
    f += WhoopFrame.crc16Modbus(f).littleEndianBytes
    f += inner
    f += WhoopFrame.crc32(inner).littleEndianBytes
    return f
}

/// Sets bytes at a frame offset inside a payload (frame offset o = payload o - 10).
func put(_ payload: inout [UInt8], at o: Int, _ bytes: [UInt8]) {
    for (i, b) in bytes.enumerated() { payload[o - 10 + i] = b }
}

func r18(unix: UInt32, hr: UInt8, rr: [UInt16] = [], tempCenti: UInt16 = 3350, motion: UInt8 = 2, oxygen: UInt8 = 0) -> [UInt8] {
    var p = [UInt8](repeating: 0, count: 120)
    put(&p, at: 15, unix.littleEndianBytes)
    put(&p, at: 22, [hr, UInt8(rr.count)])
    for (i, v) in rr.enumerated() { put(&p, at: 24 + 2 * i, v.littleEndianBytes) }
    put(&p, at: 73, tempCenti.littleEndianBytes)
    put(&p, at: 81, [motion << 4, oxygen])
    return testFrame(type: 47, seq: 18, payload: p)
}

final class PacketTests: XCTestCase {
    func testAssemblerResyncsAndSplits() {
        let f = WhoopFrame.command(145, sequence: 1, body: [1])
        var a = FrameAssembler()
        XCTAssertTrue(a.feed([0x00, 0x13] + Array(f[0..<5])).isEmpty)
        let out = a.feed(Array(f[5...]))
        XCTAssertEqual(out.count, 1)
        XCTAssertEqual(out.first?.raw, f)
        XCTAssertEqual(a.droppedBytes, 2)
    }

    func testAssemblerRejectsBadCRC() {
        var f = WhoopFrame.command(145, sequence: 1, body: [1])
        f[12] ^= 0xFF
        var a = FrameAssembler()
        XCTAssertTrue(a.feed(f).isEmpty)
        XCTAssertEqual(a.badFrames, 1)
    }

    func testCommandResponse() {
        var a = FrameAssembler()
        let p = a.feed(testFrame(type: 36, seq: 9, payload: [26, 4, 1, 0x10, 0x20]))[0]
        let r = CommandResponse(p)
        XCTAssertEqual(r?.command, 26)
        XCTAssertEqual(r?.originSeq, 4)
        XCTAssertEqual(r?.result, .success)
    }

    func testStandardHeartRate() {
        let b = HeartRateDecoder.standard([0x10, 60, 0x00, 0x04], at: .now)
        XCTAssertEqual(b?.bpm, 60)
        XCTAssertEqual(b?.rr, [1000])
        let wide = HeartRateDecoder.standard([0x01, 0x2C, 0x01], at: .now)
        XCTAssertEqual(wide?.bpm, 300)
    }

    func testRealtimeHeartRate() {
        var p = [UInt8](repeating: 0, count: 12)
        put(&p, at: 10, UInt32(1_800_000_000).littleEndianBytes)
        put(&p, at: 16, [72, 1, 0x00, 0x04])
        var a = FrameAssembler()
        let beat = HeartRateDecoder.realtime(a.feed(testFrame(type: 40, seq: 0, payload: p))[0])
        XCTAssertEqual(beat?.bpm, 72)
        XCTAssertEqual(beat?.rr, [1000])
    }

    func testHistoryRecord() {
        var a = FrameAssembler()
        let rec = HistoryDecoder.record(a.feed(r18(unix: 1_800_000_000, hr: 55, rr: [1100]))[0])
        XCTAssertEqual(rec?.bpm, 55)
        XCTAssertEqual(rec?.rr.count, 1)
        XCTAssertEqual(rec?.motion, .sleep)
        XCTAssertEqual(rec?.skinTemp ?? 0, 33.5, accuracy: 0.001)
    }

    func testOffloadAcksOnlyAfterSave() {
        var a = FrameAssembler()
        var off = HistoryOffload()
        let token: [UInt8] = [1, 2, 3, 4, 5, 6, 7, 8]
        var end = [UInt8](repeating: 0, count: 24)
        end[0] = 2
        put(&end, at: 21, token)
        let frames = r18(unix: 1_800_000_000, hr: 55) + r18(unix: 1_800_000_000, hr: 55) + r18(unix: 1_800_000_001, hr: 56)
            + testFrame(type: 49, seq: 0, payload: end)
        var chunk: HistoryChunk?
        for p in a.feed(frames) {
            if case .persist(let c)? = off.handle(p) { chunk = c }
        }
        XCTAssertEqual(chunk?.records.count, 2)
        XCTAssertEqual(chunk?.token, token)
        XCTAssertNil(off.saved(token: [9, 9, 9, 9, 9, 9, 9, 9]))
        XCTAssertEqual(off.saved(token: token), .historyAck(token: token))
        XCTAssertNil(off.saved(token: token))
    }

    func testLockDetector() {
        var d = LockDetector()
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        d.historyRequested(at: t0)
        XCTAssertEqual(d.evaluate(now: t0.addingTimeInterval(10), firmware: FirmwareVersion("50.43.1.0")), .unknown)
        if case .locked = d.evaluate(now: t0.addingTimeInterval(50), firmware: FirmwareVersion("50.43.1.0")) {} else { XCTFail() }
        d.sawHistoryData()
        XCTAssertEqual(d.evaluate(now: t0.addingTimeInterval(60), firmware: nil), .unlocked)
    }

    func testFirmwareAndRedaction() {
        XCTAssertTrue(FirmwareVersion("50.43.0.1")!.mayNeedToken)
        XCTAssertFalse(FirmwareVersion("50.42.1.0")!.mayNeedToken)
        XCTAssertEqual(ConsoleDecoder.redact("serial 4A7F2C9B10D3E8F6A1 ok"), "serial [redacted] ok")
    }
}

/// A synthetic day: 2 h awake, 8 h asleep in 90-minute cycles, 1 h awake.
func syntheticDay(start: Date, deepHR: Double = 50, hrvAmp: Double = 40) -> [Epoch] {
    var out: [Epoch] = []
    var t = start
    func add(_ hr: Double, amp: Double, motion: MotionState, move: Double) {
        let base = 60000 / hr
        let n = Int(30 * hr / 60)
        let rr = (0..<n).map { base + ($0 % 2 == 0 ? amp : -amp) / 2 }
        out.append(Epoch(start: t, bpm: hr, rr: rr, movement: move, steps: motion == .wake ? 3 : 0, skinTemp: 33.4, motion: motion))
        t = t.addingTimeInterval(30)
    }
    for i in 0..<240 { add(i % 2 == 0 ? 80 : 84, amp: 20, motion: .wake, move: 0.2) }
    for cycle in 0..<5 {
        let deep = cycle < 3 ? 100 : 0
        for _ in 0..<deep { add(deepHR, amp: hrvAmp, motion: .sleep, move: 0.004) }
        for _ in 0..<(cycle < 3 ? 40 : 120) { add(deepHR + 6, amp: hrvAmp * 0.6, motion: .sleep, move: 0.006) }
        for i in 0..<(cycle < 3 ? 40 : 60) { add(i % 2 == 0 ? deepHR + 8 : deepHR + 14, amp: hrvAmp * 0.3, motion: .sleep, move: 0.006) }
    }
    for _ in 0..<60 { add(deepHR + 6, amp: hrvAmp * 0.6, motion: .sleep, move: 0.006) }
    for i in 0..<120 { add(i % 2 == 0 ? 85 : 90, amp: 20, motion: .wake, move: 0.25) }
    return out
}

final class AnalyticsTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testRMSSD() {
        let rr = (0..<40).map { $0 % 2 == 0 ? 1000.0 : 1040.0 }
        XCTAssertEqual(HRV.rmssd(rr) ?? 0, 40, accuracy: 0.001)
        XCTAssertEqual(HRV.rmssd(rr + [3000]) ?? 0, 40, accuracy: 0.001)
        XCTAssertNil(HRV.rmssd([1000, 1010]))
    }

    func testEffortRestIsTheRestingHR() {
        func night(_ i: Int, rest: Double, effort: Double?) -> SleepNight {
            let out = start.addingTimeInterval(Double(i) * 86400)
            var n = SleepNight(inBed: out.addingTimeInterval(-8 * 3600), outOfBed: out, stages: [], asleepMinutes: 450,
                               efficiency: 0.9, latencyMinutes: 10, wakeups: 0, minutes: [:], rmssd: 50, restingHR: rest, skinTemp: nil)
            n.effortHR = effort
            return n
        }
        // Strain and zones were fitted on the sleep median: an old deep-sleep value kept on a night doesn't count.
        let b = Baseline(history: (0..<5).map { night($0, rest: 63, effort: 60) })
        XCTAssertEqual(b.restingHR?.mean ?? 0, 63, accuracy: 0.001)
        XCTAssertEqual(b.effortRestingHR ?? 0, 63, accuracy: 0.001)
        // A night saved without the field still decodes, and the copy keeps every field.
        let data = try! JSONEncoder().encode(night(0, rest: 58, effort: nil))
        XCTAssertNil(try! JSONDecoder().decode(SleepNight.self, from: data).effortHR)
        var n = night(0, rest: 58, effort: 55)
        n.respiratoryRate = 15
        let c = n.with(rmssd: 40, restingHR: 57)
        XCTAssertEqual(c.effortHR, 55)
        XCTAssertEqual(c.respiratoryRate, 15)
    }

    func testNightEndsAtTheLastRealWakeUp() {
        let sleep = [SleepStage](repeating: .light, count: 600)
        let awake = [SleepStage](repeating: .awake, count: 80)
        let tail: [SleepStage] = Array(repeating: .rem, count: 10) + [.awake, .light]
        XCTAssertEqual(SleepAnalyzer.lastWakeUp(sleep + awake + tail), 600)
        XCTAssertEqual(SleepAnalyzer.lastWakeUp(sleep + awake), 600)
        // A short wake in the night, or a long sleep after a long wake, stays.
        XCTAssertEqual(SleepAnalyzer.lastWakeUp(sleep + Array(awake.prefix(20)) + tail), 632)
        XCTAssertEqual(SleepAnalyzer.lastWakeUp(sleep + awake + sleep), 1280)
        let dozing: [SleepStage] = Array(repeating: .light, count: 8) + Array(repeating: .awake, count: 12) + Array(repeating: .rem, count: 14)
        XCTAssertEqual(SleepAnalyzer.lastWakeUp(sleep + Array(awake.prefix(36)) + dozing), 600)
    }

    func testRestingHRIsTheSleepMedian() {
        let epochs = (0..<40).map { i in
            Epoch(start: start.addingTimeInterval(Double(i) * 30), bpm: Double(50 + i), rr: [], movement: nil, steps: 0, skinTemp: nil, motion: nil)
        }
        let stages: [SleepStage] = (0..<40).map { $0 < 4 ? .awake : .light }
        // Asleep beats 54...89: the median is 71.5, awake beats left out.
        XCTAssertEqual(SleepAnalyzer.restingHR(night: epochs, stages: stages) ?? 0, 71.5, accuracy: 0.001)
        XCTAssertNil(SleepAnalyzer.restingHR(night: Array(epochs.prefix(10)), stages: Array(stages.prefix(10))))
    }

    func testEpochsFromRecords() {
        let recs = (0..<60).map { BandRecord(time: start.addingTimeInterval(Double($0)), bpm: 60 + ($0 == 7 ? 30 : 0), rr: [1000], steps: $0 / 10) }
        let e = Epoch.build(from: recs)
        XCTAssertEqual(e.count, 2)
        XCTAssertEqual(e[1].bpm, 60)
        // Max HR is the highest single reading, like Whoop's (not the 30 s mean).
        XCTAssertEqual(e[0].peakBPM, 90)
        XCTAssertEqual(e[0].topBPM, 90)
        // Average HR is beats / time: 60 and 120 bpm for equal times is 80, not 90.
        let two = [Epoch(start: start, bpm: 60, rr: [], movement: nil, steps: 0, skinTemp: nil, motion: nil),
                   Epoch(start: start.addingTimeInterval(30), bpm: 120, rr: [], movement: nil, steps: 0, skinTemp: nil, motion: nil)]
        XCTAssertEqual(Epoch.averageHR(two) ?? 0, 80, accuracy: 0.001)
        XCTAssertEqual(e[0].rr.count, 30)
        XCTAssertEqual(e[0].steps + e[1].steps, 5)
    }

    func testSleepNight() throws {
        let night = try XCTUnwrap(SleepAnalyzer.analyze(syntheticDay(start: start)))
        let hours = night.asleepMinutes / 60
        XCTAssertGreaterThan(hours, 7.5)
        XCTAssertLessThan(hours, 8.6)
        XCTAssertEqual(night.inBed.timeIntervalSince(start), 7200, accuracy: 120)
        XCTAssertGreaterThan(night.minutes[.deep] ?? 0, 100)
        XCTAssertGreaterThan(night.minutes[.rem] ?? 0, 30)
        // Resting HR is the median heart rate while asleep; in this synthetic night most sleep sits at 56 bpm.
        XCTAssertEqual(night.restingHR ?? 0, 56, accuracy: 1)
        // The 50 bpm stretches are deep sleep, not light.
        let deepShare = (night.minutes[.deep] ?? 0) / night.asleepMinutes
        XCTAssertGreaterThan(deepShare, 0.25)
        XCTAssertLessThan(deepShare, 0.5)
        XCTAssertNotNil(night.rmssd)
        XCTAssertGreaterThan(night.efficiency, 0.9)
    }

    /// Skin temperature is the night's middle value; a night saved with the average moves to it once.
    func testSkinTempIsTheMiddleValue() throws {
        // A quarter of the night with the blanket off, 4 degrees colder.
        let night = try XCTUnwrap(SleepAnalyzer.analyze(syntheticDay(start: start)))
        var epochs: [Epoch] = []
        let count = Int(night.outOfBed.timeIntervalSince(night.inBed) / Epoch.length)
        for i in 0..<count {
            epochs.append(Epoch(start: night.inBed.addingTimeInterval(Double(i) * Epoch.length), bpm: 56, rr: [], movement: 0, steps: 0,
                                skinTemp: i % 4 == 0 ? 30 : 34, motion: .sleep))
        }
        XCTAssertEqual(SleepAnalyzer.skinTemp(epochs), 34)
        var old = night; old.skinTemp = 33; old.skinTempMean = nil
        let moved = try XCTUnwrap(SleepAnalyzer.middleSkinTemp(of: old, epochs: epochs))
        XCTAssertEqual(moved.skinTemp, 34); XCTAssertEqual(moved.skinTempMean, 33)
        var same = moved; same.skinTemp = old.skinTemp; same.skinTempMean = nil
        XCTAssertEqual(same, old)
        XCTAssertNil(SleepAnalyzer.middleSkinTemp(of: moved, epochs: epochs))
        XCTAssertNil(SleepAnalyzer.middleSkinTemp(of: old, epochs: Array(epochs.prefix(count / 3))))
        var whoop = old; whoop.source = "whoop"
        XCTAssertNil(SleepAnalyzer.middleSkinTemp(of: whoop, epochs: epochs))
        // Files from before have no average in them.
        let file = try JSONEncoder().encode(old)
        XCTAssertFalse(String(decoding: file, as: UTF8.self).contains("skinTempMean"))
        XCTAssertEqual(try JSONDecoder().decode(SleepNight.self, from: file), old)
    }

    /// Breathing read from R-R: a heart rate swinging 15 times a minute is 15 breaths
    /// (before the shift onto Whoop's scale).
    func testRespiratoryRate() throws {
        var epochs: [Epoch] = []
        var t = 0.0
        for k in 0..<40 {
            var rr: [Double] = []
            var acc = 0.0
            while acc < 30_000 {
                let beat = 1000 + 40 * sin(2 * Double.pi * (t / 60_000) * 15)
                rr.append(beat); acc += beat; t += beat
            }
            epochs.append(Epoch(start: start.addingTimeInterval(Double(k) * 30), bpm: 60, rr: rr, movement: 0.004, steps: 0, skinTemp: nil, motion: .sleep))
        }
        let rate = try XCTUnwrap(SleepAnalyzer.respiratoryRate(epochs, stages: Array(repeating: .light, count: epochs.count)))
        XCTAssertEqual(rate + SleepAnalyzer.breathingLevel, 15, accuracy: 1)
    }

    /// The flagged hour keeps the evening sleep whole, so it is the longest; and the flag
    /// alone after a sleep ends doesn't stretch it.
    func testStillUpFlagKeepsASleepWhole() throws {
        var e: [Epoch] = []
        func add(_ minutes: Int, bpm: Double, motion: MotionState, movement: Double) {
            for _ in 0..<(minutes * 2) {
                e.append(Epoch(start: start.addingTimeInterval(Double(e.count) * 30), bpm: bpm, rr: [],
                               movement: movement, steps: 0, skinTemp: nil, motion: motion))
            }
        }
        add(60, bpm: 95, motion: .wake, movement: 0.2)
        add(210, bpm: 64, motion: .sleep, movement: 0.007)     // morning sleep, 3.5 h
        add(600, bpm: 100, motion: .wake, movement: 0.2)       // the day
        add(190, bpm: 63, motion: .sleep, movement: 0.007)
        add(60, bpm: 62, motion: .up, movement: 0.007)         // flagged "up", still and slow
        add(100, bpm: 62, motion: .sleep, movement: 0.007)
        add(25, bpm: 66, motion: .up, movement: 0.007)         // awake in bed: flag only
        add(60, bpm: 100, motion: .wake, movement: 0.2)
        let night = try XCTUnwrap(SleepAnalyzer.analyze(e))
        let eveningStart = start.addingTimeInterval(Double(60 + 210 + 600) * 60)
        XCTAssertEqual(night.inBed.timeIntervalSince(eveningStart), 0, accuracy: 60)
        // Ends with the last real sleep, not after the flagged minutes in bed.
        XCTAssertEqual(night.outOfBed.timeIntervalSince(eveningStart) / 60, 350, accuracy: 1)
        // The flagged hour counts as sleep.
        XCTAssertGreaterThan(night.asleepMinutes, 300)
    }

    func testNoSleepWhenAwake() {
        let day = (0..<1000).map { Epoch(start: start.addingTimeInterval(Double($0) * 30), bpm: 90, rr: [], movement: 0.3, steps: 4, skinTemp: nil, motion: .wake) }
        XCTAssertNil(SleepAnalyzer.analyze(day))
    }

    func testRecoveryFollowsBaseline() throws {
        let history = (0..<5).compactMap { i -> SleepNight? in
            SleepAnalyzer.analyze(syntheticDay(start: start.addingTimeInterval(Double(i) * 86400),
                                               deepHR: 50 + Double(i % 3), hrvAmp: 40 + Double(i % 2) * 6))
        }
        XCTAssertEqual(history.count, 5)
        let baseline = Baseline(history: history)
        XCTAssertTrue(baseline.isReady)
        XCTAssertEqual(baseline.skinTemp ?? 0, 33.4, accuracy: 0.01)
        // One night can't be a temperature baseline.
        XCTAssertNil(Baseline(history: Array(history.prefix(1))).skinTemp)
        XCTAssertFalse(Baseline(history: Array(history.prefix(2))).isReady)

        let good = try XCTUnwrap(SleepAnalyzer.analyze(syntheticDay(start: start, deepHR: 47, hrvAmp: 60)))
        let bad = try XCTUnwrap(SleepAnalyzer.analyze(syntheticDay(start: start, deepHR: 58, hrvAmp: 22)))
        let g = try XCTUnwrap(RecoveryScore(night: good, baseline: baseline, sleepNeedHours: 8))
        let b = try XCTUnwrap(RecoveryScore(night: bad, baseline: baseline, sleepNeedHours: 8))
        XCTAssertGreaterThan(g.score, b.score)
        XCTAssertEqual(g.level, .high)
        XCTAssertEqual(b.level, .low)
        XCTAssertNil(RecoveryScore(night: good, baseline: Baseline(history: []), sleepNeedHours: 8))
    }

    func testStrain() {
        let rest = (0..<120).map { Epoch(start: start.addingTimeInterval(Double($0) * 30), bpm: 56, rr: [], movement: 0, steps: 0, skinTemp: nil, motion: .still) }
        XCTAssertLessThan(StrainScore(epochs: rest, restingHR: 55, age: 30, female: false).strain, 0.5)
        let run = (0..<120).map { Epoch(start: start.addingTimeInterval(Double($0) * 30), bpm: 160, rr: [], movement: 0.5, steps: 5, skinTemp: nil, motion: .wake) }
        let s = StrainScore(epochs: run, restingHR: 55, age: 30, female: false)
        // Points on the standard curve.
        XCTAssertEqual(StrainScore.fromLoad(200), 13.5, accuracy: 0.05)
        XCTAssertEqual(StrainScore.fromLoad(30), 6.6, accuracy: 0.05)
        // Sitting at a fifth of reserve all day adds nothing.
        let sitting = (0..<2880).map { Epoch(start: start.addingTimeInterval(Double($0) * 30), bpm: 81, rr: [], movement: 0, steps: 0, skinTemp: nil, motion: .still) }
        XCTAssertEqual(StrainScore(epochs: sitting, restingHR: 55, age: 30, female: false).strain, 0)
        XCTAssertEqual(StrainScore.fromLoad(10_000), 21)
        XCTAssertEqual(StrainScore.fromLoad(StrainScore.load(forStrain: 10)), 10, accuracy: 0.05)
        // An hour at ~80 % of reserve on its own.
        XCTAssertGreaterThan(s.strain, 10)
        XCTAssertLessThan(s.strain, 14)
        // 160 bpm with rest 55 and max 187 is 80 % of reserve minus a little: zone 3.
        XCTAssertEqual(s.zoneMinutes[2], 60, accuracy: 0.01)
    }

    /// A night with a short wake-up after its first sleep, when the heart rate is still high: one night, not a nap and a night.
    func splitNight(awake: Int) -> [Epoch] {
        var out: [Epoch] = []
        func add(_ n: Int, _ hr: Double, _ motion: MotionState, _ move: Double) {
            for i in 0..<n {
                let bpm = hr + (i % 2 == 0 ? 0.5 : -0.5), base = 60000 / bpm
                out.append(Epoch(start: start.addingTimeInterval(Double(out.count) * 30), bpm: bpm, rr: (0..<30).map { base + ($0 % 2 == 0 ? 20 : -20) },
                                 movement: move, steps: 0, skinTemp: 34, motion: motion))
            }
        }
        add(240, 96, .wake, 0.2); add(170, 79, .sleep, 0.006); add(awake, 108, .wake, 0.5)
        add(800, 63, .sleep, 0.006); add(100, 90, .wake, 0.2)
        return out
    }

    func testAShortWakeUpDoesNotCutTheNight() throws {
        let e = splitNight(awake: 14), slept = start.addingTimeInterval(240 * 30)
        let whole = try XCTUnwrap(SleepAnalyzer.analyze(e))
        XCTAssertEqual(whole.inBed.timeIntervalSince(slept), 0, accuracy: 300)
        XCTAssertEqual(whole.asleepMinutes, 485, accuracy: 3)
        // Up for 40 minutes: the first sleep stays on its own.
        let apart = try XCTUnwrap(SleepAnalyzer.analyze(splitNight(awake: 80)))
        XCTAssertEqual(apart.asleepMinutes, 400, accuracy: 3)
        // A night saved cut in two is made whole from its records; a whole one is left alone.
        let cut = SleepNight(inBed: whole.inBed.addingTimeInterval(92 * 60), outOfBed: whole.outOfBed, stages: [], asleepMinutes: 400,
                             efficiency: 0.95, latencyMinutes: 5, wakeups: 1, minutes: [:], rmssd: 50, restingHR: 63, skinTemp: 34)
        XCTAssertEqual(SleepAnalyzer.rejoined(cut, epochs: e)?.inBed, whole.inBed)
        XCTAssertNil(SleepAnalyzer.rejoined(whole, epochs: e))
    }

    func testSleepNeed() {
        XCTAssertEqual(SleepNeed.hours(base: 8, strain: nil, recentNights: []), 8)
        XCTAssertGreaterThan(SleepNeed.hours(base: 8, strain: 18, recentNights: []), 8)
        // The strain part grows faster the harder the day.
        XCTAssertEqual(SleepNeed.strainHours(9) * 60, 9.3, accuracy: 0.1)
        XCTAssertEqual(SleepNeed.strainHours(12) * 60, 20.2, accuracy: 0.1)
        XCTAssertEqual(SleepNeed.strainHours(15) * 60, 36.8, accuracy: 0.1)
        XCTAssertEqual(SleepNeed.strainHours(18) * 60, 59.9, accuracy: 0.1)
        // 7:45 baseline after a very short night: half of what was missed is owed.
        let short = SleepNight(inBed: Date(timeIntervalSince1970: 0), outOfBed: Date(timeIntervalSince1970: 4 * 3600),
                               stages: [], asleepMinutes: 240, efficiency: 0.98, latencyMinutes: 0, wakeups: 0,
                               minutes: [:], rmssd: nil, restingHR: nil, skinTemp: nil)
        XCTAssertEqual(SleepNeed.hours(base: 7.75, strain: nil, recentNights: [short]) * 60, 465 + 114.5, accuracy: 1)
    }
}

final class RecordCodecTests: XCTestCase {
    func testRoundTripAndMerge() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        let a = BandRecord(time: t, bpm: 55, rr: [1090, 1102], steps: 12, activity: 0, skinTemp: 33.42, motion: .sleep, accel: 0.004)
        let b = BandRecord(time: t.addingTimeInterval(1), bpm: nil)
        let back = RecordCodec.decode(RecordCodec.encode([a, b]))
        XCTAssertEqual(back.count, 2)
        XCTAssertEqual(back[0].bpm, 55)
        XCTAssertEqual(back[0].rr, [1090, 1102])
        XCTAssertEqual(back[0].steps, 12)
        XCTAssertEqual(back[0].motion, .sleep)
        XCTAssertEqual(back[0].skinTemp ?? 0, 33.42, accuracy: 0.001)
        XCTAssertEqual(back[0].accel ?? 0, 0.004, accuracy: 0.0001)
        XCTAssertNil(back[1].bpm)
        XCTAssertNil(back[1].steps)
        XCTAssertNil(back[1].motion)
        let live = BandRecord(time: t, bpm: 57)
        XCTAssertEqual(RecordCodec.merge([a, live]).first?.bpm, 55)
        XCTAssertEqual(RecordCodec.merge([live, a]).first?.bpm, 55)
        // Two live ones: the later. Out of order comes back in order.
        XCTAssertEqual(RecordCodec.merge([b, live, BandRecord(time: t, bpm: 58)]).map(\.bpm), [58, nil])
        // Only the stretch asked for, both ends included.
        let many = RecordCodec.encode((0..<10).map { BandRecord(time: t.addingTimeInterval(Double($0)), bpm: 60 + $0) })
        XCTAssertEqual(RecordCodec.decode(many, from: 1_800_000_003, to: 1_800_000_005).map(\.bpm), [63, 64, 65])
    }

    /// The possible blood oxygen byte: kept when there is one, and a file without it still reads the same.
    func testOxygenByteIsKept() {
        var a = FrameAssembler()
        let with = a.feed(r18(unix: 1_800_000_000, hr: 55, rr: [1100], oxygen: 96))[0]
        let without = a.feed(r18(unix: 1_800_000_001, hr: 55))[0]
        let records = [with, without].compactMap(HistoryDecoder.record)
        XCTAssertEqual(records.map(\.oxygen), [96, nil])
        XCTAssertEqual(RecordCodec.decode(RecordCodec.encode(records)), records.map { r in
            var r = r; r.accel = r.accel.map { Double(Float($0)) }; return r
        })
        var plain = records[0]; plain.oxygen = nil
        XCTAssertEqual(RecordCodec.encode([plain]).count + 1, RecordCodec.encode([records[0]]).count)
        XCTAssertEqual(RecordCodec.decode(RecordCodec.encode([plain])).first?.oxygen, nil)

        // Past nights, out of a raw log that also holds other frames and ends mid-entry.
        let t = Date(timeIntervalSince1970: 1_800_000_100)
        let log = RawLog.encode([RawLogEntry(time: t, channel: 0x37, bytes: [0x10, 60, 0, 4]), RawLogEntry(time: t, channel: 5, bytes: without.raw),
                                 RawLogEntry(time: t, channel: 5, bytes: with.raw), RawLogEntry(time: t, channel: 5, bytes: with.raw)])
        let found = OxygenLog.samples(inRawLog: log + log.prefix(40))
        XCTAssertEqual(found, [OxygenLog.Sample](repeating: .init(unix: 1_800_000_000, motion: 2, value: 96), count: 2))
        XCTAssertEqual([UInt8](OxygenLog.encode(found)), UInt32(1_800_000_000).littleEndianBytes + [2, 96])
    }

    /// Home opens on the last numbers: they come back as they were saved.
    func testLastNumbersRoundTrip() throws {
        func night(_ i: Int) -> SleepNight {
            let bed = Date(timeIntervalSince1970: 1_800_000_000 + Double(i) * 86400)
            return SleepNight(inBed: bed, outOfBed: bed.addingTimeInterval(8 * 3600), stages: [], asleepMinutes: 440, efficiency: 0.92,
                              latencyMinutes: 8, wakeups: 2, minutes: [:], rmssd: 48 + Double(i), restingHR: 58 - Double(i) / 2, skinTemp: 33.1)
        }
        let base = Baseline(history: (0..<5).map(night))
        let score = try XCTUnwrap(RecoveryScore(night: night(5), baseline: base, sleepNeedHours: 8))
        XCTAssertEqual(try JSONDecoder().decode(RecoveryScore.self, from: JSONEncoder().encode(score)).drivers, score.drivers)
        let again = try JSONDecoder().decode(Baseline.self, from: JSONEncoder().encode(base))
        XCTAssertEqual(again.lnRMSSD?.mean, base.lnRMSSD?.mean)
        XCTAssertEqual(again.restingHR?.sd, base.restingHR?.sd)
        XCTAssertNil(again.respiratoryRate)
        XCTAssertEqual(again.skinTemp, base.skinTemp)
    }
}

final class AIModelListTests: XCTestCase {
    func testParseOpenRouterList() {
        let json = """
        {"data":[
          {"id":"google/gemma-4-31b-it:free","name":"Gemma 4 31B (free)","pricing":{"prompt":"0","completion":"0"},
           "architecture":{"input_modalities":["text","image"],"output_modalities":["text"]}},
          {"id":"openai/gpt-4o-mini","name":"GPT-4o mini","pricing":{"prompt":"0.00000015","completion":"0.0000006"},
           "architecture":{"input_modalities":["text","image"],"output_modalities":["text"]}},
          {"id":"x/voice","name":"Voice","architecture":{"output_modalities":["audio"]}},
          {"id":"antdigital/lingdt-decision-fast-1.0:free","name":"LingDT Decision Fast 1.0 (free)","pricing":{"prompt":"0","completion":"0"},
           "architecture":{"input_modalities":["text"],"output_modalities":["text"]}},
          {"id":"nvidia/nemotron-3.5-embed-8b:free","name":"Nemotron 3.5 Embed 8B (free)","architecture":{"output_modalities":["text"]}}
        ]}
        """
        let list = AIModelInfo.parseList(Data(json.utf8))
        XCTAssertEqual(list.map(\.id), ["google/gemma-4-31b-it:free", "openai/gpt-4o-mini"])
        XCTAssertTrue(list[0].free)
        XCTAssertFalse(list[1].free)
        XCTAssertTrue(list[1].images)
    }
}

final class WhoopImportTests: XCTestCase {
    /// A ZIP like Whoop's export: deflated cycles, stored workouts, a folder entry.
    static let zip = "UEsDBBQAAAAIAIgufF0Yw/4zoQEAACcDAAAmAAAAbXlfd2hvb3BfZGF0YS9waHlzaW9sb2dpY2FsX2N5Y2xlcy5jc3Ztj01vozAQQO/5Fb6sFLRTZJuPQG5tWqkrbS/Jrno2MKFWwSDjtGV//Y4hahPUA5L9sJ/f7MayQTY4ZR1zukXYTQBNdbn1y3+dQdhj2b2hHdlQdhbZDwKD06ZmL+gNVjlk66JvA3j8Am/KalXoRruRrdshgMOrNsxh27N1ic2gT8Tumq6rWPcx1mjIe69GdnBWaQMPBm09suJkDVZ0QzUBPKkP9rg/P3VLRarGL3BoEHvWmQEdPKtXPC9n3KM9drZVpjz395oqO5pprreTcpjOVidiujOUrU0AvwwrKGFBf+v6xbFvL9x7tj48H4Lln/3D0xLdvvvUBZybDfrJL0CFhbsCeDzqUqMpRxpqRiVNrQc3s5XkMr0R4oYLJqOt4FvO4ZNJz3ji2d8/u5888qs0hUTCRkAUhSnkaZiAkGEMMhYcBPE0g2urXFp5uk0ma5aBSEIJsRQQJwlIUuTkEylEMcSZvwW5hIyvvou6qIoFJBsfRlU5OUIBGX0kpKhkqr42RNdRkY+KJ7bJfRQVUF0c+TMUShZOWzlFxQnkdC5b/QdQSwMEFAAAAAAAiC58XYGba5ozAQAAMwEAABoAAABteV93aG9vcF9kYXRhL3dvcmtvdXRzLmNzdkN5Y2xlIHN0YXJ0IHRpbWUsQ3ljbGUgZW5kIHRpbWUsQ3ljbGUgdGltZXpvbmUsV29ya291dCBzdGFydCB0aW1lLFdvcmtvdXQgZW5kIHRpbWUsRHVyYXRpb24gKG1pbiksQWN0aXZpdHkgbmFtZSxBY3Rpdml0eSBTdHJhaW4sRW5lcmd5IGJ1cm5lZCAoY2FsKSxNYXggSFIgKGJwbSksQXZlcmFnZSBIUiAoYnBtKQoyMDI2LTExLTAxIDIzOjEwOjAwLDIwMjYtMTEtMDIgMjM6MDU6MDAsVVRDKzAzOjAwLDIwMjYtMTEtMDIgMTc6MDA6MDAsMjAyNi0xMS0wMiAxNzo0NTowMCw0NSwiUnVubmluZywgb3V0ZG9vciIsMTEuMiw1MjAsMTcxLDE0OApQSwMEFAAAAAAAiC58XQAAAAAAAAAAAAAAAA4AAABteV93aG9vcF9kYXRhL1BLAQIUAxQAAAAIAIgufF0Yw/4zoQEAACcDAAAmAAAAAAAAAAAAAACAAQAAAABteV93aG9vcF9kYXRhL3BoeXNpb2xvZ2ljYWxfY3ljbGVzLmNzdlBLAQIUAxQAAAAAAIgufF2Bm2uaMwEAADMBAAAaAAAAAAAAAAAAAACAAeUBAABteV93aG9vcF9kYXRhL3dvcmtvdXRzLmNzdlBLAQIUAxQAAAAAAIgufF0AAAAAAAAAAAAAAAAOAAAAAAAAAAAAEAD9QVADAABteV93aG9vcF9kYXRhL1BLBQYAAAAAAwADANgAAAB8AwAAAAA="

    func testZipAndParse() throws {
        let data = try XCTUnwrap(Data(base64Encoded: Self.zip))
        let files = try ZipReader.files(in: data)
        XCTAssertEqual(files.count, 2)
        let result = try WhoopExport.parse(files: files)
        XCTAssertEqual(result.days.count, 2)
        let d = result.days[0]
        XCTAssertEqual(d.recovery, 66)
        XCTAssertEqual(d.restingHR, 52)
        XCTAssertEqual(d.hrv, 71)
        XCTAssertEqual(d.deepMin, 95)
        XCTAssertEqual(d.remMin, 116)
        XCTAssertEqual(d.strain, 12.4)
        XCTAssertEqual(result.workouts.first?.name, "Running, outdoor")
        let nights = result.nights
        XCTAssertEqual(nights.count, 2)
        XCTAssertEqual(nights[0].asleepMinutes, 421)
        XCTAssertEqual(nights[0].efficiency, 0.92, accuracy: 0.001)
        XCTAssertTrue(nights[0].isImported)
    }

    func testBaselineFromImportedNights() throws {
        var nights: [SleepNight] = []
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<5 {
            nights.append(SleepNight(inBed: t0.addingTimeInterval(Double(i) * 86400), outOfBed: t0.addingTimeInterval(Double(i) * 86400 + 28000),
                                     stages: [], asleepMinutes: 420, efficiency: 0.9, latencyMinutes: 0, wakeups: 0, minutes: [:],
                                     rmssd: 60 + Double(i), restingHR: 52 + Double(i % 2), skinTemp: nil, source: "whoop"))
        }
        XCTAssertTrue(Baseline(history: nights).isReady)
    }

    func testCSVQuotesAndBOM() {
        let rows = CSV.split("\u{FEFF}a,b\r\n\"x, \"\"y\"\"\",2\n")
        XCTAssertEqual(rows[0], ["a", "b"])
        XCTAssertEqual(rows[1], ["x, \"y\"", "2"])
    }

    func testNotWhoop() {
        XCTAssertThrowsError(try WhoopExport.parse(files: ["notes.txt": Data("hi".utf8)]))
    }
}

final class AppGroupTests: XCTestCase {
    func testReadsRenamedGroupFromProfile() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict><key>Entitlements</key><dict>
        <key>com.apple.security.application-groups</key><array><string>group.com.wateen.app.AB12CD34EF</string></array>
        </dict></dict></plist>
        """
        let data = Data([0x30, 0x82, 0x01]) + Data(plist.utf8) + Data([0x00, 0xA0])
        XCTAssertEqual(AppGroup.groups(fromProvision: data), ["group.com.wateen.app.AB12CD34EF"])
        XCTAssertEqual(AppGroup.pick(from: AppGroup.groups(fromProvision: data)), "group.com.wateen.app.AB12CD34EF")
        XCTAssertEqual(AppGroup.pick(from: ["group.com.wateen.app"]), "group.com.wateen.app")
        XCTAssertNil(AppGroup.pick(from: []))
    }
}

final class RecoveryHistoryTests: XCTestCase {
    func testScoresNeedThreeEarlierNights() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var nights: [SleepNight] = []
        for i in 0..<6 {
            let start: Date = t0.addingTimeInterval(Double(i) * 86400)
            let hrv: Double = 60 + Double(i % 3) * 4
            let rhr: Double = 52 + Double(i % 2)
            nights.append(SleepNight(inBed: start, outOfBed: start.addingTimeInterval(28000), stages: [], asleepMinutes: 450,
                                     efficiency: 0.9, latencyMinutes: 0, wakeups: 0, minutes: [:], rmssd: hrv, restingHR: rhr, skinTemp: nil))
        }
        XCTAssertEqual(RecoveryHistory.scores(nights: nights, sleepNeedHours: 8).count, 3)
    }
}

final class InstantResponseTests: XCTestCase {
    func testDetectsRiseAfterEvent() throws {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        var recs: [BandRecord] = []
        for s in stride(from: -3600, through: 5400, by: 1) {
            let bpm: Int = s > 1200 ? 72 : 62
            recs.append(BandRecord(time: t.addingTimeInterval(TimeInterval(s)), bpm: bpm, motion: .still))
        }
        let r = try XCTUnwrap(InstantResponse.evaluate(at: t, records: recs))
        XCTAssertEqual(r.deltaBPM, 10, accuracy: 0.5)
        XCTAssertTrue(r.isNotable)
        XCTAssertNil(InstantResponse.evaluate(at: t, records: Array(recs.prefix(500))))
    }
}

final class PatternTests: XCTestCase {
    func testPermutationSeparatesRealEffect() {
        let a: [Double] = [40, 42, 38, 41, 39, 43]
        let b: [Double] = [60, 62, 58, 61, 59, 63]
        XCTAssertLessThan(PatternEngine.permutationP(a, b), 0.01)
        let c: [Double] = [50, 52, 48, 51, 49, 53]
        let d: [Double] = [51, 49, 52, 50, 48, 53]
        XCTAssertGreaterThan(PatternEngine.permutationP(c, d), 0.3)
    }

    func testLateMealPattern() {
        let cal = Calendar(identifier: .gregorian)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var nights: [SleepNight] = []
        var events: [PatternEngine.Event] = []
        for i in 0..<12 {
            let bed: Date = t0.addingTimeInterval(Double(i) * 86400)
            let late = i % 2 == 0
            let deep: Double = late ? 60 + Double(i % 3) : 95 + Double(i % 3)
            nights.append(SleepNight(inBed: bed, outOfBed: bed.addingTimeInterval(27000), stages: [], asleepMinutes: 420, efficiency: 0.9,
                                     latencyMinutes: 10, wakeups: 0, minutes: [.deep: deep], rmssd: 60, restingHR: 52, skinTemp: nil))
            let meal: Date = late ? bed.addingTimeInterval(-3600) : bed.addingTimeInterval(-5 * 3600)
            events.append(PatternEngine.Event(kind: .meal, time: meal))
        }
        let results = PatternEngine.run(nights: nights, events: events, days: [], calendar: cal)
        let r = results.first { $0.id == "late-meal-deep" }
        XCTAssertNotNil(r)
        XCTAssertGreaterThanOrEqual(r?.strength ?? 0, 4)
        XCTAssertEqual(r?.hitRate ?? 0, 1, accuracy: 0.001)
    }

    func testExperimentBeforeAndDuring() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let start = t0.addingTimeInterval(14 * 86400)
        var nights: [SleepNight] = []
        for i in 0..<28 {
            let bed: Date = t0.addingTimeInterval(Double(i) * 86400)
            let hrv: Double = i >= 14 ? 70 + Double(i % 3) : 55 + Double(i % 3)
            nights.append(SleepNight(inBed: bed, outOfBed: bed.addingTimeInterval(27000), stages: [], asleepMinutes: 420, efficiency: 0.9,
                                     latencyMinutes: 10, wakeups: 0, minutes: [:], rmssd: hrv, restingHR: 52, skinTemp: nil))
        }
        let e = Experiment(name: "No caffeine after 2 PM", metric: .hrv, start: start)
        let r = e.result(nights: nights)
        XCTAssertNotNil(r)
        XCTAssertGreaterThan(r?.delta ?? 0, 10)
    }
}

final class LiveOnlySleepTests: XCTestCase {
    func testSleepFromHeartRateAlone() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let live = syntheticDay(start: start).map {
            Epoch(start: $0.start, bpm: $0.bpm, rr: $0.rr, movement: nil, steps: 0, skinTemp: nil, motion: nil)
        }
        let night = try XCTUnwrap(SleepAnalyzer.analyze(live))
        XCTAssertEqual(night.liveOnly, true)
        XCTAssertGreaterThan(night.asleepMinutes / 60, 6.5)
        XCTAssertLessThan(night.asleepMinutes / 60, 8.8)
    }

    func testGapEndsTheNight() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var day = syntheticDay(start: start)
        // Remove 2 hours in the middle of the night (band off).
        let cutFrom = start.addingTimeInterval(7200 + 4 * 3600), cutTo = cutFrom.addingTimeInterval(7200)
        day.removeAll { $0.start >= cutFrom && $0.start < cutTo }
        let night = try XCTUnwrap(SleepAnalyzer.analyze(day))
        XCTAssertLessThan(night.asleepMinutes / 60, 5)
    }
}

final class CycleBaselineTests: XCTestCase {
    func testLutealNightsComparedWithLuteal() {
        let cal = Calendar(identifier: .gregorian)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let cycle = CycleModel(periodStarts: [t0, t0.addingTimeInterval(28 * 86400), t0.addingTimeInterval(56 * 86400)], calendar: cal)
        var nights: [SleepNight] = []
        for i in 0..<56 {
            let bed: Date = t0.addingTimeInterval(Double(i) * 86400 + 3600)
            let luteal: Bool = cycle.phase(on: bed) == .luteal
            let hrv: Double = luteal ? 50 + Double(i % 3) : 65 + Double(i % 3)
            nights.append(SleepNight(inBed: bed, outOfBed: bed.addingTimeInterval(27000), stages: [], asleepMinutes: 450, efficiency: 0.9,
                                     latencyMinutes: 5, wakeups: 0, minutes: [:], rmssd: hrv, restingHR: 52, skinTemp: nil))
        }
        let tonight = t0.addingTimeInterval(56 * 86400 + 25 * 86400)
        let aware = Baseline.cycleAware(history: nights, cycle: cycle, tonight: tonight)
        XCTAssertTrue(aware.matched)
        let night = SleepNight(inBed: tonight, outOfBed: tonight.addingTimeInterval(27000), stages: [], asleepMinutes: 450, efficiency: 0.9,
                               latencyMinutes: 5, wakeups: 0, minutes: [:], rmssd: 51, restingHR: 52, skinTemp: nil)
        let plain = RecoveryScore(night: night, baseline: Baseline(history: nights), sleepNeedHours: 8)!
        let matched = RecoveryScore(night: night, baseline: aware.baseline, sleepNeedHours: 8)!
        XCTAssertGreaterThan(matched.score, plain.score)
    }
}

final class WorkoutTests: XCTestCase {
    func testDetectsRunWithShortDip() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var e: [Epoch] = []
        for i in 0..<200 {
            let inRun = i >= 40 && i < 120 && !(i >= 80 && i < 84)
            let bpm: Double = inRun ? 155 : 70
            e.append(Epoch(start: t0.addingTimeInterval(Double(i) * 30), bpm: bpm, rr: [], movement: inRun ? 0.6 : 0.01,
                           steps: inRun ? 80 : 0, skinTemp: nil, motion: inRun ? .wake : .still))
        }
        let w = WorkoutDetector.detect(e, restingHR: 55, age: 30, female: false)
        XCTAssertEqual(w.count, 1)
        XCTAssertEqual(w.first?.minutes ?? 0, 40, accuracy: 1)
        XCTAssertEqual(w.first?.guess, "Run")
        XCTAssertGreaterThan(w.first?.strain ?? 0, 3)
    }

    private func day(_ shape: (Int) -> (bpm: Double, steps: Int, movement: Double)) -> [Epoch] {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        return (0..<240).map { i in
            let s = shape(i)
            return Epoch(start: t0.addingTimeInterval(Double(i) * 30), bpm: s.bpm, rr: [], movement: s.movement,
                         steps: s.steps, skinTemp: nil, motion: nil)
        }
    }

    /// A rest under 3 minutes in the middle of a session keeps it one activity.
    func testShortRestInsideStaysOneActivity() {
        let e = day { i in
            let on = (20..<100).contains(i) && !(58..<63).contains(i)
            return on ? (140, 40, 0.4) : (68, 0, 0.01)
        }
        let w = WorkoutDetector.detect(e, restingHR: 55, age: 30, female: false)
        XCTAssertEqual(w.count, 1)
        XCTAssertEqual(w.first?.minutes ?? 0, 40, accuracy: 1)
    }

    /// Moving about the house at a third of reserve isn't an activity.
    func testModerateEffortBelowHalfReserveIsNot() {
        let e = day { i in (20..<60).contains(i) ? (100, 15, 0.2) : (68, 0, 0.01) }
        XCTAssertTrue(WorkoutDetector.detect(e, restingHR: 55, age: 30, female: false).isEmpty)
    }

    /// Two bouts 6 minutes apart are one session; an 11-minute bout alone isn't an activity.
    func testJoinsCloseBoutsAndSkipsShortOnes() {
        let joined = day { i in ((20..<60).contains(i) || (72..<112).contains(i)) ? (140, 40, 0.4) : (68, 0, 0.01) }
        let w = WorkoutDetector.detect(joined, restingHR: 55, age: 30, female: false)
        XCTAssertEqual(w.count, 1)
        XCTAssertEqual(w.first?.minutes ?? 0, 46, accuracy: 1)
        let short = day { i in (20..<42).contains(i) ? (140, 40, 0.4) : (68, 0, 0.01) }
        XCTAssertTrue(WorkoutDetector.detect(short, restingHR: 55, age: 30, female: false).isEmpty)
    }

    /// 13 minutes walking about at just over half of reserve isn't
    /// an activity on WHOOP; the same 13 minutes held at 140 is.
    func testShortLightBoutIsNot() {
        let light = day { i in (20..<46).contains(i) ? ((i - 20) % 3 == 2 ? 112.0 : 131.0, 30, 0.3) : (68, 0, 0.01) }
        XCTAssertTrue(WorkoutDetector.detect(light, restingHR: 67, age: 23, female: false).isEmpty)
        let hard = day { i in (20..<46).contains(i) ? (140, 30, 0.3) : (68, 0, 0.01) }
        XCTAssertEqual(WorkoutDetector.detect(hard, restingHR: 67, age: 23, female: false).count, 1)
    }

    /// Two short walks with a quiet stop between them aren't an activity: neither is long
    /// enough. The same time walked through is. (Made-up numbers.)
    func testWalkStopWalkIsNot() {
        let stop = day { i in
            guard (20..<62).contains(i) else { return (75, 0, 0.01) }
            return (34..<44).contains(i) ? (100, 3, 0.05) : (145, 45, 0.3)
        }
        XCTAssertTrue(WorkoutDetector.detect(stop, restingHR: 60, age: 30, female: false).isEmpty)
        let walk = day { i in (20..<62).contains(i) ? (145, 45, 0.3) : (75, 0, 0.01) }
        XCTAssertEqual(WorkoutDetector.detect(walk, restingHR: 60, age: 30, female: false).count, 1)
    }

    /// Only the part that counts is kept: a short burst, a quiet stretch, then 15 minutes' effort.
    func testKeepsOnlyTheActivePart() {
        let e = day { i in
            if (20..<24).contains(i) || (36..<66).contains(i) { return (145, 45, 0.3) }
            return (75, 0, 0.01)
        }
        let w = WorkoutDetector.detect(e, restingHR: 60, age: 30, female: false)
        XCTAssertEqual(w.count, 1)
        XCTAssertEqual(w.first?.minutes ?? 0, 15, accuracy: 1)
    }

    /// Longer sessions keep their rests (lifting).
    func testLongSessionKeepsRests() {
        let e = day { i in
            guard (20..<100).contains(i) else { return (75, 0, 0.01) }
            return (i - 20) % 20 < 11 ? (150, 5, 0.3) : (95, 0, 0.02)
        }
        XCTAssertEqual(WorkoutDetector.detect(e, restingHR: 60, age: 30, female: false).count, 1)
    }

    /// Sitting still with a raised heart rate (stress, caffeine) isn't a workout.
    func testStillRaisedHeartRateIsNot() {
        let e = day { i in (20..<60).contains(i) ? (112, 0, 0.0) : (68, 0, 0.01) }
        XCTAssertTrue(WorkoutDetector.detect(e, restingHR: 55, age: 30, female: false).isEmpty)
    }
}

final class NapTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    /// Awake, `nap` epochs of sleep from epoch 120, then awake to `total`. `measured`: with the band's movement.
    private func afternoon(nap: Int, total: Int, measured: Bool = true) -> [Epoch] {
        (0..<total).map { i in
            let asleep = (120..<(120 + nap)).contains(i)
            return Epoch(start: t0.addingTimeInterval(Double(i) * 30), bpm: asleep ? 62 : 88, rr: [],
                         movement: measured ? (asleep ? 0.007 : 0.1) : nil, steps: 0, skinTemp: nil,
                         motion: measured ? (asleep ? .sleep : .wake) : nil)
        }
    }

    func testNapShownOnlyOnceOver() {
        XCTAssertTrue(NapDetector.finished(afternoon(nap: 180, total: 300)).isEmpty, "still going")
        XCTAssertTrue(NapDetector.finished(afternoon(nap: 180, total: 310)).isEmpty, "up for 5 minutes")
        XCTAssertEqual(NapDetector.finished(afternoon(nap: 180, total: 340)).count, 1)
    }

    /// Live beats carry no movement: sitting quietly must not read as a nap before the band's history comes.
    func testNoNapWithoutMovementData() {
        XCTAssertTrue(NapDetector.finished(afternoon(nap: 180, total: 400, measured: false)).isEmpty)
        XCTAssertTrue(NapDetector.all(afternoon(nap: 180, total: 400, measured: false)).isEmpty)
    }

    func testShortRestIsNoNap() {
        XCTAssertTrue(NapDetector.all(afternoon(nap: 70, total: 400)).isEmpty)
        XCTAssertEqual(NapDetector.all(afternoon(nap: 120, total: 400)).count, 1)
    }

    private func sleep(_ fromHour: Double, _ hours: Double) -> SleepNight {
        SleepNight(inBed: t0.addingTimeInterval(fromHour * 3600), outOfBed: t0.addingTimeInterval((fromHour + hours) * 3600),
                   stages: [], asleepMinutes: hours * 60, efficiency: 1, latencyMinutes: 0, wakeups: 0, minutes: [:],
                   rmssd: 50, restingHR: 60, skinTemp: nil)
    }

    /// A night, a long evening sleep the next day, then a longer one soon after (made-up times).
    func testLongSleepBeforeALongerOneIsANap() {
        let a = sleep(0, 7), b = sleep(24, 5), c = sleep(34, 7)
        XCTAssertEqual(MainSleep.split([a, b]).mains, [a, b], "17 hours apart: two nights")
        let s = MainSleep.split([a, b, c])
        XCTAssertEqual(s.mains, [a, c])
        XCTAssertEqual(s.naps, [b])
        // As a nap it comes off the need and leaves no debt.
        XCTAssertEqual(SleepDebt.hours(nights: [a], needHours: 5), 0, accuracy: 0.001)
        XCTAssertEqual(b.asNap.minutes, 300, accuracy: 0.01)
        XCTAssertTrue(MainSleep.split([]).mains.isEmpty)
    }
}

final class WearTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testGapsFindOffWristAndMissingTime() {
        var e: [Epoch] = []
        for i in 0..<60 {
            let cold: Bool = i >= 20 && i < 50
            e.append(Epoch(start: start.addingTimeInterval(Double(i) * 30), bpm: cold ? nil : 60, rr: [],
                           movement: 0, steps: 0, skinTemp: cold ? 24 : 33, motion: .still))
        }
        let end: Date = start.addingTimeInterval(3600)
        let gaps = Wear.gaps(e, from: start, to: end)
        XCTAssertEqual(gaps.count, 2)
        XCTAssertEqual(gaps[0].minutes, 15, accuracy: 0.01)
        XCTAssertEqual(gaps[1].minutes, 30, accuracy: 0.01)
        XCTAssertEqual(Wear.wornMinutes(e, from: start, to: end), 15, accuracy: 0.01)
    }

    func testPatchyNightIsMarkedAndNotScored() {
        let good = syntheticDay(start: start)
        let goodNight = SleepAnalyzer.analyze(good)
        XCTAssertNotNil(goodNight)
        XCTAssertFalse(goodNight!.lowQuality)

        var patchy = good
        for i in patchy.indices where i >= 240 && i % 5 < 2 { patchy[i].bpm = nil; patchy[i].skinTemp = 24 }
        guard let night = SleepAnalyzer.analyze(patchy) else { return XCTFail("no night") }
        XCTAssertTrue(night.lowQuality)
        XCTAssertNotNil(night.qualityNote)

        let history: [SleepNight] = (0..<5).compactMap { d in
            SleepAnalyzer.analyze(syntheticDay(start: start.addingTimeInterval(Double(d - 6) * 86400)))
        }
        let base = Baseline(history: history + [night])
        XCTAssertEqual(base.nights, history.count)
        XCTAssertNil(RecoveryScore(night: night, baseline: base, sleepNeedHours: 8))
    }
}

final class ReplayTests: XCTestCase {
    func testBinaryLogRoundTripsAndDecodes() {
        let t0: UInt32 = 1_800_000_000
        var entries: [RawLogEntry] = []
        for i in 0..<30 {
            let frame: [UInt8] = r18(unix: t0 + UInt32(i), hr: 55, rr: [1100, 1110])
            // Split each frame in two chunks, like BLE notifications.
            let cut = 50
            let when = Date(timeIntervalSince1970: Double(t0) + Double(i))
            entries.append(RawLogEntry(time: when, channel: 5, bytes: Array(frame[0..<cut])))
            entries.append(RawLogEntry(time: when, channel: 5, bytes: Array(frame[cut...])))
        }
        entries.append(RawLogEntry(time: Date(timeIntervalSince1970: Double(t0) + 40), channel: RawLog.standardHR, bytes: [0x00, 60]))
        let data = RawLog.encode(entries)
        let back = RawLog.decode(data)
        XCTAssertEqual(back, entries)

        let r = Replay.run(data)
        XCTAssertEqual(r.frames, 30)
        XCTAssertEqual(r.framesByType[47], 30)
        XCTAssertEqual(r.records.count, 30)
        XCTAssertEqual(r.beats, 1)
        XCTAssertEqual(r.badFrames, 0)
        XCTAssertFalse(r.summary.isEmpty)
    }

    func testHexCaptureAndUnknownLayout() {
        let known: [UInt8] = r18(unix: 1_800_000_000, hr: 60)
        let other: [UInt8] = testFrame(type: 47, seq: 24, payload: [UInt8](repeating: 0, count: 120))
        func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined() }
        let text = "12:00:01 notify: \(hex(known))\n12:00:02 notify: \(hex(other))\n"
        let r = Replay.run(Data(text.utf8))
        XCTAssertEqual(r.frames, 2)
        XCTAssertEqual(r.records.count, 1)
        XCTAssertEqual(r.unknownLayouts[24], 1)
    }
}

final class ComparisonTests: XCTestCase {
    func testRowsMatchByWakeDayAndAgreementIsComputed() {
        let cal = Calendar(identifier: .gregorian)
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        var whoop: [WhoopDay] = []
        var recs: [(day: Date, score: Int)] = []
        for i in 0..<6 {
            let wake: Date = base.addingTimeInterval(Double(i) * 86400)
            var w = WhoopDay(cycleStart: wake.addingTimeInterval(-86400))
            w.wakeOnset = wake
            w.recovery = Double(50 + i * 5)
            w.hrv = Double(60 + i)
            whoop.append(w)
            recs.append((day: wake, score: 52 + i * 5))
        }
        let rows = WhoopComparison.rows(whoop: whoop, nights: [], recoveries: recs, days: [], calendar: cal)
        XCTAssertEqual(rows.count, 6)
        let agree = WhoopComparison.agreement(rows)
        XCTAssertEqual(agree.count, 1)
        let rec: MetricAgreement = agree[0]
        XCTAssertEqual(rec.metric, "Recovery")
        XCTAssertEqual(rec.meanDiff, 2, accuracy: 0.001)
        XCTAssertEqual(rec.correlation ?? 0, 1, accuracy: 0.001)
    }
}

final class AppleHealthImportTests: XCTestCase {
    func testParsesSleepStepsAndPicksOneSource() throws {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <HealthData locale="en_SA">
         <Record type="HKCategoryTypeIdentifierSleepAnalysis" sourceName="Watch" startDate="2026-11-20 23:00:00 +0300" endDate="2026-11-20 23:20:00 +0300" value="HKCategoryValueSleepAnalysisAwake"/>
         <Record type="HKCategoryTypeIdentifierSleepAnalysis" sourceName="Watch" startDate="2026-11-20 23:20:00 +0300" endDate="2026-11-21 02:00:00 +0300" value="HKCategoryValueSleepAnalysisAsleepCore"/>
         <Record type="HKCategoryTypeIdentifierSleepAnalysis" sourceName="Watch" startDate="2026-11-21 02:00:00 +0300" endDate="2026-11-21 03:00:00 +0300" value="HKCategoryValueSleepAnalysisAsleepDeep"/>
         <Record type="HKCategoryTypeIdentifierSleepAnalysis" sourceName="Watch" startDate="2026-11-21 03:00:00 +0300" endDate="2026-11-21 06:00:00 +0300" value="HKCategoryValueSleepAnalysisAsleepREM"/>
         <Record type="HKCategoryTypeIdentifierSleepAnalysis" sourceName="iPhone" startDate="2026-11-20 23:30:00 +0300" endDate="2026-11-21 03:00:00 +0300" value="HKCategoryValueSleepAnalysisAsleepUnspecified"/>
         <Record type="HKQuantityTypeIdentifierStepCount" sourceName="iPhone" unit="count" startDate="2026-11-21 10:00:00 +0300" endDate="2026-11-21 10:10:00 +0300" value="1000"/>
         <Record type="HKQuantityTypeIdentifierStepCount" sourceName="Watch" unit="count" startDate="2026-11-21 10:00:00 +0300" endDate="2026-11-21 10:10:00 +0300" value="1200"/>
         <Record type="HKQuantityTypeIdentifierRestingHeartRate" sourceName="Watch" unit="count/min" startDate="2026-11-21 08:00:00 +0300" endDate="2026-11-21 08:00:00 +0300" value="58"/>
         <Record type="HKQuantityTypeIdentifierHeartRate" sourceName="Watch" unit="count/min" startDate="2026-11-21 08:00:00 +0300" endDate="2026-11-21 08:00:00 +0300" value="70"/>
        </HealthData>
        """
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let r = try AppleHealthExport.parse(Data(xml.utf8), calendar: cal)
        XCTAssertEqual(r.recordsRead, 8)
        XCTAssertEqual(r.nights.count, 1)
        let n: SleepNight = r.nights[0]
        XCTAssertEqual(n.source, "apple")
        XCTAssertEqual(n.asleepMinutes, 400, accuracy: 0.5)
        XCTAssertEqual(n.minutes[.deep] ?? 0, 60, accuracy: 0.5)
        XCTAssertEqual(n.latencyMinutes, 20, accuracy: 0.5)
        XCTAssertEqual(r.days.count, 1)
        XCTAssertEqual(r.days[0].steps ?? 0, 1200, accuracy: 0.1)
        XCTAssertEqual(r.days[0].restingHR ?? 0, 58, accuracy: 0.1)
    }

    func testRejectsOtherXML() {
        XCTAssertThrowsError(try AppleHealthExport.parse(Data("<foo/>".utf8)))
    }
}

final class BakeoffTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testScreenshotReplyParsesAndScores() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        let wake: Date = cal.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 7))!
        let reply = """
        Here you go: {"segments":[{"stage":"awake","start":"23:10","end":"23:30"},{"stage":"light","start":"23:30","end":"01:00"},
        {"stage":"SWS","start":"01:00","end":"02:00"},{"stage":"rem","start":"02:00","end":"04:00"},{"stage":"light","start":"04:00","end":"06:40"}]}
        """
        guard let ref = ReferenceStages.parse(reply, wakeDay: wake, calendar: cal) else { return XCTFail("no parse") }
        XCTAssertEqual(ref.segments.count, 5)
        XCTAssertEqual(ref.asleepMinutes, 430, accuracy: 0.1)
        XCTAssertEqual(ref.minutes(.deep), 60, accuracy: 0.1)
        XCTAssertTrue(ref.start! < cal.startOfDay(for: wake))
    }

    func testKappaIsOneForIdenticalAndLowForShuffled() {
        let a: [SleepStage] = (0..<200).map { i in SleepStage.allCases[(i / 10) % 4] }
        let same = StageAgreement.score(a.map { ($0, $0) })
        XCTAssertEqual(same?.agreement ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(same?.kappa ?? 0, 1, accuracy: 0.001)
        let shifted = StageAgreement.score(zip(a, a.dropFirst(20) + a.prefix(20)).map { ($0, $1) })
        XCTAssertLessThan(shifted?.kappa ?? 1, 0.2)
    }

    func testEveryMetricGetsABoardAndWateenScores() {
        var nights: [BakeoffNight] = []
        var refs: [Date: ReferenceDay] = [:]
        let cal = Calendar(identifier: .gregorian)
        for d in 0..<5 {
            let s: Date = start.addingTimeInterval(Double(d) * 86400)
            let epochs = syntheticDay(start: s)
            guard let n = SleepAnalyzer.analyze(epochs) else { return XCTFail("no night") }
            let day = cal.startOfDay(for: n.outOfBed)
            nights.append(BakeoffNight(wakeDay: day, sleepWindow: epochs, dayEpochs: Array(epochs.suffix(120))))
            refs[day] = ReferenceDay(wakeDay: day, values: [.hrv: 50, .restingHR: 52, .sleepTime: 420, .strain: 5])
        }
        let profile = BakeoffProfile(age: 30, female: false, weightKg: 75, heightCm: 178)
        let boards = Bakeoff.run(nights: nights, references: refs, profile: profile, needHours: 8, calendar: cal)
        XCTAssertEqual(boards.count, BakeoffMetric.allCases.count)
        let sleep = boards.first { $0.metric == .sleepTime }!
        XCTAssertEqual(sleep.versions.first?.pairs, 5)
        let hrv = boards.first { $0.metric == .hrv }!
        XCTAssertGreaterThan(hrv.versions.first?.pairs ?? 0, 0)
        XCTAssertNil(hrv.winner)
        XCTAssertEqual(hrv.inUse(manual: nil)?.id, "hrv.wateen.1")
        XCTAssertEqual(hrv.inUse(manual: "hrv.median5.1")?.id, "hrv.median5.1")
    }

    func testStrainMethodsRankHardDayAboveEasyDay() {
        func day(_ hr: Double) -> [Epoch] {
            (0..<240).map { Epoch(start: start.addingTimeInterval(Double($0) * 30), bpm: hr, rr: [], movement: 0.3,
                                  steps: 2, skinTemp: nil, motion: .wake) }
        }
        for (info, fn) in StrainMethods.all {
            let easy = fn(day(70), 55, 30, false) ?? 0
            let hard = fn(day(165), 55, 30, false) ?? 0
            XCTAssertGreaterThan(hard, easy, info.id)
        }
    }
}

final class WhoopExtrasTests: XCTestCase {
    func testNapsDebtPerformanceAndZonesAreImported() throws {
        let sleeps = """
        Cycle start time,Sleep onset,Wake onset,Sleep performance %,Asleep duration (min),Sleep need (min),Sleep debt (min),Nap
        2026-12-07 07:00:00,2026-12-07 23:00:00,2026-12-08 07:00:00,88,420,480,35,false
        2026-12-08 07:00:00,2026-12-08 14:00:00,2026-12-08 14:30:00,,25,,,true
        """
        let workouts = """
        Workout start time,Workout end time,Duration (min),Activity name,Activity Strain,HR Zone 1 %,HR Zone 2 %,HR Zone 3 %,HR Zone 4 %,HR Zone 5 %
        2026-12-08 18:00:00,2026-12-08 19:00:00,60,Padel,12.5,10,20,40,20,10
        """
        let imp = try WhoopExport.parse(files: ["sleeps.csv": Data(sleeps.utf8), "workouts.csv": Data(workouts.utf8)])
        XCTAssertEqual(imp.naps?.count, 1)
        XCTAssertEqual(imp.days.count, 1)
        XCTAssertEqual(imp.days[0].sleepDebtMin, 35)
        XCTAssertEqual(imp.days[0].sleepPerformance, 88)
        let z: [Double] = imp.workouts[0].zoneMinutes ?? []
        XCTAssertEqual(z, [6, 12, 24, 12, 6])
        let refs = ReferenceDay.from(whoop: imp)
        XCTAssertTrue(refs.contains { $0.values[.sleepDebt] == 35 })
        XCTAssertTrue(refs.contains { !$0.workouts.isEmpty })
    }
}

final class ZipWriterTests: XCTestCase {
    func testRoundTripThroughReader() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wateen-test-\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: url) }
        let w = try ZipWriter(url: url)
        try w.add(name: "a.json", data: Data("{\"x\":1}".utf8))
        try w.add(name: "band/records-20261206.bin", data: Data([1, 2, 3, 4, 5]))
        try w.finish()
        let files = try ZipReader.files(in: Data(contentsOf: url))
        XCTAssertEqual(files["a.json"], Data("{\"x\":1}".utf8))
        XCTAssertEqual(files["band/records-20261206.bin"], Data([1, 2, 3, 4, 5]))
        XCTAssertEqual(ZipWriter.crc32(Data("123456789".utf8)), 0xCBF4_3926)
    }
}
