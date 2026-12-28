import SwiftUI
import WateenCore

/// Wateen's numbers next to Whoop's, day by day, for the membership month.
/// Whoop's side comes from a Whoop data export (Settings > Import from Whoop).
struct ComparisonView: View {
    @State private var rows: [CompareRow] = []
    @State private var agreement: [MetricAgreement] = []
    @State private var hasImport = false

    var body: some View {
        List {
            Section {
                Text("During your Whoop month both apps read the same nights. Export your data from Whoop, import it here, and see how close Wateen gets. Differences help tune the algorithms.")
                    .font(.w(.footnote)).foregroundStyle(.wText2)
                if !hasImport {
                    NavigationLink("Import from Whoop") { WhoopImportView() }
                }
            }
            if hasImport && rows.isEmpty {
                Section {
                    Text("No days to compare yet. You need nights that Wateen measured itself on the same days as the Whoop export. Export from Whoop again near the end of the month.")
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                }
            }
            if !agreement.isEmpty {
                Section("How close") {
                    ForEach(agreement) { a in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(tr(a.metric)).font(.w(.subheadline, .semibold))
                                Spacer()
                                Text(tr(a.pairs == 1 ? "%lld day" : "%lld days", a.pairs)).font(.w(.caption)).foregroundStyle(.wText2)
                            }
                            Text(detail(a)).font(.w(.caption)).foregroundStyle(.wText2).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if !rows.isEmpty {
                Section("Day by day (Whoop / Wateen)") {
                    ForEach(rows) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(r.day.wFormatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                                .font(.w(.subheadline, .semibold))
                            Grid(alignment: .leading, horizontalSpacing: Spacing.m, verticalSpacing: 2) {
                                pair("Recovery", r.whoop.recovery, r.wateen.recovery) { Fmt.percent($0) }
                                pair("HRV", r.whoop.hrv, r.wateen.hrv) { Fmt.ms($0) }
                                pair("Resting HR", r.whoop.restingHR, r.wateen.restingHR) { Fmt.bpm($0) }
                                pair("Sleep", r.whoop.sleepHours, r.wateen.sleepHours) { Fmt.duration(hours: $0) }
                                pair("Strain", r.whoop.strain, r.wateen.strain) { Fmt.decimal($0) }
                            }
                            .font(.w(.caption)).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .navigationTitle("Wateen vs Whoop")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    @ViewBuilder private func pair(_ name: String, _ a: Double?, _ b: Double?, _ fmt: (Double) -> String) -> some View {
        if a != nil || b != nil {
            GridRow {
                Text(tr(name)).foregroundStyle(.wText2)
                Text(a.map(fmt) ?? "—").foregroundStyle(.wText)
                Text(b.map(fmt) ?? "—").foregroundStyle(Palette.ai)
            }
        }
    }

    private func detail(_ a: MetricAgreement) -> String {
        let unit = a.unit.isEmpty ? "" : " " + tr(a.unit)
        let mean: String, spread: String
        if a.unit == "h" {
            mean = (a.meanDiff >= 0 ? "+" : "−") + Fmt.duration(hours: abs(a.meanDiff))
            spread = Fmt.duration(hours: a.meanAbsDiff)
        } else {
            mean = Fmt.signed(a.meanDiff) + unit
            spread = Fmt.decimal(a.meanAbsDiff) + unit
        }
        var s = tr("Wateen reads %@ on average, typically %@ apart", mean, spread)
        if let r = a.correlation { s += " · " + tr("r = %@", Fmt.decimal(r, 2)) }
        return s
    }

    private func load() async {
        guard BandStore.shared.savedImport() != nil else { hasImport = false; return }
        hasImport = true
        // Each night's own need reads that day's records for naps: off the main thread.
        let found = await Task.detached(priority: .userInitiated) { () -> [CompareRow] in
            let store = BandStore.shared
            guard let imported = store.savedImport() else { return [] }
            let nights = store.nights()
            let need = UserDefaults.standard.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8
            // Wateen's own recovery: scored only on nights it measured, each against its own need, as Today scores it.
            let own = RecoveryHistory.scores(nights: nights, naps: { $0.isImported ? [] : NightNeed.recentNaps(before: $0, nights: nights, store: store) }) { n in
                n.isImported ? need : NightNeed.of(n, nights: nights, base: need, store: store).total
            }
                .filter { $0.night.source == nil }
                .map { (day: $0.night.outOfBed, score: $0.score.score) }
            return WhoopComparison.rows(whoop: imported.days, nights: nights, recoveries: own, days: store.days())
        }.value
        rows = found
        agreement = WhoopComparison.agreement(found)
    }
}
