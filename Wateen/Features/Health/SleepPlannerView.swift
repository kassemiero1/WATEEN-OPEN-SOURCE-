import SwiftData
import SwiftUI
import WateenCore

// MARK: - Sleep planner. The alarm lives here.
//
// Tonight's bedtime for tomorrow's goal, time in bed, the band alarm with its
// mode (Exact time / Sleep goal / In the green) and wake-by time, and a
// Schedule with a wake time for each weekday.

struct SleepPlannerView: View {
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    @AppStorage(SleepGoal.key) private var goalRaw = SleepGoal.perform.rawValue
    @AppStorage(SettingsKey.alarmOn) private var alarmOn = false
    @AppStorage(SettingsKey.alarmMinutes) private var alarmMinutes = 7 * 60
    @AppStorage(SettingsKey.alarmDays) private var dayMask = 0
    @AppStorage(SettingsKey.usualWake) private var usualWake = 7 * 60
    @AppStorage(AlarmMode.key) private var modeRaw = AlarmMode.exact.rawValue
    @State private var pickGoal = false
    @State private var pickMode = false
    @State private var pickTime = false
    @State private var showSchedule = false
    @State private var status: String?
    @State private var buzzing = false

    @State private var scheduleOn = !WakeSchedule.minutes.isEmpty
    private var goal: SleepGoal { SleepGoal(rawValue: goalRaw) ?? .perform }
    private var mode: AlarmMode { AlarmMode(rawValue: modeRaw) ?? .exact }

    var body: some View { bodyCore.featureIntro(.sp) }

    @ViewBuilder private var bodyCore: some View {
        let plan = SleepPlanner.plan(entries: entries, now: .now)
        let inBed = plan.wake.timeIntervalSince(plan.bedtime) / 3600
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Button { showSchedule = true } label: {
                            Image(systemName: "calendar.badge.clock").font(.w(22, .light))
                                .frame(width: 54, height: 54)
                                .overlay(Circle().stroke(Palette.textPrimary, lineWidth: 2))
                        }
                        .buttonStyle(.plain).foregroundStyle(.wText)
                        .accessibilityLabel(tr("Schedule"))
                        Text(tr(scheduleOn ? "On" : "Off")).homeCaps(11, color: scheduleOn ? Palette.textPrimary : Palette.textSecondary)
                            .padding(.horizontal, 12).frame(height: 28)
                            .background(Palette.textPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                WateenMarkView(size: 48).padding(.top, 4)
                Text(headline(plan))
                    .font(.w(23, .regular)).foregroundStyle(.wText)
                    .multilineTextAlignment(.center).padding(.horizontal, 20).padding(.top, 22)

                VStack(spacing: 12) {
                    Text("Tomorrow I want to").homeCaps(13, color: Palette.textSecondary)
                    ZStack {
                        Rectangle().fill(Palette.textPrimary.opacity(0.25)).frame(height: 1).padding(.horizontal, -16)
                        Button { pickGoal = true } label: {
                            Text(tr(goal.title)).homeCaps(13)
                                .padding(.horizontal, 24).frame(height: 48)
                                .background(Color(light: 0xE4E8EC, dark: 0x1B2026), in: Capsule())
                                .overlay(Capsule().stroke(Palette.textPrimary, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 48)

                HStack(alignment: .top) {
                    bigTime(plan.bedtime, "Suggested time to bed")
                    Spacer()
                    bigTime(plan.wake, "Your wake time")
                }
                .padding(.horizontal, 6).padding(.top, 52)

                bedBar(inBed, plan).padding(.top, 4)

                alarmCard(plan).padding(.top, 40).padding(.horizontal, -16)
                if let status { Text(tr(status)).font(.w(.footnote)).foregroundStyle(.wText2).padding(.top, 10) }

                NavigationLink { AlarmView() } label: {
                    HStack {
                        Text("Alarm settings").homeCaps(12.5)
                        Spacer()
                        Text("Strength, repeat, iPhone alarm").font(.w(13)).foregroundStyle(.wText2)
                        Image(systemName: "chevron.forward").font(.w(12, .semibold)).foregroundStyle(.wText3)
                    }
                    .padding(16)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain).padding(.top, 16)
            }
            .padding(.horizontal, 16).padding(.bottom, 30)
        }
        .background(
            LinearGradient(colors: [Color(light: 0xD5DCE2, dark: 0x3A4650), Color(light: 0xEEF1F4, dark: 0x0C0F12)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        )
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 10) {
                    Text("Sleep planner").homeCaps(15)
                    IntroReplayButton(set: .sp)
                }
            }
        }
        .sheet(isPresented: $pickGoal) { goalSheet }
        .sheet(isPresented: $pickMode) { modeSheet }
        .sheet(isPresented: $pickTime) {
            NavigationStack {
                VStack(spacing: 16) {
                    TimeWheelPicker(minutes: $alarmMinutes).frame(maxWidth: .infinity)
                    Text("The latest the alarm goes off. Days on your Schedule use their own time.").font(.w(.footnote)).foregroundStyle(.wText2)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(20)
                .navigationTitle(tr("Wake by")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { pickTime = false; arm() } } }
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showSchedule, onDismiss: { scheduleOn = !WakeSchedule.minutes.isEmpty }) { NavigationStack { SleepScheduleView() } }
        .onChange(of: alarmOn) { _, on in
            if on && dayMask == 0 { dayMask = (1...7).reduce(0) { $0 | (1 << $1) } }
            arm()
        }
        .onChange(of: modeRaw) { arm() }
        .onChange(of: goalRaw) { SleepPlanner.syncReminder() }
    }

    private func headline(_ plan: SleepPlan) -> String {
        let bed = plan.bedtime.wTime
        switch goal {
        case .peak: return tr("Go to bed at %@ tonight to get all the sleep you need.", bed)
        case .perform: return tr("Go to bed at %@ tonight to get 85%% of your sleep need.", bed)
        case .getBy: return tr("Go to bed at %@ tonight to get by tomorrow.", bed)
        case .consistency: return tr("Go to bed at %@ tonight to keep your schedule steady.", bed)
        case .improve: return tr("Go to bed at %@ tonight to sleep a little more than last week.", bed)
        }
    }

    private func bigTime(_ d: Date, _ label: String) -> some View {
        VStack(spacing: 6) {
            Text(d.wTime.displayDigits).font(.wNum(38, .bold)).monospacedDigit().foregroundStyle(.wText)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(tr(label)).homeCaps(12, color: Palette.textSecondary).multilineTextAlignment(.center)
                .frame(maxWidth: 150)
        }
    }

    /// WHOOP-084: dotted drops from the two times, the hatched time-in-bed bar with its
    /// length in a pill, and the dashed OPTIMAL bracket under it.
    private func bedBar(_ inBed: Double, _ plan: SleepPlan) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                HStack {
                    DottedDrop().frame(width: 2, height: 52)
                    Spacer()
                    DottedDrop().frame(width: 2, height: 52)
                }
                .padding(.horizontal, 34)
                Text("Time in bed").homeCaps(12).padding(.top, 28)
            }
            ZStack {
                HatchBar().frame(height: 30).padding(.horizontal, 34)
                Text(Fmt.duration(hours: inBed).displayDigits).font(.wNum(20, .bold)).monospacedDigit().foregroundStyle(.wText)
                    .padding(.horizontal, 22).frame(height: 44)
                    .background(Color(light: 0xE8ECEF, dark: 0x14181C), in: Capsule())
                    .overlay(Capsule().stroke(Palette.textPrimary, lineWidth: 2.5))
            }
            ZStack(alignment: .bottom) {
                DashedBracket().stroke(Palette.sleep.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .frame(height: 50).padding(.horizontal, 34)
                    .environment(\.layoutDirection, .leftToRight)
                Text("Optimal").homeCaps(13, color: Palette.sleep)
                    .offset(y: 8)
            }
            Text("\(plan.bedtime.wTime) – \(plan.wake.wTime)".displayDigits)
                .font(.wNum(15, .semibold)).monospacedDigit().foregroundStyle(Palette.sleep).padding(.top, 16)
        }
        .accessibilityElement(children: .combine)
    }

    private func alarmCard(_ plan: SleepPlan) -> some View {
        let wakeBy = BandAlarmSync.wakeBy()
        let wakeByText = Fmt.time(minutesOfDay: wakeBy)
        let early = Fmt.time(minutesOfDay: (wakeBy - 30 + 1440) % 1440)
        return VStack(spacing: 22) {
            HStack {
                Image(systemName: "applewatch.radiowaves.left.and.right").font(.w(26, .light)).foregroundStyle(.wText)
                    .frame(width: 60, alignment: .leading).accessibilityHidden(true)
                Spacer()
                Text("Alarm").homeCaps(15)
                Spacer()
                Toggle(tr("Alarm"), isOn: $alarmOn).labelsHidden().tint(Palette.recoveryHigh).frame(width: 60, alignment: .trailing)
            }
            HStack(spacing: 14) {
                alarmBox("Alarm set to", tr(mode.title)) { pickMode = true }
                alarmBox("Wake time set to", wakeByText) { pickTime = true }
            }
            .opacity(alarmOn ? 1 : 0.5)
            Text(mode == .exact ? tr("Wakes you at %@.", wakeByText)
                 : mode == .sleepGoal ? tr("Wakes you between %@ and %@ once you've slept your goal, or at %@ at the latest.", early, wakeByText, wakeByText)
                 : tr("Wakes you between %@ and %@ once your recovery is in the green, or at %@ at the latest.", early, wakeByText, wakeByText))
                .font(.w(14)).foregroundStyle(.wText2).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button { Task { buzzing = true; status = await testBuzz(); buzzing = false } } label: { Label { Text("Test buzz") } icon: { Image(systemName: "waveform").accessibilityHidden(true) } }
                    .buttonStyle(.wWell).disabled(buzzing)
                Button { Task { status = await BandBuzz.stop() } } label: { Label("Stop buzz", systemImage: "stop.fill") }
                    .buttonStyle(.wWell)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 28)
        .background(Color(light: 0xDCE2E7, dark: 0x3A4650), in: UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 34, style: .continuous))
    }

    private func alarmBox(_ label: String, _ value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(tr(label)).homeCaps(12.5, color: Palette.textSecondary)
                Text(value.displayDigits).homeCaps(15).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 88)
            .background(Palette.textPrimary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Palette.textPrimary.opacity(0.85), lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(!alarmOn)
    }

    private var goalSheet: some View {
        NavigationStack {
            List {
                ForEach(SleepGoal.allCases) { g in
                    Button { goalRaw = g.rawValue; pickGoal = false } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr(g.title)).font(.w(.body, .semibold)).foregroundStyle(.wText)
                                Text(tr(g.detail)).font(.w(.footnote)).foregroundStyle(.wText2)
                            }
                            Spacer()
                            if g == goal { Image(systemName: "checkmark").foregroundStyle(Palette.brand) }
                        }
                    }
                }
            }
            .navigationTitle(tr("Tomorrow I want to")).navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    private var modeSheet: some View {
        let nights = BandStore.shared.nights().count
        return NavigationStack {
            List {
                ForEach(AlarmMode.allCases) { m in
                    let locked = nights < m.nightsNeeded
                    Button { if !locked { modeRaw = m.rawValue; pickMode = false } } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr(m.title)).font(.w(.body, .semibold)).foregroundStyle(locked ? Palette.textTertiary : Palette.textPrimary)
                                Text(locked ? tr("Unlocks after %lld nights with the band.", m.nightsNeeded) : tr(m.detail))
                                    .font(.w(.footnote)).foregroundStyle(.wText2)
                            }
                            Spacer()
                            if locked { Image(systemName: "lock.fill").foregroundStyle(.wText3) }
                            else if m == mode { Image(systemName: "checkmark").foregroundStyle(Palette.brand) }
                        }
                    }
                    .disabled(locked)
                }
                Section {
                    Text("Smart modes move the buzz earlier, never later, using what the band records tonight. The band must stay connected overnight; if it can't sync, it wakes you at your wake-by time.")
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                }
            }
            .navigationTitle(tr("Alarm set to")).navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    private func arm() { Task { status = await BandAlarmSync.apply(); SleepPlanner.syncReminder() } }

    private func testBuzz() async -> String {
        let strength = AlarmStrength(rawValue: UserDefaults.standard.string(forKey: SettingsKey.alarmStrength) ?? "") ?? .strong
        do {
            try await BandHub.shared.send(.runHaptics(strength.pattern))
            try? await Task.sleep(for: .seconds(4))
            try? await BandHub.shared.send(.stopHaptics)
            return "Sent to the band."
        } catch {
            return BandAlarmSync.message(for: error)
        }
    }
}

/// Diagonal hatching between two end ticks (time-in-bed bar).
private struct HatchBar: View {
    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 7
            }
            ctx.clip(to: Path(CGRect(origin: .zero, size: size)))
            ctx.stroke(p, with: .color(Palette.textSecondary.opacity(0.7)), lineWidth: 1.2)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: 2, height: size.height)), with: .color(Palette.textPrimary))
            ctx.fill(Path(CGRect(x: size.width - 2, y: 0, width: 2, height: size.height)), with: .color(Palette.textPrimary))
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// A dotted vertical line, dropping from a time to the bar.
private struct DottedDrop: View {
    var body: some View {
        Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 0, y: 52)) }
            .stroke(Palette.textSecondary, style: StrokeStyle(lineWidth: 2, dash: [2, 4]))
            .accessibilityHidden(true)
    }
}

/// Open-topped rounded bracket under the time-in-bed bar, with a gap for its label.
private struct DashedBracket: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c: CGFloat = 12
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.addQuadCurve(to: CGPoint(x: r.minX + c, y: r.maxY), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.midX - 56, y: r.maxY))
        p.move(to: CGPoint(x: r.midX + 56, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY - c), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}

/// Schedule: a wake time per weekday. The band alarm uses it automatically.
struct SleepScheduleView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var schedule = WakeSchedule.minutes
    @AppStorage(SettingsKey.usualWake) private var usualWake = 7 * 60
    @State private var editing: Int?

    var body: some View {
        List {
            Section {
                ForEach(weekdays, id: \.self) { day in
                    let on = schedule[day] != nil
                    HStack {
                        Text(Fmt.calendar.weekdaySymbols[day - 1]).foregroundStyle(.wText)
                        Spacer()
                        if on {
                            Button(Fmt.time(minutesOfDay: schedule[day] ?? usualWake)) { editing = day }
                                .font(.w(.body, .semibold)).monospacedDigit()
                        }
                        Toggle(tr("Use a wake time"), isOn: Binding(get: { on }, set: { schedule[day] = $0 ? usualWake : nil }))
                            .labelsHidden().tint(Palette.recoveryHigh)
                    }
                }
            } footer: {
                Text(tr("Days that are off use your usual wake time (%@). The alarm and tonight's bedtime follow the next day's time.", Fmt.time(minutesOfDay: usualWake)))
            }
        }
        .navigationTitle(tr("Schedule")).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    WakeSchedule.minutes = schedule
                    Task { _ = await BandAlarmSync.apply(); SleepPlanner.syncReminder() }
                    dismiss()
                }
            }
        }
        .sheet(item: Binding(get: { editing.map { Day(id: $0) } }, set: { editing = $0?.id })) { d in
            NavigationStack {
                TimeWheelPicker(minutes: Binding(get: { schedule[d.id] ?? usualWake }, set: { schedule[d.id] = $0 }))
                    .padding(20)
                    .navigationTitle(Fmt.calendar.weekdaySymbols[d.id - 1]).navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { editing = nil } } }
            }
            .presentationDetents([.medium])
        }
    }

    private struct Day: Identifiable { let id: Int }

    /// Locale order (Sunday-first in KSA).
    private var weekdays: [Int] {
        let first = Fmt.calendar.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }
}
