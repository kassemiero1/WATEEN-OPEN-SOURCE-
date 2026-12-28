import SwiftUI
import WateenCore

/// A workout in progress: the clock, live heart rate from the band, each exercise's sets
/// (tick a set when it's done), a rest timer, and Finish. Strain isn't touched.
struct StrengthSessionView: View {
    enum Tab: String, CaseIterable { case live = "Live session", exercises = "Exercises" }

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var band = BandHub.ble
    @State var session: StrengthSession
    /// Live heart rate lives apart from the band; this page shows it beat by beat.
    @ObservedObject private var pulse = BandHub.ble.pulse
    /// WHOOP's 3, 2, 1 before the clock starts.
    var countdown = false
    @State private var counting = false
    @State private var tab: Tab = .live
    @State private var picking = false
    @State private var restUntil: Date?
    @State private var confirmDiscard = false
    @State private var summary: [StrengthRecord]?
    @AppStorage("strength.rest") private var restSeconds = 90

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                tabs
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        switch tab {
                        case .live: live
                        case .exercises: exerciseList
                        }
                    }
                    .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, restUntil == nil ? 30 : 110)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .whoopPage()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button(tr("Finish workout"), systemImage: "checkmark") { finish() }.disabled(session.doneSets.isEmpty)
                        Picker(tr("Rest between sets"), selection: $restSeconds) {
                            ForEach([60, 90, 120, 180], id: \.self) { Text(tr("%lld s", $0)).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Button(tr(session.doneSets.isEmpty ? "Leave workout" : "Discard workout"), systemImage: "xmark", role: .destructive) {
                            if session.doneSets.isEmpty { dismiss() } else { confirmDiscard = true }
                        }
                    } label: {
                        Image(systemName: "ellipsis").font(.w(18, .semibold)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(tr("Workout options"))
                }
                ToolbarItem(placement: .principal) { header }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { picking = true } label: { Image(systemName: "plus").font(.w(20, .regular)) }
                        .accessibilityLabel(tr("Add exercise"))
                }
            }
            .tint(.wText)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if let restUntil { restBar(restUntil) }
                    bottomPill.padding(.horizontal, 20).padding(.bottom, 6)
                }
            }
            .confirmationDialog(tr("Leave without saving?"), isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(tr("Discard workout"), role: .destructive) { dismiss() }
                Button(tr("Keep going"), role: .cancel) {}
            }
            .sheet(isPresented: $picking) {
                ExercisePicker { names in
                    for name in names {
                        session.exercises.append(StrengthExercise(name: name, sets: StrengthStore.shared.last(name) ?? [StrengthSet(reps: 10)]))
                    }
                    if !names.isEmpty { tab = .live }
                }
            }
            .sheet(isPresented: Binding(get: { summary != nil }, set: { if !$0 { summary = nil; dismiss() } })) {
                StrengthSummarySheet(session: session, records: summary ?? [])
            }
        }
        .overlay {
            if counting {
                StrengthCountdown {
                    session.start = .now
                    withAnimation(.easeOut(duration: 0.3)) { counting = false }
                }
                .transition(.opacity)
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            if session.exercises.isEmpty { tab = .exercises }
            if countdown { counting = true }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    /// The date in caps with the running clock under it.
    private var header: some View {
        VStack(spacing: 2) {
            Text(Fmt.format(session.start, .dateTime.day().month(.abbreviated).year())).homeCaps(14).lineLimit(1)
            TimelineView(.periodic(from: session.start, by: 1)) { ctx in
                Text(counting ? "0:00:00".displayDigits : clock(ctx.date.timeIntervalSince(session.start), hours: true))
                    .font(.wNum(15, .semibold)).monospacedDigit().foregroundStyle(.wText2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var tabs: some View {
        HStack(spacing: 36) {
            ForEach(Tab.allCases, id: \.self) { t in
                Button { withAnimation(.easeOut(duration: 0.2)) { tab = t } } label: {
                    VStack(spacing: 10) {
                        Text(tr(t.rawValue)).homeCaps(13, color: tab == t ? Palette.textPrimary : Palette.textSecondary).lineLimit(1)
                        Rectangle().fill(tab == t ? Color.wText : .clear).frame(height: 2.5)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    @ViewBuilder private var live: some View {
        if let bpm = band.liveBPM {
            HStack(spacing: 8) {
                Image(systemName: "heart.fill").foregroundStyle(Palette.recoveryLow).accessibilityHidden(true)
                Text(verbatim: "\(bpm)".displayDigits).font(.wNum(28, .bold)).monospacedDigit().foregroundStyle(.wText)
                Text("bpm").font(.w(14)).foregroundStyle(.wText2)
                Spacer()
            }
            .accessibilityElement(children: .combine)
        }
        if session.exercises.isEmpty {
            Text("Add your first exercise to start logging sets.")
                .font(.w(16)).foregroundStyle(.wText2).padding(.top, 4)
            addExerciseCard
        }
        ForEach($session.exercises) { $e in
            exerciseCard($e)
        }
    }

    /// EXERCISES: the order of today's exercises, and the dashed ADD EXERCISE card.
    @ViewBuilder private var exerciseList: some View {
        ForEach(session.exercises) { e in
            HStack(spacing: 14) {
                Image(systemName: "dumbbell.fill").font(.w(20)).foregroundStyle(.wText2)
                    .frame(width: 56, height: 56)
                    .background(Palette.textPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr(e.name)).font(.w(17, .medium)).foregroundStyle(.wText)
                    Text(tr("%lld of %lld sets done", e.sets.filter(\.done).count, e.sets.count))
                        .font(.w(13)).foregroundStyle(.wText2)
                }
                Spacer()
                Button { session.exercises.removeAll { $0.id == e.id } } label: {
                    Image(systemName: "minus.circle").font(.w(20)).foregroundStyle(.wText2).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Remove %@", tr(e.name)))
            }
            .padding(6).padding(.trailing, 4)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        addExerciseCard
    }

    private var addExerciseCard: some View {
        Button { picking = true } label: {
            HStack(spacing: 22) {
                Image(systemName: "plus").font(.w(26, .regular)).foregroundStyle(.wText)
                    .frame(width: 84, height: 64)
                    .background(Palette.textPrimary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text("Add exercise").homeCaps(15)
                Spacer()
            }
            .padding(6)
            .background(Palette.recoveryHigh.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Palette.recoveryHigh, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// START FIRST SET (dimmed) with no exercises, FINISH WORKOUT once sets are ticked.
    @ViewBuilder private var bottomPill: some View {
        if session.exercises.isEmpty {
            WPillLabel(title: "Start first set").disabled(true)
        } else if session.doneSets.isEmpty {
            WPillLabel(title: "Tick a set to finish").disabled(true)
        } else {
            whitePill("Finish workout") { finish() }
        }
    }

    private func exerciseCard(_ e: Binding<StrengthExercise>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(tr(e.wrappedValue.name)).font(.w(19, .semibold)).foregroundStyle(.wText)
                Spacer()
                Menu {
                    Button(tr("Remove exercise"), systemImage: "trash", role: .destructive) {
                        session.exercises.removeAll { $0.id == e.wrappedValue.id }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.w(17, .semibold)).frame(width: 44, height: 36)
                }
                .accessibilityLabel(tr("More for %@", tr(e.wrappedValue.name)))
            }
            ForEach(e.sets) { $set in
                SetEditRow(index: (e.wrappedValue.sets.firstIndex { $0.id == set.id } ?? 0) + 1, set: $set) {
                    restUntil = .now.addingTimeInterval(TimeInterval(restSeconds))
                }
            }
            HStack {
                Button {
                    let last = e.wrappedValue.sets.last
                    e.wrappedValue.sets.append(StrengthSet(kg: last?.kg, reps: last?.reps))
                } label: {
                    Label(tr("Add set"), systemImage: "plus").font(.w(15, .medium)).frame(minHeight: 40)
                }
                .buttonStyle(.plain).foregroundStyle(.wText)
                Spacer()
                if e.wrappedValue.sets.count > 1 {
                    Button { e.wrappedValue.sets.removeLast() } label: {
                        Label(tr("Remove set"), systemImage: "minus").font(.w(15)).frame(minHeight: 40)
                    }
                    .buttonStyle(.plain).foregroundStyle(.wText2)
                }
            }
        }
        .padding(18)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func restBar(_ until: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = max(0, until.timeIntervalSince(ctx.date))
            HStack(spacing: 14) {
                Image(systemName: "timer").font(.w(18)).accessibilityHidden(true)
                Text(left > 0 ? tr("Rest %@", clock(left)) : tr("Rest over. Next set.")).font(.wNum(17, .semibold)).monospacedDigit()
                Spacer()
                Button { restUntil = until.addingTimeInterval(30) } label: { Text(verbatim: AppLanguage.isArabic ? "+30".displayDigits : "+30s").font(.w(15, .semibold)).frame(minWidth: 44, minHeight: 40) }
                    .accessibilityLabel(tr("Add 30 seconds"))
                Button { restUntil = nil } label: { Text("Skip").homeCaps(12).frame(minWidth: 44, minHeight: 40) }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.black)
            .padding(.horizontal, 20).padding(.vertical, 8)
            .background(left > 0 ? Color.white : Palette.recoveryHigh, in: Capsule())
            .padding(.horizontal, 16).padding(.bottom, 6)
            .onChange(of: left == 0) { _, over in if over { UINotificationFeedbackGenerator().notificationOccurred(.warning) } }
        }
    }

    private func clock(_ t: TimeInterval, hours: Bool = false) -> String {
        let s = max(0, Int(t))
        return (hours || s >= 3600) ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    private func finish() {
        session.minutes = Date.now.timeIntervalSince(session.start) / 60
        summary = StrengthStore.shared.finish(session)
    }
}

/// After Finish: time, sets, volume and any new records.
struct StrengthSummarySheet: View {
    let session: StrengthSession
    let records: [StrengthRecord]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Image(systemName: "checkmark.circle.fill").font(.w(54)).foregroundStyle(Palette.recoveryHigh)
                        .frame(maxWidth: .infinity).accessibilityHidden(true)
                    Text("Workout saved").font(.w(26, .semibold)).foregroundStyle(.wText).frame(maxWidth: .infinity)
                    HStack(spacing: 10) {
                        stat(Fmt.clock(minutes: session.minutes), "Time")
                        stat("\(session.doneSets.count)", "Sets")
                        stat(Fmt.number(session.volume), "kg lifted")
                    }
                    if !records.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("New personal records").homeCaps(13, color: Palette.textSecondary)
                            ForEach(records, id: \.exercise) { r in
                                HStack {
                                    Image(systemName: "trophy.fill").foregroundStyle(Palette.caution).accessibilityHidden(true)
                                    Text(tr(r.exercise)).foregroundStyle(.wText)
                                    Spacer()
                                    Text(tr("%@ kg × %lld", Fmt.decimal(r.kg), r.reps)).fontWeight(.semibold).monospacedDigit().foregroundStyle(.wText)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(18)
                        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    Text("Saved as a Weightlifting activity: it counts towards Strength activity time. Strain stays based on your heart rate.")
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                    whitePill("Done") { dismiss() }
                }
                .padding(20)
            }
            .whoopPage()
        }
        .interactiveDismissDisabled()
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 6) {
            Text(value.displayDigits).font(.wNum(22, .bold)).monospacedDigit().foregroundStyle(.wText).lineLimit(1).minimumScaleFactor(0.6)
            Text(tr(label)).font(.w(12)).foregroundStyle(.wText2)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
