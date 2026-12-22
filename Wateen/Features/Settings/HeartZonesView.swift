import SwiftUI
import WateenCore

/// Settings for heart-rate zones: max heart rate (automatic or yours) and
/// optional manual zones. Reached from Strain > Heart rate zones > Edit.
struct HeartZonesView: View {
    @AppStorage(SettingsKey.hrMaxUser) private var maxUser = 0.0
    @AppStorage(SettingsKey.hrHighestSeen) private var highestSeen = 0.0
    @AppStorage(SettingsKey.hrManualZones) private var manualRaw = ""
    @ObservedObject private var insights = BandInsights.shared
    @State private var bounds: [Double] = []

    private var resting: Double { (insights.baseline.effortRestingHR ?? insights.night?.effortRestHR ?? 60).rounded() }
    private var formulaMax: Double { HeartZones.ageMax(age: SettingsKey.age) }
    private var zones: HeartZones { ZoneSettings.zones(restingHR: resting) }

    /// WHOOP SCR-38: Heart Rate Zones heading and formula line, RESTING HR and MAX HR
    /// boxes, Manual Heart Rate Zones switch, then a ZONE / ZONE MIN / ZONE MAX table
    /// from Zone 5 down, each name with its colour bar. Changes save as you make them.
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Heart rate zones").font(.w(26, .medium)).foregroundStyle(.wText)
                    .accessibilityAddTraits(.isHeader)
                Text(manualRaw.isEmpty
                     ? tr("Karvonen method: each zone is a share of your heart-rate reserve (max minus resting), from 50 % for zone 1 to 90 % for zone 5. Zones follow your resting heart rate as it changes.")
                     : tr("Manual zones stay as you set them. Each zone starts at the bpm shown."))
                    .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true).padding(.top, 12)

                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Resting HR").homeCaps(12, color: Palette.textSecondary)
                        field(Fmt.bpm(resting), editable: false)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Max HR").homeCaps(12, color: Palette.textSecondary)
                        if maxUser > 0 {
                            HStack(spacing: 6) {
                                stepButton("minus", tr("Lower max heart rate")) { maxUser = max(120, maxUser - 1) }
                                field(Fmt.bpm(maxUser), editable: true)
                                stepButton("plus", tr("Raise max heart rate")) { maxUser = min(230, maxUser + 1) }
                            }
                        } else {
                            field(Fmt.bpm(ZoneSettings.maxHR()), editable: false)
                        }
                    }
                }
                .padding(.top, 26)

                Toggle(isOn: Binding(get: { maxUser > 0 }, set: { maxUser = $0 ? ZoneSettings.maxHR() : 0 })) {
                    Text("Set my own max heart rate").homeCaps(13)
                }
                .tint(Palette.recoveryHigh).padding(.top, 22)
                Text(maxUser > 0
                     ? tr("Your own number is used for zones, strain and calories.")
                     : highestSeen > formulaMax
                        ? tr("Automatic: the highest heart rate your band has seen (%@), because it's above the age formula (%@).", Fmt.bpm(highestSeen), Fmt.bpm(formulaMax))
                        : tr("Automatic: the age formula 208 − 0.7 × age (%@), until the band sees a higher heart rate. A max from a hard test is more accurate.", Fmt.bpm(formulaMax)))
                    .font(.w(14)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true).padding(.top, 8)

                Toggle(isOn: Binding(
                    get: { !manualRaw.isEmpty },
                    set: { on in
                        if on { bounds = zones.lowerBounds; save() } else { manualRaw = "" }
                    })) {
                    Text("Set zones by hand").homeCaps(13)
                }
                .tint(Palette.recoveryHigh).padding(.top, 26)

                HStack {
                    Text("Zone").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Zone min").frame(maxWidth: .infinity)
                    Text("Zone max").frame(maxWidth: .infinity)
                }
                .homeCaps(11.5, color: Palette.textSecondary).padding(.top, 28).padding(.bottom, 6)
                ForEach((0..<5).reversed(), id: \.self) { i in zoneRow(i) }
            }
            .padding(20).padding(.bottom, 20)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Heart rate settings").homeCaps(15) } }
        .onAppear { bounds = ZoneSettings.manualBounds ?? zones.lowerBounds }
        .onDisappear { insights.refresh() }
    }

    private func field(_ text: String, editable: Bool) -> some View {
        Text(text.displayDigits).font(.wNum(17, .semibold)).monospacedDigit()
            .foregroundStyle(editable ? Palette.textPrimary : Palette.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(editable ? Palette.textPrimary.opacity(0.10) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Palette.textPrimary.opacity(0.25), lineWidth: 1))
    }

    private func stepButton(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.w(14, .bold)).foregroundStyle(.wText)
                .frame(width: 34, height: 46)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func save() {
        manualRaw = bounds.map { String(Int($0)) }.joined(separator: ",")
    }

    private func stepRange(_ i: Int) -> ClosedRange<Double> {
        let low: Double = i == 0 ? resting + 1 : bounds[i - 1] + 1
        let high: Double = i == 4 ? zones.maxHR - 1 : bounds[i + 1] - 1
        return low...max(low, high)
    }

    private func zoneRow(_ i: Int) -> some View {
        let z = zones
        let manual = !manualRaw.isEmpty && bounds.count == 5
        return HStack(spacing: 10) {
            HStack(spacing: 0) {
                Rectangle().fill(ZoneColor.all[i]).frame(width: 4)
                Text(tr("Zone %lld", i + 1)).font(.w(15, .semibold)).foregroundStyle(.wText).padding(.leading, 12)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(LinearGradient(colors: [ZoneColor.all[i].opacity(0.28), .clear], startPoint: .leading, endPoint: .trailing))
            if manual {
                HStack(spacing: 0) {
                    stepButton("minus", tr("Lower zone %lld start", i + 1)) {
                        bounds[i] = max(stepRange(i).lowerBound, bounds[i] - 1); save()
                    }
                    Text(verbatim: "\(Int(bounds[i]))".displayDigits).font(.wNum(16, .semibold)).monospacedDigit().foregroundStyle(.wText)
                        .frame(maxWidth: .infinity)
                    stepButton("plus", tr("Raise zone %lld start", i + 1)) {
                        bounds[i] = min(stepRange(i).upperBound, bounds[i] + 1); save()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Palette.textPrimary.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                field("\(Int(z.lowerBounds[i]))", editable: false)
            }
            field("\(Int(z.upperBounds[i]))", editable: false)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: manual ? .contain : .combine)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(tr(label))
            Spacer()
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}
