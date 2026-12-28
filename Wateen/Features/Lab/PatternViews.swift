import SwiftData
import SwiftUI
import WateenCore

/// Lab > Patterns: built-in comparisons and your own 2-week experiments.
struct PatternsSection: View {
    let entries: [IntakeEntry]
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage("lab.experiments") private var experimentsJSON = "[]"
    @State private var results: [PatternResult] = []
    @State private var nights: [SleepNight] = []
    @State private var showNew = false

    private var experiments: [Experiment] {
        LabPatterns.decode(experimentsJSON)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
        AICard(title: "How patterns work") {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Wateen compares nights and days with and without something you did, like a late meal or afternoon coffee.")
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    ClaimChip(kind: .pattern)
                    Text("Each pattern shows the actual days as dots, how often it held, its strength, and \"not proven\".")
                }
            }
        }

        if results.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("No patterns yet").font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                    HStack(spacing: Spacing.xs) {
                        StrengthDots(value: 0)
                        Text(tr("Needs at least 4 nights with and 4 without each habit, from band data plus your logs."))
                            .font(.w(.caption)).foregroundStyle(.wText2)
                    }
                }
            }
        } else {
            ForEach(results) { PatternCard(result: $0) }
        }

        SectionHeader(title: "Experiments") {
            Button("Start") { showNew = true }.font(.w(.subheadline, .semibold))
        }
        if experiments.isEmpty {
            Card {
                Text(tr("Try one change for two weeks, like no caffeine after 2 PM, and Wateen compares those nights with the two weeks before."))
                    .font(.w(.footnote)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        ForEach(experiments) { e in
            ExperimentCard(experiment: e, nights: nights) {
                experimentsJSON = LabPatterns.encode(experiments.filter { $0.id != e.id })
            }
        }
        }
        // On the container: modifiers on an EmptyView never run, which left
        // patterns uncomputed and the Start button dead.
        .task(id: insights.updated) { (results, nights) = await LabPatterns.load(entries) }
        .sheet(isPresented: $showNew) {
            NewExperimentSheet { e in experimentsJSON = LabPatterns.encode(experiments + [e]) }
                .presentationDetents([.medium, .large])
        }
    }
}

/// Patterns and experiments, for the Lab's pages.
enum LabPatterns {
    static func decode(_ json: String) -> [Experiment] {
        (try? JSONDecoder().decode([Experiment].self, from: Data(json.utf8))) ?? []
    }
    static func encode(_ list: [Experiment]) -> String {
        (try? String(decoding: JSONEncoder().encode(list), as: UTF8.self)) ?? "[]"
    }

    /// Strongest evidence first, with the nights they came from.
    @MainActor static func load(_ entries: [IntakeEntry]) async -> ([PatternResult], [SleepNight]) {
        let events = entries.compactMap { e -> PatternEngine.Event? in
            switch e.kind {
            case .meal: PatternEngine.Event(kind: .meal, time: e.date)
            case .caffeine: PatternEngine.Event(kind: .caffeine, time: e.date)
            case .water: nil
            }
        }
        let journal = JournalStore.shared
        let answers = journal.answersForPatterns
        let habits = journal.allHabits.map { (id: $0.id, title: $0.title) }
        return await Task.detached(priority: .utility) { () -> ([PatternResult], [SleepNight]) in
            let store = BandStore.shared
            let nights = store.nights()
            var days = store.days()
            if let imp = store.savedImport() {
                days += imp.days.map { DaySummary(day: Fmt.calendar.startOfDay(for: $0.cycleStart), strain: $0.strain, recovery: nil, source: "whoop") }
            }
            let all = PatternEngine.run(nights: nights, events: events, days: days)
                + PatternEngine.journal(nights: nights, habits: habits, answers: answers)
            return (all.sorted { $0.pValue < $1.pValue }, nights)
        }.value
    }
}

struct PatternCard: View {
    let result: PatternResult

    private var effect: String {
        let d = abs(result.delta)
        let better = result.higherIsBetter ? result.delta > 0 : result.delta < 0
        let key = (result.delta > 0 ? "%@ more %@" : "%@ less %@") + (better ? " (better)" : " (worse)")
        return tr(key, Fmt.amount(d, unit: result.unit), tr(result.outcome))
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text(tr(result.title) + " " + Fmt.arrow + " " + tr(result.outcome)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                    Spacer()
                    ClaimChip(kind: .pattern)
                }
                Text(tr("On those nights: %@, on average.", effect))
                    .font(.w(.footnote)).foregroundStyle(.wText)
                DotStrip(points: result.points).frame(height: 54).environment(\.layoutDirection, .leftToRight)
                HStack(spacing: Spacing.s) {
                    StrengthDots(value: result.strength)
                    Text(tr("Held on %lld%% of %lld nights · %lld without", Int((result.hitRate * 100).rounded()), result.exposedCount, result.controlCount))
                        .font(.w(.caption)).foregroundStyle(.wText2)
                }
                Text("Likely related, not proven. Other things you did may explain it.")
                    .font(.w(.caption)).foregroundStyle(.wText3)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Each night as a dot: exposed nights filled, others hollow, on one value axis.
struct DotStrip: View {
    let points: [PatternPoint]

    var body: some View {
        GeometryReader { geo in
            let values = points.map(\.value)
            let lo = values.min() ?? 0, hi = max((values.max() ?? 1), lo + 1)
            ZStack(alignment: .leading) {
                Capsule().fill(.wTrack).frame(height: 2).frame(maxHeight: .infinity)
                ForEach(points.indices, id: \.self) { i in
                    let p = points[i]
                    let x = CGFloat((p.value - lo) / (hi - lo)) * (geo.size.width - 10)
                    Group {
                        if p.exposed { Circle().fill(Palette.ai) } else { Circle().strokeBorder(Palette.textTertiary, lineWidth: 1.5) }
                    }
                    .frame(width: 10, height: 10)
                    .offset(x: x, y: p.exposed ? -10 : 10)
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            HStack(spacing: 8) {
                HStack(spacing: 4) { Circle().fill(Palette.ai).frame(width: 10, height: 10); Text(tr("with")).foregroundStyle(Palette.ai) }
                HStack(spacing: 4) { Circle().strokeBorder(Palette.textTertiary, lineWidth: 1.5).frame(width: 10, height: 10); Text(tr("without")).foregroundStyle(.wText3) }
            }
            .font(.w(.caption2))
            .offset(y: 14)
        }
        .padding(.bottom, 10)
        .accessibilityHidden(true)
    }
}

struct ExperimentCard: View {
    let experiment: Experiment
    let nights: [SleepNight]
    var onDelete: () -> Void
    @State private var confirm = false

    var body: some View {
        let day = min(experiment.days, max(0, Fmt.calendar.dateComponents([.day], from: experiment.start, to: .now).day ?? 0))
        let result = experiment.result(nights: nights)
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    Text(experiment.name).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                    Spacer()
                    Text(day >= experiment.days ? tr("Finished") : tr("Day %lld of %lld", day + 1, experiment.days))
                        .font(.w(.caption, .semibold)).foregroundStyle(.wText2)
                }
                Meter(value: Double(day) / Double(experiment.days), stops: CategoryGradient.ai)
                if let r = result {
                    let better = r.higherIsBetter ? r.delta > 0 : r.delta < 0
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                        ClaimChip(kind: .pattern)
                        Text([tr(experiment.metric.title) + ":", Fmt.amount(r.meanControl, unit: r.unit), Fmt.arrow, Fmt.amount(r.meanExposed, unit: r.unit), tr(better ? "(better)" : "(worse)")].joined(separator: " "))
                            .font(.w(.footnote)).foregroundStyle(.wText)
                    }
                    HStack(spacing: Spacing.s) {
                        StrengthDots(value: r.strength)
                        Text(tr("%lld nights during vs %lld before. Not proven.", r.exposedCount, r.controlCount)).font(.w(.caption)).foregroundStyle(.wText2)
                    }
                } else {
                    Text(tr("Compares %@ during the experiment with the %lld days before. Needs 4+ nights on each side.", AppLanguage.isArabic ? tr(experiment.metric.title) : (experiment.metric == .hrv ? "HRV" : experiment.metric.title.lowercased()), experiment.days))
                        .font(.w(.caption)).foregroundStyle(.wText2)
                }
                Button("Remove", role: .destructive) { confirm = true }.font(.w(.caption, .semibold))
            }
        }
        .confirmationDialog("Remove this experiment?", isPresented: $confirm) {
            Button("Remove", role: .destructive, action: onDelete)
        }
    }
}

struct NewExperimentSheet: View {
    var onStart: (Experiment) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = tr("No caffeine after 2 PM")
    @State private var metric = Experiment.Metric.hrv

    private let presets: [(String, Experiment.Metric)] = [
        ("No caffeine after 2 PM", .hrv), ("Dinner 3 hours before bed", .deep),
        ("In bed by 11 PM", .sleep), ("No screens in bed", .sleep), ("Evening walk", .restingHR),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Change") {
                    TextField("What you'll do", text: $name)
                    ForEach(presets, id: \.0) { p in
                        Button { name = tr(p.0); metric = p.1 } label: {
                            HStack {
                                Text(tr(p.0)).foregroundStyle(.wText)
                                Spacer()
                                if name == tr(p.0) && metric == p.1 {
                                    Image(systemName: "checkmark").foregroundStyle(.wBrand)
                                }
                            }
                        }
                    }
                }
                Section {
                    Picker("Watch", selection: $metric) {
                        ForEach(Experiment.Metric.allCases, id: \.self) { Text(tr($0.title)).tag($0) }
                    }
                } footer: {
                    Text(tr("Starts today and runs 14 days. Keep everything else as usual so the comparison is fair."))
                }
            }
            .navigationTitle("New experiment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        onStart(Experiment(name: name.trimmingCharacters(in: .whitespaces), metric: metric,
                                           start: Fmt.calendar.startOfDay(for: .now)))
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
