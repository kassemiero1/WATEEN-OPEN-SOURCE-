import SwiftUI
import WateenCore

/// Names you give detected workouts, and activities you add by hand.
enum ActivityStore {
    struct Manual: Codable, Hashable, Identifiable {
        var id = UUID()
        var name: String
        var start: Date
        var minutes: Double
        // Filled for typed and recorded activities (older entries have none).
        var type: String?
        var wear: WearLocation?
        var avgHR: Double?
        var maxHR: Double?
        var strain: Double?
        var kcal: Double?
        var zoneMinutes: [Double]?
        /// Heart rate every 10 seconds during a recorded workout.
        var hr: [Double]?
        /// GPS route as [latitude, longitude] pairs.
        var route: [[Double]]?
        var distanceKm: Double?
        var notes: String?
    }

    private static let d = UserDefaults.standard

    static func name(for w: DetectedWorkout) -> String? {
        (d.dictionary(forKey: "activities.names") as? [String: String])?[key(w.start)]
    }

    /// The name given to a detected activity that started at `start`, if any.
    static func name(startingAt start: Date) -> String? {
        (d.dictionary(forKey: "activities.names") as? [String: String])?[key(start)]
    }

    static func setName(_ name: String, for w: DetectedWorkout) {
        var all = (d.dictionary(forKey: "activities.names") as? [String: String]) ?? [:]
        all[key(w.start)] = name
        d.set(all, forKey: "activities.names")
    }

    static var manual: [Manual] {
        get { SafeDefaults.list(of: Manual.self, forKey: "activities.manual", in: d) }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "activities.manual") }
    }

    private static func key(_ t: Date) -> String { String(Int(t.timeIntervalSince1970 / 60)) }
}

/// Strain > Activities: today's detected workouts (tap to name) and manual ones.
struct ActivitiesCard: View {
    let workouts: [DetectedWorkout]
    @State private var manual = ActivityStore.manual
    @State private var naming: DetectedWorkout?
    @State private var adding = false
    @State private var recording = false
    @State private var draftName = ""
    @State private var refresh = 0

    var body: some View {
        let _ = refresh
        let today = manual.filter { Fmt.calendar.isDateInToday($0.start) }
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                if workouts.isEmpty && today.isEmpty {
                    PendingNote(text: "Workouts are detected from heart rate and movement. You can name them, or add one yourself.")
                }
                ForEach(workouts) { w in
                    NavigationLink { WorkoutDetailView(detected: w) } label: {
                        row(title: WorkoutTypeGuess.title(for: w),
                            detail: tr("%@ · %@ · avg %@", w.start.wTime, Fmt.duration(minutes: w.minutes), Fmt.bpm(w.avgHR)),
                            trailing: Fmt.decimal(w.strain), symbol: WorkoutTypeGuess.type(for: w).symbol)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(tr("Rename"), systemImage: "pencil") { draftName = WorkoutTypeGuess.title(for: w); naming = w }
                    }
                }
                ForEach(today) { m in
                    NavigationLink { WorkoutDetailView(manual: m) } label: {
                        row(title: m.name, detail: m.hr != nil
                                ? tr("%@ · %@ · recorded live", m.start.wTime, Fmt.duration(minutes: m.minutes))
                                : tr("%@ · %@ · added by you", m.start.wTime, Fmt.duration(minutes: m.minutes)),
                            trailing: m.strain.map { Fmt.decimal($0) }, symbol: ActivityType.find(m.type)?.symbol ?? "plus.circle")
                    }
                    .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete", role: .destructive) {
                                manual.removeAll { $0.id == m.id }; ActivityStore.manual = manual
                            }
                        }
                }
                HStack(spacing: Spacing.s) {
                    Button { recording = true } label: { Label("Start workout", systemImage: "record.circle") }
                        .buttonStyle(.wPrimary)
                    Button { adding = true } label: { Label("Add activity", systemImage: "plus") }
                        .buttonStyle(.wSecondary)
                }
            }
        }
        .alert("Name this workout", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("e.g. Padel", text: $draftName)
            Button("Save") {
                if let w = naming, !draftName.trimmingCharacters(in: .whitespaces).isEmpty {
                    ActivityStore.setName(draftName.trimmingCharacters(in: .whitespaces), for: w); refresh += 1
                }
                naming = nil
            }
            Button("Cancel", role: .cancel) { naming = nil }
        }
        .fullScreenCover(isPresented: $recording, onDismiss: { manual = ActivityStore.manual }) { LiveWorkoutView() }
        .sheet(isPresented: $adding) {
            AddActivitySheet { m in manual.append(m); ActivityStore.manual = manual }
                .presentationDetents([.medium])
        }
    }

    /// Matches the approved Strain screen: tinted icon tile, title and detail,
    /// strain on the right with a small label.
    private func row(title: String, detail: String, trailing: String?, symbol: String) -> some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: symbol)
                .font(.w(.body, .semibold))
                .foregroundStyle(Palette.activity)
                .frame(width: 40, height: 40)
                .background(Palette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(title)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                Text(detail).font(.w(.caption)).foregroundStyle(.wText2)
            }
            Spacer()
            if let trailing {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(trailing).font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit().foregroundStyle(.wText)
                    Text(tr("strain")).font(.w(.caption2)).foregroundStyle(.wText2)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Add activity, laid out like WHOOP's: a note, SELECT ACTIVITY, Start and End
/// time, where the band was worn, and SAVE at the bottom.
struct AddActivitySheet: View {
    var onAdd: (ActivityStore.Manual) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var type: String?
    @State private var wear = WearLocation.wrist
    @State private var start = Date.now.addingTimeInterval(-3600)
    @State private var minutes = 60.0

    private var canSave: Bool { type != nil || !name.trimmingCharacters(in: .whitespaces).isEmpty }

    /// End time, kept 5 minutes to 5 hours after the start.
    private var end: Binding<Date> {
        Binding(get: { start.addingTimeInterval(minutes * 60) },
                set: { minutes = min(300, max(5, ($0.timeIntervalSince(start) / 60).rounded())) })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: "waveform.path.ecg.rectangle").font(.w(20)).foregroundStyle(Color(hex: 0x6FA8DC))
                            .accessibilityHidden(true)
                        Text("Wateen works out this activity's Strain from your band's heart rate for that time.")
                            .font(.w(15)).foregroundStyle(Color(hex: 0x6FA8DC)).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0x6FA8DC).opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    NavigationLink { ActivityTypePicker(selection: $type) } label: {
                        HStack(spacing: 18) {
                            Image(systemName: ActivityType.find(type)?.symbol ?? "figure.stand").font(.w(24))
                                .foregroundStyle(.wText2).frame(width: 34).accessibilityHidden(true)
                            Text(ActivityType.find(type).map { tr($0.name) } ?? tr("Select activity")).homeCaps(14)
                            Spacer()
                            Image(systemName: "chevron.forward").font(.w(15, .semibold)).foregroundStyle(.wText)
                                .flipsForRightToLeftLayoutDirection(true)
                        }
                        .padding(.horizontal, 20).frame(minHeight: 64)
                        .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    WFieldRow(title: "Name (optional)", text: $name)

                    section("Time")
                    VStack(spacing: 14) {
                        WDatePicker("Start time", selection: $start, maximum: Date.now, mode: .dateAndTime)
                        WDatePicker("End time", selection: end, mode: .dateAndTime)
                        Text(Fmt.duration(minutes: minutes)).font(.w(14)).foregroundStyle(.wText2)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .font(.w(17)).foregroundStyle(.wText)
                    .padding(.horizontal, 4)

                    section("Location")
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Where did you wear your band?").font(.w(17)).foregroundStyle(.wText)
                        Menu {
                            Picker(tr("Band worn on"), selection: $wear) {
                                ForEach(WearLocation.allCases) { Text(tr($0.title)).tag($0) }
                            }
                        } label: {
                            Text(tr(wear.title)).homeCaps(14)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        WSettingsNote(text: wear.note)
                    }
                    .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
            }
            .safeAreaInset(edge: .bottom) {
                Button { save() } label: {
                    Text("Save").homeCaps(15, color: canSave ? .black : Palette.textTertiary)
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(canSave ? Color.white : wSettingsFill, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canSave)
                .padding(.horizontal, 24).padding(.bottom, 8)
            }
            .whoopPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.w(17, .semibold)) }
                        .accessibilityLabel(tr("Close"))
                }
                ToolbarItem(placement: .principal) { Text("Add activity").homeCaps(15) }
            }
            .tint(.wText)
        }
    }

    /// WHOOP's section label: caps, then a thin line to the edge.
    private func section(_ title: String) -> some View {
        HStack(spacing: 14) {
            Text(tr(title)).homeCaps(13, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
            Rectangle().fill(Palette.separator).frame(height: 1)
        }
        .padding(.top, 6)
    }

    private func save() {
        let typed = name.trimmingCharacters(in: .whitespaces)
        var m = ActivityStore.Manual(name: typed.isEmpty ? (ActivityType.find(type).map { tr($0.name) } ?? "") : typed,
                                     start: start, minutes: minutes)
        m.type = type; m.wear = wear
        m.strain = WorkoutRecorder.strainFromBand(start: start, minutes: minutes)
        onAdd(m)
        dismiss()
    }
}
