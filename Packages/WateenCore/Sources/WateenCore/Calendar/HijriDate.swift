import Foundation

/// A Hijri date from Apple's Umm al-Qura calendar (computed on device), with an
/// optional manual offset for local moon-sighting, and the option to roll over
/// to the next day at sunset, which is when the Islamic day begins.
public struct HijriDate: Equatable, Sendable {
    public let day: Int
    public let month: Int
    public let year: Int
    /// True when the date shown has already rolled over at sunset.
    public let isEvening: Bool

    public static let englishMonths = [
        "Muharram", "Safar", "Rabi al-Awwal", "Rabi al-Thani", "Jumada al-Ula", "Jumada al-Akhirah",
        "Rajab", "Sha'ban", "Ramadan", "Shawwal", "Dhu al-Qa'dah", "Dhu al-Hijjah",
    ]
    public static let arabicMonths = [
        "محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة",
        "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة",
    ]

    /// - Parameters:
    ///   - adjustmentDays: -2...+2, for countries that follow a local sighting.
    ///   - sunset: if given and `date` is at or after it, the next Hijri day is returned.
    public init(_ date: Date, timeZone: TimeZone = .current, adjustmentDays: Int = 0, sunset: Date? = nil) {
        var cal = Calendar(identifier: .islamicUmmAlQura)
        cal.timeZone = timeZone
        var shifted = date.addingTimeInterval(Double(adjustmentDays) * 86_400)
        var evening = false
        if let sunset, date >= sunset {
            shifted = shifted.addingTimeInterval(86_400)
            evening = true
        }
        let c = cal.dateComponents([.day, .month, .year], from: shifted)
        day = c.day ?? 1
        month = c.month ?? 1
        year = c.year ?? 1
        isEvening = evening
    }

    public var englishMonth: String { Self.englishMonths[(month - 1) % 12] }
    public var arabicMonth: String { Self.arabicMonths[(month - 1) % 12] }
    public var isRamadan: Bool { month == 9 }

    /// "6 Jumada al-Akhirah 1448"
    public var englishText: String { "\(day) \(englishMonth) \(year)" }

    /// "٦ جمادى الآخرة ١٤٤٨"
    public var arabicText: String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "ar")
        f.usesGroupingSeparator = false
        let d = f.string(from: NSNumber(value: day)) ?? "\(day)"
        let y = f.string(from: NSNumber(value: year)) ?? "\(year)"
        return "\(d) \(arabicMonth) \(y)"
    }
}
