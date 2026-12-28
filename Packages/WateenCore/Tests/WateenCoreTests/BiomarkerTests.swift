import XCTest
@testable import WateenCore

final class BiomarkerTests: XCTestCase {
    /// The same cases as BiomarkerTest.kt.
    func testNames() {
        XCTAssertEqual(Biomarker.all.count, 131)
        XCTAssertEqual(Set(Biomarker.all.map(\.name)).count, 131)
        for b in Biomarker.all { XCTAssertEqual(Biomarker.matching(b.name)?.name, b.name) }
        let cases: [(String, String, String?)] = [
            ("Vitamin D (25-OH)", "ng/mL", "Vitamin D (25-OH)"), ("25-Hydroxyvitamin D", "", "Vitamin D (25-OH)"), ("TSH", "mIU/L", "Thyroid Stimulating Hormone (TSH)"),
            ("LDL cholesterol", "", "LDL Cholesterol"), ("HDL-C", "", "HDL Cholesterol"), ("ALT (SGPT)", "U/L", "Alanine Aminotransferase (ALT)"),
            ("HbA1c", "%", "Hemoglobin A1c (HbA1c)"), ("Hemoglobin", "g/dL", "Hemoglobin"), ("Lymphocytes", "%", "Lymphocyte %"), ("Lymphocytes", "10^9/L", "Lymphocytes"),
            ("Bilirubin (Direct)", "", "Bilirubin, Direct"), ("Bilirubin (Indirect)", "", nil), ("Glucose (urine)", "", nil), ("Glucose (Fasting)", "", "Glucose"),
            ("Anti-Mullerian Hormone", "", "Anti-Müllerian Hormone (AMH)"), ("Testosterone (Free)", "", "Free Testosterone"), ("Something else", "", nil), ("", "%", nil), ("(TSH)", "", "Thyroid Stimulating Hormone (TSH)"),
        ]
        for (name, unit, want) in cases { XCTAssertEqual(Biomarker.matching(name, unit: unit)?.name, want, name) }
    }

    func testTypicalHighStress() {
        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        func day(_ high: Int, _ low: Int) -> [StressPoint] { (0..<(high + low)).map { StressPoint(time: t0.addingTimeInterval(Double($0) * 60), value: $0 < high ? 2.4 : 0.5, active: false) } }
        XCTAssertNil(StressMonitor.typicalHigh([]))
        XCTAssertNil(StressMonitor.typicalHigh([day(10, 50)]))
        XCTAssertNil(StressMonitor.typicalHigh([day(10, 50), day(5, 5)]))
        XCTAssertEqual(StressMonitor.typicalHigh([day(10, 50), day(30, 50), day(5, 5)])!, 20, accuracy: 1e-9)
    }
}
