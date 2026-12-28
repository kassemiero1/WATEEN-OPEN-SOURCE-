import SwiftUI
import WateenCore

/// What you want from sleep: how much of your need to aim for, or a steady schedule.
enum SleepGoal: String, CaseIterable, Identifiable {
    // Raw values are stored; add new goals at the end and never rename these.
    case peak, perform, getBy, consistency, improve
    var id: String { rawValue }
    static let key = "sleep.goal"
    static var current: SleepGoal { SleepGoal(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .perform }

    var title: String {
        switch self {
        case .peak: "Peak"
        case .perform: "Perform"
        case .getBy: "Get by"
        case .consistency: "Consistency"
        case .improve: "Improve my sleep"
        }
    }
    var detail: String {
        switch self {
        case .peak: "100% of your sleep need"
        case .perform: "85% of your sleep need"
        case .getBy: "70% of your sleep need"
        case .consistency: "Same bed and wake time every day"
        case .improve: "30 minutes more than last week, up to your need"
        }
    }
    /// Hours to aim for tonight. "Improve" adds 30 minutes to last week's
    /// average, never past the full need.
    static func targetHours(need: Double, goal: SleepGoal = current) -> Double {
        guard goal == .improve else { return need * goal.share }
        let week = BandStore.shared.nights().filter { !$0.lowQuality }.suffix(7).map { $0.asleepMinutes / 60 }
        guard !week.isEmpty else { return need }
        return min(need, week.reduce(0, +) / Double(week.count) + 0.5)
    }
    /// Share of the sleep need the plan aims for.
    var share: Double {
        switch self { case .peak, .consistency, .improve: 1; case .perform: 0.85; case .getBy: 0.7 }
    }
}

/// Wake time per weekday. Days left empty use the usual wake time.
enum WakeSchedule {
    static let key = "sleep.wakeSchedule"
    /// Index 1 = Sunday … 7 = Saturday (Calendar weekday).
    static var minutes: [Int: Int] {
        get {
            guard let d = UserDefaults.standard.dictionary(forKey: key) as? [String: Int] else { return [:] }
            return Dictionary(uniqueKeysWithValues: d.compactMap { k, v in Int(k).map { ($0, v) } })
        }
        set { UserDefaults.standard.set(Dictionary(uniqueKeysWithValues: newValue.map { (String($0.key), $0.value) }), forKey: key) }
    }

    /// Wake minutes for the morning after `now` (or this morning before 4 am).
    static func wake(after now: Date = .now, usual: Int, calendar: Calendar = .current) -> Int {
        let morning = calendar.component(.hour, from: now) < 4 ? now : now.addingTimeInterval(86_400)
        return minutes[calendar.component(.weekday, from: morning)] ?? usual
    }
}

struct SleepGoalView: View {
    @AppStorage(SleepGoal.key) private var goal = SleepGoal.perform.rawValue
    @AppStorage(SettingsKey.usualWake) private var usualWake = 7 * 60
    @State private var schedule = WakeSchedule.minutes

    var body: some View {
        WSettingsPage(title: "Sleep goal") {
            WSettingsGroup(title: "Sleep goal",
                           note: "Your bedtime in Tonight's plan aims for this. Most adults do best on all of their need; less is fine for a busy stretch.") {
                ForEach(SleepGoal.allCases) { g in
                    Button {
                        goal = g.rawValue
                        SleepPlanner.syncReminder()
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tr(g.title)).homeCaps(13)
                                Text(tr(g.detail)).font(.w(14)).foregroundStyle(.wText2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                            if goal == g.rawValue {
                                Image(systemName: "checkmark").font(.w(15, .bold)).foregroundStyle(Palette.sleep)
                            }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 14).frame(minHeight: 64)
                        .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(goal == g.rawValue ? Palette.sleep : .clear, lineWidth: 2))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(goal == g.rawValue ? .isSelected : [])
                }
            }
            WSettingsGroup(title: "Wake time by day",
                           note: "For days off or early shifts. Days that are off use your usual wake time. An alarm that's on still comes first.") {
                ForEach(Self.weekdays, id: \.self) { day in
                    let on = Binding(get: { schedule[day] != nil },
                                     set: { schedule[day] = $0 ? usualWake : nil; save() })
                    let time = Binding(get: { schedule[day] ?? usualWake },
                                       set: { schedule[day] = $0; save() })
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: on) { Text(verbatim: Fmt.calendar.weekdaySymbols[day - 1]).homeCaps(13) }
                            .tint(Palette.sleep)
                        if on.wrappedValue { TimeField("Wake at", minutes: time) }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }

    private func save() { WakeSchedule.minutes = schedule; SleepPlanner.syncReminder() }

    /// Week starts on Sunday in KSA; follows the iPhone's calendar.
    static var weekdays: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }
}

/// Sleep score with its three parts, plus debt and naps.
struct SleepScoreCard: View {
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage(SettingsKey.sleepNeed) private var baseNeed = 8.0

    var body: some View {
        let need = SleepNumbers.need(insights)
        let nights = insights.recentNights
        let score = insights.night.map { SleepScore(night: $0, previous: Array(nights.dropLast()), needHours: need, naps: insights.nightNaps) }
        let naps = insights.nap.map { [$0] } ?? []
        let debt = SleepDebt.hours(nights: nights, needHours: baseNeed, naps: naps, count: 3)
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    CardTitle(title: "Sleep score", symbol: "sparkles", color: Palette.sleep)
                    Spacer()
                    InfoButton(id: .sleepScore)
                }
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text(score?.score.map { "\($0)".displayDigits } ?? "—").metric(MetricSize.card).foregroundStyle(.wText)
                    Text("/ 100").font(.w(.subheadline)).foregroundStyle(.wText2)
                    Spacer()
                    ClaimChip(kind: .estimate)
                }
                part("Hours vs need", score.map { $0.hours }, weight: "50%")
                part("Regularity", score?.regularity, weight: "25%")
                part("Efficiency", score.map { $0.efficiency }, weight: "25%")
                Divider().overlay(.wSeparator)
                HStack {
                    Label(tr("Sleep debt, 3 nights"), systemImage: "hourglass").font(.w(.subheadline)).foregroundStyle(.wText)
                    Spacer()
                    Text(nights.isEmpty ? "—" : debt.hoursMinutes.displayDigits).font(.w(.subheadline, .semibold)).monospacedDigit()
                }
                if debt >= 1 {
                    Text(tr("About %lld nights of an extra hour pays it back.", SleepDebt.nightsToRepay(debt)))
                        .font(.w(.caption)).foregroundStyle(.wText2)
                }
                if let nap = insights.nap {
                    HStack {
                        Label(tr("Nap today"), systemImage: "powersleep").font(.w(.subheadline)).foregroundStyle(.wText)
                        Spacer()
                        Text("\(nap.start.wTime) · \(Fmt.minutes(nap.minutes))".displayDigits).font(.w(.subheadline, .semibold)).monospacedDigit()
                    }
                    Text("Tonight's need is lowered by your nap.").font(.w(.caption)).foregroundStyle(.wText2)
                }
                NavigationLink {
                    SleepGoalView()
                } label: {
                    HStack {
                        Label { Text(tr("Goal: %@", tr(SleepGoal.current.title))) } icon: { Image(systemName: "target").accessibilityHidden(true) }.font(.w(.subheadline))
                        Spacer()
                        Image(systemName: "chevron.forward").font(.w(.caption, .bold)).foregroundStyle(.wText3)
                    }
                    .foregroundStyle(Palette.sleep)
                }
                .buttonStyle(.plain)
                if score == nil { PendingNote(text: "Your sleep score appears after the first night with the band.") }
            }
        }
    }

    private func part(_ title: String, _ value: Double?, weight: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(tr(title)).font(.w(.footnote)).foregroundStyle(.wText)
                Text(weight.displayDigits).font(.w(.caption2)).foregroundStyle(.wText3)
                Spacer()
                Text(value.map { Fmt.percent(min(100, $0)) } ?? "—").font(.w(.footnote, .semibold)).monospacedDigit()
            }
            Meter(value: min(1, max(0, (value ?? 0) / 100)), stops: CategoryGradient.sleep, height: 6)
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}
