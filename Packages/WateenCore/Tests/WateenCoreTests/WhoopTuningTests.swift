import XCTest
@testable import WateenCore

final class WhoopTuningTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    /// The median gap between two sets of nights (made-up numbers).
    func testBreathingOffsetIsTheMedianGap() {
        let band = [14.0, 14.2, 14.4, 14.6, 14.8, 15.0, 15.2, 15.4, 15.6, 15.8]
        let whoop = [14.3, 14.7, 14.8, 15.2, 15.3, 15.2, 15.3, 15.9, 16.0, 16.1]
        XCTAssertEqual(WhoopTuningFit.breathingOffset(band: band, whoop: whoop)!, 0.4, accuracy: 1e-9)
        XCTAssertEqual(WhoopTuning.standard.breathingOffset, 0, accuracy: 1e-9)
        // Too few nights: none fitted, the standard stays.
        XCTAssertNil(WhoopTuningFit.breathingOffset(band: [17, 17], whoop: [18, 18]))
        // Kept within ±1.5.
        XCTAssertEqual(WhoopTuningFit.breathingOffset(band: [10, 10, 10], whoop: [18, 18, 18])!, 1.5, accuracy: 1e-9)
        var c = WhoopTuning.standard
        c.breathingFit = 0.3
        XCTAssertEqual(c.breathingOffset, 0.3, accuracy: 1e-9)
        // A tuning saved before the breathing fit still loads, with the standard offset.
        var old = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(WhoopTuning.standard)) as! [String: Any]
        old["breathingFit"] = nil; old["breathingPairs"] = nil
        let back = try! JSONDecoder().decode(WhoopTuning.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertEqual(back.breathingOffset, 0, accuracy: 1e-9)
    }

    func testStandardValues() {
        let s = WhoopTuning.standard
        // Strain 3.39 + 5.46 ln(1 + 0.027 load), recovery 0.30 / 0.30 / 0.50 / 0.30.
        XCTAssertEqual(s.strain(load: 200), 13.525, accuracy: 0.001)
        for l in [0.01, 1, 5.41, 5.43, 123, 900] { XCTAssertEqual(s.load(forStrain: s.strain(load: l)), l, accuracy: 1e-6) }
        // From 0 up without a jump or a kink where the two parts meet.
        XCTAssertEqual(s.strain(load: 0), 0)
        XCTAssertEqual(s.load(forStrain: 0), 0)
        let edge = WhoopTuning.lightestLoad, step = 1e-4
        XCTAssertEqual(s.strain(load: edge - 1e-9), s.strain(load: edge), accuracy: 1e-6)
        XCTAssertEqual((s.strain(load: edge) - s.strain(load: edge - step)) / step, (s.strain(load: edge + step) - s.strain(load: edge)) / step, accuracy: 1e-3)
        // Sleep, the S-curve: 71 / (1 + e^(-8.35 (share - 0.449))) + 0.19 r + 0.37 e - 33.8.
        XCTAssertEqual(s.sleepScore(hours: 100, regularity: 100, efficiency: 90), 88.79, accuracy: 0.01)
        XCTAssertEqual(s.sleepScore(hours: 76, regularity: 20, efficiency: 80), 65.68, accuracy: 0.01)
        // No consistency yet: 45 stands in.
        XCTAssertEqual(s.sleepScore(hours: 38, regularity: nil, efficiency: 90), 33.60, accuracy: 0.01)
        // Over the need counts as the need.
        XCTAssertEqual(s.sleepScore(hours: 130, regularity: 40, efficiency: 95), s.sleepScore(hours: 100, regularity: 40, efficiency: 95), accuracy: 1e-9)
        XCTAssertEqual(s.sleepScore(hours: 75, regularity: 30, efficiency: 95), 72.73, accuracy: 0.01)
        // Recovery's S-curve: a normal day 58.7, blend 0.5 -> 69.0.
        XCTAssertEqual(s.recovery(hrvZ: 0, rhrZ: 0, sleepPerformance: 70, breathingZ: nil), 58.66, accuracy: 0.01)
        XCTAssertEqual(s.recovery(hrvZ: 1, rhrZ: 0, sleepPerformance: 85, breathingZ: 1), RecoveryScore.curve(0.3 + 0.5 - 0.3), accuracy: 0.001)
        XCTAssertEqual(RecoveryScore.curve(0.5), 69.0, accuracy: 0.1)
        XCTAssertEqual(RecoveryScore.blend(forScore: RecoveryScore.curve(-1.2)), -1.2, accuracy: 1e-9)
        XCTAssertEqual(s, WhoopTuning())
        let back = try! JSONDecoder().decode(WhoopTuning.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.fingerprint, s.fingerprint)
    }

    func testStrainFitsTheExportAndNeedsSixPoints() {
        var truth = WhoopTuning.standard
        truth.strainStart = 2.9; truth.strainRise = 5.0
        let loads: [Double] = [10, 20, 35, 60, 150, 260, 320, 360, 570]
        let pts = loads.map { WhoopTuningFit.StrainPoint(load: $0, whoop: truth.strain(load: $0)) }
        let fitted = WhoopTuningFit.fit(days: [], naps: [], strain: pts)
        for t in loads { XCTAssertEqual(fitted.strain(load: t), truth.strain(load: t), accuracy: 0.35) }
        XCTAssertEqual(fitted.strainPoints, loads.count)
        XCTAssertEqual(fitted.strainErr.count, 2)
        XCTAssertLessThan(fitted.strainErr[1], fitted.strainErr[0])
        // Too few points: the standard curve stays.
        XCTAssertEqual(WhoopTuningFit.fit(days: [], naps: [], strain: Array(pts.prefix(5))), .standard)
    }

    func testNeedBaselineFromTheExport() {
        var days: [WhoopDay] = []
        let strains: [Double] = [10, 9.5, 12.5, 11, 8, 13]
        for i in 0..<6 {
            var d = WhoopDay(cycleStart: t0.addingTimeInterval(Double(i) * 86400))
            d.sleepOnset = d.cycleStart
            d.wakeOnset = d.cycleStart.addingTimeInterval(8 * 3600)
            d.strain = strains[i]
            if i > 0 {
                let debt = i.isMultiple(of: 2) ? 0.0 : 120
                d.sleepDebtMin = debt
                d.sleepNeedMin = 470 + debt + SleepNeed.strainHours(strains[i - 1]) * 60
            }
            days.append(d)
        }
        // A 90-minute nap before night 3 took 90 minutes off its need.
        days[3].sleepNeedMin! -= 90
        let nap = WhoopNap(onset: days[2].wakeOnset!.addingTimeInterval(6 * 3600), wake: nil, asleepMin: 90,
                           inBedMin: nil, lightMin: nil, deepMin: nil, remMin: nil, awakeMin: nil)
        let c = WhoopTuningFit.fit(days: days, naps: [nap], strain: [])
        XCTAssertEqual(try XCTUnwrap(c.sleepBaseHours) * 60, 470, accuracy: 1)
        XCTAssertEqual(c.needPoints, 5)
    }

    func testNeedBaselineFollowsTheNewestNights() {
        let days = (0..<13).map { i -> WhoopDay in
            var d = WhoopDay(cycleStart: t0.addingTimeInterval(Double(i) * 86400))
            d.sleepOnset = d.cycleStart; d.wakeOnset = d.cycleStart.addingTimeInterval(8 * 3600)
            d.sleepDebtMin = 0; d.sleepNeedMin = i < 8 ? 460 : 480
            return d
        }
        XCTAssertEqual(try XCTUnwrap(WhoopTuningFit.fit(days: days, naps: [], strain: []).sleepBaseHours) * 60, 480, accuracy: 0.6)
    }

    /// Whoop mornings from known weights; `truth` nil: the standard ones.
    func recoveryDays(_ truth: WhoopTuning) -> [WhoopDay] {
        var days: [WhoopDay] = []
        let hrv: [Double] = [50, 55, 48, 60, 45, 52, 58, 41, 63, 49, 54, 47, 57, 44, 51]
        let rhr: [Double] = [62, 61, 64, 60, 66, 63, 61, 67, 59, 64, 62, 65, 60, 66, 63]
        let perf: [Double] = [70, 80, 60, 90, 50, 75, 85, 45, 95, 65, 78, 55, 88, 52, 72]
        let resp: [Double] = [15, 15.4, 14.8, 15.9, 14.6, 15.2, 15.6, 14.5, 16, 15.1, 14.9, 15.7, 15.3, 14.7, 15.5]
        for i in hrv.indices {
            var d = WhoopDay(cycleStart: t0.addingTimeInterval(Double(i) * 86400))
            d.hrv = hrv[i]; d.restingHR = rhr[i]; d.sleepPerformance = perf[i]; d.respiratoryRate = resp[i]
            days.append(d)
        }
        // Score each morning from the same z-scores the fit sees.
        for r in WhoopTuningFit.recoveryRows(days.map { var d = $0; d.recovery = 50; return d }).enumerated() {
            let i = r.offset + 3
            days[i].recovery = min(99, max(1, truth.recovery(hrvZ: r.element.hrvZ, rhrZ: r.element.rhrZ,
                                                             sleepPerformance: r.element.perf, breathingZ: r.element.breathingZ)))
        }
        return days
    }

    func testRecoveryKeepsTheStandardWithoutBetterEvidence() {
        // Whoop recovery that the standard weights already explain: nothing to gain, nothing changes.
        let c = WhoopTuningFit.fit(days: recoveryDays(.standard), naps: [], strain: [])
        XCTAssertEqual(c.wHRV, WhoopTuning.standard.wHRV)
        XCTAssertEqual(c.recoveryPoints, 0)
    }

    func testRecoveryMovesTowardTheExport() {
        var truth = WhoopTuning.standard
        truth.wHRV = 0.5; truth.wSleep = 0.7; truth.wBreathing = 0.1
        let c = WhoopTuningFit.fit(days: recoveryDays(truth), naps: [], strain: [])
        XCTAssertEqual(c.recoveryPoints, 12)
        XCTAssertGreaterThan(c.wHRV, WhoopTuning.standard.wHRV)
        XCTAssertGreaterThan(c.wSleep, WhoopTuning.standard.wSleep)
        XCTAssertLessThan(c.recoveryErr[1], c.recoveryErr[0])
    }

    /// WHOOP reading higher than the standard on a normal day moves the curve's middle.
    func testRecoveryLevelIsFitted() {
        var truth = WhoopTuning.standard
        truth.recoveryMiddle = 0.8
        let c = WhoopTuningFit.fit(days: recoveryDays(truth), naps: [], strain: [])
        XCTAssertEqual(try XCTUnwrap(c.recoveryMiddle), 0.74, accuracy: 0.04)
        XCTAssertEqual(c.wHRV, WhoopTuning.standard.wHRV, accuracy: 0.03)
        XCTAssertNotEqual(c.fingerprint, WhoopTuning.standard.fingerprint)
        // A tuning saved before it was fitted keeps the standard middle.
        var old = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(c)) as! [String: Any]
        old["recoveryMiddle"] = nil
        let back = try! JSONDecoder().decode(WhoopTuning.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertEqual(back.recovery(hrvZ: 0, rhrZ: 0, sleepPerformance: 70, breathingZ: nil), 58.66, accuracy: 0.01)
    }

    /// A tuning saved with the old sleep weights still loads, and scores sleep on the S-curve.
    func testOldSavedTuningUsesTheSleepCurve() {
        var old = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(WhoopTuning.standard)) as! [String: Any]
        old["hoursFull"] = nil; old["wHours"] = 0.59; old["wRegularity"] = 0.32; old["wEfficiency"] = 0.09
        let back = try! JSONDecoder().decode(WhoopTuning.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertNil(back.hoursFull)
        XCTAssertEqual(back.sleepScore(hours: 100, regularity: 50, efficiency: 90), 79.29, accuracy: 0.01)
        XCTAssertEqual(back.sleepScore(hours: 100, regularity: nil, efficiency: 90), 78.34, accuracy: 0.01)
    }

    func testSleepIsOnlyScoredFromTheExport() {
        var truth = WhoopTuning.standard
        truth.hoursFull = 0.9; truth.wHours = 0.7; truth.wRegularity = 0.2; truth.wEfficiency = 0.1
        let rows: [(Double, Double, Double)] = [(43, 49, 88), (100, 26, 91), (80, 60, 85), (95, 75, 93), (60, 30, 80),
                                                (70, 90, 95), (100, 80, 97), (55, 40, 82), (88, 20, 90)]
        let days = rows.enumerated().map { i, r -> WhoopDay in
            var d = WhoopDay(cycleStart: t0.addingTimeInterval(Double(i) * 86400))
            d.sleepNeedMin = 480; d.asleepMin = 4.8 * r.0; d.sleepConsistency = r.1; d.efficiency = r.2
            d.sleepPerformance = truth.sleepScore(hours: r.0, regularity: r.1, efficiency: r.2)
            return d
        }
        let c = WhoopTuningFit.fit(days: days, naps: [], strain: [])
        XCTAssertEqual(c.sleepPoints, rows.count)
        XCTAssertEqual(c.sleepErr.count, 2)
        XCTAssertEqual(c.sleepErr[0], c.sleepErr[1])
        XCTAssertEqual(c.wHours, WhoopTuning.standard.wHours)
        XCTAssertEqual(c.hoursFull, WhoopTuning.standard.hoursFull)
    }

    func testSolve() {
        let x = try! XCTUnwrap(WhoopTuningFit.solve([[2, 1], [1, 3]], [5, 10]))
        XCTAssertEqual(x[0], 1, accuracy: 1e-9)
        XCTAssertEqual(x[1], 3, accuracy: 1e-9)
        XCTAssertNil(WhoopTuningFit.solve([[1, 2], [2, 4]], [1, 2]))
    }
}
