import SwiftData
import SwiftUI
import UserNotifications
import WateenCore

// MARK: - Sleep planner
//
// Works now from your wake time, sleep need and logged caffeine. Once the band
// is paired, the need adapts to measured sleep debt and strain.

enum SleepPlanner {
    /// Minutes after midnight of the next wake: the alarm if one is on and
    /// rings within a day, otherwise the usual wake time.
    static func wakeMinutes(now: Date = .now) -> Int {
        let d = UserDefaults.standard
        let usual = WakeSchedule.wake(after: now, usual: d.object(forKey: SettingsKey.usualWake) as? Int ?? 7 * 60)
        guard d.bool(forKey: SettingsKey.alarmOn) || d.bool(forKey: SettingsKey.phoneAlarmOn) else { return usual }
        let minutes = d.object(forKey: SettingsKey.alarmMinutes) as? Int ?? 7 * 60
        let mask = d.integer(forKey: SettingsKey.alarmDays)
        let alarm = WakeAlarm(hour: minutes / 60, minute: minutes % 60, weekdays: Set((1...7).filter { mask & (1 << $0) != 0 }))
        if let next = alarm.nextOccurrence(after: now), next.timeIntervalSince(now) < 26 * 3600 { return minutes }
        return usual
    }

    static func plan(entries: [IntakeEntry], now: Date = .now) -> SleepPlan {
        let d = UserDefaults.standard
        let need = SleepGoal.targetHours(need: d.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8)
        let halfLife = d.object(forKey: SettingsKey.caffeineHalfLife) as? Double ?? 5
        let threshold = d.object(forKey: SettingsKey.caffeineSleepThreshold) as? Double ?? 50
        let doses = entries.filter { $0.kind == .caffeine && $0.date > now.addingTimeInterval(-CaffeineModel(halfLifeHours: halfLife).lookback) }.caffeineDoses
        return SleepPlan(now: now, wakeMinutes: wakeMinutes(now: now), needHours: need,
                         caffeine: CaffeineModel(halfLifeHours: halfLife), doses: doses, threshold: threshold)
    }

    /// Daily "time to wind down" notification at bedtime - 30 min.
    static func syncReminder() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ["wateen.winddown", "wateen.recording"])
        let d = UserDefaults.standard
        // Night 2 was lost when Wateen was swiped closed. At bedtime, remind
        // that the band is recording and the app must stay in the background.
        if d.string(forKey: "band.peripheralID") != nil || d.object(forKey: "band.lastSync") != nil {
            let need = SleepGoal.targetHours(need: d.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8)
            var m = (wakeMinutes() - Int(need * 60) - 15) % 1440
            if m < 0 { m += 1440 }
            let c = UNMutableNotificationContent()
            c.title = tr("Wateen is recording tonight")
            c.body = tr("Keep the band on and leave Wateen in the background. Don't swipe it away, or tonight won't be recorded.")
            center.add(UNNotificationRequest(identifier: "wateen.recording", content: c,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: m / 60, minute: m % 60), repeats: true)))
        }
        guard d.bool(forKey: SettingsKey.windDownReminder) else { return }
        let need = SleepGoal.targetHours(need: d.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8)
        let wake = wakeMinutes()   // the alarm when one is on, like the plan card
        var minutes = (wake - Int(need * 60) - 15 - 30) % 1440
        if minutes < 0 { minutes += 1440 }
        let content = UNMutableNotificationContent()
        content.title = tr("Time to wind down")
        content.body = tr("Lights low, screens away. Bed in 30 minutes for %@ of sleep before you wake.", Fmt.duration(hours: need))
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: minutes / 60, minute: minutes % 60), repeats: true)
        center.add(UNNotificationRequest(identifier: "wateen.winddown", content: content, trigger: trigger))
    }
}

struct SleepPlanCard: View {
    let now: Date
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    @AppStorage(SettingsKey.caffeineSleepThreshold) private var threshold = 50.0
    @AppStorage(SettingsKey.sleepNeed) private var need = 8.0
    @AppStorage(SettingsKey.usualWake) private var usualWake = 7 * 60
    @AppStorage(SettingsKey.windDownReminder) private var reminder = false
    @AppStorage(SettingsKey.featureCaffeine) private var caffeineOn = true
    var showControls = true

    var body: some View {
        let plan = SleepPlanner.plan(entries: entries, now: now)
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    CardTitle(title: "Tonight's plan", symbol: "bed.double.fill", color: Palette.sleep)
                    Spacer()
                    ClaimChip(kind: .estimate)
                }
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text(plan.bedtime.wTime).metric(MetricSize.card).foregroundStyle(.wText)
                    Text("in bed").font(.w(.subheadline)).foregroundStyle(.wText2)
                }
                Text(tr("For %@ of sleep before %@.", Fmt.duration(hours: need * SleepGoal.current.share), plan.wake.wTime))
                    .font(.w(.footnote)).foregroundStyle(.wText2)
                Divider().overlay(.wSeparator)
                row("moon.zzz.fill", "Wind down", plan.windDown.wTime)
                row("fork.knife", "Last big meal", plan.lastMeal.wTime)
                if caffeineOn {
                    row("cup.and.saucer.fill", "Last coffee",
                        plan.coffeeCutoff.map { $0 <= now.addingTimeInterval(300) ? tr("Now at the latest") : $0.wTime } ?? tr("None today"))
                    if plan.caffeineAtBedtime >= 1 {
                        Text(plan.caffeineAtBedtime > threshold
                         ? tr("About %lld mg of caffeine will still be active at bedtime, above your %lld mg sleep-safe level.", Int(plan.caffeineAtBedtime), Int(threshold))
                         : tr("About %lld mg of caffeine will still be active at bedtime.", Int(plan.caffeineAtBedtime)))
                            .font(.w(.caption)).foregroundStyle(plan.caffeineAtBedtime > threshold ? Palette.caution : Palette.textSecondary)
                    }
                }
                if showControls {
                    Divider().overlay(.wSeparator)
                    Stepper(value: $need, in: 6...10, step: 0.25) {
                        LabeledContent("Sleep need", value: Fmt.duration(hours: need))
                    }
                    .font(.w(.subheadline))
                    TimeField("Usual wake time", minutes: $usualWake)
                    .font(.w(.subheadline))
                    Toggle("Wind-down reminder", isOn: $reminder).font(.w(.subheadline)).tint(Palette.sleep)
                    Text("Uses your alarm time when an alarm is on. Once the band is paired, your need adapts to last night's sleep and today's strain.")
                        .font(.w(.caption)).foregroundStyle(.wText3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onChange(of: reminder) {
            if reminder {
                Task {
                    let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
                    if !ok { reminder = false }
                    SleepPlanner.syncReminder()
                }
            } else { SleepPlanner.syncReminder() }
        }
        .onChange(of: need) { SleepPlanner.syncReminder() }
        .onChange(of: usualWake) { SleepPlanner.syncReminder() }
    }

    private func row(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack {
            Label(tr(title), systemImage: symbol).font(.w(.subheadline)).foregroundStyle(.wText)
            Spacer()
            Text(value.displayDigits).font(.w(.subheadline, .semibold)).monospacedDigit().foregroundStyle(.wText)
        }
    }
}
