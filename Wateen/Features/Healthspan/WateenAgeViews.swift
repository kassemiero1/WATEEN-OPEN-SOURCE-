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

func gapText(_ gap: Double) -> String {
    if abs(gap) < 0.25 { return tr("Same as your age") }
    return gap < 0 ? tr("%@ years younger", Fmt.decimal(abs(gap))) : tr("%@ years older", Fmt.decimal(abs(gap)))
}

// MARK: Card

struct LockedAge: View {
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

struct VO2Summary: View {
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

// MARK: Pieces of the page (WateenAgePage.swift)

struct AgeWhatIf: View {
    @ObservedObject private var model = HealthspanModel.shared
    @State private var tryValues: [HealthspanInput: Double] = [:]

    var body: some View { whatIf }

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
}

struct AgeVO2Section: View {
    @ObservedObject private var model = HealthspanModel.shared
    @State private var addingTest = false

    var body: some View {
        vo2Section.sheet(isPresented: $addingTest) { VO2TestSheet { Task { await model.refresh(force: true) } } }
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
}

/// Under the Lean body mass row.
struct AgeLeanMass: View {
    @AppStorage(HealthspanKey.leanMassPct) private var leanPct = 0.0
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("Optional. The share of your weight that isn't fat, from a body-composition scale. Left out of Wateen Age until you set it."))
                .font(.w(13)).foregroundStyle(.wText3).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(leanPct > 0 ? tr("%@%%", Fmt.number(leanPct)) : tr("Not set")).font(.w(16, .semibold)).foregroundStyle(.wText).monospacedDigit()
                Spacer()
                if leanPct > 0 { Button(tr("Clear")) { leanPct = 0 }.font(.w(15)).tint(.wBrand) }
                Stepper(tr("Lean body mass"), value: $leanPct, in: 0...95, step: 1).labelsHidden()
            }
        }
        .padding(.top, 4)
    }
}

/// What the page means and how it's worked out, behind its (i).
struct AgeInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var intro = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Button { intro = true } label: { Label(tr("Replay the introduction"), systemImage: "play.circle").font(.w(16, .semibold)) }
                        .tint(.wBrand).padding(.top, 20)
                    explainer("What is Wateen Age?", [
                        "Wateen Age shows how your body is aging, from your sleep, activity and fitness over the last six months. Because it looks at six months, it moves slowly: you'll usually see a change after a few weeks of new habits.",
                        "A Wateen Age equal to your real age means you're meeting the guidelines for good long-term health.",
                    ])
                    explainer("Wateen Age explained", [
                        "Younger (lower than your real age): you're doing better than the guidelines for good long-term health.",
                        "On track (the same as your real age): you're meeting the guidelines for good long-term health.",
                        "Older (higher than your real age): you're not meeting the guidelines yet. Start with the habits marked in orange: they add the most years.",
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
                    aboutSection.padding(.top, 34)
                }
                .padding(.horizontal, 20).padding(.bottom, 40)
            }
            .whoopPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Text("Wateen Age").homeCaps(15) }
                ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } }
            }
            .fullScreenCover(isPresented: $intro) { IntroView(set: .wa) }
        }
    }

    private func explainer(_ title: String, _ paragraphs: [String]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr(title)).font(.w(26, .medium)).foregroundStyle(.wText)
                .accessibilityAddTraits(.isHeader)
            ForEach(paragraphs, id: \.self) { Text(tr($0)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.top, 40)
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
