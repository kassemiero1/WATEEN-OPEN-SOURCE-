import Charts
import SwiftUI
import WateenCore

// MARK: - The Wateen Age page, after WHOOP's Healthspan:
// the orb with your age, Pace of Aging, each habit on a coloured scale, then the trends.
// The numbers are Wateen's own; only the page follows WHOOP.

enum AgeReveal {
    /// Set once you've opened your first Wateen Age.
    static let key = "wateenAge.revealed"
}

/// The age, its name and the gap, as they sit in the orb.
struct AgeWords: View {
    let result: WateenAgeResult
    var size: CGFloat = 54
    var gap = true
    var body: some View {
        VStack(spacing: size * 0.06) {
            Text(Fmt.decimal(result.age).displayDigits).font(.wNum(size, .bold)).monospacedDigit().foregroundStyle(.white)
            Text("Wateen Age").homeCaps(max(9, size * 0.24), color: .white.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.6)
            if gap { Text(gapText(result.gap)).font(.w(max(12, size * 0.28), .medium)).foregroundStyle(Color(hex: 0xA9E8E4)).padding(.top, 3) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Slow ... value ... Fast over ticks from -1.0x to 3.0x.
struct PaceGauge: View {
    let pace: Double?
    let days: Int
    /// Last week's pace, for the label beside the title.
    var before: Double? = nil
    var compares = false

    /// "slower vs. last week", compared as shown (one decimal).
    @ViewBuilder private var change: some View {
        if compares, let pace, let before {
            let d = ((pace * 10).rounded() - (before * 10).rounded())
            ChangeChip(text: tr(d == 0 ? "same as last week" : d < 0 ? "slower vs. last week" : "faster vs. last week"), up: d == 0 ? nil : d > 0, good: d < 0)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) { Text("Pace of Aging").homeCaps(13); Spacer(minLength: 0); change }
            if let pace {
                let x = min(1, max(0, (pace + 1) / 4))
                HStack {
                    side("Slow", smooth: true)
                    Spacer()
                    side("Fast", smooth: false)
                }
                .environment(\.layoutDirection, .leftToRight)
                GeometryReader { g in
                    let w = g.size.width
                    Text(tr("%@x", Fmt.decimal(pace, 1)).displayDigits).font(.wNum(24, .bold)).monospacedDigit().foregroundStyle(.wText)
                        .fixedSize().position(x: min(w - 24, max(24, w * x)), y: -10)
                    Canvas { c, sz in
                        for i in 0..<81 {
                            let px = sz.width * CGFloat(i) / 80
                            c.fill(Path(CGRect(x: px - 0.9, y: 8, width: 1.8, height: sz.height - 16)), with: .color(Palette.textSecondary.opacity(i % 20 == 0 ? 0.75 : 0.26)))
                        }
                        // From last week's pace to this one, lit.
                        if compares, let before {
                            let a = min(1, max(0, (before + 1) / 4)) * 80, b = x * 80
                            for i in 0..<81 where Double(i) >= min(a, b).rounded() && Double(i) <= max(a, b).rounded() {
                                c.fill(Path(CGRect(x: sz.width * CGFloat(i) / 80 - 0.9, y: 8, width: 1.8, height: sz.height - 16)), with: .color(Palette.textPrimary.opacity(0.7)))
                            }
                        }
                        c.fill(Path(roundedRect: CGRect(x: sz.width * x - 1.5, y: 0, width: 3, height: sz.height), cornerRadius: 1.5), with: .color(Palette.textPrimary))
                    }
                }
                .frame(height: 44)
                // Near either end the number would sit on the words, so it gets its own row.
                .padding(.top, x < 0.25 || x > 0.75 ? 22 : 0)
                .environment(\.layoutDirection, .leftToRight)
                HStack {
                    Text(verbatim: "-1.0x"); Spacer(); Text(verbatim: "1.0x"); Spacer(); Text(verbatim: "3.0x")
                }
                .font(.wNum(13, .semibold)).foregroundStyle(.wText3)
                .environment(\.layoutDirection, .leftToRight)
                if days < WateenAge.paceSettledDays {
                    Text(tr("Pace of Aging is still calibrating. It stays near 1.0x at first and gets clearer with more days."))
                        .font(.w(13)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(tr("Shows once %lld of your last 30 days have data.", WateenAge.minDays))
                    .font(.w(15)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// A smooth ring for slow, an uneven one for fast: what the orb's edge is saying.
    private func side(_ word: String, smooth: Bool) -> some View {
        HStack(spacing: 6) {
            if !smooth { Text(tr(word)).font(.w(15)).foregroundStyle(.wText2) }
            RimMark(uneven: smooth ? 0 : 0.13).fill(Palette.textSecondary.opacity(0.35))
                .overlay(RimMark(uneven: smooth ? 0 : 0.13).stroke(Palette.textSecondary, lineWidth: 1.4))
                .frame(width: 16, height: 16)
            if smooth { Text(tr(word)).font(.w(15)).foregroundStyle(.wText2) }
        }
    }

    private struct RimMark: Shape {
        let uneven: Double
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.addLines((0..<40).map { i in
                let g = Double(i) / 40 * 2 * .pi
                let k = Double(r.width) / 2 * (1 + uneven * sin(3 * g + 0.6) + uneven * 0.5 * sin(5 * g))
                return CGPoint(x: Double(r.midX) + sin(g) * k, y: Double(r.midY) - cos(g) * k)
            })
            p.closeSubpath()
            return p
        }
    }
}

// MARK: One habit on its scale

extension HealthspanInput {
    /// The stretch its scale covers.
    var scale: ClosedRange<Double> {
        switch self {
        case .sleepRegularity: 35...100
        case .sleepHours: 5...9
        case .zoneLow: 0...300
        case .zoneHigh: 0...60
        case .strength: 0...120
        case .steps: 0...16_000
        case .vo2max: 15...70
        case .restingHR: 40...80
        case .leanMass: 50...95
        }
    }
    func end(_ v: Double) -> String {
        switch self {
        case .sleepRegularity, .leanMass: "\(Int(v))%"
        case .sleepHours: tr("%@h", "\(Int(v))")
        case .zoneLow, .zoneHigh, .strength: tr("%@h", "\(Int(v / 60))")
        case .steps: v == 0 ? "0" : AppLanguage.isArabic ? Fmt.number(v) : "\(Int(v / 1000))K"
        case .vo2max, .restingHR: "\(Int(v))"
        }
    }
}

private let addsYears = Color(light: 0xC46A00, dark: 0xFFA640)
private let takesYears = Color(light: 0x0B9A5E, dark: 0x19EC8A)

/// A scale in ten parts, orange where it adds years and green where it takes them off, as
/// Wateen's own sum has it; the last six months marked above, the last 30 days below.
private struct HabitScale: View {
    let input: HealthspanInput
    let value: Double?
    let recent: Double?
    let profile: HealthspanProfile

    private func place(_ v: Double) -> Double {
        let r = input.scale
        return min(1, max(0, (v - r.lowerBound) / (r.upperBound - r.lowerBound)))
    }
    private func shade(_ i: Int) -> Color {
        guard value != nil else { return Palette.track }
        let r = input.scale
        let v = r.lowerBound + (r.upperBound - r.lowerBound) * (Double(i) + 0.5) / 10
        let years = WateenAge.rawYears(input, v, sex: profile.sex, age: profile.age)
        if years > 0.05 { return addsYears.opacity(min(1, 0.3 + years / 1.6)) }
        return takesYears.opacity(input == .sleepHours ? 1 : min(1, 0.35 - years / 1.6))
    }

    var body: some View {
        let r = input.scale
        VStack(spacing: 3) {
            GeometryReader { g in
                let w = g.size.width
                if let value { Mark().fill(.wText).frame(width: 11, height: 7).position(x: w * place(value), y: 4) }
                HStack(spacing: 2) { ForEach(0..<10, id: \.self) { i in Capsule().fill(shade(i)) } }
                    .frame(height: 4).offset(y: 10)
                if let recent { Mark().rotation(.degrees(180)).fill(.wText2).frame(width: 9, height: 6).position(x: w * place(recent), y: 20) }
            }
            .frame(height: 24)
            HStack { Text(verbatim: input.end(r.lowerBound)); Spacer(); Text(verbatim: input.end(r.upperBound)) }
                .font(.wNum(12, .semibold)).foregroundStyle(.wText3)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private struct Mark: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in p.move(to: r.origin); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)); p.closeSubpath() }
        }
    }
}

private struct HabitRow<Extra: View>: View {
    let input: HealthspanInput
    let part: AgeContribution?
    let recent: Double?
    let profile: HealthspanProfile
    let open: Bool
    let toggle: () -> Void
    @ViewBuilder let extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: toggle) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(tr(input.title)).homeCaps(12.5)
                        Spacer()
                        Image(systemName: open ? "chevron.up" : "chevron.down").font(.w(13, .medium)).foregroundStyle(.wText2)
                    }
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(part.map { input.format($0.value) } ?? "--").font(.wNum(16, .bold)).foregroundStyle(.wText)
                            HabitScale(input: input, value: part?.value, recent: recent, profile: profile)
                        }
                        VStack(spacing: 0) {
                            Text(verbatim: part.map { signed($0.years) } ?? "--").font(.wNum(18, .bold)).monospacedDigit()
                                .foregroundStyle(part.map { $0.years > 0.05 ? addsYears : takesYears } ?? Palette.textTertiary)
                            Text(tr("years")).font(.w(12)).foregroundStyle(.wText2)
                        }
                        .frame(width: 50).padding(.top, 12)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr(input.title))
            .accessibilityValue(part.map { "\(input.format($0.value)), \(gapText($0.years))" } ?? tr("Not set"))
            .accessibilityAddTraits(.isButton)
            if open { details.transition(.opacity) }
        }
        .padding(18)
    }

    private func signed(_ y: Double) -> String { Fmt.signed(y).displayDigits }

    @ViewBuilder private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let part {
                Text(tr(part.years > 0.05 ? "Opportunity for improvement" : "Working in your favor")).font(.w(16, .semibold)).foregroundStyle(.wText)
                Text(sentence(part)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
            }
            Text(tr(input.why)).font(.w(14)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
            Text(verbatim: input.source).font(.w(12)).foregroundStyle(.wText3)
            extra
        }
    }

    private func sentence(_ p: AgeContribution) -> String {
        let years = Fmt.decimal(abs(p.years))
        let now = p.years > 0.05 ? tr("This adds %@ years to your Wateen Age. Your target is %@.", years, input.format(p.target))
            : tr("This takes %@ years off your Wateen Age.", years)
        guard let recent else { return now }
        let before = WateenAge.rawYears(input, p.value, sex: profile.sex, age: profile.age)
        let change = WateenAge.rawYears(input, recent, sex: profile.sex, age: profile.age) - before
        let trend = change < -0.1 ? "Your last 30 days are better than that (%@)." : change > 0.1 ? "Your last 30 days are behind that (%@)." : "Your last 30 days are about the same (%@)."
        return now + " " + tr(trend, input.format(recent))
    }
}

// MARK: Page

struct WateenAgeDetailView: View {
    @ObservedObject private var model = HealthspanModel.shared
    @AppStorage(AgeReveal.key) private var revealed = false
    @AppStorage(HealthspanKey.leanMassPct) private var leanPct = 0.0
    @AppStorage("wateenAge.settlingHidden") private var settlingHidden = false
    @State private var back = 0
    @State private var open: HealthspanInput? = .sleepRegularity
    @State private var gone = false
    @State private var info = false

    private var week: AgeWeek? { model.weeks.indices.contains(back) ? model.weeks[back] : nil }
    private var shown: WateenAgeResult? { back == 0 ? model.age : week?.age }

    var body: some View {
        Group {
            if model.age != nil && !revealed {
                AgeRevealView(result: model.age) { withAnimation(.easeInOut(duration: 0.5)) { revealed = true } }.transition(.opacity)
            } else {
                page.transition(.opacity)
            }
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text("Wateen Age").homeCaps(14)
                    if model.age != nil && revealed { Text(tr("Updates every day")).homeCaps(9.5, color: Palette.textTertiary) }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { info = true } label: { Image(systemName: "info.circle") }.accessibilityLabel(tr("About %@", tr("Wateen Age")))
            }
        }
        .task { await model.refresh() }
        .sheet(isPresented: $info) { AgeInfoSheet() }
        .onChange(of: leanPct) { Task { await model.refresh(force: true) } }
        .featureIntro(.wa)
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if model.weeks.count > 1 { pager.padding(.top, 4) }
                orb.padding(.top, 14)
                if let a = shown {
                    if a.days < 90 && !settlingHidden && back == 0 { settling(a).padding(.top, 16) }
                    PaceGauge(pace: a.pace, days: a.days).padding(.top, 30)
                    Text(verbatim: "\(tr("Estimate")) · \(tr("± %@ years", Fmt.decimal(a.range))) · \(tr("From %lld days of data", a.days))")
                        .font(.w(12.5)).foregroundStyle(.wText3).padding(.top, 14)
                    group("Sleep", [.sleepRegularity, .sleepHours], a)
                    group("Strain", [.zoneLow, .zoneHigh, .strength, .steps], a)
                    group("Fitness", [.vo2max, .restingHR, .leanMass], a)
                    NavigationLink { AchievementsView() } label: { achievements }.buttonStyle(.plain).padding(.top, 24)
                    if model.weeks.count > 1 { trends.padding(.top, 34) }
                    AgeWhatIf().padding(.top, 34)
                } else {
                    LockedAge(days: model.dataDays)
                        .padding(20).background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous)).padding(.top, 20)
                }
                AgeVO2Section().padding(.top, 12)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .coordinateSpace(name: "agePage")
        .refreshable { await model.refresh(force: true) }
        .overlay(alignment: .top) { if gone, let a = shown { header(a).transition(.move(edge: .top).combined(with: .opacity)) } }
        .animation(.easeOut(duration: 0.22), value: gone)
    }

    private var pager: some View {
        HStack(spacing: 14) {
            arrow("chevron.backward", "Previous week", on: back < model.weeks.count - 1) { back += 1 }
            Text(weekName).homeCaps(12).monospacedDigit().frame(minWidth: 130)
            arrow("chevron.forward", "Next week", on: back > 0) { back -= 1 }
        }
        .frame(maxWidth: .infinity)
    }
    private func arrow(_ symbol: String, _ label: String, on: Bool, _ go: @escaping () -> Void) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.25)) { go() } } label: {
            Image(systemName: symbol).font(.w(13, .semibold)).foregroundStyle(on ? Palette.textPrimary : Palette.textTertiary.opacity(0.6))
                .frame(width: 40, height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!on).accessibilityLabel(tr(label))
    }
    private var weekName: String {
        let end = week?.end ?? .now
        let start = Fmt.calendar.date(byAdding: .day, value: -6, to: end) ?? end
        return "\(Self.day(start)) - \(Self.day(end))"
    }
    static func day(_ d: Date) -> String { Fmt.format(d, .dateTime.month(.abbreviated).day()).displayDigits }

    private var orb: some View {
        ZStack {
            AgeOrb(size: 330, look: shown.map { OrbLook.of(gap: $0.gap) } ?? .locked, pace: shown?.pace ?? 1, interactive: true)
            if let a = shown {
                AgeWords(result: a).contentTransition(.numericText()).allowsHitTesting(false)
            } else {
                Image(systemName: "lock.fill").font(.w(30)).foregroundStyle(.white.opacity(0.85)).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            GeometryReader { g in
                Color.clear.onChange(of: g.frame(in: .named("agePage")).maxY < 90) { _, out in gone = out }
            }
        }
    }

    /// Once the big orb scrolls away: a small one between the gap and the pace.
    private func header(_ a: WateenAgeResult) -> some View {
        HStack(alignment: .center) {
            figure(Fmt.decimal(abs(a.gap)), a.gap < 0 ? "Years younger" : "Years older", Color(light: 0x137A74, dark: 0xA9E8E4))
            ZStack {
                AgeOrb(size: 92, look: OrbLook.of(gap: a.gap), pace: a.pace ?? 1)
                AgeWords(result: a, size: 24, gap: false)
            }
            figure(a.pace.map { tr("%@x", Fmt.decimal($0, 1)) } ?? "--", "Pace of Aging", Palette.textPrimary)
        }
        .padding(.horizontal, 14).padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(stops: [.init(color: Palette.pageTop, location: 0), .init(color: Palette.pageTop, location: 0.88), .init(color: Palette.pageTop.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea(edges: .top))
        .accessibilityHidden(true)
    }
    private func figure(_ value: String, _ name: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value.displayDigits).font(.wNum(17, .bold)).foregroundStyle(color)
            Text(tr(name)).homeCaps(9.5, color: Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private func settling(_ a: WateenAgeResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb").accessibilityHidden(true)
                Text(tr("Wateen Age is still settling")).font(.w(16, .medium))
                Spacer()
                Button { withAnimation { settlingHidden = true } } label: { Image(systemName: "xmark").font(.w(13, .medium)).foregroundStyle(.wText2).frame(width: 36, height: 30) }
                    .buttonStyle(.plain).accessibilityLabel(tr("Close"))
            }
            .foregroundStyle(Color(light: 0x2C6E9E, dark: 0x6FAEDB))
            Text(tr("It has %lld days to go on so far, so it can move up and down. It gets steadier as Wateen collects more.", a.days))
                .font(.w(15)).foregroundStyle(.wText).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(Color(light: 0xE3EEF6, dark: 0x1D2A35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func group(_ title: String, _ inputs: [HealthspanInput], _ a: WateenAgeResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(tr(title)).font(.w(20, .medium)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
                Spacer()
                key("arrowtriangle.down.fill", "6-month avg.", Palette.textPrimary)
                key("arrowtriangle.up.fill", "30-day avg.", Palette.textSecondary)
            }
            VStack(spacing: 0) {
                ForEach(inputs, id: \.self) { input in
                    HabitRow(input: input, part: a.contributions.first { $0.input == input }, recent: week?.recent.values[input],
                             profile: model.profile, open: open == input,
                             toggle: { withAnimation(.snappy) { open = open == input ? nil : input } }) { extra(input) }
                    if input != inputs.last { Divider().overlay(.wSeparator).padding(.horizontal, 18) }
                }
            }
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.top, 34)
    }
    private func key(_ symbol: String, _ words: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 8)).accessibilityHidden(true)
            Text(tr(words)).font(.w(13))
        }
        .foregroundStyle(color)
    }

    @ViewBuilder private func extra(_ input: HealthspanInput) -> some View {
        switch input {
        case .sleepHours: trendLink { TrendsView(metric: .sleepHours) }
        case .steps: trendLink { TrendsView(metric: .steps) }
        case .vo2max: trendLink { TrendsView(metric: .vo2max) }
        case .restingHR: trendLink { TrendsView(metric: .restingHR) }
        case .zoneLow: trendLink { ZoneTrendView(kind: .low) }
        case .zoneHigh: trendLink { ZoneTrendView(kind: .high) }
        case .strength: trendLink { ZoneTrendView(kind: .strength) }
        case .sleepRegularity: EmptyView()
        case .leanMass: AgeLeanMass()
        }
    }
    private func trendLink<D: View>(@ViewBuilder _ to: @escaping () -> D) -> some View {
        NavigationLink(destination: to) {
            HStack(spacing: 6) {
                Text(tr("View trend")).homeCaps(12, color: Palette.brand)
                Image(systemName: "arrow.forward").font(.w(12, .semibold)).foregroundStyle(Palette.brand).accessibilityHidden(true)
            }
            .frame(minHeight: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var achievements: some View {
        let earned = Achievements.shared.badges.filter { $0.category == .healthspan && $0.earned }.count
        return HStack(spacing: 16) {
            AgeOrb(size: 56, look: .younger, pace: 1.6)
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("Explore achievements")).font(.w(17, .semibold)).foregroundStyle(.wText)
                Text(tr("Healthspan achievements earned: %lld", earned)).font(.w(14)).foregroundStyle(.wText2)
            }
            Spacer()
            Image(systemName: "chevron.forward").font(.w(14, .medium)).foregroundStyle(.wText2)
        }
        .padding(16)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.wSeparator, lineWidth: 1))
        .contentShape(Rectangle())
    }

    // MARK: Trends

    private var trends: some View {
        let weeks = Array(model.weeks.reversed())
        return VStack(alignment: .leading, spacing: 12) {
            Text(tr("Trend View")).font(.w(20, .medium)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
            chartCard("Wateen Age trend") {
                HStack(spacing: 14) {
                    legend("Your Wateen Age", addsYears)
                    legend("Your age", Palette.textPrimary)
                }
                Chart {
                    ForEach(weeks) { w in
                        LineMark(x: .value("Week", w.end), y: .value("Years", Double(w.age.chronological)), series: .value("Line", "real"))
                            .foregroundStyle(Palette.textPrimary.opacity(0.8))
                        LineMark(x: .value("Week", w.end), y: .value("Years", w.age.age), series: .value("Line", "wateen"))
                            .foregroundStyle(tone(w.age.gap)).interpolationMethod(.monotone)
                        PointMark(x: .value("Week", w.end), y: .value("Years", w.age.age)).foregroundStyle(tone(w.age.gap)).symbolSize(w.id == weeks.last?.id ? 60 : 22)
                    }
                }
                .chartYScale(domain: ageRange(weeks))
                .modifier(AgeChart(weeks: weeks, digits: 0, suffix: ""))
            }
            if weeks.contains(where: { $0.age.pace != nil }) {
                chartCard("Pace of Aging trend") {
                    Chart {
                        RuleMark(y: .value("Pace", 1)).foregroundStyle(Palette.textPrimary.opacity(0.8)).lineStyle(StrokeStyle(lineWidth: 1.5))
                        ForEach(weeks) { w in
                            if let p = w.age.pace {
                                LineMark(x: .value("Week", w.end), y: .value("Pace", p)).foregroundStyle(Palette.brand).interpolationMethod(.monotone)
                                PointMark(x: .value("Week", w.end), y: .value("Pace", p)).foregroundStyle(Palette.brand).symbolSize(w.id == weeks.last?.id ? 60 : 22)
                            }
                        }
                    }
                    .chartYScale(domain: -1.0...3.0)
                    .modifier(AgeChart(weeks: weeks, digits: 1, suffix: "x"))
                }
            }
        }
    }
    private func tone(_ gap: Double) -> Color { gap <= -0.25 ? takesYears : gap < 0.25 ? Palette.brand : addsYears }
    private func ageRange(_ weeks: [AgeWeek]) -> ClosedRange<Double> {
        let all = weeks.flatMap { [$0.age.age, Double($0.age.chronological)] }
        return ((all.min() ?? 20) - 1.5).rounded(.down)...((all.max() ?? 30) + 1.5).rounded(.up)
    }
    private func legend(_ words: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(tr(words)).homeCaps(10.5, color: Palette.textSecondary)
        }
    }
    private func chartCard<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr(title)).homeCaps(12.5)
            content()
        }
        .padding(18)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

private struct AgeChart: ViewModifier {
    let weeks: [AgeWeek]
    let digits: Int
    let suffix: String
    func body(content: Content) -> some View {
        content
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: weeks.enumerated().filter { (weeks.count - 1 - $0.offset) % 2 == 0 }.map(\.element.end)) { v in
                    AxisValueLabel { if let d = v.as(Date.self) { Text(WateenAgeDetailView.day(d)).font(.w(11)).foregroundStyle(.wText3) } }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 5)) { v in
                    AxisGridLine().foregroundStyle(Palette.separator)
                    AxisValueLabel { if let n = v.as(Double.self) { Text(verbatim: (Fmt.decimal(n, digits) + suffix).displayDigits).font(.wNum(11)).foregroundStyle(.wText3) } }
                }
            }
            .frame(height: 210)
            .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: The first look

/// Grey until you press the button; then the colour comes in and your age with it.
struct AgeRevealView: View {
    let result: WateenAgeResult?
    let done: () -> Void
    @State private var shown: Bool
    @State private var words: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(result: WateenAgeResult?, shown: Bool = false, done: @escaping () -> Void) {
        self.result = result; self.done = done
        _shown = State(initialValue: shown); _words = State(initialValue: shown)
    }

    var body: some View {
        let gap = result?.gap ?? 0
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 8)
            ZStack {
                AgeOrb(size: 340, look: shown ? OrbLook.of(gap: gap) : .hidden, pace: 1.5, interactive: true)
                if words, let result { AgeWords(result: result).transition(.opacity.combined(with: .scale(scale: 0.92))).allowsHitTesting(false) }
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 8)
            VStack(alignment: .leading, spacing: 10) {
                Text(tr(shown ? title(gap) : "Ready to view your Wateen Age?")).font(.w(26, .semibold)).foregroundStyle(.wText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(tr(shown ? note(gap) : "See how your habits are shaping your long-term health.")).font(.w(16)).foregroundStyle(.wBody)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .id(shown).transition(.opacity)
            Button { if shown { done() } else { reveal() } } label: {
                Text(tr(shown ? "Done" : "Reveal Wateen Age")).homeCaps(14, color: shown ? Palette.onInk : .black)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(shown ? Palette.ink : Color(hex: 0x19EC8A), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 26)
        }
        .padding(.horizontal, 22).padding(.bottom, 18)
        .sensoryFeedback(.success, trigger: words)
    }

    private func reveal() {
        withAnimation(.easeInOut(duration: 0.6)) { shown = true }
        withAnimation(.easeOut(duration: 0.9).delay(reduceMotion ? 0 : 0.9)) { words = true }
    }
    private func title(_ gap: Double) -> String { gap <= -0.25 ? "You're trending younger" : gap < 0.25 ? "You're right on track" : "You're trending older" }
    private func note(_ gap: Double) -> String {
        gap <= -0.25 ? "Your Wateen Age is younger than your real age. Keep doing what works."
            : gap < 0.25 ? "Your Wateen Age is close to your real age, a sign of balanced habits."
            : "Your Wateen Age is older than your real age. One small change at a time can bring it down."
    }
}
