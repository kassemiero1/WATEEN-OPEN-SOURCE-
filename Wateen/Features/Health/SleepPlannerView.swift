import SwiftData
import SwiftUI
import UserNotifications
import WateenCore

// MARK: - Sleep planner. The alarm lives here.
//
// Tonight on a 24-hour dial, a card for each goal with its own bedtime, what to do and when,
// how the time in bed is made up, a wake time for each weekday, and the band alarm with its mode.

/// "TONIGHT ----": small capitals and a line.
struct SectionLine: View {
    let title: String
    var body: some View {
        HStack(spacing: 12) {
            Text(tr(title)).homeCaps(13, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
            Rectangle().fill(.wSeparator).frame(height: 1)
        }
    }
}

struct SleepPlannerView: View {
    var body: some View { TimelineView(.everyMinute) { SleepPlannerContent(clock: $0.date) }.featureIntro(.sp) }
}

private struct SleepPlannerContent: View {
    let clock: Date
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    // Redrawn when tonight's need changes.
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage(SleepGoal.key) private var goalRaw = SleepGoal.perform.rawValue
    @AppStorage(SettingsKey.sleepNeed) private var need = 8.0
    @AppStorage(SettingsKey.alarmOn) private var alarmOn = false
    @AppStorage(SettingsKey.phoneAlarmOn) private var phoneAlarmOn = false
    @AppStorage(SettingsKey.alarmMinutes) private var alarmMinutes = 7 * 60
    @AppStorage(SettingsKey.alarmDays) private var dayMask = 0
    @AppStorage(SettingsKey.usualWake) private var usualWake = 7 * 60
    @AppStorage(SettingsKey.windDownReminder) private var reminder = false
    @AppStorage(SettingsKey.featureCaffeine) private var caffeineOn = true
    @AppStorage(AlarmMode.key) private var modeRaw = AlarmMode.exact.rawValue
    @State private var schedule = WakeSchedule.minutes
    @State private var nights = BandStore.shared.nights().count
    @State private var pickTime = false
    @State private var showSchedule = false
    @State private var editing: Weekday?
    @State private var status: String?
    @State private var buzzing = false

    private struct Weekday: Identifiable { let id: Int }
    private var goal: SleepGoal { SleepGoal(rawValue: goalRaw) ?? .perform }
    private var mode: AlarmMode { AlarmMode(rawValue: modeRaw) ?? .exact }

    var body: some View {
        let now = max(clock, Date.now)
        let plan = SleepPlanner.plan(entries: entries, now: now, goal: goal)
        // Past bedtime: bed is now, and the night is shorter than the goal.
        let late = now > plan.bedtime.addingTimeInterval(300)
        ScrollView {
            VStack(spacing: 16) {
                SleepDial(bed: late ? now : plan.bedtime, wake: plan.wake, late: late)
                HStack(spacing: 0) {
                    bigTime(late ? tr("Now") : plan.bedtime.wTime, "In bed", "moon.zzz.fill", Palette.sleep, lit: false)
                    Rectangle().fill(.wSeparator).frame(width: 1, height: 44)
                    bigTime(plan.wake.wTime, "Wake up", "sun.max.fill", late ? Palette.recoveryLow : Palette.caution, lit: late)
                }
                if late {
                    Text(tr("In bed now, you get %@ less than your goal. Sleep soon, or set a later wake time.", Fmt.duration(hours: now.timeIntervalSince(plan.bedtime) / 3600)))
                        .font(.w(14)).foregroundStyle(.wText2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }

                SectionLine(title: "Tomorrow I want to").padding(.top, 12)
                goals(now)

                SectionLine(title: "Tonight").padding(.top, 12)
                TonightSteps(now: now, plan: plan, caffeineOn: caffeineOn, reminder: $reminder)
                needCard(now, plan)

                SectionLine(title: "Wake times this week").padding(.top, 12)
                wakeWeek(plan.wake)

                SectionLine(title: "Alarm").padding(.top, 12)
                alarmCard(now)
                if let status { Text(tr(status)).font(.w(13)).foregroundStyle(.wText2).frame(maxWidth: .infinity, alignment: .leading) }
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 30)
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
        .sheet(isPresented: $pickTime) {
            timeSheet(tr("Wake by"), $alarmMinutes, note: "The latest the alarm goes off. Days on your Schedule use their own time.") { pickTime = false; arm() }
        }
        .sheet(item: $editing) { d in
            timeSheet(Fmt.calendar.weekdaySymbols[d.id - 1], Binding(get: { schedule[d.id] ?? usualWake }, set: { schedule[d.id] = $0 })) {
                // Opening it and touching Done keeps the time shown as this day's own.
                if schedule[d.id] == nil { schedule[d.id] = usualWake }
                WakeSchedule.minutes = schedule; editing = nil; follow()
            }
        }
        .onChange(of: editing?.id) { _, open in if open == nil { schedule = WakeSchedule.minutes } }
        .sheet(isPresented: $showSchedule, onDismiss: { schedule = WakeSchedule.minutes }) { NavigationStack { SleepScheduleView() } }
        .onChange(of: alarmOn) { _, on in
            if on && dayMask == 0 { dayMask = (1...7).reduce(0) { $0 | (1 << $1) } }
            arm()
        }
        .onChange(of: modeRaw) { arm() }
        .onChange(of: goalRaw) { follow() }
        .onChange(of: need) { follow() }
        .onChange(of: reminder) { _, on in
            guard on else { SleepPlanner.syncReminder(); return }
            Task {
                let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
                if !ok { reminder = false }
                SleepPlanner.syncReminder()
            }
        }
        .onReceive(insights.$updated) { _ in nights = BandStore.shared.nights().count }
    }

    private func timeSheet(_ title: String, _ minutes: Binding<Int>, note: String? = nil, done: @escaping () -> Void) -> some View {
        NavigationStack {
            VStack(spacing: 16) {
                TimeWheelPicker(minutes: minutes).frame(maxWidth: .infinity)
                if let note { Text(tr(note)).font(.w(.footnote)).foregroundStyle(.wText2).multilineTextAlignment(.center) }
                Spacer()
            }
            .padding(20)
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) } }
        }
        .presentationDetents([.medium])
    }

    private func bigTime(_ time: String, _ label: String, _ symbol: String, _ color: Color, lit: Bool) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.w(13)).foregroundStyle(color).accessibilityHidden(true)
                Text(tr(label)).homeCaps(12, color: Palette.textSecondary)
            }
            Text(time.displayDigits).font(.wNum(32, .bold)).monospacedDigit().foregroundStyle(lit ? color : Palette.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Goals

    private func goals(_ now: Date) -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(SleepGoal.allCases) { g in
                        let on = g == goal
                        let at = SleepPlanner.plan(entries: entries, now: now, goal: g)
                        Button { goalRaw = g.rawValue } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tr(g.title)).font(.w(15, .semibold)).foregroundStyle(.wText)
                                Text(tr(g.detail)).font(.w(12)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 6)
                                Text(tr("Bed by %@", at.bedtime.wTime)).font(.w(13, .semibold)).foregroundStyle(on ? Palette.sleep : Palette.textPrimary)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .multilineTextAlignment(.leading)
                            .padding(14).frame(width: 148, alignment: .leading).frame(maxHeight: .infinity)
                            .background(on ? AnyShapeStyle(Palette.sleep.opacity(0.16)) : AnyShapeStyle(WCardFill()), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? Palette.sleep : .clear, lineWidth: 1.6))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(g)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
            }
            .onAppear { reader.scrollTo(goal, anchor: .center) }
        }
        .padding(.horizontal, -16)
    }

    // MARK: Why this long

    /// How the time in bed is made up.
    private func needCard(_ now: Date, _ plan: SleepPlan) -> some View {
        let tonight = SleepPlanner.tonight(now: now)
        let full = tonight?.total ?? need, target = SleepPlanner.targetHours(now: now, goal: goal)
        let bed = plan.wake.timeIntervalSince(plan.bedtime) / 3600
        return VStack(alignment: .leading, spacing: 12) {
            Text(tr("Why this long")).font(.w(17, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
            Stepper(value: $need, in: 6...10, step: 0.25) {
                HStack {
                    Text(tr("Your usual need")).font(.w(15)).foregroundStyle(.wText)
                    Spacer()
                    Text(Fmt.duration(hours: need)).font(.wNum(15, .semibold)).monospacedDigit().foregroundStyle(.wText2)
                }
            }
            if let t = tonight {
                line(tr("Today's strain"), "+" + Fmt.duration(hours: t.strain))
                line(tr("Sleep debt"), "+" + Fmt.duration(hours: t.debt))
                if t.nap > 1.0 / 60 { line(tr("Naps"), "−" + Fmt.duration(hours: t.nap)) }
                Divider().overlay(.wSeparator)
                line(tr("Tonight's need"), Fmt.duration(hours: full), strong: true)
            }
            if target < full - 0.01 { line(tr("Your goal, %@", tr(goal.title)), "−" + Fmt.duration(hours: full - target)) }
            line(tr("Time to fall asleep"), "+" + Fmt.duration(hours: bed - target))
            Divider().overlay(.wSeparator)
            line(tr("Time in bed"), Fmt.duration(hours: bed), strong: true)
            Text(tr(tonight != nil ? "Strain and naps update through the day. From bedtime the plan stays as it is until you wake."
                    : "Strain, sleep debt and naps are added once the band has a recent night."))
                .font(.w(12)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func line(_ title: String, _ value: String, strong: Bool = false) -> some View {
        HStack {
            Text(title).font(.w(15, strong ? .semibold : .regular)).foregroundStyle(strong ? Palette.textPrimary : Palette.textSecondary)
            Spacer()
            Text(value.displayDigits).font(.wNum(15, .semibold)).monospacedDigit().foregroundStyle(.wText)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Wake times

    /// The next seven mornings, each with its wake time. Touch one to change it.
    private func wakeWeek(_ next: Date) -> some View {
        let cal = Fmt.calendar, arabic = AppLanguage.isArabic
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let day = cal.date(byAdding: .day, value: i, to: cal.startOfDay(for: next))!
                    let d = cal.component(.weekday, from: day)
                    let own = schedule[d], at = own ?? usualWake
                    let name = cal.weekdaySymbols[d - 1]
                    let time = cal.date(bySettingHour: at / 60, minute: at % 60, second: 0, of: day) ?? day
                    Button { editing = Weekday(id: d) } label: {
                        VStack(spacing: 6) {
                            Text(verbatim: arabic ? String(name.trimmingPrefix("ال")) : String(name.prefix(3)))
                                .homeCaps(arabic ? 9 : 11, color: i == 0 ? Palette.sleep : Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.6)
                            Text(Fmt.shortTime(time)).font(.wNum(16, .bold)).monospacedDigit().foregroundStyle(own != nil ? Palette.textPrimary : Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
                            Text(verbatim: at < 720 ? (arabic ? "ص" : "AM") : (arabic ? "م" : "PM")).font(.w(10)).foregroundStyle(.wText2)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(i == 0 ? Palette.sleep.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(name + ". " + time.wTime)
                    .accessibilityAddTraits(.isButton)
                }
            }
            Button { showSchedule = true } label: {
                HStack {
                    Text(tr("Edit the whole week")).font(.w(15, .semibold))
                    Spacer()
                    Image(systemName: "chevron.forward").font(.w(12, .semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(Palette.sleep).padding(.vertical, 8).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(.horizontal, 8).padding(.top, 6)
            Text(tr(alarmOn || phoneAlarmOn ? "The brighter times are your own; the alarm uses them. Other days use your usual time."
                    : "The brighter times are your own. Other days use your usual time."))
                .font(.w(12)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 8)
        }
        .padding(.horizontal, 8).padding(.vertical, 14)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Alarm

    private func alarmCard(_ now: Date) -> some View {
        let by = BandAlarmSync.wakeBy(now: now), byText = Fmt.time(minutesOfDay: by)
        let early = Fmt.time(minutesOfDay: (by - 30 + 1440) % 1440)
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button { pickTime = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Wake by")).homeCaps(11, color: Palette.textSecondary)
                        Text(byText).font(.wNum(36, .bold)).monospacedDigit().foregroundStyle(.wText)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(!alarmOn).opacity(alarmOn ? 1 : 0.5)
                Spacer()
                Toggle(tr("Alarm"), isOn: $alarmOn).labelsHidden().tint(Palette.recoveryHigh)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Choose your alarm mode")).font(.w(15, .semibold)).foregroundStyle(.wText)
                ForEach(AlarmMode.allCases) { modeCard($0) }
            }
            .opacity(alarmOn ? 1 : 0.5)
            Text(mode == .exact ? tr("Wakes you at %@.", byText)
                 : mode == .sleepGoal ? tr("Wakes you between %@ and %@ once you've slept your goal, or at %@ at the latest.", early, byText, byText)
                 : tr("Wakes you between %@ and %@ once your recovery is in the green, or at %@ at the latest.", early, byText, byText))
                .font(.w(14)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
            if mode != .exact {
                Text(tr("Smart modes move the buzz earlier, never later, using what the band records tonight. The band must stay connected overnight; if it can't sync, it wakes you at your wake-by time."))
                    .font(.w(12)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button { Task { buzzing = true; status = await testBuzz(); buzzing = false } } label: { Label { Text("Test buzz") } icon: { Image(systemName: "waveform").accessibilityHidden(true) } }
                    .buttonStyle(.wWell).disabled(buzzing)
                Button { Task { status = await BandBuzz.stop() } } label: { Label { Text("Stop buzz") } icon: { Image(systemName: "stop.fill").accessibilityHidden(true) } }
                    .buttonStyle(.wWell)
            }
            Divider().overlay(.wSeparator)
            NavigationLink { AlarmView() } label: {
                HStack(spacing: 8) {
                    Text("Alarm settings").font(.w(15, .semibold)).foregroundStyle(.wText)
                    Spacer()
                    Text("Strength, repeat, iPhone alarm").font(.w(13)).foregroundStyle(.wText2).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.forward").font(.w(12, .semibold)).foregroundStyle(.wText3).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// WHOOP's big choice: the mode and one line about it.
    private func modeCard(_ m: AlarmMode) -> some View {
        let on = m == mode, locked = nights < m.nightsNeeded
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button { modeRaw = m.rawValue } label: {
            VStack(spacing: 5) {
                HStack(spacing: 7) {
                    if locked { Image(systemName: "lock.fill").font(.w(11)).foregroundStyle(.wText2).accessibilityHidden(true) }
                    Text(tr(m.title)).homeCaps(14, color: locked ? Palette.textSecondary : Palette.textPrimary)
                }
                Text(locked ? tr("Unlocks after %lld nights with the band.", m.nightsNeeded) : tr(m.short))
                    .font(.w(13)).foregroundStyle(.wText2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).frame(maxWidth: .infinity)
            .background(on ? Palette.sleep.opacity(0.18) : Palette.textPrimary.opacity(0.05), in: shape)
            .overlay(shape.strokeBorder(on ? Palette.sleep : Palette.textPrimary.opacity(0.12), lineWidth: on ? 1.8 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!alarmOn || locked)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func arm() { Task { await PhoneAlarm.sync(); status = await BandAlarmSync.apply(); SleepPlanner.syncReminder() } }

    /// The alarm and the reminder follow a new goal, need or wake time, without a word on the page.
    private func follow() { Task { await PhoneAlarm.sync(); _ = await BandAlarmSync.apply(); SleepPlanner.syncReminder() } }

    private func testBuzz() async -> String {
        do {
            try await BandHub.shared.send(.runHaptics(AlarmStrength.current.pattern))
            try? await Task.sleep(for: .seconds(4))
            try? await BandHub.shared.send(.stopHaptics)
            return "Sent to the band."
        } catch {
            return BandAlarmSync.message(for: error)
        }
    }
}

/// A whole day round the clock, midnight at the top, with the night filled in and its length in the middle.
private struct SleepDial: View {
    let bed: Date
    let wake: Date
    let late: Bool

    var body: some View {
        let cal = Fmt.calendar
        let minute = Double(cal.component(.hour, from: bed) * 60 + cal.component(.minute, from: bed))
        let from = minute / 4 - 90, hours = wake.timeIntervalSince(bed) / 3600, share = min(1, hours / 24)
        let dawn = late ? Palette.recoveryLow : Palette.caution
        let midnight = cal.startOfDay(for: bed)
        ZStack {
            Circle().stroke(Palette.track, lineWidth: 30).padding(15)
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2), inner = size.width / 2 - 38
                for h in 0..<48 {
                    let a = (Double(h) * 7.5 - 90) * .pi / 180, long: Double = h % 2 == 0 ? 6 : 3
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + inner * cos(a), y: c.y + inner * sin(a)))
                    p.addLine(to: CGPoint(x: c.x + (inner - long) * cos(a), y: c.y + (inner - long) * sin(a)))
                    ctx.stroke(p, with: .color(Palette.textTertiary.opacity(h % 12 == 0 ? 0.9 : 0.35)), lineWidth: 1)
                }
            }
            // The colour starts at the bedtime end; past the wake end it stays the wake colour for its round tip.
            Circle().trim(from: 0, to: max(0.002, share))
                .stroke(AngularGradient(stops: [.init(color: Palette.sleep, location: 0), .init(color: Palette.sleep, location: share * 0.7),
                                                .init(color: dawn, location: share), .init(color: dawn, location: share / 2 + 0.5),
                                                .init(color: Palette.sleep, location: share / 2 + 0.501), .init(color: Palette.sleep, location: 1)], center: .center),
                        style: StrokeStyle(lineWidth: 30, lineCap: .round))
                .padding(15)
                .rotationEffect(.degrees(from))
            mark("moon.zzz.fill", at: from)
            mark("sun.max.fill", at: from + share * 360)
            ForEach([0, 6, 12, 18], id: \.self) { h in
                Text(verbatim: Fmt.format(cal.date(bySettingHour: h, minute: 0, second: 0, of: midnight) ?? midnight, .dateTime.hour()))
                    .font(.w(11)).foregroundStyle(.wText2).lineLimit(1).fixedSize()
                    .offset(place(Double(h) * 15 - 90, h % 12 == 0 ? 78 : 72))
            }
            VStack(spacing: 2) {
                Text(Fmt.duration(hours: hours)).font(.wNum(AppLanguage.isArabic ? 23 : 27, .bold)).monospacedDigit().foregroundStyle(.wText)
                    .environment(\.layoutDirection, AppLanguage.isArabic ? .rightToLeft : .leftToRight)
                Text(tr("Time in bed")).homeCaps(10, color: Palette.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(width: 272, height: 272)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func place(_ deg: Double, _ r: Double) -> CGSize { CGSize(width: r * cos(deg * .pi / 180), height: r * sin(deg * .pi / 180)) }

    private func mark(_ symbol: String, at deg: Double) -> some View {
        Image(systemName: symbol).font(.w(12, .semibold)).foregroundStyle(.white)
            .frame(width: 24, height: 24).background(.black.opacity(0.35), in: Circle())
            .offset(place(deg, 121)).accessibilityHidden(true)
    }
}

/// What to do and when, in order, from the last coffee to waking.
private struct TonightSteps: View {
    let now: Date
    let plan: SleepPlan
    let caffeineOn: Bool
    @Binding var reminder: Bool

    private struct Step: Identifiable {
        let id: String, symbol: String, color: Color
        var note: String? = nil
        let time: Date?
        var word: String? = nil
    }

    private var steps: [Step] {
        var all: [Step] = []
        if caffeineOn {
            let mg = plan.caffeineAtBedtime
            var word: String?
            if let cutoff = plan.coffeeCutoff { if cutoff <= now.addingTimeInterval(300) { word = tr("Now at the latest") } } else { word = tr("None today") }
            all.append(Step(id: "Last coffee", symbol: "cup.and.saucer.fill", color: Palette.nutrition,
                            note: mg >= 1 ? tr("About %lld mg of caffeine will still be active at bedtime.", Int(mg)) : nil,
                            time: plan.coffeeCutoff,
                            word: word))
        }
        all += [Step(id: "Last big meal", symbol: "fork.knife", color: Palette.nutrition, time: plan.lastMeal),
                Step(id: "Wind down", symbol: "book.fill", color: Palette.sleep, note: tr("Dim the lights and put the phone away."), time: plan.windDown),
                Step(id: "In bed", symbol: "bed.double.fill", color: Palette.sleep, time: plan.bedtime),
                Step(id: "Wake up", symbol: "alarm.fill", color: Palette.caution, time: plan.wake)]
        return all.sorted { ($0.time ?? .distantPast) < ($1.time ?? .distantPast) }
    }

    var body: some View {
        let steps = steps
        VStack(spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { i, s in
                let gone = s.word == nil && s.time.map { $0 < now } ?? false
                HStack(spacing: 14) {
                    Image(systemName: s.symbol).font(.w(14)).foregroundStyle(s.color).accessibilityHidden(true)
                        .frame(width: 34, height: 34).background(s.color.opacity(0.18), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr(s.id)).font(.w(16, .medium)).foregroundStyle(.wText)
                        if let n = s.note { Text(n).font(.w(12)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true) }
                    }
                    .padding(.vertical, 8)
                    Spacer(minLength: 8)
                    Text((s.word ?? s.time?.wTime ?? "").displayDigits).font(.wNum(16, .semibold)).monospacedDigit().foregroundStyle(.wText).lineLimit(1)
                }
                .frame(minHeight: 58)
                .background(alignment: .leading) {
                    // The rail between the marks.
                    VStack(spacing: 34) {
                        Rectangle().fill(i > 0 ? Palette.separator : .clear)
                        Rectangle().fill(i < steps.count - 1 ? Palette.separator : .clear)
                    }
                    .frame(width: 2).padding(.leading, 16)
                }
                .opacity(gone ? 0.45 : 1)
                .accessibilityElement(children: .combine)
            }
            Divider().overlay(.wSeparator)
            Toggle(isOn: $reminder) { Text("Wind-down reminder").font(.w(15)).foregroundStyle(.wText) }
                .tint(Palette.sleep).frame(minHeight: 54)
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                    Task { await PhoneAlarm.sync(); _ = await BandAlarmSync.apply(); SleepPlanner.syncReminder() }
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
