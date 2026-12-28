import Charts
import SwiftUI
import WateenCore

// MARK: - Strength Trainer (WHOOP-001)
//
// STRENGTH TRAINER with X and ⓘ, tabs PROGRESS | MY WORKOUTS | WATEEN WORKOUTS.
// My Workouts: QUICK START, then your workouts or the "Create your first workout" card
// with GENERATE WITH AI and BUILD MANUALLY. Logging never changes Strain.

struct StrengthTrainerView: View {
    enum Tab: String, CaseIterable { case progress = "Progress", mine = "My workouts", wateen = "Wateen workouts" }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = StrengthStore.shared
    @State private var tab: Tab = .mine
    @State private var building: StrengthTemplate?
    @State private var running: StrengthSession?
    @State private var generating = false
    @State private var info = false
    @AppStorage(IntroSet.st.seenKey) private var introSeen = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                tabs
                ScrollView {
                    Group {
                        switch tab {
                        case .progress: StrengthProgressTab()
                        case .mine: mine
                        case .wateen: wateen
                        }
                    }
                    .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 40)
                }
            }
            .whoopPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.w(17, .semibold)) }
                        .accessibilityLabel(tr("Close"))
                }
                ToolbarItem(placement: .principal) { Text("Strength Trainer").homeCaps(15) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { info = true } label: { Image(systemName: "info.circle").font(.w(19)) }
                        .accessibilityLabel(tr("About Strength Trainer"))
                }
            }
            .tint(.wText)
            .sheet(item: $building) { t in StrengthBuilderView(template: t) }
            .sheet(isPresented: $generating) { StrengthGenerateSheet { t in DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { building = t } } }
            .sheet(isPresented: $info) { StrengthInfoSheet() }
            .fullScreenCover(item: $running) { s in StrengthSessionView(session: s, countdown: true) }
        }
        .overlay {
            if !introSeen {
                IntroView(set: .st) { withAnimation(.easeOut(duration: 0.25)) { introSeen = true } }
                    .transition(.opacity)
            }
        }
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { t in
                Button { withAnimation(.easeOut(duration: 0.2)) { tab = t } } label: {
                    VStack(spacing: 10) {
                        Text(tr(t.rawValue)).homeCaps(12.5, color: tab == t ? Palette.textPrimary : Palette.textSecondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Rectangle().fill(tab == t ? Color.wText : .clear).frame(height: 2.5)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(.horizontal, 14)
    }

    private var mine: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.sessions.isEmpty {
                Text("Start a Workout").font(.w(28, .semibold)).foregroundStyle(.wText)
                Text("Jump right into a workout and log exercises as you go.")
                    .font(.w(16)).foregroundStyle(.wText2).padding(.top, 8).padding(.bottom, 22)
                    .fixedSize(horizontal: false, vertical: true)
            }
            whitePill("Quick start") { running = StrengthSession(name: tr("Workout"), start: .now, exercises: []) }
            Rectangle().fill(.wSeparator).frame(height: 1).padding(.horizontal, 24).padding(.top, 30)
            Text("My Workouts").font(.w(28, .semibold)).foregroundStyle(.wText).padding(.top, 28)

            if store.templates.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "dumbbell.fill").font(.w(54)).foregroundStyle(Color(hex: 0x8C9BFF), Color(hex: 0x3A3F4A))
                        .symbolRenderingMode(.palette).rotationEffect(.degrees(-20)).padding(.top, 34).accessibilityHidden(true)
                    Text("Create your first workout").font(.w(22, .semibold)).foregroundStyle(.wText).padding(.top, 18)
                    Text("Build a workout in seconds with your AI. Type what you want to train and Wateen does the rest.")
                        .font(.w(16)).foregroundStyle(.wText2).multilineTextAlignment(.center)
                    whitePill("Generate with AI") { generating = true }.padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 28)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 1.5))
                .padding(.top, 18)
            } else {
                VStack(spacing: 12) {
                    ForEach(store.templates) { t in
                        StrengthTemplateCard(template: t, start: { running = session(from: t) }, edit: { building = t })
                            .contextMenu { Button(tr("Delete"), systemImage: "trash", role: .destructive) { store.delete(t) } }
                    }
                }
                .padding(.top, 18)
                whitePill("Generate with AI") { generating = true }.padding(.top, 18)
            }
            darkPill("Build manually") { building = StrengthTemplate(name: "", exercises: []) }.padding(.top, 14)
        }
    }

    private var wateen: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ready-made plans. Start one as it is, or save a copy to My Workouts and change it.")
                .font(.w(15)).foregroundStyle(.wText2).padding(.bottom, 6)
            ForEach(StrengthLibrary.workouts) { t in
                StrengthTemplateCard(template: t, start: { running = session(from: t) }, edit: {
                    var copy = t; copy.id = UUID(); copy.name = tr(t.name); building = copy
                }, editTitle: "Save a copy")
            }
        }
    }

    /// A session from a plan, with last time's weights filled in.
    private func session(from t: StrengthTemplate) -> StrengthSession {
        StrengthSession(name: tr(t.name), start: .now, exercises: t.exercises.map { e in
            guard let last = store.last(e.name) else { return StrengthExercise(name: e.name, sets: e.sets.map { StrengthSet(kg: $0.kg, reps: $0.reps) }) }
            return StrengthExercise(name: e.name, sets: e.sets.indices.map { i in
                StrengthSet(kg: e.sets[i].kg ?? last[safe: i]?.kg ?? last.last?.kg, reps: e.sets[i].reps ?? last[safe: i]?.reps)
            })
        })
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

func whitePill(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(tr(title)).homeCaps(14, color: .black)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(.white, in: Capsule())
    }
    .buttonStyle(.plain)
}

func darkPill(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(tr(title)).homeCaps(14)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color(light: 0xE4E6E9, dark: 0x2B2F34), in: Capsule())
    }
    .buttonStyle(.plain)
}

struct StrengthTemplateCard: View {
    let template: StrengthTemplate
    let start: () -> Void
    let edit: () -> Void
    var editTitle = "Edit"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(template.name.isEmpty ? tr("Workout") : tr(template.name)).font(.w(19, .semibold)).foregroundStyle(.wText)
            Text(template.exercises.map { tr($0.name) }.joined(separator: " · "))
                .font(.w(14)).foregroundStyle(.wText2).lineLimit(2)
            Text(tr("%lld exercises · %lld sets", template.exercises.count, template.exercises.reduce(0) { $0 + $1.sets.count }))
                .homeCaps(11, color: Palette.textSecondary)
            HStack(spacing: 10) {
                Button(action: start) {
                    Text("Start").homeCaps(12, color: .black).frame(maxWidth: .infinity, minHeight: 40).background(.white, in: Capsule())
                }
                Button(action: edit) {
                    Text(tr(editTitle)).homeCaps(12).frame(maxWidth: .infinity, minHeight: 40)
                        .background(Color(light: 0xE4E6E9, dark: 0x343940), in: Capsule())
                }
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Progress

struct StrengthProgressTab: View {
    @ObservedObject private var store = StrengthStore.shared
    @State private var scrub: Date?

    var body: some View {
        let cal = Fmt.calendar
        let weekStart = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        let week = store.sessions.filter { $0.start >= weekStart }
        let weeks = store.weeklyVolume()
        let records = store.records().values.sorted { $0.date > $1.date }
        VStack(alignment: .leading, spacing: 26) {
            if store.sessions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Start Tracking Your Progress").font(.w(22, .semibold)).foregroundStyle(.wText)
                    Text("Complete a workout with Strength Trainer and you'll see your progress and trends here.")
                        .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                tile(tr("%lld", week.count), "Workouts this week")
                tile(Fmt.number(week.reduce(0) { $0 + $1.volume }), "kg lifted this week")
                tile(Fmt.clock(minutes: week.reduce(0) { $0 + $1.minutes }), "Time this week")
            }

            VStack(alignment: .leading, spacing: 14) {
                Text("Weekly volume").homeCaps(13, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
                if weeks.allSatisfy({ $0.kg == 0 }) {
                    Text("Finish a workout with weights and reps to see your weekly volume (weight × reps).")
                        .font(.w(15)).foregroundStyle(.wText2)
                } else {
                    let pickedWeek = scrub.flatMap { x in weeks.first { cal.dateInterval(of: .weekOfYear, for: x)?.start == $0.week } }
                    Chart {
                        ForEach(weeks, id: \.week) { w in
                            BarMark(x: .value("Week", w.week, unit: .weekOfYear), y: .value("kg", w.kg), width: .ratio(0.55))
                                .foregroundStyle(Palette.activity.opacity(pickedWeek == nil || pickedWeek?.week == w.week ? 1 : 0.35))
                                .cornerRadius(3)
                        }
                        if let w = pickedWeek {
                            DayScrubMark(day: w.week, unit: .weekOfYear, value: tr("%@ kg", Fmt.number(w.kg)),
                                         detail: tr("Week of %@", Fmt.format(w.week, .dateTime.month(.abbreviated).day())))
                        }
                    }
                    .chartScrub($scrub)
                    .chartYAxis { numberAxis() }
                    .chartXAxis { AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { v in AxisValueLabel { if let d = v.as(Date.self) { Text(Fmt.format(d, .dateTime.day().month(.abbreviated))) } } } }
                    .frame(height: 170)
                    .accessibilityLabel(tr("Weekly volume"))
                }
            }
            .padding(18)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 12) {
                Text("Personal records").homeCaps(13, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
                let all = store.records()
                ForEach(Self.keyLifts + records.map(\.exercise).filter { !Self.keyLifts.contains($0) }, id: \.self) { name in
                    recordRow(name, all[name] ?? store.bestReps(name))
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Recent workouts").homeCaps(13, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
                if store.sessions.isEmpty {
                    Text("Workouts you finish show here. They count towards Strength activity time; Strain stays based on your heart rate.")
                        .font(.w(15)).foregroundStyle(.wText2)
                }
                ForEach(store.sessions.suffix(12).reversed()) { s in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.name).font(.w(16, .medium)).foregroundStyle(.wText)
                            Text(Fmt.date(s.start) + " · " + Fmt.clock(minutes: s.minutes)).font(.w(13)).foregroundStyle(.wText2)
                        }
                        Spacer()
                        Text(tr("%@ kg", Fmt.number(s.volume))).font(.wNum(15, .semibold)).monospacedDigit().foregroundStyle(.wText)
                    }
                    .padding(14)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contextMenu { Button(tr("Delete"), systemImage: "trash", role: .destructive) { store.delete(s) } }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    static let keyLifts = ["Deadlift", "Overhead press", "Barbell row", "Back squat", "Front squat", "Bench press", "Pull-up"]

    private func recordRow(_ name: String, _ r: StrengthRecord?) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(tr(name)).font(.w(17, .medium)).foregroundStyle(.wText)
                if let r { Text(Fmt.date(r.date)).font(.w(13)).foregroundStyle(.wText2) }
            }
            Spacer(minLength: 8)
            Group {
                if let r, r.kg > 0 {
                    Text(tr("%@ kg × %lld", Fmt.decimal(r.kg), r.reps)).foregroundStyle(.wText)
                } else if let r {
                    Text(tr("%lld reps", r.reps)).foregroundStyle(.wText)
                } else {
                    Text(name == "Pull-up" ? tr("-- reps") : tr("-- kg")).foregroundStyle(.wText2)
                }
            }
            .font(.wNum(16, .semibold)).monospacedDigit()
        }
        .padding(.horizontal, 18).frame(minHeight: 64)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value.displayDigits).font(.wNum(22, .bold)).monospacedDigit().foregroundStyle(.wText)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(tr(label)).font(.w(12)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Info

struct StrengthInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Log your sets as you lift: weight, reps and a rest timer between sets. Wateen fills in last time's weights so you can see if you're getting stronger.")
                    Text("Progress shows your weekly volume (weight × reps added up) and the heaviest set of each exercise.")
                    Text("A finished workout is saved as a Weightlifting activity, so it counts towards Strength activity time. It doesn't change Strain: Strain stays based on your heart rate from the band.")
                    Text("Generate with AI uses the AI you connected in Settings. Only your request is sent, nothing else.")
                }
                .font(.w(16)).foregroundStyle(.wText)
                .padding(20)
            }
            .whoopPage()
            .navigationTitle(tr("Strength Trainer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Generate with AI

struct StrengthGenerateSheet: View {
    let onDone: (StrengthTemplate) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var request = ""
    @State private var thinking = false
    @State private var note: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("What do you want to train?").font(.w(22, .semibold)).foregroundStyle(.wText)
                TextField(tr("e.g. 45 minutes, chest and triceps, dumbbells only"), text: $request, axis: .vertical)
                    .lineLimit(2...5).padding(14)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                if let note { Text(note).font(.w(.footnote)).foregroundStyle(.wText2) }
                whitePill(thinking ? "Building…" : "Generate with AI") { Task { await run() } }
                    .disabled(thinking || request.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity(request.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
                Text("Uses the AI you connected in Settings. You can change everything before saving.")
                    .font(.w(.footnote)).foregroundStyle(.wText2)
                Spacer()
            }
            .padding(20)
            .whoopPage()
            .navigationTitle(tr("Generate with AI"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func run() async {
        guard let client = AIStore.client else { note = tr("Connect your AI in Settings to generate workouts."); return }
        thinking = true; defer { thinking = false }
        do {
            let reply = try await client.complete(system: StrengthLibrary.aiInstructions(), messages: [AIMessage(role: .user, text: request)], maxTokens: 8000, effort: "low")
            guard let t = StrengthLibrary.parse(reply) else { note = tr("The AI's answer couldn't be read. Try again."); return }
            dismiss()
            onDone(t)
        } catch {
            note = aiErrorText(error)
        }
    }
}

// MARK: - Build a workout

struct StrengthBuilderView: View {
    @Environment(\.dismiss) private var dismiss
    @State var template: StrengthTemplate
    @State private var picking = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField(tr("Workout name"), text: $template.name)
                }
                ForEach($template.exercises) { $e in
                    Section {
                        ForEach($e.sets) { $set in
                            SetEditRow(index: (e.sets.firstIndex { $0.id == set.id } ?? 0) + 1, set: $set, showDone: false)
                        }
                        .onDelete { e.sets.remove(atOffsets: $0) }
                        Button { e.sets.append(StrengthSet(kg: e.sets.last?.kg, reps: e.sets.last?.reps)) } label: {
                            Label(tr("Add set"), systemImage: "plus")
                        }
                    } header: {
                        HStack {
                            Text(tr(e.name))
                            Spacer()
                            Button(role: .destructive) { template.exercises.removeAll { $0.id == e.id } } label: { Image(systemName: "trash") }
                                .accessibilityLabel(tr("Remove %@", tr(e.name)))
                        }
                    }
                }
                Section {
                    Button { picking = true } label: { Label(tr("Add exercise"), systemImage: "plus.circle") }
                }
            }
            .scrollContentBackground(.hidden)
            .whoopPage()
            .navigationTitle(tr(template.name.isEmpty ? "New workout" : template.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Save")) {
                        if template.name.trimmingCharacters(in: .whitespaces).isEmpty { template.name = tr("Workout") }
                        StrengthStore.shared.save(template)
                        dismiss()
                    }
                    .disabled(template.exercises.isEmpty)
                }
            }
            .sheet(isPresented: $picking) { ExercisePicker { names in template.exercises += names.map { StrengthExercise.plain($0) } } }
        }
    }
}

/// Weight and reps for one set; with a check button during a session.
struct SetEditRow: View {
    let index: Int
    @Binding var set: StrengthSet
    var showDone = true
    var onDone: () -> Void = {}

    private static let kgFormat = FloatingPointFormatStyle<Double>.number.locale(Locale(identifier: "en_US")).precision(.fractionLength(0...2))
    private static let repFormat = IntegerFormatStyle<Int>.number.locale(Locale(identifier: "en_US"))

    var body: some View {
        HStack(spacing: 12) {
            Text(tr("Set %lld", index)).font(.w(15)).foregroundStyle(.wText2).frame(width: 58, alignment: .leading)
            field(TextField(tr("kg"), value: $set.kg, format: Self.kgFormat).keyboardType(.decimalPad), unit: "kg")
            field(TextField(tr("reps"), value: $set.reps, format: Self.repFormat).keyboardType(.numberPad), unit: "reps")
            if showDone {
                Button {
                    set.done.toggle()
                    if set.done { UINotificationFeedbackGenerator().notificationOccurred(.success); onDone() }
                } label: {
                    Image(systemName: "checkmark").font(.w(15, .bold))
                        .foregroundStyle(set.done ? .black : Palette.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(set.done ? AnyShapeStyle(Palette.recoveryHigh) : AnyShapeStyle(Color.wRaised), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Set %lld done", index))
                .accessibilityAddTraits(set.done ? .isSelected : [])
            }
        }
    }

    private func field<F: View>(_ f: F, unit: String) -> some View {
        HStack(spacing: 4) {
            f.font(.wNum(17, .semibold)).monospacedDigit().multilineTextAlignment(.trailing)
            Text(tr(unit)).font(.w(13)).foregroundStyle(.wText2)
        }
        .padding(.horizontal, 10).frame(minHeight: 44)
        .background(Color.wRaised.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// SELECT EXERCISES: search, a dashed "Add custom exercise" card, A to Z rows
/// in filled boxes, tick several, then ADD.
struct ExercisePicker: View {
    let pick: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var picked: [String] = []
    @State private var naming = false
    @State private var custom = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.wText2).accessibilityHidden(true)
                        TextField(tr("Search for an exercise…"), text: $query).foregroundStyle(.wText)
                            .submitLabel(.search)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 50)
                    .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    Button { custom = query.trimmingCharacters(in: .whitespaces); naming = true } label: {
                        HStack(spacing: 20) {
                            Image(systemName: "plus").font(.w(22)).foregroundStyle(.wText)
                                .accessibilityHidden(true)
                                .frame(width: 64, height: 56)
                                .background(Palette.textPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text("Add custom exercise").font(.w(17, .medium)).foregroundStyle(.wText)
                            Spacer()
                        }
                        .padding(6)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Palette.textSecondary.opacity(0.5), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)

                    ForEach(sections, id: \.0) { letter, names in
                        Text(verbatim: letter).font(.w(15, .semibold)).foregroundStyle(.wText2).padding(.top, 10)
                        ForEach(names, id: \.self) { row($0) }
                    }
                    if sections.isEmpty {
                        Text("No exercise by that name. Add it as a custom exercise.")
                            .font(.w(15)).foregroundStyle(.wText2).padding(.top, 10)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .whoopPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.backward").font(.w(17, .semibold))
                            .flipsForRightToLeftLayoutDirection(true)
                    }
                    .accessibilityLabel(tr("Back"))
                }
                ToolbarItem(placement: .principal) { Text("Select exercises").homeCaps(15) }
            }
            .tint(.wText)
            .safeAreaInset(edge: .bottom) {
                Button { pick(picked); dismiss() } label: {
                    WPillLabel(title: picked.isEmpty ? tr("Add") : tr("Add %lld", picked.count), color: Palette.recoveryHigh)
                }
                .buttonStyle(.plain)
                .disabled(picked.isEmpty)
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 6)
                .background(Palette.background)
            }
            .alert(tr("Custom exercise"), isPresented: $naming) {
                TextField(tr("Name"), text: $custom)
                Button(tr("Add")) {
                    let n = custom.trimmingCharacters(in: .whitespaces)
                    if !n.isEmpty { pick([n]); dismiss() }
                }
                Button(tr("Cancel"), role: .cancel) {}
            }
        }
    }

    /// Exercises matching the search, A to Z by their shown name, under their first letter.
    private var sections: [(String, [String])] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let list = StrengthLibrary.all
            .filter { q.isEmpty || $0.localizedCaseInsensitiveContains(q) || tr($0).localizedCaseInsensitiveContains(q) }
            .sorted { tr($0).localizedStandardCompare(tr($1)) == .orderedAscending }
        var out: [(String, [String])] = []
        for name in list {
            let letter = String(tr(name).prefix(1)).uppercased()
            if let i = out.firstIndex(where: { $0.0 == letter }) { out[i].1.append(name) } else { out.append((letter, [name])) }
        }
        return out
    }

    private func row(_ name: String) -> some View {
        let on = picked.contains(name)
        return Button {
            if on { picked.removeAll { $0 == name } } else { picked.append(name) }
        } label: {
            HStack(spacing: 20) {
                Image(systemName: "dumbbell.fill").font(.w(20)).foregroundStyle(.wText2)
                    .frame(width: 64, height: 56)
                    .background(Palette.textPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                Text(tr(name)).font(.w(17, .medium)).foregroundStyle(.wText)
                Spacer()
                // Drawn, not an SF Symbol, so no symbol name can reach VoiceOver.
                ZStack {
                    Circle().strokeBorder(on ? Palette.recoveryHigh : Palette.textSecondary, lineWidth: 2)
                    if on {
                        Circle().fill(Palette.recoveryHigh)
                        PickCheck().stroke(Palette.onInk, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                            .padding(6.5)
                    }
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
                .padding(.trailing, 10)
            }
            .padding(6)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(on ? Palette.recoveryHigh : .clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr(name))
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The tick inside a picked exercise's circle.
private struct PickCheck: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.38, y: r.maxY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        }
    }
}
