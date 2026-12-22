import SwiftUI
import WateenCore

// MARK: - Women's health: setup, phase calendar, symptoms

enum CycleSetup {
    static let doneKey = "cycle.setupDone"
    static let contraceptionKey = "cycle.contraception"
    static let regularKey = "cycle.regular"
    static let goalKey = "cycle.goal"

    enum Contraception: String, CaseIterable, Identifiable {
        case pill, hormonalIUD, copperIUD, patch, implant, ring, injection, none, other
        var id: String { rawValue }
        var title: String {
            switch self {
            case .none: "None of the above"
            case .pill: "Birth control pills"
            case .hormonalIUD: "Hormonal IUD"
            case .copperIUD: "Copper IUD"
            case .patch: "Patches"
            case .implant: "Arm implant"
            case .ring: "Vaginal ring"
            case .injection: "Injections"
            case .other: "Other"
            }
        }
        /// Hormonal methods flatten the natural rise in temperature and resting HR after ovulation.
        var hormonal: Bool { [.pill, .hormonalIUD, .implant, .patch, .ring, .injection].contains(self) }
        /// WHOOP's list in the setup.
        static let setupList: [Contraception] = [.pill, .hormonalIUD, .copperIUD, .patch, .implant, .ring, .injection, .none]
    }

    enum Goal: String, CaseIterable, Identifiable {
        case understand, symptoms, fertility, conceive, perimenopause, condition, training
        var id: String { rawValue }
        var title: String {
            switch self {
            case .understand: "Understand my cycle"
            case .symptoms: "Track my symptoms"
            case .fertility: "Understand my fertility"
            case .conceive: "Try to conceive"
            case .perimenopause: "Monitor perimenopause"
            case .condition: "Manage a hormonal condition"
            case .training: "Optimize my training"
            }
        }
    }
}

enum Symptom: String, CaseIterable, Identifiable, Codable {
    case cramps, bloating, headache, backPain, breastTender, acne, fatigue, cravings, moodLow, irritable, anxious, poorSleep, spotting, heavyFlow, lightFlow, nausea
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cramps: "Cramps"
        case .bloating: "Bloating"
        case .headache: "Headache"
        case .backPain: "Back pain"
        case .breastTender: "Tender breasts"
        case .acne: "Acne"
        case .fatigue: "Tired"
        case .cravings: "Cravings"
        case .moodLow: "Low mood"
        case .irritable: "Irritable"
        case .anxious: "Anxious"
        case .poorSleep: "Poor sleep"
        case .spotting: "Spotting"
        case .heavyFlow: "Heavy flow"
        case .lightFlow: "Light flow"
        case .nausea: "Nausea"
        }
    }
}

enum SymptomStore {
    private static let key = "cycle.symptoms"
    static var all: [String: [Symptom]] {
        get { SafeDefaults.value([String: [Symptom]].self, forKey: key) ?? [:] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }
    static func dayKey(_ d: Date) -> String { String(Int(Fmt.calendar.startOfDay(for: d).timeIntervalSince1970)) }
    static func on(_ d: Date) -> [Symptom] { all[dayKey(d)] ?? [] }
    static func set(_ s: [Symptom], on d: Date) { var a = all; a[dayKey(d)] = s.isEmpty ? nil : s; all = a }
}

struct CycleDetailView: View {
    @AppStorage(SettingsKey.cycleStarts) private var raw = ""
    @AppStorage(SettingsKey.periodLength) private var periodLength = 5
    @AppStorage(CycleSetup.doneKey) private var setupDone = false
    @AppStorage(CycleSetup.contraceptionKey) private var contraception = CycleSetup.Contraception.none.rawValue
    @State private var month = Date.now
    @State private var selected = Fmt.calendar.startOfDay(for: .now)
    @State private var symptoms: [Symptom] = SymptomStore.on(.now)
    @State private var showLog = false
    @State private var showSetup = false
    @AppStorage(TypicalSymptoms.key) private var typical = ""

    var body: some View { bodyCore.featureIntro(.hc) }

    @ViewBuilder private var bodyCore: some View {
        let model = CycleModel(periodStarts: CycleStore.decode(raw), periodLength: periodLength, typicalLength: CycleStore.typicalLength)
        Screen(title: "Cycle", glow: .sleep) {
            if !setupDone {
                Card {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        Text("Set up cycle tracking").font(.w(.headline))
                        Text("A few quick questions so Wateen reads your heart rate, HRV and temperature in the light of your cycle.")
                            .font(.w(.footnote)).foregroundStyle(.wText2)
                        Button(tr("Start")) { showSetup = true }.buttonStyle(.wPrimary)
                    }
                }
            }
            CycleCard()
            SectionHeader("Calendar")
            Card { CycleCalendar(model: model, month: $month, selected: $selected) }
            SectionHeader(title: tr("Symptoms, %@", selected.wFormatted(.dateTime.day().month()))) { EmptyView() }
            Card {
                FlowRow(items: orderedSymptoms) { s in
                    let on = symptoms.contains(s)
                    Button {
                        if on { symptoms.removeAll { $0 == s } } else { symptoms.append(s) }
                        SymptomStore.set(symptoms, on: selected)
                    } label: {
                        Text(tr(s.title)).font(.w(.footnote, .semibold))
                            .foregroundStyle(on ? Palette.onInk : Palette.textPrimary)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(on ? AnyShapeStyle(Palette.sleep) : AnyShapeStyle(Palette.raised), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if let phase = model.phase(on: selected) {
                SectionHeader("This phase")
                Card {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(tr(phase.title)).font(.w(.headline)).foregroundStyle(Palette.sleep)
                        Text(tr(Self.phaseNote(phase, hormonal: CycleSetup.Contraception(rawValue: contraception)?.hormonal == true)))
                            .font(.w(.footnote)).foregroundStyle(.wText2)
                        let common = commonSymptoms(model: model, phase: phase)
                        if !common.isEmpty {
                            Text(tr("You often log in this phase: %@", common.map { tr($0.title) }.joined(separator: tr(", "))))
                                .font(.w(.footnote)).foregroundStyle(.wText)
                        }
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                            ClaimChip(kind: .pattern)
                            Text("Ranges vary a lot between people. Not for contraception or diagnosis.").font(.w(.caption)).foregroundStyle(.wText3)
                        }
                    }
                }
            }
            NavigationLink { SettingsForm(page: .hormonal) } label: { Label { Text(tr("Cycle settings")) } icon: { Image(systemName: "gearshape").accessibilityHidden(true) } }
                .buttonStyle(.wSecondary)
        }
        .onChange(of: selected) { _, d in symptoms = SymptomStore.on(d) }
        .fullScreenCover(isPresented: $showSetup) { HormonalSetupView() }
    }

    /// The symptoms you said you usually get come first.
    private var orderedSymptoms: [Symptom] {
        let usual = TypicalSymptoms.decode(typical)
        return usual + Symptom.allCases.filter { !usual.contains($0) }
    }

    private func commonSymptoms(model: CycleModel, phase: CycleModel.Phase) -> [Symptom] {
        var counts: [Symptom: Int] = [:]
        for (k, list) in SymptomStore.all {
            guard let t = Double(k), model.phase(on: Date(timeIntervalSince1970: t)) == phase else { continue }
            for s in list { counts[s, default: 0] += 1 }
        }
        return counts.filter { $0.value >= 2 }.sorted { $0.value > $1.value }.prefix(3).map(\.key)
    }

    static func phaseNote(_ p: CycleModel.Phase, hormonal: Bool) -> String {
        if hormonal { return "With hormonal contraception the natural phase shifts in temperature and heart rate are mostly flattened, so Wateen compares you with your own recent nights instead." }
        switch p {
        case .menstrual: return "Hormones are at their lowest. Some people feel tired or crampy in the first days; light movement often helps."
        case .follicular: return "Oestrogen rises. Resting heart rate is usually at its lowest and HRV at its highest, often a good time for harder training."
        case .ovulation: return "Around ovulation skin temperature starts to rise by about 0.3 °C over the next days."
        case .luteal: return "Progesterone raises resting heart rate a few beats and lowers HRV a little. Wateen compares you with past luteal phases, so recovery isn't marked down unfairly."
        }
    }
}

struct CycleCalendar: View {
    let model: CycleModel
    @Binding var month: Date
    @Binding var selected: Date
    private let cal = Fmt.calendar

    var body: some View {
        let start = cal.date(from: cal.dateComponents([.year, .month], from: month))!
        let days = cal.range(of: .day, in: .month, for: start)!.count
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        VStack(spacing: Spacing.xs) {
            HStack {
                Button { month = cal.date(byAdding: .month, value: -1, to: month)! } label: { Image(systemName: "chevron.backward") }
                    .accessibilityLabel(tr("Previous month"))
                Spacer()
                Text(start.wFormatted(.dateTime.month(.wide).year())).font(.w(.headline))
                Spacer()
                Button { month = cal.date(byAdding: .month, value: 1, to: month)! } label: { Image(systemName: "chevron.forward") }
                    .accessibilityLabel(tr("Next month"))
            }
            .foregroundStyle(Palette.sleep)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    Text(cal.veryShortWeekdaySymbols[(cal.firstWeekday - 1 + i) % 7]).font(.w(.caption2)).foregroundStyle(.wText3)
                }
                ForEach(0..<(lead + days), id: \.self) { i in
                    if i < lead { Color.clear.frame(height: 36) } else {
                        let d = cal.date(byAdding: .day, value: i - lead, to: start)!
                        dayCell(d)
                    }
                }
            }
            HStack(spacing: Spacing.m) {
                legend(Palette.sleep, "Period")
                legend(Palette.hrv, "Fertile window")
                legend(Palette.textTertiary, "Predicted")
            }
            .font(.w(.caption2))
        }
    }

    private func dayCell(_ d: Date) -> some View {
        let phase = model.phase(on: d)
        let future = d > .now
        let isSel = cal.isDate(d, inSameDayAs: selected)
        let color: Color? = phase == .menstrual ? Palette.sleep : phase == .ovulation ? Palette.hrv : nil
        return Button { selected = cal.startOfDay(for: d) } label: {
            ZStack {
                if let color {
                    Circle().fill(future ? color.opacity(0.18) : color.opacity(0.85))
                    if future { Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 1.2, dash: [3, 3])) }
                }
                if isSel { Circle().strokeBorder(Palette.textPrimary, lineWidth: 2) }
                Text("\(cal.component(.day, from: d))".displayDigits).font(.footnote.weight(cal.isDateInToday(d) ? .bold : .regular))
                    .foregroundStyle(color != nil && !future ? Palette.onInk : Palette.textPrimary)
                if !SymptomStore.on(d).isEmpty {
                    Circle().fill(Palette.textSecondary).frame(width: 4, height: 4).offset(y: 13)
                }
            }
            .frame(height: 36)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(d.wLongDate + (phase.map { "، " + tr($0.title) } ?? ""))
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Circle().fill(c).frame(width: 8, height: 8); Text(tr(t)).foregroundStyle(.wText2) }
    }
}
