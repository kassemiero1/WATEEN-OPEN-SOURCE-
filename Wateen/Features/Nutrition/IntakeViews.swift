import Charts
import SwiftData
import SwiftUI
import WateenCore

// MARK: - Shared logging actions

struct IntakeLogger {
    let context: ModelContext

    func logCaffeine(_ mg: Double, label: String, at date: Date = .now) {
        let entry = IntakeEntry(kind: .caffeine, amount: mg, date: date, label: label)
        context.insert(entry)
        HealthSync.save(entry)
        syncWidget()
    }

    func logWater(_ ml: Double, at date: Date = .now) {
        let entry = IntakeEntry(kind: .water, amount: ml, date: date, label: "Water")
        context.insert(entry)
        HealthSync.save(entry)
        syncWidget()
    }

    func syncWidget() {
        try? context.save()
        Task { @MainActor in WidgetSync.update(context) }
    }
}

// MARK: - Today summary tiles

/// Two compact tiles on Today: caffeine in body and water vs goal, each with one quick-add.
struct IntakeSummary: View {
    let now: Date
    @Environment(\.modelContext) private var context
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    @AppStorage(SettingsKey.waterGoal) private var waterGoal = 2500.0
    @AppStorage(SettingsKey.caffeineHalfLife) private var halfLife = 5.0
    @State private var logged = 0

    var body: some View {
        let now = max(self.now, Date.now)
        let model = CaffeineModel(halfLifeHours: halfLife)
        let recent = entries.filter { $0.date > now.addingTimeInterval(-model.lookback) }
        let caffeineNow = model.amount(at: now, doses: recent.caffeineDoses)
        let water = Hydration.total(recent.waterEntries, on: now)

        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("Intake").sectionTitle()
            HStack(spacing: Spacing.s) {
                Card {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("Caffeine").capsLabel()
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(verbatim: String(Int(caffeineNow.rounded())).displayDigits).metric(MetricSize.card).foregroundStyle(.wText)
                            Text(tr("mg")).capsLabel()
                        }
                        Text("in body now").font(.w(.footnote)).foregroundStyle(.wText2)
                        Button {
                            IntakeLogger(context: context).logCaffeine(95, label: "Coffee")
                            logged += 1
                        } label: {
                            Label("Coffee", systemImage: "plus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.wSecondary)
                        .accessibilityLabel(tr("Log a coffee, 95 milligrams"))
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text("Water").capsLabel()
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(Fmt.litresNumber(water)).metric(MetricSize.card).foregroundStyle(.wText)
                            Text("/ " + Fmt.water(waterGoal)).capsLabel()
                        }
                        Meter(value: water / max(waterGoal, 1), stops: CategoryGradient.water, height: 6)
                            .padding(.vertical, 5)
                        Button {
                            IntakeLogger(context: context).logWater(250)
                            logged += 1
                        } label: {
                            Label(tr("250 ml"), systemImage: "plus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.wSecondary)
                        .accessibilityLabel(tr("Log 250 millilitres of water"))
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: logged)
    }
}

extension IntakeLogger {
    func logMeal(_ name: String, kcal: Double, protein: Double?, carbs: Double?, fat: Double?, at date: Date = .now) {
        let entry = IntakeEntry(kind: .meal, amount: kcal, date: date, label: name, protein: protein, carbs: carbs, fat: fat)
        context.insert(entry)
        HealthSync.save(entry)
        syncWidget()
    }

    /// A meal changed after it was logged. A drink's caffeine, logged with it, moves along.
    func replace(_ e: IntakeEntry, name: String, kcal: Double, protein: Double?, carbs: Double?, fat: Double?, at date: Date) {
        let old = e.date, label = e.label
        let drinks = (try? context.fetch(FetchDescriptor<IntakeEntry>(predicate: #Predicate { $0.date == old && $0.label == label }))) ?? []
        delete(e)
        logMeal(name, kcal: kcal, protein: protein, carbs: carbs, fat: fat, at: date)
        for d in drinks where d.kind == .caffeine && (date != old || name != label) {
            let mg = d.amount
            delete(d)
            logCaffeine(mg, label: name, at: date)
        }
    }

    func delete(_ entry: IntakeEntry) {
        HealthSync.delete(entry)
        context.delete(entry)
        syncWidget()
    }
}

// MARK: - Sheets and helpers

struct CustomCaffeineSheet: View {
    let onSave: (Double, Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var mg = 80.0
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            Form {
                Stepper(value: $mg, in: 5...500, step: 5) {
                    LabeledContent("Amount", value: Fmt.mg(mg))
                }
                WDatePicker("Time", selection: $date, maximum: Date.now.addingTimeInterval(60), mode: .dateAndTime)
            }
            .navigationTitle("Log caffeine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log") { onSave(mg, date); dismiss() }.bold()
                }
            }
        }
    }
}

/// Type-erased button style so one button can switch between primary and secondary.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: ButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}
