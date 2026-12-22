import SwiftUI
import WateenCore

/// The daily journal, laid out like WHOOP's (WHOOP-082/083): a day pager and day pills,
/// "What's happening today?", Smart log (type or talk; your own AI fills in the answers),
/// Behaviors as rows with ✕ and ✓, notes, and a sticky Done.
struct JournalView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = JournalStore.shared
    @StateObject private var dictation = Dictation()
    @AppStorage(SettingsKey.sex) private var sex: Sex = .unset
    @State private var date = Fmt.calendar.startOfDay(for: .now)
    @State private var day = JournalDay(day: .now)
    @State private var quick = ""
    @State private var typing = false
    @State private var thinking = false
    @State private var aiNote: String?
    @State private var editing = false
    @State private var saved = false
    @FocusState private var fieldFocused: Bool

    var body: some View { bodyCore.featureIntro(.jr) }

    private var habits: [Habit] { store.active.filter { !$0.womenOnly || sex == .woman } }

    @ViewBuilder private var bodyCore: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    pager.padding(.top, 6)
                    JournalDayPills(selected: $date, status: status).padding(.top, 22)

                    Text(question).font(.w(30, .semibold)).foregroundStyle(.wText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 34)

                    smartLog.padding(.top, 26)

                    HStack(spacing: 12) {
                        Text("Behaviors").homeCaps(13, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
                        Rectangle().fill(.wSeparator).frame(height: 1)
                    }
                    .padding(.top, 36)

                    VStack(spacing: 12) {
                        ForEach(habits) { h in
                            BehaviorRow(habit: h, answer: Binding(
                                get: { day.answers[h.id] },
                                set: { day.answers[h.id] = $0 }), date: date)
                        }
                    }
                    .padding(.top, 14)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Notes").homeCaps(13, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
                        TextField(tr("Anything else about today?"), text: $day.notes, axis: .vertical)
                            .lineLimit(3...8)
                            .padding(16)
                            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .padding(.top, 30)

                    Text("After about 2 weeks of answers, Lab > Patterns shows which habits go with better or worse nights for you.")
                        .font(.w(.footnote)).foregroundStyle(.wText2).padding(.top, 14)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 110)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { JournalBackground() }
            .navigationTitle(tr("Journal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dictation.stop(); keep(); dismiss() } label: { Image(systemName: "xmark").font(.w(17, .semibold)) }
                        .accessibilityLabel(tr("Close"))
                }
                ToolbarItem(placement: .principal) { Text("Journal").homeCaps(15) }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = true } label: { Image(systemName: "pencil").font(.w(18, .regular)) }
                        .accessibilityLabel(tr("Choose habits"))
                }
            }
            .tint(.wText)
            .safeAreaInset(edge: .bottom) {
                Button { done() } label: {
                    Text("Done").homeCaps(15, color: .black)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(.white, in: Capsule())
                        .overlay(Capsule().stroke(Color.black.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 22).padding(.bottom, 6)
            }
            .overlay {
                if saved {
                    VStack(spacing: Spacing.s) {
                        Image(systemName: "checkmark.circle.fill").font(.w(64)).foregroundStyle(Palette.recovery)
                        Text("Saved").font(.w(.title2, .bold))
                        if store.streak > 1 { Text(tr("%lld days in a row", store.streak)).foregroundStyle(.wText2) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.ultraThinMaterial)
                    .transition(.opacity)
                }
            }
            .sheet(isPresented: $editing) { HabitPicker() }
            .onAppear { day = store.day(date) }
            .onChange(of: date) { _, d in
                keep()
                day = store.day(d)
            }
            .onChange(of: dictation.listening) { was, now in
                if was && !now, !dictation.text.trimmingCharacters(in: .whitespaces).isEmpty {
                    quick = dictation.text
                    Task { await runAI() }
                }
            }
        }
    }

    private var question: String {
        let when = Fmt.format(date, .dateTime.month(.wide).day())
        return Fmt.calendar.isDateInToday(date) ? tr("What's happening today, %@?", when) : tr("What happened on %@?", when)
    }

    /// Answered all, some, or none of the day's behaviors.
    private func status(_ d: Date) -> JournalDayPills.Status {
        let n = store.day(d).answers.keys.filter { id in habits.contains { $0.id == id } }.count
        if n == 0 { return .none }
        return n >= habits.count ? .done : .partial(Double(n) / Double(max(1, habits.count)))
    }

    private var pager: some View {
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: .now)
        let first = cal.date(byAdding: .day, value: -6, to: today)!
        let title = cal.isDateInToday(date) ? tr("Today") : cal.isDateInYesterday(date) ? tr("Yesterday") : Fmt.format(date, .dateTime.weekday(.wide))
        return HStack(spacing: 40) {
            Button { date = cal.date(byAdding: .day, value: -1, to: date)! } label: {
                Image(systemName: "chevron.backward").font(.w(18, .bold)).frame(width: 44, height: 44)
            }
            .disabled(date <= first)
            .accessibilityLabel(tr("Previous day"))
            Text(title).homeCaps(15).frame(minWidth: 110)
            Button { date = cal.date(byAdding: .day, value: 1, to: date)! } label: {
                Image(systemName: "chevron.forward").font(.w(18, .bold)).frame(width: 44, height: 44)
            }
            .disabled(date >= today)
            .accessibilityLabel(tr("Next day"))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.wText)
        .frame(maxWidth: .infinity)
    }

    private var smartLog: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles").font(.w(20)).foregroundStyle(Palette.ai).accessibilityHidden(true)
                Text("Smart log with AI").font(.w(18, .medium)).foregroundStyle(.wText)
                Spacer()
                if thinking { WateenSpinner(size: 18) }
            }
            if typing || !quick.isEmpty {
                VStack(alignment: .trailing, spacing: 10) {
                    TextField(tr("e.g. two coffees, dinner at 11, phone in bed"), text: $quick, axis: .vertical)
                        .lineLimit(1...4).focused($fieldFocused)
                        .padding(12)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button { Task { await runAI() } } label: { Text("Fill in").homeCaps(12).padding(.horizontal, 16).frame(minHeight: 36) }
                        .buttonStyle(.plain)
                        .background(.white.opacity(0.12), in: Capsule())
                        .disabled(quick.trimmingCharacters(in: .whitespaces).isEmpty || thinking)
                }
            }
            if dictation.listening {
                Text(dictation.text.isEmpty ? tr("Listening…") : dictation.text)
                    .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                logButton(typing ? "Hide" : "Text", symbol: "keyboard", lit: false) {
                    typing.toggle(); fieldFocused = typing
                }
                logButton(dictation.listening ? "Stop" : "Talk", symbol: dictation.listening ? "stop.fill" : "mic", lit: true) {
                    if dictation.listening { dictation.stop() } else { dictation.text = ""; dictation.start() }
                }
            }
            if let note = aiNote ?? dictation.failed {
                Text(note).font(.w(.footnote)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Say or type what happened, in English or Arabic. Your connected AI fills in the answers below for you to check.")
                    .font(.w(.footnote)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .background(
            LinearGradient(colors: [Color(hex: 0x2A2A48), Color(hex: 0x273544)], startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color(hex: 0x4A47A0).opacity(0.7), lineWidth: 1.5))
        .environment(\.colorScheme, .dark)
    }

    private func logButton(_ title: String, symbol: String, lit: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.w(17)).foregroundStyle(lit ? Color(hex: 0x8C9BFF) : .white)
                Text(tr(title)).homeCaps(14)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(lit ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x3B3D6E), Color(hex: 0x34506A)], startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(Color(hex: 0x3F4452)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(lit ? Color(hex: 0x5B57C8) : .white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(thinking)
    }

    /// Answers save as you go, like WHOOP's; an untouched day isn't written.
    private func keep() {
        guard !day.answers.isEmpty || !day.notes.isEmpty || store.days[Fmt.calendar.startOfDay(for: day.day)] != nil else { return }
        store.save(day)
    }

    private func done() {
        dictation.stop()
        store.save(day)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(response: 0.4)) { saved = true }
        Task { try? await Task.sleep(nanoseconds: 1_100_000_000); dismiss() }
    }

    private func runAI() async {
        guard let client = AIStore.client else { aiNote = tr("Connect your AI in Settings to use smart log."); return }
        thinking = true; defer { thinking = false }
        do {
            let reply = try await client.complete(system: store.aiInstructions(), messages: [AIMessage(role: .user, text: quick)], maxTokens: 8000, effort: "low")
            let n = JournalStore.apply(reply: reply, to: &day)
            aiNote = n == 0 ? tr("Nothing matched your habits.") : tr("Filled in %lld answers. Check them below.", n)
            if n > 0 { quick = ""; typing = false; fieldFocused = false }
        } catch {
            aiNote = aiErrorText(error)
        }
    }
}

/// WHOOP's journal backdrop: warm sand at the top fading into the page.
private struct JournalBackground: View {
    var body: some View {
        LinearGradient(stops: [.init(color: Color(hex: 0xC9AE8C), location: 0),
                               .init(color: Color(light: 0xD9D2C8, dark: 0x6D6E6E), location: 0.22),
                               .init(color: Palette.pageBottom, location: 0.52)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// Seven day pills ending today: ✓ when every behavior is answered, a partial ring when some are.
struct JournalDayPills: View {
    enum Status { case none, partial(Double), done }
    @Binding var selected: Date
    let status: (Date) -> Status

    var body: some View {
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: .now)
        HStack(spacing: 8) {
            ForEach((0..<7).reversed(), id: \.self) { i in
                let d = cal.date(byAdding: .day, value: -i, to: today)!
                let on = cal.isDate(d, inSameDayAs: selected)
                Button { selected = d } label: {
                    VStack(spacing: 10) {
                        Text(Fmt.format(d, .dateTime.weekday(.abbreviated))).font(.w(15)).foregroundStyle(.wText2)
                        Text(Fmt.format(d, .dateTime.day())).font(.w(19, .semibold)).foregroundStyle(.wText)
                        mark(status(d))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(.white.opacity(0.12), in: Capsule())
                    .overlay(Capsule().stroke(.white, lineWidth: on ? 2.5 : 0))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Fmt.date(d))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private func mark(_ s: Status) -> some View {
        switch s {
        case .done:
            Image(systemName: "checkmark").font(.w(10, .heavy)).foregroundStyle(.black)
                .frame(width: 22, height: 22).background(Palette.recoveryHigh, in: Circle())
                .accessibilityLabel(tr("Done"))
        case .partial(let f):
            Circle().fill(.white.opacity(0.25)).frame(width: 22, height: 22)
                .overlay(Circle().trim(from: 0, to: f).stroke(Palette.recoveryHigh, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90)))
                .accessibilityLabel(tr("Partly done"))
        case .none:
            Circle().fill(.white.opacity(0.25)).frame(width: 22, height: 22).accessibilityHidden(true)
        }
    }
}

/// One behavior: the question, then square ✕ and ✓ (WHOOP-082). Follow-ups open under a yes.
struct BehaviorRow: View {
    let habit: Habit
    @Binding var answer: JournalDay.Answer?
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text(tr(habit.question)).font(.w(17, .medium)).foregroundStyle(.wText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                choice(false, "xmark")
                choice(true, "checkmark")
            }
            if answer?.yes == true {
                switch habit.followUp {
                case .none: EmptyView()
                case .time:
                    TimeField(title: "What time?", minutes: Binding(
                        get: {
                            guard let t = answer?.time else { return 21 * 60 }
                            let c = Fmt.calendar.dateComponents([.hour, .minute], from: t)
                            return (c.hour ?? 0) * 60 + (c.minute ?? 0)
                        },
                        set: { m in answer?.time = Fmt.calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: date) }))
                case .count:
                    Stepper(value: Binding(get: { answer?.count ?? 1 }, set: { answer?.count = $0 }), in: 1...20) {
                        Text(tr("How many: %lld", answer?.count ?? 1)).font(.w(.footnote))
                    }
                }
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func choice(_ yes: Bool, _ symbol: String) -> some View {
        let on = answer?.yes == yes
        return Button {
            UISelectionFeedbackGenerator().selectionChanged()
            answer = on ? nil : JournalDay.Answer(yes: yes, time: answer?.time, count: answer?.count)
        } label: {
            Image(systemName: symbol)
                .font(.w(16, .bold))
                .foregroundStyle(on ? .black : Palette.textPrimary)
                .frame(width: 46, height: 46)
                .background(on ? AnyShapeStyle(yes ? Palette.recoveryHigh : Color.white) : AnyShapeStyle(Color.wRaised),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr(yes ? "Yes" : "No"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Choose which habits to answer, or add your own.
struct HabitPicker: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = JournalStore.shared
    @AppStorage(SettingsKey.sex) private var sex: Sex = .unset
    @State private var query = ""
    @State private var newHabit = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField(tr("Add your own habit"), text: $newHabit)
                        Button(tr("Add")) { store.addCustom(newHabit); newHabit = "" }
                            .disabled(newHabit.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                ForEach(Habit.Group.allCases, id: \.self) { g in
                    let items = store.allHabits.filter { $0.group == g && (!$0.womenOnly || sex == .woman) && matches($0) }
                    if !items.isEmpty {
                        Section(tr(g.rawValue)) {
                            ForEach(items) { h in
                                Button {
                                    if let i = store.selected.firstIndex(of: h.id) { store.selected.remove(at: i) } else { store.selected.append(h.id) }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(tr(h.title)).foregroundStyle(.wText)
                                            Text(tr(h.question)).font(.w(.caption)).foregroundStyle(.wText2)
                                        }
                                        Spacer()
                                        Image(systemName: store.selected.contains(h.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(store.selected.contains(h.id) ? Palette.ai : Palette.textTertiary)
                                    }
                                }
                                .accessibilityAddTraits(store.selected.contains(h.id) ? .isSelected : [])
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: tr("Search habits"))
            .navigationTitle(tr("Choose habits"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
    }

    private func matches(_ h: Habit) -> Bool {
        let q = query.lowercased()
        return q.isEmpty || tr(h.title).lowercased().contains(q) || h.title.lowercased().contains(q)
    }
}
