import SwiftUI
import WateenCore

// MARK: - Band alarm
//
// A silent wake alarm that vibrates the Whoop on the wrist. The band stores the
// next occurrence itself, so it fires even if the phone is away; the band
// clears it after firing, so Wateen arms the next one on each sync.

struct AlarmView: View {
    @AppStorage(SettingsKey.alarmOn) private var isOn = false
    @AppStorage(SettingsKey.alarmMinutes) private var minutesOfDay = 7 * 60
    @AppStorage(SettingsKey.alarmDays) private var dayMask = 0
    @AppStorage(SettingsKey.alarmStrength) private var strength: AlarmStrength = .strong
    @AppStorage(SettingsKey.phoneAlarmOn) private var phoneOn = false
    @AppStorage(SettingsKey.breathCheck) private var breathCheck = true
    @AppStorage(SinkScanSheet.key) private var sinkCode = ""
    @AppStorage("band.benchmark") private var benchmark = false
    @AppStorage(BandBuzzer.benchmarkKey) private var benchmarkBuzz = false
    @State private var pickSink = false
    @State private var phoneTask: Task<Void, Never>?
    @State private var phoneStatus: String?

    @State private var status: String?
    @State private var testing = false

    private var alarm: WakeAlarm {
        WakeAlarm(hour: minutesOfDay / 60, minute: minutesOfDay % 60,
                  weekdays: Set((1...7).filter { dayMask & (1 << $0) != 0 }))
    }

    var body: some View {
        Screen(title: "Alarm", glow: .sleep) {
            Text("A silent alarm on your wrist. Only you feel it.")
                .font(.w(.footnote, .semibold)).foregroundStyle(.wText2)
                .padding(.top, -Spacing.xxs)

            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    HStack {
                        CardTitle(title: "Wake up", symbol: "alarm.fill", color: Palette.sleep)
                        Spacer()
                        Toggle("Band alarm on", isOn: $isOn.animation(.snappy)).labelsHidden().tint(Palette.sleep)
                    }
                    TimeWheelPicker(minutes: $minutesOfDay)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(tr("Time"))
                        .opacity(isOn || phoneOn ? 1 : 0.45)
                    Text(tr(nextLine)).font(.w(.footnote)).foregroundStyle(.wText2).contentTransition(.opacity)
                }
            }

            SectionHeader("Repeat")
            HStack(spacing: Spacing.xs) {
                ForEach(weekdayOrder, id: \.self) { day in
                    let on = dayMask & (1 << day) != 0
                    Button {
                        withAnimation(.snappy) { dayMask ^= (1 << day) }
                    } label: {
                        Text(Fmt.calendar.veryShortWeekdaySymbols[day - 1])
                            .font(.w(.subheadline, .semibold))
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .foregroundStyle(on ? Palette.onInk : Palette.textPrimary)
                            .background(on ? Palette.sleep : Palette.raised, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Fmt.calendar.weekdaySymbols[day - 1])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: dayMask)
            Text(tr(dayMask == 0 ? "No days picked: it rings once." : "Wateen re-arms the band for each picked day."))
                .font(.w(.caption)).foregroundStyle(.wText3)

            SectionHeader("Vibration")
            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Picker("Strength", selection: $strength) {
                        ForEach(AlarmStrength.allCases) { Text(tr($0.title)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Button {
                        Task { await testBuzz() }
                    } label: {
                        Label { Text(tr(testing ? "Buzzing…" : "Test on band")) } icon: { Image(systemName: "waveform").accessibilityHidden(true) }
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(testing)
                    if let status {
                        Text(tr(status)).font(.w(.footnote)).foregroundStyle(.wText2)
                            .transition(.opacity)
                    }
                }
            }

            SectionHeader("iPhone alarm")
            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Toggle(isOn: $phoneOn.animation(.snappy)) {
                        Label("Also ring the iPhone", systemImage: "iphone.radiowaves.left.and.right")
                            .font(.w(.subheadline, .semibold))
                    }
                    .tint(Palette.sleep)
                    Toggle(isOn: $breathCheck) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("Don't stop until I'm up")).font(.w(.subheadline, .semibold))
                            Text(tr("Do three slow breaths in Wateen to end it. Until then the band keeps buzzing while it's connected, and the iPhone rings again a minute after each Stop."))
                                .font(.w(.caption)).foregroundStyle(.wText2)
                        }
                    }
                    .tint(Palette.sleep)
                    .disabled(!phoneOn)
                    if phoneOn && breathCheck {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tr("Or wash your face")).font(.w(.subheadline, .semibold))
                                Text(tr(sinkCode.isEmpty ? "Pick something with a barcode by your sink. Scanning it also ends the alarm."
                                        : "Scanning your sink item also ends the alarm."))
                                    .font(.w(.caption)).foregroundStyle(.wText2)
                            }
                            Spacer()
                            Button(tr(sinkCode.isEmpty ? "Set up" : "Remove")) {
                                if sinkCode.isEmpty { pickSink = true } else { sinkCode = "" }
                            }
                            .font(.w(.footnote, .semibold))
                        }
                    }
                    Text(tr("The iPhone alarm follows the ringtone volume, and the check's sound follows the media volume. Turn both up before bed."))
                        .font(.w(.caption)).foregroundStyle(.wText3)
                    if let phoneStatus {
                        Text(tr(phoneStatus)).font(.w(.footnote)).foregroundStyle(.wText2)
                    }
                    Button("Try the breathing check") {
                        WakeLoop.shared.practice = true
                        UserDefaults.standard.set(true, forKey: SettingsKey.pendingBreathCheck)
                    }
                    .font(.w(.footnote, .semibold))
                }
            }

            if benchmark && isOn {
                PendingNote(text: tr(benchmarkBuzz
                    ? "Benchmark mode is on, so the band can't hold this alarm itself. Wateen buzzes it at wake-up time instead, if the band is connected to this iPhone."
                    : "Benchmark mode is on, so Wateen won't buzz the band. Turn on \"Buzz during benchmark mode\" in Band alerts."))
            }
            PendingNote(text: "The band holds the alarm itself, so it goes off even if your phone is in another room. It needs the band paired, which comes with the Bluetooth layer.")
        }
        .sheet(isPresented: $pickSink) { SinkScanSheet(expected: nil) { sinkCode = $0 } }
        .onChange(of: isOn) { arm(); SleepPlanner.syncReminder() }
        .onChange(of: minutesOfDay) { arm(); armPhone(); SleepPlanner.syncReminder() }
        .onChange(of: dayMask) { arm(); armPhone(); SleepPlanner.syncReminder() }
        .onChange(of: strength) { arm() }
        .onChange(of: phoneOn) { arm(); armPhone() }
        .onChange(of: breathCheck) { arm(); armPhone() }
    }

    /// Weekdays starting from the locale's first day.
    private var weekdayOrder: [Int] {
        let first = Fmt.calendar.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }

    private var nextLine: String {
        guard isOn || phoneOn else { return tr("Off") }
        guard let next = alarm.nextOccurrence(after: .now) else { return "—" }
        let mins = Int(next.timeIntervalSinceNow / 60)
        return tr("Rings %@, in %@", next.wFormatted(.dateTime.weekday(.wide).hour().minute()), Fmt.duration(minutes: Double(mins)))
    }

    /// One sync at a time, after taps settle: overlapping syncs could leave an
    /// old iPhone alarm scheduled that Wateen no longer knows to cancel.
    private func armPhone() {
        phoneTask?.cancel()
        let previous = phoneTask
        phoneTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await previous?.value
            phoneStatus = await PhoneAlarm.sync()
        }
    }

    private func arm() {
        Task { status = await BandAlarmSync.apply() }
    }

    private func testBuzz() async {
        testing = true
        defer { testing = false }
        do {
            try await BandHub.shared.send(.runHaptics(strength.pattern))
            status = "Sent to the band."
            // Night 1: the test buzz never stopped. Always send stop (cmd 122) after a few seconds.
            try? await Task.sleep(for: .seconds(4))
            try? await BandHub.shared.send(.stopHaptics)
        } catch BandError.notConnected, BandError.notImplemented {
            status = "Pair the band to feel a test buzz."
        } catch {
            status = BandAlarmSync.message(for: error)
        }
    }
}

/// Stops any buzz on the band now (alarm or test).
enum BandBuzz {
    @MainActor static func stop() async -> String {
        do { try await BandHub.shared.send(.stopHaptics); return "Stopped." }
        catch { return BandAlarmSync.message(for: error) }
    }
}

/// How the alarm picks its moment inside the wake window.
enum AlarmMode: String, CaseIterable, Identifiable {
    case exact, sleepGoal, green
    var id: String { rawValue }
    static let key = "alarm.mode"
    static var current: AlarmMode { AlarmMode(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .exact }
    var title: String {
        switch self {
        case .exact: "Exact time"
        case .sleepGoal: "Sleep goal"
        case .green: "In the green"
        }
    }
    var detail: String {
        switch self {
        case .exact: "Wakes you at the time you set."
        case .sleepGoal: "Wakes you once you've slept your goal, up to 30 minutes before your wake-by time."
        case .green: "Wakes you once your recovery is in the green, up to 30 minutes early, or at your wake-by time."
        }
    }
    /// One line for the mode's card.
    var short: String {
        switch self {
        case .exact: "Wake up at a set time."
        case .sleepGoal: "Wake up once you've reached your sleep goal."
        case .green: "Wake up once your Recovery is green."
        }
    }
    /// Smart modes need a few nights of your own data first.
    var nightsNeeded: Int { self == .exact ? 0 : 2 }
}

/// Pushes the saved alarm to the band (call after edits and on every sync).
enum BandAlarmSync {
    /// Wake-by minutes for the next morning: the Schedule's time for that weekday, else the alarm time.
    static func wakeBy(now: Date = .now) -> Int {
        let d = UserDefaults.standard
        let alarm = d.object(forKey: SettingsKey.alarmMinutes) as? Int ?? 7 * 60
        return WakeSchedule.wake(after: now, usual: alarm, calendar: Fmt.calendar)
    }

    /// Smart modes move the buzz earlier (never later) inside a 30-minute window,
    /// using what the band has recorded tonight. Until then it's the wake-by time.
    @MainActor static func smartFire(base: Date, now: Date) -> Date {
        let mode = AlarmMode.current
        guard mode != .exact, BandStore.shared.nights().count >= mode.nightsNeeded else { return base }
        let windowStart = base.addingTimeInterval(-30 * 60)
        guard now >= windowStart.addingTimeInterval(-3 * 3600) else { return base }
        let need = SleepPlanner.targetHours(now: now)
        // Sleep goal: in bed time tonight + need, clamped to the window.
        let ins = BandInsights.shared
        guard let tonight = ins.tonightSoFar(now: now) else { return base }
        var fire = tonight.inBed.addingTimeInterval(need * 3600 + 15 * 60)
        if mode == .green {
            // Recovery on tonight's sleep so far; not green yet means wait for the wake-by time.
            let green = RecoveryScore(night: tonight, baseline: ins.baseline, sleepNeedHours: need).map { $0.score >= 67 } ?? false
            if !green { fire = base }
        }
        return min(base, max(windowStart, fire, now.addingTimeInterval(120)))
    }

    @MainActor
    static func apply(band: BandTransport = BandHub.shared, now: Date = .now) async -> String {
        let d = UserDefaults.standard
        let minutes = d.object(forKey: SettingsKey.alarmMinutes) as? Int ?? 7 * 60
        let mask = d.integer(forKey: SettingsKey.alarmDays)
        do {
            guard d.bool(forKey: SettingsKey.alarmOn) else {
                try await band.send(.disableAlarm(id: 1))
                return "Alarm cleared on the band."
            }
            let byMinutes = WakeSchedule.minutes.isEmpty ? minutes : wakeBy(now: now)
            let alarm = WakeAlarm(hour: byMinutes / 60, minute: byMinutes % 60,
                                  weekdays: Set((1...7).filter { mask & (1 << $0) != 0 }))
            guard let next = alarm.nextOccurrence(after: now) else { return "No upcoming time." }
            // Buzzes for a minute, or the band's longest (two) when it should keep going; then it stops on its own.
            var record = BandAlarmRecord(id: 1, fireAt: smartFire(base: next, now: now), pattern: AlarmStrength.current.pattern,
                                         duration: PhoneAlarm.checkApplies ? 120 : 60)
            do {
                try await band.send(.setAlarm(record))
            } catch BandError.rejected(_) where record.pattern == .max {
                record.pattern = .strong
                try await band.send(.setAlarm(record))
            }
            return "Saved on the band."
        } catch {
            return message(for: error)
        }
    }

    static func message(for error: Error) -> String {
        switch error as? BandError {
        case .notConnected, .notImplemented: "Saved in Wateen. It goes to the band once it's paired."
        case .rejected(let detail): tr("The band refused it (code %@).", "\(detail)")
        case .invalidCommand: "That pattern isn't valid for the band."
        case .timeout: "The band didn't answer in time."
        case .listenOnly: "Benchmark mode is on, so Wateen sends nothing to the band. Use the Whoop app's alarm this month."
        case nil: "Couldn't reach the band."
        }
    }
}
