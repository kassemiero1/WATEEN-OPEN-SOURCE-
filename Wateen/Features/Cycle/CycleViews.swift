import SwiftUI
import WateenCore

// MARK: - Cycle (women)
//
// Calendar-based for now: log the day a period starts and Wateen works out the
// average cycle, today's phase and the next expected period. Once the band is
// on, nightly skin temperature sharpens the ovulation estimate.

enum CycleStore {
    static func decode(_ raw: String) -> [Date] {
        raw.split(separator: ",").compactMap { Double($0) }.map { Date(timeIntervalSince1970: $0) }
    }
    static func encode(_ dates: [Date]) -> String {
        dates.map { String(Int($0.timeIntervalSince1970)) }.joined(separator: ",")
    }
    /// The typical cycle length from setup, used until two periods are logged.
    static let typicalKey = "cycle.typicalLength"
    static var typicalLength: Int {
        let v = UserDefaults.standard.integer(forKey: typicalKey)
        return v == 0 ? 28 : v
    }
}

struct CycleCard: View {
    @AppStorage(SettingsKey.cycleStarts) private var raw = ""
    @AppStorage(SettingsKey.periodLength) private var periodLength = 5
    @State private var showLog = false

    var body: some View {
        let model = CycleModel(periodStarts: CycleStore.decode(raw), periodLength: periodLength, typicalLength: CycleStore.typicalLength)
        let now = Date.now
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    CardTitle(title: "Cycle", symbol: "circle.circle", color: Palette.sleep)
                    Spacer()
                    ClaimChip(kind: .estimate)
                }
                if let day = model.day(on: now), let phase = model.phase(on: now) {
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text(tr("Day %lld", day)).metric(MetricSize.card).foregroundStyle(.wText)
                        Text(tr(phase.title)).font(.w(.subheadline, .semibold)).foregroundStyle(Palette.sleep)
                    }
                    CycleBar(day: min(day, model.averageLength), length: model.averageLength, periodLength: periodLength)
                    if let next = model.nextPeriod(after: now) {
                        let days = Fmt.calendar.dateComponents([.day], from: Fmt.calendar.startOfDay(for: now), to: next).day ?? 0
                        Group {
                            if days < 0 {
                                Text(-days == 1 ? tr("Period expected 1 day ago. Log the start when it comes.")
                                                : tr("Period expected %lld days ago. Log the start when it comes.", -days))
                            } else {
                                Text(tr("Next period around %@, in %lld days. Average cycle %lld days.", next.wFormatted(.dateTime.weekday(.abbreviated).day().month()), days, model.averageLength))
                            }
                        }
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                    }
                } else {
                    Text("—").metric(MetricSize.card).foregroundStyle(.wText3)
                    PendingNote(text: "Log the first day of your last period to see your phase and the next one.")
                }
                Button { showLog = true } label: {
                    Label("Log period start", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.wSecondary)
            }
        }
        .sheet(isPresented: $showLog) { CycleLogSheet().presentationDetents([.medium, .large]) }
    }
}

/// The cycle as a track: period, fertile window and today's dot.
struct CycleBar: View {
    let day: Int
    let length: Int
    let periodLength: Int

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let unit = w / CGFloat(max(length, 1))
            let ovulation = length - 14
            ZStack(alignment: .leading) {
                Capsule().fill(.wTrack)
                Capsule().fill(CategoryGradient.horizontal(CategoryGradient.sleep))
                    .frame(width: unit * CGFloat(periodLength))
                Capsule().fill(CategoryGradient.horizontal(CategoryGradient.hrv))
                    .frame(width: unit * 4)
                    .offset(x: unit * CGFloat(ovulation - 3))
                Circle().fill(.wText).frame(width: 12, height: 12)
                    .offset(x: min(w - 12, unit * CGFloat((day - 1) % max(length, 1))))
            }
            // offset(x:) doesn't mirror; flip the whole track so it runs right to left in Arabic.
            .flipsForRightToLeftLayoutDirection(true)
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

struct CycleLogSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.cycleStarts) private var raw = ""
    @AppStorage(SettingsKey.periodLength) private var periodLength = 5
    @State private var date = Date.now

    var body: some View {
        let dates = CycleStore.decode(raw).sorted(by: >)
        NavigationStack {
            Form {
                Section {
                    WDatePicker("First day", selection: $date, maximum: Date.now)
                    Button("Add") {
                        var all = CycleStore.decode(raw)
                        all.append(Fmt.calendar.startOfDay(for: date))
                        raw = CycleStore.encode(Array(Set(all)).sorted())
                    }
                } footer: {
                    Text("Add past periods too: a few months gives a better average.")
                }
                Section {
                    Stepper(value: $periodLength, in: 2...10) {
                        LabeledContent("Period length", value: tr(periodLength == 1 ? "%lld day" : "%lld days", periodLength))
                    }
                }
                if !dates.isEmpty {
                    Section("Logged") {
                        ForEach(dates, id: \.self) { d in
                            Text(d.wLongDate)
                        }
                        .onDelete { idx in
                            let remove = Set(idx.map { dates[$0] })
                            raw = CycleStore.encode(CycleStore.decode(raw).filter { !remove.contains($0) })
                        }
                    }
                }
            }
            .navigationTitle("Period")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
