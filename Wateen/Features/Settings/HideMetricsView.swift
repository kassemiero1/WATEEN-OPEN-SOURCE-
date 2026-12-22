import SwiftUI

// MARK: - Hide metrics (WHOOP-139)
//
// Three switches, as WHOOP has them: hide Recovery and Sleep from Home, hide Weight and
// body composition from Home, hide Wateen Age (WHOOP's Healthspan). Hiding only changes
// what is shown: nothing stops being measured or worked out, and the pages still open.

enum HiddenMetrics {
    static let recoveryKey = "hide.recoverySleep"
    static let weightKey = "hide.weightBody"
    static let ageKey = "hide.wateenAge"

    static var recoverySleep: Bool { UserDefaults.standard.bool(forKey: recoveryKey) }
    static var weight: Bool { UserDefaults.standard.bool(forKey: weightKey) }
    static var age: Bool { UserDefaults.standard.bool(forKey: ageKey) }

    /// Dashboard rows each switch takes off Home.
    static func hides(_ m: DashMetric, recoverySleep: Bool, weight: Bool) -> Bool {
        switch m {
        case .recovery, .strainRecoveryChart, .hoursOfSleep, .restorativePct, .restorativeHours, .sleepConsistency,
             .sleepEfficiency, .sleepNeeded, .sleepPerformance, .timeInBed, .sleepDebt:
            recoverySleep
        case .weight: weight
        default: false
        }
    }
}

struct HideMetricsView: View {
    @AppStorage(HiddenMetrics.recoveryKey) private var recoverySleep = false
    @AppStorage(HiddenMetrics.weightKey) private var weight = false
    @AppStorage(HiddenMetrics.ageKey) private var age = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                row("Hide recovery & sleep", $recoverySleep,
                    "This setting hides your Recovery, Sleep score and the sleep metrics on My Dashboard from Home, so a low number doesn't set your expectations on a day you need to perform. You can still open them from the Health tab.")
                row("Hide weight & body composition", $weight,
                    "This setting hides your Weight from Home.")
                row("Hide Wateen Age", $age,
                    "This setting hides your Wateen Age and pace of aging. Its card leaves the Health tab.")
            }
            .padding(.horizontal, 20)
            .padding(.top, 26)
        }
        .whoopPage()
        .navigationTitle(tr("Hide metrics"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ title: String, _ isOn: Binding<Bool>, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle(isOn: isOn) { Text(tr(title)).homeCaps(14) }
                .tint(Palette.recoveryHigh)
            Text(tr(note)).font(.w(15)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
