import SwiftUI
import WateenCore

// MARK: - Hormonal insights setup
//
// WHOOP's flow: two intro pages, "Are you pregnant?", then numbered steps with a
// NEXT arrow inside a ring that fills step by step, SKIP THIS on the optional ones.
// Wateen asks only what it uses: goals, contraception, the last period, the
// typical cycle length (used until two periods are logged) and usual symptoms. Everything stays on this iPhone.

/// WHOOP's phase colours: menstrual red, follicular lavender, ovulatory blue, luteal purple.
enum CyclePhaseColor {
    static let menstrual = Color(hex: 0xE5484D)
    static let follicular = Color(hex: 0xB8AEF5)
    static let ovulatory = Color(hex: 0x5B9DF5)
    static let luteal = Color(hex: 0x8E5BD9)
    /// The lavender WHOOP fills a picked answer with.
    static let picked = Color(hex: 0x9C93E8)
}

enum CycleGoals {
    static func decode(_ raw: String) -> Set<CycleSetup.Goal> {
        Set(raw.split(separator: ",").compactMap { CycleSetup.Goal(rawValue: String($0)) })
    }
    static func encode(_ goals: Set<CycleSetup.Goal>) -> String {
        CycleSetup.Goal.allCases.filter(goals.contains).map(\.rawValue).joined(separator: ",")
    }
}

enum TypicalSymptoms {
    static let key = "cycle.typicalSymptoms"
    static let most = 5
    static func decode(_ raw: String) -> [Symptom] {
        raw.split(separator: ",").compactMap { Symptom(rawValue: String($0)) }
    }
    static func encode(_ list: [Symptom]) -> String { list.map(\.rawValue).joined(separator: ",") }
}

/// The four phases as a ring (the setup's picture).
struct CycleWheel: View {
    var size: CGFloat = 200
    var body: some View {
        let parts: [(Color, Double, Double)] = [
            (CyclePhaseColor.menstrual, 0, 0.18), (CyclePhaseColor.follicular, 0.19, 0.46),
            (CyclePhaseColor.ovulatory, 0.47, 0.56), (CyclePhaseColor.luteal, 0.57, 0.99),
        ]
        ZStack {
            ForEach(parts.indices, id: \.self) { i in
                Circle().trim(from: parts[i].1, to: parts[i].2)
                    .stroke(parts[i].0, style: StrokeStyle(lineWidth: size * 0.08, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            WateenMarkView(size: size * 0.3)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct HormonalSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CycleSetup.doneKey) private var setupDone = false
    @AppStorage(CycleSetup.contraceptionKey) private var savedContraception = CycleSetup.Contraception.none.rawValue
    @AppStorage(CycleSetup.goalKey) private var savedGoals = ""
    @AppStorage(TypicalSymptoms.key) private var savedSymptoms = ""
    @AppStorage(SettingsKey.cycleStarts) private var raw = ""
    @AppStorage(CycleStore.typicalKey) private var savedLength = 0
    @State private var length = 28
    @State private var skippedLength = false
    @AppStorage(SettingsKey.featureCycle) private var cycleOn = false

    private enum Page: Int, CaseIterable { case intro, privacy, pregnant, goals, story, contraception, lastPeriod, length, symptoms, pregnantStop }
    private static let steps: [Page] = [.goals, .story, .contraception, .lastPeriod, .length, .symptoms]

    @State private var page = Page.intro
    @State private var pregnant: Int?
    @State private var goals: Set<CycleSetup.Goal> = []
    @State private var contraception: CycleSetup.Contraception?
    @State private var lastStart = Fmt.calendar.startOfDay(for: .now)
    @State private var symptoms: [Symptom] = []

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 18) { content }
                    .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            bottom.padding(.horizontal, 24).padding(.bottom, 12)
        }
        .whoopPage()
        .onAppear {
            goals = CycleGoals.decode(savedGoals)
            contraception = CycleSetup.Contraception(rawValue: savedContraception)
            symptoms = TypicalSymptoms.decode(savedSymptoms)
            if savedLength > 0 { length = savedLength }
            if let last = CycleStore.decode(raw).max() { lastStart = last }
        }
    }

    // MARK: Bar

    private var stepIndex: Int? { Self.steps.firstIndex(of: page) }

    private var topBar: some View {
        HStack {
            Button { back() } label: {
                Image(systemName: page == .intro ? "xmark" : "chevron.backward").font(.w(18, .semibold))
                    .foregroundStyle(.wText).frame(width: 44, height: 44)
                    .flipsForRightToLeftLayoutDirection(page != .intro)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr(page == .intro ? "Close" : "Back"))
            Spacer()
            if let i = stepIndex {
                VStack(spacing: 3) {
                    Text("Menstrual cycle insights").homeCaps(11, color: Palette.textSecondary)
                    Text(tr("Step %lld of %lld", i + 1, Self.steps.count)).homeCaps(11)
                }
            }
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 8)
    }

    private func back() {
        switch page {
        case .intro: dismiss()
        case .pregnantStop: page = .pregnant
        default: page = Page(rawValue: page.rawValue - 1) ?? .intro
        }
    }

    // MARK: Pages

    @ViewBuilder private var content: some View {
        switch page {
        case .intro:
            CycleWheel(size: 220).frame(maxWidth: .infinity).padding(.vertical, 30)
            title("Feel in tune with your body")
            para("Insights aligned with your cycle and its hormonal changes, so you can work with your body, not against it.")
        case .privacy:
            Image(systemName: "lock.shield").font(.w(64, .light)).foregroundStyle(CyclePhaseColor.picked)
                .frame(maxWidth: .infinity).padding(.vertical, 40)
            title("You control your data")
            para("Your cycle data stays on this iPhone and in your own backups. Coach, through the AI you connected, sees only your cycle day and phase, and only while Hormonal insights is on. You can turn it off or delete what you logged anytime.")
        case .pregnant:
            title("Are you pregnant?")
            VStack(spacing: 12) {
                answer("Yes", 0); answer("No", 1); answer("I'm not sure", 2)
            }
            .padding(.top, 8)
        case .pregnantStop:
            title("Congratulations")
            para("Wateen's cycle insights don't cover pregnancy, so they stay off. Sleep, Recovery and Strain carry on as usual. Ask your doctor about your training during pregnancy.")
        case .goals:
            title("What are your goals?")
            para("Pick any that fit.")
            FlowRow(items: CycleSetup.Goal.allCases) { g in
                chip(tr(g.title), on: goals.contains(g)) {
                    if goals.contains(g) { goals.remove(g) } else { goals.insert(g) }
                }
            }
        case .story:
            CycleWheel(size: 180).frame(maxWidth: .infinity).padding(.vertical, 24)
            title("Your cycle tells a story")
            para("Each phase shifts your resting heart rate, HRV and skin temperature a little. Wateen reads your nights against the same phase in past cycles, so a normal luteal rise isn't marked as poor recovery.")
            legend
        case .contraception:
            title("Do you use any of these?")
            para("Hormonal methods flatten the natural shifts the band can see, so Wateen reads your nights differently.")
            VStack(spacing: 10) {
                ForEach(CycleSetup.Contraception.setupList) { c in
                    option(tr(c.title), on: contraception == c) { contraception = c }
                }
            }
        case .lastPeriod:
            title("When was your last period?")
            para("The first day of bleeding.")
            DatePicker(tr("First day"), selection: $lastStart, in: ...Date.now, displayedComponents: .date)
                .datePickerStyle(.graphical).labelsHidden()
                .tint(CyclePhaseColor.picked)
                .environment(\.calendar, Fmt.calendar)
                .padding(8)
                .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        case .length:
            title("What's your typical cycle length?")
            para("From the first day of one period to the day before the next. Wateen uses it until you've logged two periods.")
            Picker(tr("Cycle length"), selection: $length) {
                ForEach(21...45, id: \.self) { d in Text(tr("%lld days", d)).tag(d) }
            }
            .pickerStyle(.wheel).labelsHidden()
            .frame(maxWidth: .infinity)
        case .symptoms:
            title("Which cycle symptoms do you usually get?")
            para(tr("Pick up to %lld. Wateen puts them first when you log a day.", TypicalSymptoms.most))
            FlowRow(items: Symptom.allCases) { s in
                let on = symptoms.contains(s)
                chip(tr(s.title), on: on) {
                    if on { symptoms.removeAll { $0 == s } } else if symptoms.count < TypicalSymptoms.most { symptoms.append(s) }
                }
                .disabled(!on && symptoms.count >= TypicalSymptoms.most)
            }
        }
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach([("Menstrual", CyclePhaseColor.menstrual), ("Follicular", CyclePhaseColor.follicular),
                     ("Ovulatory", CyclePhaseColor.ovulatory), ("Luteal", CyclePhaseColor.luteal)], id: \.0) { name, color in
                HStack(spacing: 10) {
                    Circle().fill(color).frame(width: 10, height: 10)
                    Text(tr(name)).font(.w(15)).foregroundStyle(.wText)
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: Bottom

    @ViewBuilder private var bottom: some View {
        switch page {
        case .intro: whitePill("Get started") { page = .privacy }
        case .privacy: whitePill("Continue") { page = .pregnant }
        case .pregnant:
            whitePill("Continue") { page = pregnant == 0 ? .pregnantStop : .goals }
                .disabled(pregnant == nil).opacity(pregnant == nil ? 0.4 : 1)
        case .pregnantStop: whitePill("Done") { cycleOn = false; dismiss() }
        default:
            let i = stepIndex ?? 0
            HStack {
                if page == .lastPeriod || page == .length || page == .symptoms {
                    Button { advance(skip: true) } label: { Text("Skip this").homeCaps(13, color: Palette.textSecondary) }
                        .buttonStyle(.plain).frame(minHeight: 44)
                }
                Spacer()
                Button { advance(skip: false) } label: {
                    ZStack {
                        Circle().stroke(Palette.textPrimary.opacity(0.15), lineWidth: 3)
                        Circle().trim(from: 0, to: Double(i + 1) / Double(Self.steps.count))
                            .stroke(CyclePhaseColor.picked, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: page == .symptoms ? "checkmark" : "arrow.forward")
                            .font(.w(20, .semibold)).foregroundStyle(.wText)
                            .flipsForRightToLeftLayoutDirection(page != .symptoms)
                    }
                    .frame(width: 64, height: 64).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(page == .contraception && contraception == nil)
                .opacity(page == .contraception && contraception == nil ? 0.4 : 1)
                .accessibilityLabel(tr(page == .symptoms ? "Done" : "Next"))
            }
        }
    }

    @State private var skippedPeriod = false

    private func advance(skip: Bool) {
        if page == .lastPeriod { skippedPeriod = skip }
        if page == .length { skippedLength = skip }
        if page == .symptoms {
            if skip { symptoms = TypicalSymptoms.decode(savedSymptoms) }
            finish()
            return
        }
        page = Page(rawValue: page.rawValue + 1) ?? .symptoms
    }

    private func finish() {
        savedGoals = CycleGoals.encode(goals)
        if let contraception { savedContraception = contraception.rawValue }
        savedSymptoms = TypicalSymptoms.encode(symptoms)
        if !skippedLength { savedLength = length }
        if !skippedPeriod {
            var all = CycleStore.decode(raw)
            all.append(Fmt.calendar.startOfDay(for: lastStart))
            raw = CycleStore.encode(Array(Set(all)).sorted())
        }
        setupDone = true
        cycleOn = true
        dismiss()
    }

    // MARK: Pieces

    private func title(_ t: String) -> some View {
        Text(tr(t)).font(.w(28, .semibold)).foregroundStyle(.wText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func para(_ t: String) -> some View {
        Text(tr(t)).font(.w(16)).foregroundStyle(.wText2).lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func answer(_ t: String, _ value: Int) -> some View {
        option(tr(t), on: pregnant == value) { pregnant = value }
    }

    private func option(_ t: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).homeCaps(13, color: on ? .black : Palette.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(on ? CyclePhaseColor.picked : wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func chip(_ t: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.w(15, .medium))
                .foregroundStyle(on ? .black : Palette.textPrimary)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(on ? CyclePhaseColor.picked : wSettingsFill, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
