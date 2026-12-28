import SwiftUI
import WateenCore

/// What unlocks after how many nights with the band.
enum CalibrationPlan {
    struct Milestone: Identifiable {
        let nights: Int
        let title: String
        let detail: String
        let symbol: String
        var id: String { title }
    }

    static let milestones: [Milestone] = [
        Milestone(nights: 1, title: "Sleep stages and sleep score", detail: "From your first night.", symbol: "moon.fill"),
        Milestone(nights: 3, title: "Recovery, stress and strain target", detail: "Your baseline HRV and resting heart rate.", symbol: "heart.fill"),
        Milestone(nights: 3, title: "Sleep regularity", detail: "Bed and wake times compared with earlier nights.", symbol: "clock.fill"),
        Milestone(nights: 7, title: "VO2 max estimate", detail: "A rough fitness estimate from your heart rates.", symbol: "lungs.fill"),
        Milestone(nights: 7, title: "Vitals ranges and highlights", detail: "Your normal range for each vital.", symbol: "waveform.path.ecg"),
        Milestone(nights: 14, title: "Journal patterns", detail: "Links between your habits and your nights.", symbol: "book.closed.fill"),
        Milestone(nights: 21, title: "Wateen Age", detail: "How old your habits make your body look.", symbol: "infinity"),
        Milestone(nights: 21, title: "Pace of aging", detail: "Whether your Wateen Age is speeding up or slowing down.", symbol: "speedometer"),
    ]

    /// Nights Wateen has measured with good data.
    static var nights: Int { BandStore.shared.nights().filter { !$0.isImported && !$0.lowQuality }.count }
}

struct CalibrationCard: View {
    let nights: Int
    var body: some View {
        // One countdown everywhere: the next thing that unlocks (night 1 showed
        // "3 more nights", "2 more nights" and "1 of 60" side by side).
        let next = CalibrationPlan.milestones.first { $0.nights > nights }
        let goal = next?.nights ?? 21
        HStack(spacing: Spacing.m) {
            GradientRing(progress: min(1, Double(nights) / Double(goal)), stops: CategoryGradient.ai, size: 54, lineWidth: 6) {
                Text("\(min(nights, goal))".displayDigits).font(.w(.subheadline, .bold))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Getting to know you").font(.w(.body, .semibold)).foregroundStyle(.wText)
                Text(next.map { tr("%lld of %lld nights to %@.", min(nights, goal), goal, tr($0.title)) } ?? tr("Fully calibrated."))
                    .font(.w(.caption)).foregroundStyle(.wText2)
            }
            Spacer()
            Image(systemName: "chevron.forward").font(.w(.footnote, .semibold)).foregroundStyle(.wText3)
        }
        .padding(Spacing.m)
        .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Calibration timeline, laid out like WHOOP's (WHOOP-077…080): a purple header with the
/// first week as a 7-part ring, "Your key milestones" (filled with a link once unlocked,
/// outlined with progress while locked), then "Beyond the first 7 days".
struct CalibrationView: View {
    @State private var nights = 0
    @AppStorage(NewDesign.key) private var newDesign = true

    var body: some View {
        Group { if newDesign { AnyView(newer) } else { AnyView(earlier) } }
            .whoopPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Text("Calibration timeline").homeCaps(15) } }
            .task { nights = CalibrationPlan.nights }
    }

    // MARK: The new design: how far you are, then one line from the first night to the last

    private static let purple = Color(hex: 0xC060E0)
    private func leftText(_ left: Int) -> String { tr(left == 1 ? "1 more night to unlock" : "%lld more nights to unlock", left) }

    private var newer: some View {
        let all = CalibrationPlan.milestones
        let next = all.first { $0.nights > nights }
        let goal = next?.nights ?? all[all.count - 1].nights
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 0) {
                    WDial(progress: Double(min(nights, goal)) / Double(goal), color: Self.purple, size: 196, lineWidth: 14) {
                        VStack(spacing: 0) {
                            Text("\(nights)".displayDigits).font(.wNum(58, .bold)).foregroundStyle(.wText)
                            Text("Nights logged").homeCaps(11.5, color: Palette.textSecondary)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tr("%lld of %lld nights logged", min(nights, goal), goal))
                    PageSays(sentence: next.map { PageSentence(title: tr("Next: %@", tr($0.title)), detail: leftText($0.nights - nights)) }
                             ?? PageSentence(title: tr("Fully calibrated."), detail: nil))
                }
                .frame(maxWidth: .infinity).padding(.top, 14)
                .ringGlow(Self.purple)

                VStack(spacing: 0) {
                    ForEach(all) { m in step(m, next: m.id == next?.id, last: m.id == all.last?.id) }
                }
                .newCard().padding(.top, 26)

                Text("Every night counts. Wear the band to sleep: Wateen compares you only with yourself, so it needs a few nights to learn your normal.")
                    .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 20).padding(.horizontal, 4)
                Text("Nights imported from Whoop don't count here: they help baselines, but Wateen learns your band's signals from its own nights.")
                    .font(.w(.footnote)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12).padding(.horizontal, 4)
            }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
    }

    @ViewBuilder private func step(_ m: CalibrationPlan.Milestone, next: Bool, last: Bool) -> some View {
        let done = nights >= m.nights
        let unlit = Palette.textPrimary.opacity(0.2)
        let row = HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                Image(systemName: m.symbol).accessibilityLabel(tr(m.title)).accessibilityHidden(true).font(.w(16)).foregroundStyle(done ? Color.white : next ? Self.purple : Palette.textSecondary)
                    .frame(width: 40, height: 40)
                    .background { if done { Circle().fill(Self.purple) } else { Circle().strokeBorder(next ? Self.purple : unlit, lineWidth: 1.5) } }
                    .accessibilityHidden(true)
                if !last { Rectangle().fill(done ? Self.purple.opacity(0.55) : unlit).frame(width: 2).frame(maxHeight: .infinity) }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("Night %lld", m.nights)).homeCaps(11, color: done || next ? Self.purple : Palette.textSecondary)
                Text(tr(m.title)).font(.w(17, .semibold)).foregroundStyle(done || next ? Palette.textPrimary : Palette.textSecondary)
                Text(done ? tr(m.detail) : leftText(m.nights - nights)).font(.w(14)).foregroundStyle(.wText2)
                if next {
                    GeometryReader { g in
                        Capsule().fill(Palette.track).overlay(alignment: .leading) {
                            Capsule().fill(Self.purple).frame(width: g.size.width * max(0.03, Double(nights) / Double(m.nights)))
                        }
                    }
                    .frame(height: 6).padding(.top, 7)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, last ? 0 : 26)
            if done && opens(m) != nil {
                Image(systemName: "chevron.forward").font(.w(12, .semibold)).foregroundStyle(.wText3).padding(.top, 14).accessibilityHidden(true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        if done, let title = opens(m) {
            go(m) { row }.accessibilityHint(tr(title))
        } else {
            row
        }
    }

    private var earlier: some View {
        let week = CalibrationPlan.milestones.filter { $0.nights <= 7 }
        let later = CalibrationPlan.milestones.filter { $0.nights > 7 }
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Unlock key milestones").font(.w(28, .semibold)).foregroundStyle(.wText)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Every night counts. Wear the band to sleep: Wateen compares you only with yourself, so it needs a few nights to learn your normal.")
                            .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                    }
                    SegmentRing(done: min(nights, 7), total: 7)
                }
                .padding(.top, 10)

                Text("Your key milestones").font(.w(24, .semibold)).foregroundStyle(.wText).padding(.top, 44)
                VStack(spacing: 14) { ForEach(week) { m in milestone(m) } }.padding(.top, 18)

                Text("Beyond the first 7 days").font(.w(24, .semibold)).foregroundStyle(.wText).padding(.top, 44)
                VStack(spacing: 14) { ForEach(later) { m in milestone(m) } }.padding(.top, 18)

                Text("Nights imported from Whoop don't count here: they help baselines, but Wateen learns your band's signals from its own nights.")
                    .font(.w(.footnote)).foregroundStyle(.wText2).padding(.top, 24)
            }
            .padding(.horizontal, 20).padding(.bottom, 40)
        }
        .background(alignment: .top) {
            LinearGradient(colors: [Color(light: 0xEADCF2, dark: 0x4A2A5E), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 420).ignoresSafeArea().allowsHitTesting(false)
        }
    }

    @ViewBuilder private func milestone(_ m: CalibrationPlan.Milestone) -> some View {
        let done = nights >= m.nights
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: m.symbol).accessibilityLabel(tr(m.title)).accessibilityHidden(true).font(.w(26)).foregroundStyle(done ? Color(hex: 0xC060E0) : Palette.textSecondary)
                .frame(width: 52, height: 52)
                .background(Color(light: 0xF1E6F7, dark: 0x2E2438), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(tr(m.title)).font(.w(17, .semibold)).foregroundStyle(.wText)
                if done {
                    Text(tr(m.detail)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                    if let title = opens(m) {
                        go(m) { cta(title) }.padding(.top, 4)
                    }
                } else {
                    let left = m.nights - nights
                    Text(leftText(left)).font(.w(15)).foregroundStyle(.wText2)
                    if m.nights <= 7 {
                        HStack(spacing: 5) {
                            ForEach(0..<m.nights, id: \.self) { i in
                                Capsule().fill(i < nights ? Color(hex: 0xC060E0) : Color.wRaised).frame(height: 5)
                            }
                        }
                        .padding(.top, 4)
                    } else {
                        GeometryReader { g in
                            Capsule().fill(Color.wRaised).overlay(alignment: .leading) {
                                Capsule().fill(Color(hex: 0xC060E0)).frame(width: g.size.width * min(1, Double(nights) / Double(m.nights)))
                            }
                        }
                        .frame(height: 5).padding(.top, 4)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background {
            if done { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(WCardFill()) }
            else { RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 1) }
        }
        .accessibilityElement(children: .combine)
    }

    /// Where an unlocked milestone takes you.
    private func opens(_ m: CalibrationPlan.Milestone) -> String? {
        switch m.symbol {
        case "moon.fill", "clock.fill": "View sleep"
        case "heart.fill": "View recovery"
        case "lungs.fill", "waveform.path.ecg": "View health monitor"
        case "infinity", "speedometer": "View Wateen Age"
        default: nil
        }
    }

    private func go<V: View>(_ m: CalibrationPlan.Milestone, @ViewBuilder _ label: () -> V) -> some View {
        let shown = label()
        return Group {
            switch m.symbol {
            case "moon.fill", "clock.fill": NavigationLink(value: HealthRoute.sleep) { shown }
            case "heart.fill": NavigationLink(value: HealthRoute.recovery) { shown }
            case "infinity", "speedometer": NavigationLink { WateenAgeDetailView() } label: { shown }
            default: NavigationLink(value: HealthRoute.vitals) { shown }
            }
        }
        .buttonStyle(.plain)
    }

    private func cta(_ title: String) -> some View {
        HStack(spacing: 8) {
            Text(tr(title)).homeCaps(12.5, color: Color(hex: 0xC060E0))
            Image(systemName: "arrow.forward").font(.w(13, .semibold)).foregroundStyle(Color(hex: 0xC060E0))
        }
        .frame(minHeight: 36)
    }
}

/// The first week as a ring of seven parts, with "n/7 nights logged" inside.
struct SegmentRing: View {
    let done: Int
    let total: Int
    var size: CGFloat = 118

    var body: some View {
        ZStack {
            ForEach(0..<total, id: \.self) { i in
                let gap = 0.018
                Circle().trim(from: Double(i) / Double(total) + gap, to: Double(i + 1) / Double(total) - gap)
                    .stroke(i < done ? Color(hex: 0xC060E0) : Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 2) {
                Text(verbatim: "\(done)/\(total)").font(.w(26, .bold)).foregroundStyle(.wText)
                Text("Nights logged").homeCaps(9.5, color: Palette.textSecondary).multilineTextAlignment(.center)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("%lld of %lld nights logged", done, total))
    }
}

/// "Wear the band to sleep for N more nights…" with one segment per night.
/// Hidden once the page has what it needs.
struct CalibrationStrip: View {
    let goal: Int
    let done: Int
    let text: String

    var body: some View {
        if done < goal {
            let left = goal - done
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(alignment: .top, spacing: Spacing.s) {
                    Image(systemName: "moon.stars.fill").foregroundStyle(Palette.ai).accessibilityHidden(true)
                    Text(tr(text, left))
                        .font(.w(.footnote, .semibold)).foregroundStyle(.wText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 4) {
                    ForEach(0..<goal, id: \.self) { i in
                        Capsule()
                            .fill(i < done ? AnyShapeStyle(CategoryGradient.diagonal(CategoryGradient.ai)) : AnyShapeStyle(.wTrack))
                            .frame(height: 6)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(Spacing.m)
            .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityValue(tr("%lld of %lld nights", done, goal))
        }
    }
}
