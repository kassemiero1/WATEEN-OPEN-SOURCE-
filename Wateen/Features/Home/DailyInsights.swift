import SwiftUI
import WateenCore

// MARK: - Daily insight cards
//
// One card a day under the rings on Today ("Your first green", "Reaching
// optimal strain"). Each card has a rule over your own data; the highest
// priority card that fires today and hasn't been shown in the last week wins,
// and the pick stays fixed for the rest of the day.

/// What the rules can look at. Built once per refresh on the main actor.
struct InsightContext {
    var recovery: Int?
    var recoveryHistory: [Int] = []          // oldest first, including today
    var recoveryYesterday: Int?
    var hrv: Double?
    var hrvMax30: Double?
    var restingHR: Double?
    var rhrNormal: Double?
    var respRate: Double?
    var asleepHours: Double?
    var needHours: Double?
    var efficiency: Double?
    var deepMin: Double?
    var deepNormal: Double?
    var remMin: Double?
    var remNormal: Double?
    var wakeups: Int?
    var bedtimeLateMin: Double?              // vs your usual bedtime
    var strain: Double?
    var strainTarget: ClosedRange<Double>?
    var strainMax: Double?                   // highest before today
    var lowStrainDays = 0
    var weekZone13 = 0.0
    var weekZone45 = 0.0
    var steps: Int?
    var stressLatest: Double?
    var stressHighMin = 0.0
    var stressLowShare: Double?
    var workoutsToday = 0
    var anyDetectedEver = false
    var napMin: Double?
    var nightsMeasured = 0
    var baselineReady = false
    var streak = 0
    var streakAtRisk = false
    var waterDays = 0
    var proteinToday: Double?
    var proteinGoal: Double?
    var ramadan = false
    var female = false
    var greenEver = 0                         // green days so far
}

struct DailyInsight: Identifiable {
    let id: String
    let title: String
    let body: String
    let priority: Int
    /// Returns the number to put in the text ("" for none), or nil when it doesn't apply today.
    let rule: (InsightContext) -> String?

    func text(_ arg: String) -> (String, String) {
        (arg.isEmpty ? tr(title) : tr(title, arg), arg.isEmpty ? tr(body) : tr(body, arg))
    }
}

enum DailyInsights {
    private static func d(_ v: Double) -> String { Fmt.decimal(v) }
    private static func i(_ v: Double) -> String { "\(Int(v.rounded()))" }

    static let all: [DailyInsight] = [
        // Firsts and milestones
        .init(id: "first-green", title: "Your first green", body: "Your body is fully charged today. A good day to push a little harder if you feel like it.", priority: 100) {
            ($0.recovery ?? 0) >= 67 && $0.greenEver == 1 ? "" : nil },
        .init(id: "first-night", title: "First night in the books", body: "Wateen has your first full night. Every night from here makes your scores more personal.", priority: 99) {
            $0.nightsMeasured == 1 ? "" : nil },
        .init(id: "baseline-ready", title: "Your baseline is ready", body: "Recovery now compares you with your own normal, not with typical values for your age.", priority: 98) {
            $0.baselineReady && $0.nightsMeasured <= 4 ? "" : nil },
        .init(id: "first-workout", title: "Wateen spotted a workout", body: "We picked up an activity from your heart rate and movement. Check the type is right so it learns.", priority: 90) {
            $0.workoutsToday > 0 && !$0.anyDetectedEver ? "" : nil },
        .init(id: "first-big-day", title: "Your first big day", body: "Strain passed 14 today. Give tonight's sleep priority so tomorrow can catch up.", priority: 88) {
            ($0.strain ?? 0) >= 14 && ($0.strainMax ?? 0) < 14 ? "" : nil },
        .init(id: "one-week", title: "One week in", body: "Seven days of data. Weekly trends now open on the Sleep, Recovery and Strain pages.", priority: 87) {
            $0.nightsMeasured == 7 ? "" : nil },
        // Recovery
        .init(id: "green-twice", title: "Back-to-back green", body: "Two green days in a row. Your body is handling your load well.", priority: 70) {
            ($0.recovery ?? 0) >= 67 && ($0.recoveryYesterday ?? 0) >= 67 ? "" : nil },
        .init(id: "red", title: "Take it easier today", body: "Recovery is in the red. Light movement, water and an early night will help more than a hard session.", priority: 80) {
            ($0.recovery ?? 100) < 34 ? "" : nil },
        .init(id: "bounce", title: "Big bounce back", body: "Recovery rose %@ points since yesterday. Whatever you did last night worked.", priority: 78) { c in
            guard let r = c.recovery, let y = c.recoveryYesterday, r - y >= 30 else { return nil }; return "\(r - y)" },
        .init(id: "hrv-high", title: "HRV at a 30-day high", body: "Your HRV hit %@ ms, the best in a month. A sign your body is well rested.", priority: 74) { c in
            guard let h = c.hrv, let m = c.hrvMax30, h > m else { return nil }; return i(h) },
        .init(id: "rhr-up", title: "Resting heart rate is up", body: "It's %@ bpm above your normal. Late meals, heat, alcohol or a cold coming on can all do this.", priority: 76) { c in
            guard let r = c.restingHR, let n = c.rhrNormal, r - n >= 5 else { return nil }; return i(r - n) },
        .init(id: "three-red", title: "Three red days", body: "Your body has been under strain for a while. Think about a proper rest day.", priority: 85) { c in
            c.recoveryHistory.suffix(3).count == 3 && c.recoveryHistory.suffix(3).allSatisfy { $0 < 34 } ? "" : nil },
        .init(id: "trend-up", title: "Trending up", body: "Your 7-day recovery average is up %@%% on the week before.", priority: 50) { c in
            let h = c.recoveryHistory; guard h.count >= 14 else { return nil }
            let a = Double(h.suffix(7).reduce(0, +)) / 7, b = Double(h.dropLast(7).suffix(7).reduce(0, +)) / 7
            guard b > 0, a / b >= 1.08 else { return nil }; return i((a / b - 1) * 100) },
        .init(id: "resp-up", title: "Breathing faster at night", body: "Your breathing rate was higher than usual. If you also feel off, rest and watch for symptoms.", priority: 72) { c in
            guard let r = c.respRate, r >= 20.5 else { return nil }; return "" },
        // Strain
        .init(id: "optimal-strain", title: "Reaching optimal strain", body: "You're in your best range for today. Keep going toward %@ for a little more fitness gain.", priority: 60) { c in
            guard let s = c.strain, let t = c.strainTarget, t.contains(s), s < t.upperBound - 0.3 else { return nil }; return d(t.upperBound) },
        .init(id: "over-target", title: "Past your target", body: "You went above today's target. Fine now and then, just make tonight's sleep count.", priority: 58) { c in
            guard let s = c.strain, let t = c.strainTarget, s > t.upperBound + 0.5 else { return nil }; return "" },
        .init(id: "quiet-days", title: "A quiet few days", body: "Strain has been low for three days. A walk or short session would keep you moving.", priority: 40) {
            $0.lowStrainDays >= 3 ? "" : nil },
        .init(id: "zones-hard", title: "Hard work logged", body: "%@ minutes in your top heart rate zones this week. That's what builds fitness.", priority: 45) {
            $0.weekZone45 >= 30 ? i($0.weekZone45) : nil },
        .init(id: "zones-150", title: "Weekly activity goal met", body: "You reached 150 minutes of moderate activity this week, the amount health guidelines suggest.", priority: 46) {
            $0.weekZone13 >= 150 ? "" : nil },
        .init(id: "10k", title: "10,000 steps", body: "You passed ten thousand steps today.", priority: 35) {
            ($0.steps ?? 0) >= 10_000 ? "" : nil },
        .init(id: "hard-on-red", title: "Big effort on a low day", body: "You pushed hard while recovery was red. Tomorrow's score may dip, so plan an easier day.", priority: 79) {
            ($0.recovery ?? 100) < 34 && ($0.strain ?? 0) >= 12 ? "" : nil },
        .init(id: "strain-record", title: "New strain record", body: "%@ is your highest strain since you started. Recovery matters most now.", priority: 66) { c in
            guard let s = c.strain, let m = c.strainMax, s > m, s >= 10 else { return nil }; return d(s) },
        // Sleep
        .init(id: "need-met", title: "You got all the sleep you needed", body: "100% of your sleep need last night. Your body has what it needs for today.", priority: 55) { c in
            guard let a = c.asleepHours, let n = c.needHours, a >= n else { return nil }; return "" },
        .init(id: "debt-cleared", title: "Sleep debt paid off", body: "A longer night cleared most of your sleep debt. Try to keep bedtime close to tonight's plan.", priority: 57) { c in
            guard let a = c.asleepHours, let n = c.needHours, a >= n + 0.75 else { return nil }; return "" },
        .init(id: "short-night", title: "A short night", body: "You slept %@. Even a 20-minute nap before 4 PM can take the edge off.", priority: 75) { c in
            guard let a = c.asleepHours, a < 6 else { return nil }; return Fmt.duration(hours: a) },
        .init(id: "deep-up", title: "Extra deep sleep", body: "More deep sleep than usual. That's when your body does most of its physical repair.", priority: 44) { c in
            guard let x = c.deepMin, let n = c.deepNormal, x >= n * 1.2 else { return nil }; return "" },
        .init(id: "rem-up", title: "Plenty of REM", body: "REM was above your normal. REM supports memory and mood.", priority: 43) { c in
            guard let x = c.remMin, let n = c.remNormal, x >= n * 1.2 else { return nil }; return "" },
        .init(id: "on-schedule", title: "Right on schedule", body: "You went to bed within 30 minutes of your plan. Consistency is what moves sleep scores most.", priority: 42) { c in
            guard let l = c.bedtimeLateMin, abs(l) <= 30 else { return nil }; return "" },
        .init(id: "late-night", title: "A late night", body: "Bedtime was %@ later than usual. Try to wind down earlier tonight to get back on track.", priority: 64) { c in
            guard let l = c.bedtimeLateMin, l >= 90 else { return nil }; return Fmt.duration(minutes: l) },
        .init(id: "efficient", title: "Efficient sleep", body: "You were asleep %@%% of the time you spent in bed.", priority: 38) { c in
            guard let e = c.efficiency, e >= 0.9 else { return nil }; return i(e * 100) },
        .init(id: "restless", title: "A restless night", body: "You woke up %@ times. A cooler, darker room and less caffeine late in the day can help.", priority: 62) { c in
            guard let w = c.wakeups, w >= 8 else { return nil }; return "\(w)" },
        .init(id: "nap", title: "Nap counted", body: "Wateen found a %@ nap and counted it toward today's sleep need.", priority: 52) { c in
            c.napMin.map { Fmt.duration(minutes: $0) } },
        // Stress
        .init(id: "calm-day", title: "A calm day", body: "Stress stayed low for most of the day.", priority: 30) {
            ($0.stressLowShare ?? 0) >= 0.7 ? "" : nil },
        .init(id: "stress-long", title: "A stressful stretch", body: "Stress stayed high for %@. A 3-minute breathing session can help you settle.", priority: 68) {
            $0.stressHighMin >= 60 ? Fmt.duration(minutes: $0.stressHighMin) : nil },
        // Habits
        .init(id: "water-5", title: "Well hydrated", body: "You hit your water goal five days this week.", priority: 34) {
            $0.waterDays >= 5 ? "" : nil },
        .init(id: "protein", title: "Protein target reached", body: "You reached %@ g of protein today, right on your goal.", priority: 33) { c in
            guard let p = c.proteinToday, let g = c.proteinGoal, g > 0, p >= g else { return nil }; return i(p) },
        // Streak
        .init(id: "streak", title: "%@-day streak", body: "You've worn your band %@ days in a row. Keep it going for your next milestone.", priority: 54) {
            StreakMilestones.all.contains($0.streak) ? "\($0.streak)" : nil },
        .init(id: "streak-risk", title: "Keep your streak alive", body: "Your band has been off for a while. Put it back on today to keep your %@-day streak.", priority: 82) {
            $0.streakAtRisk && $0.streak >= 2 ? "\($0.streak)" : nil },
        // Ramadan
        .init(id: "ramadan-sleep", title: "Split sleep in Ramadan", body: "Your core sleep was short. A nap after Dhuhr helps fill the gap.", priority: 77) { c in
            c.ramadan && (c.asleepHours ?? 9) < 5.5 ? "" : nil },
        // Fallbacks, so the card always has something useful.
        .init(id: "calibrating", title: "Getting to know you", body: "Wear the band to sleep tonight. Recovery becomes fully personal after 3 nights.", priority: 5) {
            !$0.baselineReady ? "" : nil },
        .init(id: "plan-tonight", title: "Plan tonight's sleep", body: "Open the Sleep planner to see when to go to bed for tomorrow's goal.", priority: 2) { _ in "" },
    ]

    private static let historyKey = "insight.history" // [id: lastShownDay]
    static let readKey = "insight.readCount"
    static let readTodayKey = "insight.readDay"

    static let dismissedKey = "insight.dismissed"   // "dayStamp|id,id": removed today with the check or a swipe

    /// Today's cards, most important first. Every card whose rule fires and that wasn't shown
    /// in the last week (or was shown today) is in the stack; a fallback card only appears when
    /// nothing else has anything to say. Cards removed today stay removed.
    @MainActor
    static func stack(_ c: InsightContext, now: Date = .now) -> [(DailyInsight, String)] {
        let day = Fmt.calendar.startOfDay(for: now).timeIntervalSince1970
        let ud = UserDefaults.standard
        let history = ud.dictionary(forKey: historyKey) as? [String: Double] ?? [:]
        let gone = dismissed(on: now)
        let firing = all.compactMap { ins in ins.rule(c).map { (ins, $0) } }
        let fresh = firing.filter { ins, _ in
            guard let last = history[ins.id] else { return true }
            return last == day || day - last >= 6 * 86_400
        }
        var cards = fresh.filter { $0.0.priority > 5 }.sorted { $0.0.priority > $1.0.priority }
        if cards.isEmpty, gone.isEmpty, let fallback = firing.filter({ $0.0.priority <= 5 }).max(by: { $0.0.priority < $1.0.priority }) {
            cards = [fallback]
        }
        cards.removeAll { gone.contains($0.0.id) }
        cards = Array(cards.prefix(5))
        // The card on top counts as shown today. Write only on a change: a write on every
        // render woke @AppStorage views and looped Today's body.
        if let top = cards.first, history[top.0.id] != day {
            var h = history; h[top.0.id] = day
            ud.set(h, forKey: historyKey)
        }
        return cards
    }

    static func dismissed(on now: Date = .now) -> Set<String> {
        let stamp = String(Int(Fmt.calendar.startOfDay(for: now).timeIntervalSince1970))
        guard let saved = UserDefaults.standard.string(forKey: dismissedKey), let bar = saved.firstIndex(of: "|"),
              saved[..<bar] == stamp else { return [] }
        return Set(saved[saved.index(after: bar)...].split(separator: ",").map(String.init))
    }

    /// Removes a card for the rest of today.
    static func dismiss(_ id: String, now: Date = .now) {
        let stamp = String(Int(Fmt.calendar.startOfDay(for: now).timeIntervalSince1970))
        var gone = dismissed(on: now)
        gone.insert(id)
        UserDefaults.standard.set(stamp + "|" + gone.sorted().joined(separator: ","), forKey: dismissedKey)
    }

    /// Reads the app's state into a context.
    @MainActor
    static func context(water: [Date: Double], waterGoal: Double, proteinToday: Double, proteinGoal: Double) -> InsightContext {
        let ins = BandInsights.shared
        let ach = Achievements.shared
        var c = InsightContext()
        c.recovery = ins.recovery?.score
        c.recoveryHistory = ins.recoveryHistory.map { $0.score }
        if ins.recoveryHistory.count >= 2 { c.recoveryYesterday = ins.recoveryHistory[ins.recoveryHistory.count - 2].score }
        c.greenEver = ins.recoveryHistory.filter { $0.score >= 67 }.count
        c.hrv = ins.night?.rmssd
        let earlier = ins.monthNights.dropLast()
        c.hrvMax30 = earlier.compactMap(\.rmssd).max()
        c.restingHR = ins.night?.restingHR
        c.rhrNormal = ins.baseline.restingHR?.mean
        c.respRate = ins.respiratoryRate
        if let n = ins.night {
            c.asleepHours = n.asleepMinutes / 60
            c.efficiency = n.efficiency
            c.deepMin = n.minutes[.deep]
            c.remMin = n.minutes[.rem]
            c.wakeups = n.wakeups
            let deeps = earlier.compactMap { $0.minutes[.deep] }, rems = earlier.compactMap { $0.minutes[.rem] }
            if deeps.count >= 4 { c.deepNormal = deeps.reduce(0, +) / Double(deeps.count) }
            if rems.count >= 4 { c.remNormal = rems.reduce(0, +) / Double(rems.count) }
            let beds = earlier.suffix(14).map { minutesOfNight($0.inBed) }
            if beds.count >= 4 { c.bedtimeLateMin = minutesOfNight(n.inBed) - beds.reduce(0, +) / Double(beds.count) }
        }
        c.needHours = ins.sleepNeedHours
        c.strain = ins.strain?.strain
        c.strainTarget = ins.recovery.map { StrainPlanner.target(recovery: $0.score) }
        let past = ins.week.dropLast()
        c.strainMax = BandStore.shared.days().filter { !Fmt.calendar.isDateInToday($0.day) }.compactMap(\.strain).max()
        c.lowStrainDays = past.suffix(3).count == 3 && past.suffix(3).allSatisfy { ($0.strain ?? 0) < 6 && $0.strain != nil } ? 3 : 0
        if let z = ins.strain?.zoneMinutes, z.count >= 5 {
            c.weekZone13 = z[0] + z[1] + z[2]
            c.weekZone45 = z[3] + z[4]
        }
        c.steps = ins.steps
        if let s = ins.stress {
            c.stressLatest = s.latest?.value
            c.stressHighMin = s.highMinutes
            let total = s.highMinutes + s.mediumMinutes + s.lowMinutes
            if total >= 240 { c.stressLowShare = s.lowMinutes / total }
        }
        c.workoutsToday = ins.workouts.count
        c.anyDetectedEver = UserDefaults.standard.bool(forKey: "insight.sawWorkout")
        if !ins.workouts.isEmpty && !c.anyDetectedEver { UserDefaults.standard.set(true, forKey: "insight.sawWorkout") }
        c.napMin = ins.nap?.minutes
        c.nightsMeasured = ach.nightsWorn
        c.baselineReady = ins.baseline.isReady
        c.streak = ach.streak
        c.streakAtRisk = ach.streak > 0 && !ach.wornDays.contains(Fmt.calendar.startOfDay(for: .now)) && Fmt.calendar.component(.hour, from: .now) >= 14
        c.waterDays = water.filter { $0.value >= waterGoal }.count
        c.proteinToday = proteinToday
        c.proteinGoal = proteinGoal
        c.ramadan = RamadanSchedule.isActive(now: .now)
        return c
    }

    /// Minutes after 6 PM, so 11 PM and 1 AM compare correctly.
    private static func minutesOfNight(_ d: Date) -> Double {
        let comps = Fmt.calendar.dateComponents([.hour, .minute], from: d)
        var m = Double((comps.hour ?? 0) * 60 + (comps.minute ?? 0)) - 18 * 60
        if m < 0 { m += 24 * 60 }
        return m
    }
}

/// Day streak milestones (5, 10, 25, 50, 100, 200, 365).
enum StreakMilestones {
    static let all = [5, 10, 25, 50, 100, 200, 365]
    static func next(after n: Int) -> Int { all.first { $0 > n } ?? (n + 100) }
    static func previous(_ n: Int) -> Int { all.last { $0 <= n } ?? 0 }
    static let celebratedKey = "streak.celebrated"
}

/// The cards under the rings: today's insights stacked, the next ones peeking out below.
/// The check or a sideways swipe removes the top card; when the last one goes, the tiles
/// under it move up into its place.
struct InsightStack: View {
    let cards: [(DailyInsight, String)]
    /// Pull to refresh in progress: the capsule spins (WHOOP's W with a turning arc).
    var refreshing = false
    let dismiss: (String) -> Void
    @State private var dx: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let top = cards.first {
            VStack(spacing: 0) {
                // WHOOP: the count is the cards left, this one included (1 = the last, no stack below).
                InsightCard(insight: top.0, arg: top.1, remaining: cards.count, refreshing: refreshing) { fly(top.0.id, direction: 1) }
                    .id(top.0.id)
                    .offset(x: dx)
                    .rotationEffect(.degrees(reduceMotion ? 0 : Double(dx / 45)), anchor: .bottom)
                    .opacity(1 - min(0.6, abs(dx) / 500))
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 18)
                            .onChanged { v in
                                guard abs(v.translation.width) > abs(v.translation.height) else { return }
                                dx = v.translation.width
                            }
                            .onEnded { v in
                                let far = abs(v.translation.width) > 100 || abs(v.predictedEndTranslation.width) > 260
                                if far && abs(v.translation.width) > abs(v.translation.height) {
                                    fly(top.0.id, direction: v.translation.width > 0 ? 1 : -1)
                                } else {
                                    withAnimation(.spring(duration: 0.3)) { dx = 0 }
                                }
                            }
                    )
                    .zIndex(1)
                    .accessibilityAction(named: Text("Dismiss")) { fly(top.0.id, direction: 1) }
                // The next cards' edges, like a stack of notifications.
                ForEach(1..<min(cards.count, 3), id: \.self) { i in
                    UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12, style: .continuous)
                        .fill(Palette.cardBottom.opacity(i == 1 ? 0.75 : 0.45))
                        .frame(height: 7)
                        .padding(.horizontal, CGFloat(i) * 12)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityHint(cards.count > 1 ? tr("%lld more insights after this one", cards.count - 1) : "")
        }
    }

    /// Slides the top card off, then removes it; the next card (or the tiles) move up.
    private func fly(_ id: String, direction: CGFloat) {
        withAnimation(.easeIn(duration: reduceMotion ? 0.01 : 0.2)) { dx = direction * 520 } completion: {
            dismiss(id)
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { dx = 0 }
        }
    }
}

/// One insight: title, body and a check that marks it read and removes it.
struct InsightCard: View {
    let insight: DailyInsight
    let arg: String
    /// Cards left in the stack, this one included.
    var remaining = 1
    var refreshing = false
    let done: () -> Void
    @AppStorage(DailyInsights.readKey) private var readCount = 0

    var body: some View {
        let (title, body) = insight.text(arg)
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.w(17, .semibold)).foregroundStyle(.wText)
                Text(body).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button {
                readCount += 1
                done()
            } label: {
                VStack(spacing: 6) {
                    if refreshing {
                        ZStack {
                            WateenMarkView(size: 13)
                            RefreshArc()
                        }
                        .frame(width: 22, height: 22)
                    } else {
                        Image(systemName: "checkmark").font(.w(16, .bold))
                    }
                    Text("\(remaining)".displayDigits).font(.w(13, .semibold))
                }
                .foregroundStyle(Palette.textPrimary)
                .frame(width: 38, height: 58)
                .background(Palette.textPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Mark as read"))
            .accessibilityValue(tr("%lld left", remaining))
            .sensoryFeedback(.success, trigger: readCount)
        }
        .padding(16)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// A short arc turning round the Wateen mark while Home refreshes.
private struct RefreshArc: View {
    @State private var turn = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Circle().trim(from: 0, to: 0.28)
            .stroke(Palette.textPrimary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .rotationEffect(.degrees(turn))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { turn = 360 }
            }
            .accessibilityHidden(true)
    }
}
