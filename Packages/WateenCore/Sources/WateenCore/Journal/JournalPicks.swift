import Foundation

/// Which habits to start a journal with, from the person. Only a start: everything can be
/// added or taken away. (JournalPicks.kt on Android.)
public enum JournalPicks {
    /// `region` comes from the phone's time zone and region settings ("SA"), never from its location.
    public struct About: Equatable, Sendable {
        public var age: Int, woman: Bool, region: String, month: Int
        /// Cycle tracking, Ramadan mode and caffeine are on.
        public var cycle: Bool, ramadan: Bool, caffeine: Bool
        public var active: Bool
        public init(age: Int, woman: Bool = false, region: String = "", month: Int = 1,
                    cycle: Bool = false, ramadan: Bool = false, caffeine: Bool = true, active: Bool = false) {
            self.age = age; self.woman = woman; self.region = region; self.month = month
            self.cycle = cycle; self.ramadan = ramadan; self.caffeine = caffeine; self.active = active
        }
    }

    /// A habit worth asking this person about, and why. `why` is shown under it.
    public struct Pick: Equatable, Identifiable, Sendable {
        public let id: String, why: String
    }

    public static let most = 10

    /// Many phones in the region are set to another country, so the clock's city says more.
    private static let cities = ["Asia/Riyadh": "SA", "Asia/Dubai": "AE", "Asia/Kuwait": "KW", "Asia/Qatar": "QA",
                                 "Asia/Bahrain": "BH", "Asia/Muscat": "OM", "Africa/Cairo": "EG", "Asia/Amman": "JO",
                                 "Asia/Beirut": "LB", "Asia/Baghdad": "IQ"]
    /// The country to pick for, from the phone's time zone and its region setting.
    public static func region(zone: String, country: String) -> String { cities[zone] ?? country }

    private static let gulf: Set<String> = ["SA", "AE", "KW", "QA", "BH", "OM"]
    private static let shisha = gulf.union(["EG", "JO", "LB", "IQ", "SY", "PS", "YE", "TN", "MA", "DZ", "LY", "SD", "TR"])

    public static func of(_ p: About) -> [Pick] {
        var all: [Pick] = []
        func add(_ why: String, _ ids: String...) {
            for id in ids where !all.contains(where: { $0.id == id }) { all.append(Pick(id: id, why: why)) }
        }
        if p.ramadan { add(ramadanWhy, "fasting", "qiyam") }
        if p.woman && p.cycle { add(cycleWhy, "period", "cramps") }
        if p.caffeine { add(common, "caffeine") }
        add(common, "late-meal", "screens-bed", "stressful-day")
        // Tobacco and alcohol are never suggested to anyone under 18.
        if gulf.contains(p.region) { add(place, "heavy-dinner", "fajr-sleep") }
        if gulf.contains(p.region) && (5...9).contains(p.month) { add(place, "hot-day") }
        if shisha.contains(p.region) && p.age >= 18 { add(place, "shisha") }
        if !p.region.isEmpty && !shisha.contains(p.region) && p.age >= 18 { add(place, "alcohol") }
        if p.age < 25 { add(ageWhy, "exams", "gaming") }
        else if p.age < 45 { add(ageWhy, "work-late") }
        else if p.age < 60 { add(ageWhy, "work-late", "joint-pain") }
        else { add(ageWhy, "medication", "joint-pain", "nap") }
        if p.active { add(activeWhy, "late-workout", "sore") }
        add(common, "nap", "late-workout")
        return Array(all.prefix(most))
    }

    public static let common = "Often moves sleep and recovery"
    public static let place = "For your region"
    public static let ageWhy = "For your age"
    public static let cycleWhy = "For your cycle"
    public static let ramadanWhy = "For Ramadan"
    public static let activeWhy = "For how active you are"
}

/// Whether the journal opens by itself, asking about yesterday: once a day, after waking.
public enum MorningJournal {
    /// - Parameters:
    ///   - woke: the end of last night's sleep, when the band has it.
    ///   - asked: when it last opened by itself.
    ///   - answered: yesterday already has answers.
    ///   - started: any day was ever saved.
    public static func due(now: Date, woke: Date?, asked: Date?, answered: Bool, started: Bool, calendar cal: Calendar) -> Bool {
        if let asked, cal.isDate(asked, inSameDayAs: now) { return false }
        if answered { return false }
        if let woke, cal.isDate(woke, inSameDayAs: now) { return (0...8 * 3600).contains(now.timeIntervalSince(woke)) }
        // Without a night, only in the morning, and only once a journal has been started.
        return started && (5..<12).contains(cal.component(.hour, from: now))
    }
}
