import Charts
import SwiftUI
import WateenCore

/// "Strain and recovery": how the two scores work together, with the
/// person's own last 30 days placed on the charts. Original wording.
struct StrainRecoveryGuide: View {
    @ObservedObject private var insights = BandInsights.shared
    @State private var days: [DaySummary] = []
    @State private var scrub: Double?

    private struct Level: Identifiable {
        let name: String, range: String, detail: String, low: Double, high: Double
        var id: String { name }
    }
    private let levels: [Level] = [
        Level(name: "Light day", range: "0 – 7", detail: "Everyday moving and easy activity. Lets the body rebuild.", low: 0, high: 7),
        Level(name: "Moderate day", range: "7 – 12", detail: "A steady workout or a busy day on your feet. Keeps fitness ticking over.", low: 7, high: 12),
        Level(name: "Hard day", range: "12 – 17", detail: "A tough session. Builds fitness when recovery allows it.", low: 12, high: 17),
        Level(name: "All out", range: "17 – 21", detail: "Races, very long or very intense days. Needs real recovery after.", low: 17, high: 21),
    ]

    enum Zone: String, CaseIterable {
        case restorative = "Restorative", optimal = "Optimal", overreaching = "Overreaching"
        var color: Color {
            switch self {
            case .restorative: Palette.recovery
            case .optimal: Palette.activity
            case .overreaching: Palette.heartRate
            }
        }
        var detail: String {
            switch self {
            case .restorative: "Strain below today's target. Good for easy days, tapering and when you're run down."
            case .optimal: "Strain inside today's target. Enough load to improve, without digging a hole."
            case .overreaching: "Strain above today's target. Useful in short blocks to build fitness, risky if it becomes the norm."
            }
        }
        static func of(strain: Double, recovery: Int) -> Zone {
            let t = StrainPlanner.target(recovery: recovery)
            return strain < t.lowerBound ? .restorative : strain > t.upperBound ? .overreaching : .optimal
        }
    }

    private struct Pair: Identifiable {
        let day: Date, strain: Double, recovery: Int
        var id: Date { day }
    }
    private struct BandPoint: Identifiable {
        let recovery: Int, low: Double, high: Double
        var id: Int { recovery }
    }

    private var paired: [Pair] {
        days.compactMap { d in
            guard let s = d.strain, let r = d.recovery else { return nil }
            return Pair(day: d.day, strain: s, recovery: r)
        }
    }

    var body: some View {
        Screen(title: "Strain and recovery", glow: .strain) {
            Text("Two numbers, one day. Recovery tells you how ready your body is this morning. Strain tells you how much load you put on it since. Used together, they help you push on the right days and ease off on the others.")
                .font(.w(.subheadline)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: Spacing.xs) {
                scoreTile(title: "Recovery", value: insights.recovery.map { "\($0.score)%" }, stops: CategoryGradient.recovery,
                          progress: insights.recovery.map { Double($0.score) / 100 }, note: "Set once, in the morning")
                scoreTile(title: "Strain", value: insights.strain.map { Fmt.decimal($0.strain) }, stops: CategoryGradient.activity,
                          progress: insights.strain.map { $0.strain / 21 }, note: "Grows all day, 0 to 21")
            }

            SectionHeader("What is strain?")
            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Strain adds up the time your heart spends above resting, giving more weight to higher zones. The scale gets harder to climb as it goes up: moving from 5 to 10 takes far less than moving from 15 to 20.")
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(levels) { l in
                        HStack(alignment: .top, spacing: Spacing.s) {
                            Meter(value: l.high / 21, stops: CategoryGradient.activity, height: 6)
                                .frame(width: 54).padding(.top, 6)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(tr(l.name)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                                    Spacer()
                                    Text(l.range.displayDigits).font(.w(.footnote, .semibold)).monospacedDigit().foregroundStyle(.wText2)
                                }
                                Text(tr(l.detail)).font(.w(.caption)).foregroundStyle(.wText2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            SectionHeader("Your daily target")
            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Each morning, Wateen turns your recovery into a strain range for the day. The more ready you are, the higher it goes.")
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: Spacing.xs) {
                        targetTile(label: "Low recovery", range: "1 – 33%", recovery: 17, color: Palette.alert)
                        targetTile(label: "Medium", range: "34 – 66%", recovery: 50, color: Palette.caution)
                        targetTile(label: "High", range: "67 – 99%", recovery: 83, color: Palette.recovery)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                        ClaimChip(kind: .estimate)
                        Text("Targets are Wateen's own rule of thumb, not a medical limit.").font(.w(.caption)).foregroundStyle(.wText2)
                    }
                }
            }

            SectionHeader("Your training, decoded")
            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Every day lands in one of three zones, depending on where strain ended up against that day's target.")
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                        .fixedSize(horizontal: false, vertical: true)
                    zoneChart
                    ForEach(Zone.allCases, id: \.self) { z in
                        let count = paired.filter { Zone.of(strain: $0.strain, recovery: $0.recovery) == z }.count
                        HStack(alignment: .top, spacing: Spacing.s) {
                            Circle().fill(z.color).frame(width: 10, height: 10).padding(.top, 5).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(tr(z.rawValue)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                                    Spacer()
                                    if !paired.isEmpty {
                                        Text(count == 1 ? tr("1 day") : tr("%lld days", count)).font(.w(.footnote, .semibold)).foregroundStyle(.wText2)
                                    }
                                }
                                Text(tr(z.detail)).font(.w(.caption)).foregroundStyle(.wText2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            SectionHeader("Pick your zone for your goal")
            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    goalRow("Getting fitter", "Mostly optimal days, with a few overreaching days in a row, then easier days to absorb them.")
                    goalRow("Keeping fitness", "Mostly optimal, with restorative days when recovery drops.")
                    goalRow("Before a race or big day", "Taper: a week or so of mostly restorative days, keeping a little intensity.")
                    goalRow("Unwell or very tired", "Restorative until recovery comes back to your usual.")
                    Text("No zone is right or wrong by itself. What matters is the mix across weeks, and that hard blocks are followed by real rest.")
                        .font(.w(.footnote, .semibold)).foregroundStyle(.wText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Spacing.xxs)
                }
            }

            AICard(title: "Good to know") {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    ClaimChip(kind: .pattern)
                    Text("High strain often goes with lower recovery the next morning, but sleep, stress, alcohol and illness move recovery too. One doesn't simply cause the other.")
                }
            }

            InfoLinkRow(ids: [.strain, .strainTarget, .recovery])
        }
        .onAppear {
            let start = Fmt.calendar.date(byAdding: .day, value: -30, to: .now) ?? .now
            days = BandStore.shared.days().filter { $0.day >= start }
        }
    }

    // MARK: Pieces

    private var zoneChart: some View {
        let band = stride(from: 0, through: 100, by: 5).map { r -> BandPoint in
            let t = StrainPlanner.target(recovery: r)
            return BandPoint(recovery: r, low: t.lowerBound, high: t.upperBound)
        }
        return Chart {
            ForEach(band) { b in
                AreaMark(x: .value("Recovery", b.recovery), yStart: .value("Low", b.low), yEnd: .value("High", b.high))
                    .foregroundStyle(Palette.activity.opacity(0.18))
            }
            ForEach(paired) { d in
                PointMark(x: .value("Recovery", d.recovery), y: .value("Strain", d.strain))
                    .foregroundStyle(Zone.of(strain: d.strain, recovery: d.recovery).color)
                    .symbolSize(50)
            }
            // The day nearest your finger (the latest of any at the same recovery).
            if let x = scrub, let d = paired.sorted(by: { $0.day > $1.day }).min(by: { abs(Double($0.recovery) - x) < abs(Double($1.recovery) - x) }) {
                ScrubMark(x: d.recovery, y: d.strain, color: Zone.of(strain: d.strain, recovery: d.recovery).color,
                          value: tr("Strain") + " " + Fmt.decimal(d.strain) + " · " + "\(d.recovery)%".displayDigits,
                          detail: d.day.scrubDay)
            }
        }
        .chartScrub($scrub)
        .chartXScale(domain: 0...100)
        .chartYScale(domain: 0...21)
        .chartXAxis { numberAxis(.automatic(desiredCount: 5)) }
        .chartYAxis { numberAxis(.automatic(desiredCount: 5)) }
        .chartXAxisLabel(tr("Recovery %"))
        .chartYAxisLabel(tr("Strain"))
        .frame(height: 200)
        .environment(\.layoutDirection, .leftToRight)
        .overlay {
            if paired.isEmpty {
                Text("Your days will show here once the band has a few.")
                    .font(.w(.caption)).foregroundStyle(.wText3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Strain against recovery for the last 30 days. The shaded band is the target."))
    }

    private func scoreTile(title: String, value: String?, stops: [Color], progress: Double?, note: String) -> some View {
        VStack(spacing: Spacing.xs) {
            GradientRing(progress: progress, stops: stops, size: 76, lineWidth: 8) {
                Text((value ?? "—").displayDigits).font(.w(.headline, .bold))
            }
            Text(tr(title)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
            Text(tr(note)).font(.w(.caption2)).foregroundStyle(.wText2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(Spacing.m)
        .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func targetTile(label: String, range: String, recovery: Int, color: Color) -> some View {
        let t = StrainPlanner.target(recovery: recovery)
        return VStack(spacing: 4) {
            Circle().strokeBorder(color, lineWidth: 5).frame(width: 34, height: 34).accessibilityHidden(true)
            Text(tr(label)).font(.w(.caption, .semibold)).foregroundStyle(.wText)
            Text(range.displayDigits).font(.w(.caption2)).foregroundStyle(.wText2)
            Text(tr("Strain %@", "\(Fmt.decimal(t.lowerBound))–\(Fmt.decimal(t.upperBound))"))
                .font(.w(.caption2, .semibold)).foregroundStyle(.wText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.s)
        .background(.wRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func goalRow(_ goal: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tr(goal)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
            Text(tr(text)).font(.w(.caption)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// "Read more" links to explainers at the bottom of a page.
struct InfoLinkRow: View {
    let ids: [MetricID]
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            SectionHeader("Read more")
            VStack(spacing: 0) {
                ForEach(ids) { id in LearnRow(id: id) }
            }
            .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
    }
}

/// Small link to the guide, for the Strain and Recovery pages.
struct StrainRecoveryGuideLink: View {
    var body: some View {
        NavigationLink { StrainRecoveryGuide() } label: {
            HealthLinkRow(title: "Strain and recovery", detail: "How the two work together, and your training zones",
                          symbol: "arrow.triangle.2.circlepath", color: Palette.activity, stops: CategoryGradient.activity, value: "")
        }
        .buttonStyle(.plain)
    }
}
