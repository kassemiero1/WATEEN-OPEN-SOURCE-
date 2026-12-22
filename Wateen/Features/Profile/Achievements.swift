import Foundation
import WateenCore

/// Levels, the daily streak and achievements, all worked out from your own data on the phone.
@MainActor
final class Achievements: ObservableObject {
    static let shared = Achievements()

    /// WHOOP's achievements. Milestone ones count up through 5, 10, 25...;
    /// "times" ones count each time they happen; Healthspan ones are on while that input takes
    /// years off your Wateen Age.
    struct Badge: Identifiable, Hashable {
        enum Category: String, CaseIterable { case sleep = "Sleep", recovery = "Recovery", strain = "Strain", healthspan = "Healthspan", other = "Other", activities = "Activities" }
        enum Kind: Hashable { case milestones, times, state }
        /// The medal's shape: sleep hexagon, recovery shield, strain diamond, healthspan pebble,
        /// activities seal; Other mixes diamond and clover.
        enum Outline: String, Hashable { case hexagon, shield, diamond, pebble, seal, clover }

        let id: String
        /// English key, shown through tr() (activities: the activity's name).
        let title: String
        let detail: String
        /// Fills %@ in `detail` (activities: the activity's name, translated).
        var detailArg: String? = nil
        let symbol: String
        let category: Category
        var kind: Kind = .milestones
        let outline: Outline
        /// Each time it happened, oldest first (empty where Wateen keeps no dates).
        var dates: [Date] = []
        var count = 0
        /// Healthspan: years this input takes off (negative) or adds to your Wateen Age.
        var years: Double? = nil

        static let steps = [5, 10, 25, 50, 100, 250, 500, 1000]
        /// The milestone reached (0 before the first); for "times" badges, the count.
        var reached: Int { kind == .milestones ? (Self.steps.last { $0 <= count } ?? 0) : count }
        /// The next milestone above the count.
        var next: Int { Self.steps.first { $0 > count } ?? (count / 1000 + 1) * 1000 }
        var stepsReached: [Int] { Self.steps.filter { $0 <= count } }
        var earned: Bool { kind == .state ? (years ?? 0) < 0 : reached > 0 }
        /// Coloured (glow, bar) once there is any progress.
        var active: Bool { kind == .state ? earned : count > 0 }
        /// How many it adds to the Total: milestones reached, times done, or 1.
        var times: Int {
            switch kind {
            case .milestones: stepsReached.count
            case .times: count
            case .state: earned ? 1 : 0
            }
        }
        var shownTitle: String { tr(title) }
        var shownDetail: String { detailArg.map { tr(detail, tr($0)) } ?? tr(detail) }
        /// The day the n-th one happened, when Wateen has it.
        func date(_ n: Int) -> Date? { n >= 1 && dates.count >= n ? dates[n - 1] : nil }
    }

    /// WHOOP's 30 levels, by Recoveries: nights slept with the band.
    /// Carbon, Iron, Steel, Gunmetal and Titanium are one level each; Bronze, Silver, Gold,
    /// Platinum and Diamond five each.
    struct Level {
        static let tiers = ["Carbon", "Iron", "Steel", "Gunmetal", "Titanium", "Bronze", "Silver", "Gold", "Platinum", "Diamond"]
        static let thresholds = [0, 4, 7, 14, 21, 30, 40, 50, 65, 80, 100, 125, 150, 200, 250,
                                 300, 400, 500, 650, 800, 1000, 1200, 1400, 1600, 1800, 2000, 2250, 2500, 2750, 3000]

        let number: Int   // 1-30
        var tier: String { Self.tiers[Self.tierIndex(number)] }
        /// 0-4 for levels 1-5, then 5 (Bronze) to 9 (Diamond).
        static func tierIndex(_ n: Int) -> Int { n <= 5 ? n - 1 : 5 + (n - 6) / 5 }
        var needed: Int { Self.thresholds[number - 1] }
        var nextNeeded: Int? { number < 30 ? Self.thresholds[number] : nil }

        static func at(nights: Int) -> Level {
            Level(number: (thresholds.lastIndex { $0 <= nights } ?? 0) + 1)
        }
    }

    @Published private(set) var badges: [Badge] = []
    @Published private(set) var nightsWorn = 0
    @Published private(set) var streak = 0
    @Published private(set) var bestStreak = 0
    @Published private(set) var wornDays: Set<Date> = []
    @Published private(set) var firstNight: Date?

    static let streakMilestones = [3, 7, 14, 30, 60, 100, 200, 365]
    static let breathKey = "achievements.breathSessions"

    var level: Level { Level.at(nights: nightsWorn) }

    private init() { refresh() }

    func refresh() {
        let cal = Fmt.calendar
        let store = BandStore.shared
        let nights = store.nights().filter { !$0.isImported && !$0.lowQuality }
        let days = store.days().filter { $0.source == nil }
        let need = UserDefaults.standard.object(forKey: SettingsKey.sleepNeed) as? Double ?? 8
        nightsWorn = nights.count
        firstNight = nights.first?.inBed

        // Worn days: a measured night ending that day, or a day with strain.
        var worn = Set(nights.map { cal.startOfDay(for: $0.outOfBed) })
        for d in days where d.strain != nil { worn.insert(cal.startOfDay(for: d.day)) }
        wornDays = worn
        let today = cal.startOfDay(for: .now)
        var d = worn.contains(today) ? today : cal.date(byAdding: .day, value: -1, to: today)!
        var run = 0
        while worn.contains(d) { run += 1; d = cal.date(byAdding: .day, value: -1, to: d)! }
        streak = run
        var best = 0, cur = 0, prev: Date?
        for day in worn.sorted() {
            cur = (prev.map { cal.dateComponents([.day], from: $0, to: day).day == 1 } ?? false) ? cur + 1 : 1
            best = max(best, cur); prev = day
        }
        bestStreak = max(best, run)

        // Badges: the day of each time it happened, oldest first.
        let day = { (d: Date) in cal.startOfDay(for: d) }
        let scored = nights.enumerated()
            .map { i, n in (day: day(n.outOfBed), score: SleepScore(night: n, previous: Array(nights[..<i].suffix(4)), needHours: need)) }
            .sorted { $0.day < $1.day }
        let sortedDays = days.sorted { $0.day < $1.day }
        func consecutive(_ a: Date, _ b: Date) -> Bool { cal.dateComponents([.day], from: a, to: b).day == 1 }

        // Human Metronome: 7 nights in a row of 90 %+ consistency averaging 70 %+ performance.
        var metronome: [Date] = [], mRun: [(day: Date, score: SleepScore)] = []
        for s in scored {
            if let last = mRun.last?.day {
                if last == s.day { continue }
                if !consecutive(last, s.day) { mRun = [] }
            }
            guard (s.score.regularity ?? 0) >= 90 else { mRun = []; continue }
            mRun.append(s)
            if mRun.count == 7 {
                let avg = Double(mRun.compactMap { $0.score.score }.reduce(0, +)) / 7
                if avg >= 70 { metronome.append(s.day); mRun = [] } else { mRun.removeFirst() }
            }
        }
        // Green Week: 7 green days in a row.
        var greenWeeks: [Date] = [], greenRun = 0, prevDay: Date?
        for d in sortedDays {
            let k = day(d.day)
            if let p = prevDay, !consecutive(p, k) { greenRun = 0 }
            prevDay = k
            if let r = d.recovery, r >= 67 { greenRun += 1; if greenRun == 7 { greenWeeks.append(k); greenRun = 0 } } else { greenRun = 0 }
        }
        // Peak Day: 90 %+ recovery after a night of 100 % sleep performance.
        var bestScore: [Date: Int] = [:]
        for s in scored { if let v = s.score.score { bestScore[s.day] = max(bestScore[s.day] ?? 0, v) } }
        let peak = sortedDays.filter { ($0.recovery ?? 0) >= 90 && (bestScore[day($0.day)] ?? 0) >= 100 }.map { day($0.day) }

        // Activities by type: typed ones you logged, and found ones you named after a type.
        var byType: [String: [Date]] = [:]
        func typeOf(_ name: String?) -> ActivityType? { name.flatMap { n in ActivityType.all.first { $0.name == n } } }
        for m in ActivityStore.manual {
            if let t = ActivityType.find(m.type) ?? typeOf(m.name), t.id != "nap" { byType[t.id, default: []].append(m.start) }
        }
        for e in ActivityLog.all() {
            if let t = typeOf(ActivityStore.name(startingAt: e.start)), t.id != "nap" { byType[t.id, default: []].append(e.start) }
        }
        let firstOfType = byType.values.compactMap { $0.min() }.sorted()
        let journalDays = JournalStore.shared.days.values.filter { !$0.answers.isEmpty }.map(\.day).sorted()
        let breaths = UserDefaults.standard.integer(forKey: Self.breathKey)

        // Healthspan: what each input does to your Wateen Age now.
        let age = HealthspanModel.shared.age
        func years(_ i: HealthspanInput) -> Double? { age?.contributions.first { $0.input == i }?.years }

        func b(_ id: String, _ title: String, _ detail: String, _ symbol: String, _ c: Badge.Category,
               _ outline: Badge.Outline, _ kind: Badge.Kind = .milestones, dates: [Date]) -> Badge {
            Badge(id: id, title: title, detail: detail, symbol: symbol, category: c, kind: kind, outline: outline,
                  dates: dates.sorted(), count: dates.count)
        }
        func h(_ id: String, _ title: String, _ detail: String, _ symbol: String, _ y: Double?) -> Badge {
            Badge(id: id, title: title, detail: detail, symbol: symbol, category: .healthspan, kind: .state, outline: .pebble, years: y)
        }
        var list: [Badge] = [
            b("sleep-specialist", "Sleep Specialist", "Total nights of 85%+ Sleep Performance", "moon.stars.fill", .sleep, .hexagon,
              dates: scored.filter { ($0.score.score ?? 0) >= 85 }.map { $0.day }),
            b("sandman", "Sandman", "Total days with 100% Sleep Performance", "moon.zzz.fill", .sleep, .hexagon,
              dates: scored.filter { ($0.score.score ?? 0) >= 100 }.map { $0.day }),
            b("human-metronome", "Human Metronome", "7-day streak of 90%+ Sleep Consistency and 70%+ Avg Sleep Performance",
              "metronome.fill", .sleep, .hexagon, .times, dates: metronome),
            b("green-monster", "Green Monster", "Total green Recoveries", "leaf.fill", .recovery, .shield,
              dates: sortedDays.filter { ($0.recovery ?? 0) >= 67 }.map { day($0.day) }),
            b("green-week", "Green Week", "7-day Green Recovery streak", "calendar", .recovery, .shield, .times, dates: greenWeeks),
            b("peak-day", "Peak Day", "Logged 90%+ Recovery and 100% Sleep Performance", "mountain.2.fill", .recovery, .shield, .times, dates: peak),
            b("steady-stepper", "Steady Stepper", "Total days with 10,000+ steps", "shoeprints.fill", .strain, .diamond,
              dates: sortedDays.filter { ($0.steps ?? 0) >= 10_000 }.map { day($0.day) }),
            b("strain-seeker", "Strain Seeker", "Total days hitting 15+ Strain", "flame.fill", .strain, .diamond,
              dates: sortedDays.filter { ($0.strain ?? 0) >= 15 }.map { day($0.day) }),
            b("all-out-day", "All Out Day", "Hit a Day Strain of 20+", "bolt.fill", .strain, .diamond, .times,
              dates: sortedDays.filter { ($0.strain ?? 0) >= 20 }.map { day($0.day) }),
            h("healthspan", "Healthspan", "Earn this achievement when your Wateen Age is younger than your age.", "hourglass", age.map { $0.gap }),
            h("cardio-crusher", "Cardio Crusher", "Earn this achievement when your Zone 1–3 training improves your Wateen Age.", "heart.fill", years(.zoneLow)),
            h("circadian-slumber", "Circadian Slumber", "Earn this achievement when your Sleep Consistency improves your Wateen Age.", "clock.fill", years(.sleepRegularity)),
            h("dream-chaser", "Dream Chaser", "Earn this achievement when your sleep duration improves your Wateen Age.", "bed.double.fill", years(.sleepHours)),
            h("intensity-junkie", "Intensity Junkie", "Earn this achievement when your Zone 4–5 training improves your Wateen Age.", "bolt.heart.fill", years(.zoneHigh)),
            h("lean-and-mean", "Lean and Mean", "Earn this achievement when your Lean Body Mass improves your Wateen Age.", "figure.arms.open", years(.leanMass)),
            h("stepping-it-up", "Stepping It Up", "Earn this achievement when your daily step count improves your Wateen Age.", "figure.walk", years(.steps)),
            h("strong-suit", "Strong Suit", "Earn this achievement when your Strength Activity Time improves your Wateen Age.", "dumbbell.fill", years(.strength)),
            h("vo2-riser", "VO₂ Riser", "Earn this achievement when your VO₂ Max improves your Wateen Age.", "lungs.fill", years(.vo2max)),
            h("zen-seeker", "Zen Seeker", "Earn this achievement when your Resting Heart Rate improves your Wateen Age.", "heart.circle.fill", years(.restingHR)),
            b("jack-of-all-trades", "Jack of All Trades", "Total activity types logged", "square.grid.2x2.fill", .other, .diamond, dates: firstOfType),
            b("journal-keeper", "Journal Keeper", "Total days you filled in the journal", "book.closed.fill", .other, .clover, dates: journalDays),
            Badge(id: "deep-breather", title: "Deep Breather", detail: "Total breathing sessions finished", symbol: "wind",
                  category: .other, outline: .diamond, count: breaths),
        ]
        // One per activity you've logged, most logged first.
        for (id, dates) in byType.sorted(by: { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.key < $1.key }) {
            guard let t = ActivityType.find(id) else { continue }
            var a = b("activity-" + id, t.name, "Total %@ activities logged", t.symbol, .activities, .seal, dates: dates)
            a.detailArg = t.name
            list.append(a)
        }
        badges = list
    }

    /// WHOOP's Total: every milestone and time earned. Unique: achievements earned at least once.
    var totalEarned: Int { badges.reduce(0) { $0 + $1.times } }
    var uniqueEarned: Int { badges.filter(\.earned).count }

    // MARK: Celebrations

    /// What has been celebrated: each badge's highest milestone (or count) shown so far.
    private static let celebratedKey = "achievements.celebrated"
    /// The most shown in a row; the rest are only in the list.
    private static let maxInARow = 3

    private func rank(_ b: Badge) -> Int { b.kind == .state ? (b.earned ? 1 : 0) : b.reached }

    /// Earned since the last celebration, newest first. The first time ever, everything
    /// already earned counts as celebrated, so an update doesn't replay old badges.
    func toCelebrate() -> [Badge] {
        guard !DemoMode.isOn else { return [] }
        guard let seen = UserDefaults.standard.dictionary(forKey: Self.celebratedKey) as? [String: Int] else {
            markCelebrated(badges)
            return []
        }
        let new = badges.filter { rank($0) > (seen[$0.id] ?? 0) }
            .sorted { ($0.date($0.reached) ?? .distantPast) > ($1.date($1.reached) ?? .distantPast) }
        markCelebrated(Array(new.dropFirst(Self.maxInARow)))
        return Array(new.prefix(Self.maxInARow))
    }

    func markCelebrated(_ shown: [Badge]) {
        guard !DemoMode.isOn else { return }
        var seen = UserDefaults.standard.dictionary(forKey: Self.celebratedKey) as? [String: Int] ?? [:]
        for b in shown { seen[b.id] = max(seen[b.id] ?? 0, rank(b)) }
        UserDefaults.standard.set(seen, forKey: Self.celebratedKey)
    }
}
