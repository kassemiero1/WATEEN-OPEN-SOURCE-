package com.wateen.shared

import com.wateen.shared.health.StressMonitor
import com.wateen.shared.health.StressPoint
import com.wateen.shared.labs.Biomarker
import com.wateen.shared.time.Moment
import kotlin.test.*

class BiomarkerTest {
    /** The same cases as BiomarkerTests.swift. */
    @Test fun names() {
        assertEquals(131, Biomarker.all.size)
        assertEquals(131, Biomarker.all.map { it.name }.toSet().size)
        for (b in Biomarker.all) assertEquals(b.name, Biomarker.matching(b.name)?.name)
        for ((name, unit, want) in listOf(
            Triple("Vitamin D (25-OH)", "ng/mL", "Vitamin D (25-OH)"), Triple("25-Hydroxyvitamin D", "", "Vitamin D (25-OH)"), Triple("TSH", "mIU/L", "Thyroid Stimulating Hormone (TSH)"),
            Triple("LDL cholesterol", "", "LDL Cholesterol"), Triple("HDL-C", "", "HDL Cholesterol"), Triple("ALT (SGPT)", "U/L", "Alanine Aminotransferase (ALT)"),
            Triple("HbA1c", "%", "Hemoglobin A1c (HbA1c)"), Triple("Hemoglobin", "g/dL", "Hemoglobin"), Triple("Lymphocytes", "%", "Lymphocyte %"), Triple("Lymphocytes", "10^9/L", "Lymphocytes"),
            Triple("Bilirubin (Direct)", "", "Bilirubin, Direct"), Triple("Bilirubin (Indirect)", "", null), Triple("Glucose (urine)", "", null), Triple("Glucose (Fasting)", "", "Glucose"),
            Triple("Anti-Mullerian Hormone", "", "Anti-Müllerian Hormone (AMH)"), Triple("Testosterone (Free)", "", "Free Testosterone"), Triple("Something else", "", null), Triple("", "%", null), Triple("(TSH)", "", "Thyroid Stimulating Hormone (TSH)"),
        )) assertEquals(want, Biomarker.matching(name, unit)?.name, name)
    }

    @Test fun typicalHighStress() {
        fun day(high: Int, low: Int) = List(high + low) { StressPoint(Moment(1.7e9 + it * 60), if (it < high) 2.4 else 0.5, false) }
        assertNull(StressMonitor.typicalHigh(emptyList()))
        assertNull(StressMonitor.typicalHigh(listOf(day(10, 50))))
        assertNull(StressMonitor.typicalHigh(listOf(day(10, 50), day(5, 5))))
        assertEquals(20.0, StressMonitor.typicalHigh(listOf(day(10, 50), day(30, 50), day(5, 5)))!!, 1e-9)
    }
}
