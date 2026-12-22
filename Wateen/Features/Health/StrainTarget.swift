import SwiftUI
import WateenCore

// MARK: - Strain Target
//
// WHOOP's sheet: ? on the left, STRAIN TARGET, a switch on the right that shows or
// hides the target; the big ring with today's Strain and the target band; one line
// on where the target comes from; TRAINING STATE; START ACTIVITY. Without a
// Recovery yet you can set your own goal, as on WHOOP.

enum StrainTarget {
    static let onKey = "strain.targetOn"
    static let goalKey = "strain.ownGoal"

    static var isOn: Bool { UserDefaults.standard.object(forKey: onKey) as? Bool ?? true }
    static var ownGoal: Double { UserDefaults.standard.double(forKey: goalKey) }

    /// Today's target: from Recovery when there is one, else your own goal; nil when switched off.
    static func range(recovery: Int?) -> ClosedRange<Double>? {
        guard isOn else { return nil }
        if let recovery { return StrainPlanner.target(recovery: recovery) }
        let g = ownGoal
        return g > 0 ? max(0, g - 0.5)...min(21, g + 0.5) : nil
    }

    enum State: String, CaseIterable { case restoring = "Restoring", optimal = "Optimal", overreaching = "Overreaching" }

    static func state(strain: Double, target: ClosedRange<Double>) -> State {
        strain < target.lowerBound ? .restoring : strain > target.upperBound ? .overreaching : .optimal
    }
}

struct StrainTargetView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage(StrainTarget.onKey) private var on = true
    @AppStorage(StrainTarget.goalKey) private var ownGoal = 0.0
    @State private var info = false
    @State private var recording = false

    var body: some View {
        let strain = insights.strain?.strain
        let recovery = insights.recovery?.score
        let target = on ? StrainTarget.range(recovery: recovery) : nil
        VStack(spacing: 0) {
            HStack {
                Button { info = true } label: {
                    Image(systemName: "questionmark.circle").font(.w(24, .light)).foregroundStyle(.wText2)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("About Strain Target"))
                Spacer()
                Text("Strain target").homeCaps(15).accessibilityAddTraits(.isHeader)
                Spacer()
                Toggle(tr("Show Strain target"), isOn: $on).labelsHidden().tint(Palette.activity)
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 0) {
                    WDial(progress: strain.map { $0 / 21 }, color: Palette.activity, size: 260, lineWidth: 18,
                          band: target.map { ($0.lowerBound / 21)...($0.upperBound / 21) },
                          tick: target.map { ($0.lowerBound + $0.upperBound) / 2 / 21 }) {
                        VStack(spacing: 10) {
                            Text("Activity strain").homeCaps(14)
                            Text(strain.map { Fmt.decimal($0) } ?? "– – –").font(.wNum(54, .bold)).monospacedDigit()
                                .foregroundStyle(.wText)
                            Text(tr(target.map { StrainTarget.state(strain: strain ?? 0, target: $0).rawValue } ?? "No target"))
                                .homeCaps(14, color: Palette.textSecondary)
                        }
                    }
                    .padding(.top, 26)
                    .accessibilityElement(children: .combine)

                    HStack(alignment: .top, spacing: 16) {
                        WateenMarkView(size: 38)
                        Text(message(recovery: recovery, target: target))
                            .font(.w(18, .medium)).foregroundStyle(.wText)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 20).padding(.top, 34)

                    if recovery == nil && on {
                        WStepRow(title: "Your own goal", value: $ownGoal, range: 0...21, step: 0.5) { g in
                            g == 0 ? tr("Off") : Fmt.decimal(g)
                        }
                        .padding(.horizontal, 20).padding(.top, 20)
                    }

                    Rectangle().fill(.wSeparator).frame(height: 4).padding(.top, 28)

                    VStack(spacing: 18) {
                        Text("Training state").homeCaps(14)
                        let now = target.map { StrainTarget.state(strain: strain ?? 0, target: $0) }
                        HStack(spacing: 0) {
                            ForEach(StrainTarget.State.allCases, id: \.self) { s in
                                VStack(spacing: 8) {
                                    swatch(s)
                                    Text(tr(s.rawValue)).homeCaps(11, color: s == now ? Palette.textPrimary : Palette.textSecondary)
                                }
                                .frame(maxWidth: .infinity)
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(s == now ? .isSelected : [])
                            }
                        }
                    }
                    .padding(.horizontal, 20).padding(.top, 28)
                }
                .padding(.bottom, 20)
            }

            Button { recording = true } label: {
                Text("Start activity").homeCaps(14, color: .white)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Palette.activity, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 40).padding(.bottom, 12)
        }
        .whoopPage()
        .presentationDragIndicator(.visible)
        .fullScreenCover(isPresented: $recording) { LiveWorkoutView() }
        .sheet(isPresented: $info) { MetricInfoSheet(id: .strainTarget).presentationDragIndicator(.visible) }
    }

    private func message(recovery: Int?, target: ClosedRange<Double>?) -> String {
        if !on { return tr("The Strain target is off. Switch it on to see today's target on your Strain ring.") }
        if let target, recovery != nil {
            return tr("Aim for %@ today, from your Recovery.", Fmt.decimal(target.lowerBound, 0) + "–" + Fmt.decimal(target.upperBound, 0))
        }
        if ownGoal > 0 { return tr("Your own goal today: %@.", Fmt.decimal(ownGoal)) }
        return tr("A Recovery is required to calculate an optimal Strain goal. Set your own goal and track towards it.")
    }

    /// WHOOP's legend squares: solid, light stripes, half solid.
    @ViewBuilder private func swatch(_ s: StrainTarget.State) -> some View {
        let c = Palette.activity
        switch s {
        case .restoring: RoundedRectangle(cornerRadius: 2).fill(c.opacity(0.35)).frame(width: 18, height: 18)
        case .optimal: RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 18, height: 18)
        case .overreaching:
            ZStack {
                RoundedRectangle(cornerRadius: 2).fill(c.opacity(0.35))
                StrainSwatchTriangle().fill(c)
            }
            .frame(width: 18, height: 18)
        }
    }
}

private struct StrainSwatchTriangle: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath() }
    }
}
