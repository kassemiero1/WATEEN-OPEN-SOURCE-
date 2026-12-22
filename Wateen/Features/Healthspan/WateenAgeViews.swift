import SwiftUI
import WateenCore

// MARK: - Wateen Age (Health tab card + detail page)
//
// Design approved on the review board (wateen-ui/wateen-age). The age uses the
// AI violet-blue gradient (it's a model's estimate); mint = years off,
// coral = years added; VO2 max is activity blue.

extension HealthspanInput {
    var title: String {
        switch self {
        case .sleepHours: "Sleep"
        case .sleepRegularity: "Sleep regularity"
        case .zoneLow: "Zones 1–3"
        case .zoneHigh: "Zones 4–5"
        case .strength: "Strength training"
        case .steps: "Steps"
        case .vo2max: "VO2 max"
        case .restingHR: "Resting heart rate"
        case .leanMass: "Lean body mass"
        }
    }

    func format(_ v: Double) -> String {
        switch self {
        case .sleepHours: Fmt.duration(hours: v)
        case .sleepRegularity, .leanMass: tr("%@%%", Fmt.number(v.rounded()))
        case .zoneLow, .zoneHigh, .strength: tr("%@ min/wk", Fmt.number(v.rounded()))
        case .steps: tr("%@/day", Fmt.number((v / 100).rounded() * 100))
        case .vo2max: Fmt.decimal(v)
        case .restingHR: tr("%@ bpm", Fmt.number(v.rounded()))
        }
    }

    var why: String {
        switch self {
        case .sleepHours: "Sleeping under 7 hours is linked to higher risk. 7 to 9 hours is the target."
        case .sleepRegularity: "Going to bed and waking at the same times is linked to longer life, even more than sleep length."
        case .zoneLow: "Moderate activity, like brisk walking. 150 minutes a week is the guideline; more keeps helping up to about 600."
        case .zoneHigh: "Hard effort, where talking is difficult. Even 20 minutes a week counts."
        case .strength: "30 to 60 minutes a week of strength training is linked to the lowest risk. More than that adds little."
        case .steps: "Risk falls with each extra 1,000 steps up to about 8,000 a day, then more slowly."
        case .vo2max: "Fitness is one of the strongest signs of a long life. Compared with the average for your age and sex."
        case .restingHR: "A lower resting heart rate during sleep usually means a fitter heart."
        case .leanMass: "More muscle for your weight is linked to longer life. Enter it from a body-composition scale."
        }
    }
}

private func gapText(_ gap: Double) -> String {
    if abs(gap) < 0.25 { return tr("Same as your age") }
    return gap < 0 ? tr("%@ years younger", Fmt.decimal(abs(gap))) : tr("%@ years older", Fmt.decimal(abs(gap)))
}

private func paceTitle(_ b: PaceBand) -> String {
    switch b {
    case .reversing: tr("Reversing")
    case .slowing: tr("Slowing")
    case .steady: tr("Steady")
    case .accelerated: tr("Faster")
    }
}

private func paceNote(_ b: PaceBand) -> String {
    switch b {
    case .reversing: tr("Your last 30 days are turning your Wateen Age back.")
    case .slowing: tr("You're aging slower than the calendar.")
    case .steady: tr("You're aging at the same speed as the calendar.")
    case .accelerated: tr("Your last 30 days are aging you faster than the calendar.")
    }
}

// MARK: Card

/// Health tab card. Tap opens the detail page.
struct WateenAgeCard: View {
    @ObservedObject private var model = HealthspanModel.shared

    var body: some View {
        NavigationLink {
            WateenAgeDetailView()
        } label: {
            VStack(spacing: Spacing.s) {
                Card {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        HStack {
                            CardTitle(title: "Wateen Age", symbol: "hourglass", color: Palette.ai)
                            Spacer()
                            ClaimChip(kind: .estimate)
                            Image(systemName: "chevron.forward").font(.w(.footnote, .semibold)).foregroundStyle(.wText3)
                        }
                        if let a = model.age {
                            AgeHero(result: a, compact: true)
                        } else {
                            LockedAge(days: model.dataDays)
                        }
                    }
                }
                if let v = model.vo2 { VO2Summary(vo2: v, profile: model.profile) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .task { await model.refresh() }
    }
}

private struct LockedAge: View {
    let days: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("Unlocks after %lld days of sleep, heart rate and steps.", WateenAge.minDays))
                .font(.w(.subheadline)).foregroundStyle(.wText2)
            Meter(value: min(1, Double(days) / Double(WateenAge.minDays)), stops: CategoryGradient.ai)
            Text(tr("%lld of %lld days", days, WateenAge.minDays)).font(.w(.caption)).foregroundStyle(.wText3)
            Text(tr("Importing a Whoop export fills this in right away.")).font(.w(.caption)).foregroundStyle(.wText3)
        }
    }
}

private struct AgeHero: View {
    let result: WateenAgeResult
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.decimal(result.age).displayDigits)
                    .font(.wNum(compact ? 52 : 60, .bold)).monospacedDigit()
                    .foregroundStyle(CategoryGradient.horizontal(CategoryGradient.ai))
                Text(compact ? tr("years") : tr("± %@ years", Fmt.decimal(result.range)))
                    .font(.w(.headline)).foregroundStyle(.wText2)
            }
            .accessibilityElement(children: .combine)
            Text(verbatim: "\(tr("Your age: %lld", result.chronological)) · \(gapText(result.gap))")
                .font(.w(.subheadline)).foregroundStyle(.wText2)
            AgeRuler(result: result).padding(.top, 6)
            PaceRow(pace: result.pace, days: result.days)
        }
    }
}

/// WHOOP-115: PACE OF AGING, Slow ... value ... Fast over a row of ticks from -1.0x to 3.0x,
/// the tick at the value tall and bright.
private struct PaceGauge: View {
    let pace: Double?
    let days: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pace of Aging").homeCaps(13)
            if let pace {
                let x = min(1, max(0, (pace + 1) / 4))
                ZStack {
                    HStack {
                        Label { Text("Slow") } icon: { Image(systemName: "tortoise") }.font(.w(15)).foregroundStyle(.wText2)
                        Spacer()
                        Label { Text("Fast") } icon: { Image(systemName: "hare") }.labelStyle(TrailingIcon()).font(.w(15)).foregroundStyle(.wText2)
                    }
                    Text(tr("%@x", Fmt.decimal(pace, 1)).displayDigits).font(.wNum(24, .bold)).monospacedDigit().foregroundStyle(.wText)
                }
                Canvas { c, sz in
                    let n = 61
                    let sel = Int((x * Double(n - 1)).rounded())
                    for i in 0..<n {
                        let px = sz.width * CGFloat(i) / CGFloat(n - 1)
                        let on = i == sel
                        let h: CGFloat = on ? sz.height : sz.height * 0.6
                        c.fill(Path(CGRect(x: px - (on ? 1.5 : 0.75), y: (sz.height - h) / 2, width: on ? 3 : 1.5, height: h)),
                               with: .color(on ? Palette.textPrimary : Palette.textSecondary.opacity(abs(i - sel) < 4 ? 0.9 : 0.45)))
                    }
                }
                .frame(height: 40)
                .environment(\.layoutDirection, .leftToRight)
                HStack {
                    Text(verbatim: "-1.0x"); Spacer(); Text(verbatim: "1.0x"); Spacer(); Text(verbatim: "3.0x")
                }
                .font(.w(13, .semibold)).foregroundStyle(.wText3)
                .environment(\.layoutDirection, .leftToRight)
                Text(paceNote(PaceBand(pace))).font(.w(15)).foregroundStyle(.wText2).padding(.top, 4)
            } else {
                Text(tr("Unlocks after %lld days of data (%lld so far).", WateenAge.paceMinDays, days))
                    .font(.w(15)).foregroundStyle(.wText2)
            }
        }
        .padding(22)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private struct TrailingIcon: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 6) { configuration.title; configuration.icon }
        }
    }
}

/// Real age (line) and Wateen Age (dot) with its range on one ruler.
private struct AgeRuler: View {
    let result: WateenAgeResult
    var body: some View {
        let lo = Double(result.chronological - 8), hi = Double(result.chronological + 8)
        let p = { (x: Double) in (min(hi, max(lo, x)) - lo) / (hi - lo) }
        VStack(spacing: 4) {
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(.wTrack).frame(height: 6)
                    Capsule().fill(CategoryGradient.horizontal(CategoryGradient.ai)).opacity(0.35)
                        .frame(width: max(6, w * (p(result.age + result.range) - p(result.age - result.range))), height: 6)
                        .offset(x: w * p(result.age - result.range))
                    Rectangle().fill(.wText).frame(width: 2, height: 22).offset(x: w * p(Double(result.chronological)) - 1)
                    Circle().fill(CategoryGradient.horizontal(CategoryGradient.ai)).frame(width: 20, height: 20)
                        .overlay(Circle().stroke(.wSurface, lineWidth: 3))
                        .offset(x: w * p(result.age) - 10)
                }
                .frame(height: 22)
            }
            .frame(height: 22)
            HStack {
                ForEach([-8, -4, 0, 4, 8], id: \.self) { d in
                    Text(Fmt.number(result.chronological + d).displayDigits).font(.w(.caption2)).foregroundStyle(.wText3)
                    if d != 8 { Spacer() }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct PaceRow: View {
    let pace: Double?
    let days: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(tr("Pace of Aging")).font(.w(.subheadline, .semibold))
                Spacer()
                if let pace { Text(tr("%@×", Fmt.decimal(pace, 2))).font(.w(.subheadline, .bold)).monospacedDigit() }
            }
            if let pace {
                let band = PaceBand(pace)
                let all: [PaceBand] = [.reversing, .slowing, .steady, .accelerated]
                HStack(spacing: 3) {
                    ForEach(all, id: \.self) { b in
                        VStack(spacing: 4) {
                            Capsule().fill(b == band ? AnyShapeStyle(CategoryGradient.horizontal(CategoryGradient.ai)) : AnyShapeStyle(Palette.track)).frame(height: 8)
                            Text(paceTitle(b)).font(.caption2.weight(b == band ? .bold : .regular))
                                .foregroundStyle(b == band ? Palette.textPrimary : Palette.textTertiary)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(tr("Pace of Aging")) \(Fmt.decimal(pace, 2)), \(paceTitle(band))")
            } else {
                Text(tr("Unlocks after %lld days of data (%lld so far).", WateenAge.paceMinDays, days))
                    .font(.w(.caption)).foregroundStyle(.wText3)
            }
        }
        .padding(.top, 8)
    }
}

private struct VO2Summary: View {
    let vo2: VO2Estimate
    let profile: HealthspanProfile
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    CardTitle(title: "VO2 max", symbol: "lungs.fill", color: Palette.strain)
                    Spacer()
                    ClaimChip(kind: .estimate)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Fmt.number(vo2.value.rounded()).displayDigits).font(.wNum(40, .bold))
                        .foregroundStyle(.wStrain).monospacedDigit()
                    Text(tr("± %@ mL/kg/min", Fmt.number(vo2.error.rounded()))).font(.w(.subheadline)).foregroundStyle(.wText2)
                }
                Text(normLine).font(.w(.subheadline)).foregroundStyle(.wText2)
            }
        }
    }

    private var normLine: String {
        let n = VO2Max.norm(age: profile.age, sex: profile.sex)
        let who = profile.sex == .male ? tr("men") : tr("women")
        let d = vo2.value - n
        let key = abs(d) < 2 ? "About average for %@ aged %lld (median %@)." : d > 0 ? "Above average for %@ aged %lld (median %@)." : "Below average for %@ aged %lld (median %@)."
        return tr(key, who, profile.age, Fmt.number(n.rounded()))
    }
}

// MARK: Detail page

struct WateenAgeDetailView: View {
    @ObservedObject private var model = HealthspanModel.shared
    @State private var open: HealthspanInput?
    @State private var tryValues: [HealthspanInput: Double] = [:]
    @State private var addingTest = false
    @AppStorage(HealthspanKey.leanMassPct) private var leanPct = 0.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    AgeOrb(size: 230)
                    if let a = model.age {
                        VStack(spacing: 2) {
                            Text(Fmt.decimal(a.age).displayDigits).font(.wNum(54, .bold)).monospacedDigit().foregroundStyle(.white)
                            Text("Wateen Age").homeCaps(12, color: .white)
                            Text(gapText(a.gap)).font(.w(14, .medium)).foregroundStyle(.white.opacity(0.85)).padding(.top, 4)
                        }
                        .accessibilityElement(children: .combine)
                    } else {
                        Image(systemName: "lock.fill").font(.w(30)).foregroundStyle(.white.opacity(0.85)).accessibilityHidden(true)
                    }
                }
                .frame(maxWidth: .infinity).padding(.top, 20)

                if let a = model.age {
                    HStack {
                        ClaimChip(kind: .estimate)
                        Spacer()
                        Text(tr("From %lld days of data", a.days)).font(.w(.footnote)).foregroundStyle(.wText2)
                    }
                    .padding(.top, 24)
                    VStack(alignment: .leading, spacing: 12) {
                        Text(verbatim: "\(tr("Your age: %lld", a.chronological)) · \(tr("± %@ years", Fmt.decimal(a.range)))")
                            .font(.w(15)).foregroundStyle(.wText2)
                        AgeRuler(result: a)
                    }
                    .padding(20).background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous)).padding(.top, 12)
                    PaceGauge(pace: a.pace, days: a.days).padding(.top, 12)
                } else {
                    LockedAge(days: model.dataDays)
                        .padding(20).background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous)).padding(.top, 24)
                }

                if let a = model.age {
                    contributions(a).padding(.top, 12)
                    whatIf.padding(.top, 12)
                }

                explainer("What is Wateen Age?", [
                    "Wateen Age shows how your body is aging, from your sleep, activity and fitness over the last six months. Because it looks at six months, it moves slowly: you'll usually see a change after a few weeks of new habits.",
                    "A Wateen Age equal to your real age means you're meeting the guidelines for good long-term health.",
                ])
                explainer("Wateen Age explained", [
                    "Younger (lower than your real age): you're doing better than the guidelines for good long-term health.",
                    "On track (the same as your real age): you're meeting the guidelines for good long-term health.",
                    "Older (higher than your real age): you're not meeting the guidelines yet. Work on the habits that add the most years in What changes your age.",
                ])
                explainer("Track progress", [
                    "The biggest changes come from keeping healthy habits for several weeks, not a few days.",
                    "Your Wateen Age rises with your real age. Watch the gap between the two to see your habits working.",
                ])
                explainer("What is Pace of Aging?", [
                    "Pace of Aging is how fast your Wateen Age is changing, on a scale from -1.0x to 3.0x, like a speedometer for your Wateen Age.",
                    "It uses your last 30 days, so it reacts to new habits sooner than Wateen Age does.",
                ])
                explainer("Pace of Aging explained", [
                    "Faster (more than 1.1x): your Wateen Age is rising faster than your real age.",
                    "Steady (0.9x to 1.1x): your Wateen Age is rising at the same speed as your real age.",
                    "Slowing (0x to 0.9x): your Wateen Age is rising slower than your real age.",
                    "Reversing (less than 0x): your Wateen Age is going down even as your real age goes up.",
                ])

                vo2Section.padding(.top, 34)
                leanSection.padding(.top, 12)
                aboutSection.padding(.top, 12)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Wateen Age").homeCaps(15) } }
        .task { await model.refresh() }
        .refreshable { await model.refresh(force: true) }
        .sheet(isPresented: $addingTest) { VO2TestSheet { Task { await model.refresh(force: true) } } }
        .onChange(of: leanPct) { Task { await model.refresh(force: true) } }
    }

    private func explainer(_ title: String, _ paragraphs: [String]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr(title)).font(.w(26, .medium)).foregroundStyle(.wText)
                .accessibilityAddTraits(.isHeader)
            ForEach(paragraphs, id: \.self) { Text(tr($0)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.top, 40)
    }

    private func contributions(_ a: WateenAgeResult) -> some View {
        let mx = max(1, a.contributions.map { abs($0.years) }.max() ?? 1)
        return WhoopBox {
            VStack(alignment: .leading, spacing: 0) {
                Text("What changes your age").homeCaps(13).padding(.bottom, 8)
                ForEach(a.contributions) { c in
                    Button { withAnimation(.snappy) { open = open == c.input ? nil : c.input } } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: Spacing.xs) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(tr(c.input.title)).font(.w(.subheadline))
                                    Text(verbatim: "\(c.input.format(c.value)) · \(tr("Target %@", c.input.format(c.target)))")
                                        .font(.w(.caption)).foregroundStyle(.wText3)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                DivergingBar(years: c.years, max: mx).frame(width: 90)
                                Text(verbatim: "\(c.years < 0 ? "−" : "+")\(Fmt.decimal(abs(c.years)))".displayDigits)
                                    .font(.w(.subheadline, .semibold)).monospacedDigit()
                                    .foregroundStyle(c.years < 0 ? Palette.recovery : Palette.sleep)
                                    .frame(width: 48, alignment: .trailing)
                            }
                            if open == c.input {
                                Text(tr(c.input.why)).font(.w(.caption)).foregroundStyle(.wText2)
                                Text(c.input.source).font(.w(.caption2)).foregroundStyle(.wText3)
                            }
                        }
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(tr(c.input.title)), \(c.input.format(c.value)), \(c.years < 0 ? tr("%@ years younger", Fmt.decimal(abs(c.years))) : tr("%@ years older", Fmt.decimal(abs(c.years))))")
                    if c.id != a.contributions.last?.id { Divider().overlay(.wSeparator) }
                }
                Text(tr("Tap a row to see why it counts and the study behind it.")).font(.w(.caption)).foregroundStyle(.wText3).padding(.top, 6)
            }
        }
    }

    private var whatIf: some View {
        let sliders: [(HealthspanInput, ClosedRange<Double>, Double)] = [
            (.steps, 2000...15000, 500), (.sleepHours, 4...9.5, 0.25), (.zoneLow, 0...600, 10),
            (.zoneHigh, 0...200, 5), (.strength, 0...150, 10),
        ]
        return WhoopBox {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Try a change").homeCaps(13)
                Text(tr("Move a slider to see what one habit would do.")).font(.w(.caption)).foregroundStyle(.wText3)
                if let base = model.averages {
                    ForEach(sliders.indices, id: \.self) { i in
                        let (input, range, step) = sliders[i]
                        let now = tryValues[input] ?? base.values[input]
                        if let now {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack {
                                    Text(tr(input.title)).font(.w(.subheadline, .medium))
                                    Spacer()
                                    Text(input.format(now)).font(.w(.subheadline)).monospacedDigit().foregroundStyle(.wText2)
                                }
                                Slider(value: Binding(get: { min(range.upperBound, max(range.lowerBound, now)) },
                                                      set: { tryValues[input] = $0 }), in: range, step: step)
                                    .tint(.wBrand)
                                    .accessibilityLabel(tr(input.title))
                            }
                        }
                    }
                    if let r = tried(base) {
                        HStack {
                            Text(tr("Wateen Age would be %@", Fmt.decimal(r.age)))
                            Spacer()
                            Text(gapText(r.gap)).foregroundStyle(r.gap < 0 ? Palette.recovery : Palette.sleep)
                        }
                        .font(.w(.subheadline, .semibold))
                        .padding(Spacing.s)
                        .background(.wRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        if !tryValues.isEmpty {
                            Button(tr("Reset")) { tryValues = [:] }.font(.w(.subheadline)).tint(.wBrand)
                        }
                    }
                }
            }
        }
    }

    private func tried(_ base: HealthspanAverages) -> WateenAgeResult? {
        var a = base
        for (k, v) in tryValues { a.values[k] = v }
        return WateenAge.score(a, profile: model.profile, vo2Error: model.vo2?.error ?? 5)
    }

    private var vo2Section: some View {
        WhoopBox {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    CardTitle(title: "VO2 max", symbol: "lungs.fill", color: Palette.strain)
                    Spacer()
                    ClaimChip(kind: .estimate)
                }
                if let v = model.vo2 {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.decimal(v.value).displayDigits).font(.wNum(40, .bold))
                            .foregroundStyle(.wStrain).monospacedDigit()
                        Text(tr("± %@ mL/kg/min", Fmt.number(v.error.rounded()))).font(.w(.subheadline)).foregroundStyle(.wText2)
                    }
                    MethodRow(done: true, title: tr("Formula (Nes 2011): %@", Fmt.decimal(v.nes)),
                              detail: tr("Age, BMI, sleeping heart rate %@ bpm and your activity (%@ of 14.5).", Fmt.number(v.restingHR.rounded()), Fmt.decimal(v.activityIndex)))
                    if let u = v.uth {
                        MethodRow(done: true, title: tr("Max heart rate method (Uth 2004): %@", Fmt.decimal(u)),
                                  detail: tr("Uses the highest heart rate the band has seen: %@ bpm.", Fmt.number((v.maxHR ?? 0).rounded())))
                    } else {
                        MethodRow(done: false, title: tr("Max heart rate method (Uth 2004)"),
                                  detail: tr("Starts after a hard workout where your heart rate gets close to its max."))
                    }
                    MethodRow(done: v.calibrated, title: v.calibrated ? tr("Corrected by your test results: %@", (v.calibration >= 0 ? "+" : "−") + Fmt.decimal(abs(v.calibration))) : tr("Your own test results"),
                              detail: tr("A lab test or WHOOP's VO2 max makes this more accurate."))
                } else {
                    Text(tr("Appears after 7 nights with the band.")).font(.w(.subheadline)).foregroundStyle(.wText2)
                }
                let refs = HealthspanSettings.refs
                ForEach(refs, id: \.self) { r in
                    HStack {
                        Text(r.kind == .lab ? tr("Lab test") : tr("WHOOP"))
                        Text(Fmt.decimal(r.value).displayDigits).monospacedDigit()
                        Spacer()
                        Text(r.date, style: .date).foregroundStyle(.wText3)
                        Button(role: .destructive) {
                            HealthspanSettings.refs.removeAll { $0 == r }
                            Task { await model.refresh(force: true) }
                        } label: { Image(systemName: "minus.circle.fill") }
                        .accessibilityLabel(tr("Delete"))
                    }
                    .font(.w(.subheadline))
                }
                Button { addingTest = true } label: { Label(tr("Add a test result"), systemImage: "plus") }
                    .font(.w(.subheadline, .semibold)).tint(.wBrand).padding(.top, 4)
            }
        }
    }

    private var leanSection: some View {
        WhoopBox {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    Text(tr("Lean body mass")).font(.w(.headline))
                    Spacer()
                    Text(leanPct > 0 ? tr("%@%%", Fmt.number(leanPct)) : tr("Not set")).foregroundStyle(.wText2).monospacedDigit()
                }
                Text(tr("Optional. The share of your weight that isn't fat, from a body-composition scale. Left out of Wateen Age until you set it."))
                    .font(.w(.caption)).foregroundStyle(.wText3)
                Stepper(tr("Lean body mass"), value: $leanPct, in: 0...95, step: 1).labelsHidden()
                if leanPct > 0 { Button(tr("Clear")) { leanPct = 0 }.font(.w(.subheadline)).tint(.wBrand) }
            }
        }
    }

    private var aboutSection: some View {
        WhoopBox {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(tr("How Wateen Age works")).font(.w(.headline))
                Text(tr("Each habit changes long-term health risk by an amount measured in large published studies. Wateen turns that risk into years (about 10% more risk is one year older) and compares you with someone who meets the health guidelines. Habits that go together, like fitness and resting heart rate, are counted with an overlap correction so nothing is counted twice. It uses your last 6 months; Pace of Aging compares your last 30 days with that."))
                    .font(.w(.subheadline)).foregroundStyle(.wText2)
                Text(tr("This is an estimate, not a medical test. The studies show links between habits and health, not proof that one causes the other."))
                    .font(.w(.subheadline)).foregroundStyle(.wText2)
                Text(tr("Sources")).font(.w(.subheadline, .semibold)).padding(.top, 4)
                ForEach(sources, id: \.self) { Text($0).font(.w(.caption)).foregroundStyle(.wText3) }
            }
        }
    }

    private var sources: [String] {
        HealthspanInput.allCases.map(\.source).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } } + [
            "Nes et al., Med Sci Sports Exerc 2011 (VO2 max formula)",
            "Uth et al., Eur J Appl Physiol 2004 (VO2 max from heart rate)",
            "Kaminsky et al., Mayo Clin Proc 2015 (VO2 max norms)",
            "WHOOP Healthspan white paper, 2025 (method idea)",
        ]
    }
}

/// A WHOOP card: the filled rounded box with roomy padding.
private struct WhoopBox<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content.frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct DivergingBar: View {
    let years: Double
    let max: Double
    var body: some View {
        GeometryReader { g in
            let half = g.size.width / 2
            let w = Swift.max(4, half * Swift.min(1, abs(years) / max))
            ZStack(alignment: .leading) {
                Capsule().fill(.wTrack)
                Capsule().fill(years < 0 ? Palette.recovery : Palette.sleep)
                    .frame(width: w)
                    .offset(x: years < 0 ? half - w : half)
                Rectangle().fill(.wText3).frame(width: 1, height: 14).offset(x: half, y: 0)
            }
            .frame(height: 8)
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16)
        .accessibilityHidden(true)
    }
}

private struct MethodRow: View {
    let done: Bool
    let title: String
    let detail: String
    var body: some View {
        HStack(alignment: .top, spacing: Spacing.xs) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").accessibilityHidden(true).foregroundStyle(done ? Palette.strain : Palette.textTertiary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.w(.subheadline))
                Text(detail).font(.w(.caption)).foregroundStyle(.wText3)
            }
        }
    }
}

private struct VO2TestSheet: View {
    var onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var value = 45.0
    @State private var date = Date.now
    @State private var kind = VO2Reference.Kind.lab

    var body: some View {
        NavigationStack {
            Form {
                Picker(tr("Source"), selection: $kind) {
                    Text(tr("Lab test")).tag(VO2Reference.Kind.lab)
                    Text(tr("WHOOP")).tag(VO2Reference.Kind.whoop)
                }
                .pickerStyle(.segmented)
                Stepper(value: $value, in: 15...90, step: 0.5) {
                    HStack { Text(tr("VO2 max")); Spacer(); Text(Fmt.decimal(value).displayDigits).monospacedDigit() }
                }
                WDatePicker("Date", selection: $date, maximum: .now)
                Section {
                    Text(tr("Wateen moves its estimate toward your results. A lab test counts more than WHOOP's number."))
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                }
            }
            .navigationTitle(tr("Add a test result"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        HealthspanSettings.refs.append(VO2Reference(date: date, value: value, kind: kind))
                        onSave(); dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
