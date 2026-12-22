import SwiftUI
import WateenCore

/// "If I train for X minutes in zone Y, where will my strain land?"
struct StrainPlanSheet: View {
    @ObservedObject private var insights = BandInsights.shared
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 45.0
    @State private var zone = 2

    private var female: Bool { (UserDefaults.standard.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue }

    var body: some View {
        let trimp = insights.strain?.trimp ?? 0
        let now = StrainPlanner.strain(trimp: trimp)
        let after = StrainPlanner.projected(currentTrimp: trimp, minutes: minutes, zone: zone,
                                            restingHR: insights.baseline.effortRestingHR ?? 60,
                                            maxHR: insights.zones?.maxHR ?? 190, female: female)
        let target = insights.recovery.map { StrainPlanner.target(recovery: $0.score) }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    Card {
                        VStack(spacing: Spacing.s) {
                            HStack(alignment: .lastTextBaseline) {
                                VStack(alignment: .leading) {
                                    Text("Now").font(.w(.caption)).foregroundStyle(.wText2)
                                    Text(Fmt.decimal(now)).metric(MetricSize.card).foregroundStyle(.wText2)
                                }
                                Spacer()
                                Image(systemName: "arrow.forward").foregroundStyle(.wText3)
                                Spacer()
                                VStack(alignment: .trailing) {
                                    Text("After this workout").font(.w(.caption)).foregroundStyle(.wText2)
                                    Text(Fmt.decimal(after)).metric(MetricSize.hero).foregroundStyle(Palette.activity)
                                        .contentTransition(.numericText(value: after))
                                        .animation(.snappy, value: after)
                                }
                            }
                            if let target {
                                Text(verdict(after, target))
                                    .font(.w(.footnote)).foregroundStyle(.wText2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: Spacing.s) {
                            LabeledContent(tr("Length"), value: Fmt.minutes(minutes))
                            Slider(value: $minutes, in: 10...180, step: 5).tint(Palette.activity)
                            Text("Effort").font(.w(.subheadline))
                            Picker("Effort", selection: $zone) {
                                ForEach(0..<5) { Text(tr("Zone %lld", $0 + 1)).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            Text(tr(zoneHint(zone))).font(.w(.caption)).foregroundStyle(.wText2)
                        }
                    }
                    if let target, let need = StrainPlanner.minutesToReach(target.lowerBound, currentTrimp: trimp, zone: zone, female: female) {
                        Text(tr("To reach today's target you need about %@ in zone %lld.", Fmt.minutes(need), zone + 1))
                            .font(.w(.footnote)).foregroundStyle(.wText2)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                        ClaimChip(kind: .estimate)
                        Text("Assumes steady effort in the middle of the zone. Real strain comes from your heart rate during the workout.")
                            .font(.w(.caption)).foregroundStyle(.wText3)
                    }
                }
                .padding(Spacing.l)
            }
            .background(Palette.background)
            .navigationTitle(tr("Plan a workout"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func verdict(_ s: Double, _ t: ClosedRange<Double>) -> String {
        s < t.lowerBound ? tr("Still under today's target (%@).", range(t))
        : s > t.upperBound ? tr("Above today's target (%@). Fine now and then; watch tomorrow's recovery.", range(t))
        : tr("Right in today's target (%@).", range(t))
    }
    private func range(_ t: ClosedRange<Double>) -> String { Fmt.decimal(t.lowerBound, 0) + "–" + Fmt.decimal(t.upperBound, 0) }

    private func zoneHint(_ z: Int) -> String {
        ["Easy: a walk, you can sing.", "Light: you can chat in full sentences.", "Moderate: a few words at a time.",
         "Hard: short phrases only.", "Max: all out, a minute or two."][z]
    }
}
