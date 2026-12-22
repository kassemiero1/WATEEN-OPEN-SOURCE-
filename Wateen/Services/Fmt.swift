import Foundation

// MARK: - One place for numbers, durations, units, times and dates
//
// Every number the app shows goes through here, so English and Arabic follow
// the same rules:
// - Western digits (0-9) by default; Arabic-Indic (٠-٩) when chosen in
//   Settings and the app is in Arabic (AppDigits). Everything is built with
//   Western digits first and converted at the end by displayDigits.
// - Gregorian calendar (ar_SA alone would switch dates to Hijri).
// - Units in the chosen language: 7h 13m / 7 س 13 د, 55 bpm / 55 نبضة/د.
// Times and dates use the in-app language, not the iPhone's.

extension String {
    /// Arabic-Indic and Persian digits and separators turned into Western ones.
    var latinDigits: String {
        var out = ""
        out.reserveCapacity(count)
        for u in unicodeScalars {
            switch u.value {
            case 0x0660...0x0669: out.unicodeScalars.append(Unicode.Scalar(u.value - 0x0660 + 48)!)
            case 0x06F0...0x06F9: out.unicodeScalars.append(Unicode.Scalar(u.value - 0x06F0 + 48)!)
            case 0x066B: out.append(".")   // Arabic decimal separator
            case 0x066C: out.append(",")   // Arabic thousands separator
            case 0x066A: out.append("%")   // Arabic percent sign
            default: out.unicodeScalars.append(u)
            }
        }
        return out
    }

    /// Western digits turned into Arabic-Indic: 0-9 → ٠-٩, and a point or
    /// comma between digits, or a percent sign after one, into ٫ ٬ ٪.
    /// Digits that belong to Latin names stay as they are: gpt-4o, SpO2, v1,
    /// and product names like "Whoop 5.0".
    var arabicIndicDigits: String {
        let chars = Array(self)
        var out = ""
        out.reserveCapacity(chars.count)
        func isDigit(_ i: Int) -> Bool { i >= 0 && i < chars.count && chars[i].isASCII && chars[i].isNumber }
        func isLatin(_ i: Int) -> Bool { i >= 0 && i < chars.count && chars[i].isASCII && chars[i].isLetter }
        // Mark each run of digits (with . or , inside) that touches a Latin
        // letter or follows a product name, so it is left alone.
        var keep = [Bool](repeating: false, count: chars.count)
        var i = 0
        while i < chars.count {
            guard isDigit(i) else { i += 1; continue }
            var j = i
            while j < chars.count && (isDigit(j) || ((chars[j] == "." || chars[j] == ",") && isDigit(j + 1))) { j += 1 }
            let before = String(chars[max(0, i - 6)..<i])
            if isLatin(i - 1) || isLatin(j) || (i >= 1 && chars[i - 1] == "-" && isLatin(i - 2)) || before.hasSuffix("Whoop ") {
                for k in i..<j { keep[k] = true }
            }
            i = j
        }
        for (i, c) in chars.enumerated() {
            if keep[i] {
                out.append(c)
            } else if let v = c.asciiValue, (48...57).contains(v) {
                out.unicodeScalars.append(Unicode.Scalar(0x0660 + UInt32(v - 48))!)
            } else if c == "." && isDigit(i - 1) && isDigit(i + 1) {
                out.append("٫")
            } else if c == "," && isDigit(i - 1) && isDigit(i + 1) {
                out.append("٬")
            } else if c == "%" && isDigit(i - 1) {
                out.append("٪")
            } else {
                out.append(c)
            }
        }
        return out
    }

    /// The digits the user chose: Western by default, Arabic-Indic when picked
    /// (and the app is in Arabic). Use on every number shown on screen.
    var displayDigits: String { AppDigits.useArabic ? latinDigits.arabicIndicDigits : latinDigits }
}

enum Fmt {
    static var arabic: Bool { AppLanguage.isArabic }

    // MARK: Durations

    /// Hours and minutes from minutes: "7h 13m" / "7 س 13 د". Drops a zero
    /// part ("45m", "8h") so Arabic never shows "0 س 17 د".
    static func duration(minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded()))
        let h = total / 60, m = total % 60
        if arabic {
            if h == 0 { return "\(m) د".displayDigits }
            if m == 0 { return "\(h) س".displayDigits }
            return "\(h) س \(m) د".displayDigits
        }
        if h == 0 { return "\(m)m" }
        if m == 0 { return "\(h)h" }
        return "\(h)h \(String(format: "%02d", m))m"
    }

    /// Same, from hours.
    static func duration(hours: Double) -> String { duration(minutes: hours * 60) }

    /// WHOOP's clock-style duration: "7:30", "0:45" (hours:minutes).
    static func clock(minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded()))
        return "\(total / 60):\(String(format: "%02d", total % 60))".displayDigits
    }

    /// WHOOP's activity duration with seconds: "0:30:00".
    static func clockSeconds(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        return "\(s / 3600):\(String(format: "%02d", s / 60 % 60)):\(String(format: "%02d", s % 60))".displayDigits
    }

    /// A time with no AM/PM marker, as on WHOOP's Tonight's Sleep card: "12:30", "7:30".
    static func shortTime(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale, calendar: calendar).hour(.defaultDigits(amPM: .omitted)).minute(.twoDigits)).displayDigits
    }

    /// Spoken form for VoiceOver: "7 hours 13 minutes" / "7 ساعات و13 دقيقة".
    static func spokenDuration(minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded()))
        let h = total / 60, m = total % 60
        guard arabic else { return tr("%lld h %lld min", h, m) }
        // Arabic counts: 1 ساعة، ساعتين، 3-10 ساعات، 11+ ساعة.
        func count(_ n: Int, _ one: String, _ two: String, _ few: String) -> String {
            switch n {
            case 1: one
            case 2: two
            case 3...10: "\(n) \(few)".displayDigits
            default: "\(n) \(one)".displayDigits
            }
        }
        let hs = count(h, "ساعة", "ساعتين", "ساعات"), ms = count(m, "دقيقة", "دقيقتين", "دقائق")
        if h == 0 { return ms }
        if m == 0 { return hs }
        return hs + " و" + ms
    }

    /// Minutes alone: "12 min" / "12 دقيقة".
    static func minutes(_ value: Double) -> String { tr("%lld min", Int(value.rounded())) }

    // MARK: Units

    static func bpm(_ value: Double) -> String { tr("%lld bpm", Int(value.rounded())) }
    static func bpm(_ value: Int) -> String { tr("%lld bpm", value) }
    static func ms(_ value: Double) -> String { tr("%lld ms", Int(value.rounded())) }
    static func kcal(_ value: Double) -> String { tr("%lld kcal", Int(value.rounded())) }
    static func grams(_ value: Double) -> String { tr("%lld g", Int(value.rounded())) }
    static func mg(_ value: Double) -> String { tr("%lld mg", Int(value.rounded())) }
    static func ml(_ value: Double) -> String { tr("%lld ml", Int(value.rounded())) }
    static func litres(_ value: Double) -> String { tr("%@ L", rawDecimal(value, 1)) }
    static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%".displayDigits }

    /// A plain number with grouping: "12,480".
    static func number(_ value: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        f.maximumFractionDigits = 0
        return (f.string(from: NSNumber(value: value.rounded())) ?? "\(Int(value))").displayDigits
    }
    static func number(_ value: Int) -> String { number(Double(value)) }

    /// Fixed decimals: "15.2" (or "١٥٫٢" with Arabic digits).
    static func decimal(_ value: Double, _ digits: Int = 1) -> String {
        rawDecimal(value, digits).displayDigits
    }
    /// Always Western, for building strings that are converted later (tr args).
    static func rawDecimal(_ value: Double, _ digits: Int = 1) -> String {
        String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    /// Signed difference with a real minus sign: "+0.3", "−0.2".
    static func signed(_ value: Double, _ digits: Int = 1) -> String {
        // Round first, so -0.03 shows "0.0", not "−0.0".
        let p = pow(10, Double(digits)), r = (value * p).rounded() / p
        return (r > 0 ? "+" : r < 0 ? "−" : "") + decimal(abs(r), digits)
    }

    // MARK: Times and dates

    static var locale: Locale { L10n.locale }

    static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar))
            .replacingOccurrences(of: "\u{202F}", with: " ").displayDigits
    }
    static func date(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar)).displayDigits
    }
    static func longDate(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: locale, calendar: calendar)).displayDigits
    }
    static func dateTime(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, calendar: calendar)).displayDigits
    }
    /// Any Date.FormatStyle, in the app's language with Western digits.
    static func format(_ date: Date, _ style: Date.FormatStyle) -> String {
        var s = style.locale(locale)
        s.calendar = calendar
        return date.formatted(s).displayDigits
    }
    /// "5 minutes ago" / "قبل 5 دقائق".
    static func relative(_ date: Date, to now: Date = .now) -> String {
        date.formatted(Date.RelativeFormatStyle(presentation: .named, locale: locale, calendar: calendar)).displayDigits
    }

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = locale
        c.timeZone = .current
        return c
    }
}

extension Date {
    /// Short time in the app's language: "6:42 ص" / "6:42 AM".
    var wTime: String { Fmt.time(self) }
    var wDate: String { Fmt.date(self) }
    var wDateTime: String { Fmt.dateTime(self) }
    var wLongDate: String { Fmt.longDate(self) }
    func wFormatted(_ style: Date.FormatStyle) -> String { Fmt.format(self, style) }
    var wRelative: String { Fmt.relative(self) }
    /// Calendar days from `other` to this date: 0 same day, 1 tomorrow.
    func daysAfter(_ other: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: other), to: calendar.startOfDay(for: self)).day ?? 0
    }
}

extension Fmt {
    /// A time of day stored as minutes after midnight (alarm, suhoor, wake time).
    static func time(minutesOfDay: Int) -> String {
        time(calendar.date(bySettingHour: minutesOfDay / 60, minute: minutesOfDay % 60, second: 0, of: .now) ?? .now)
    }
}

extension Fmt {
    /// Water: "250 ml" / "250 مل", "1.25 L" / "1.25 لتر".
    static func water(_ ml: Double) -> String {
        guard ml >= 1000 else { return Self.ml(ml) }
        return tr("%@ L", litresNumber(ml))
    }
    /// Litres as a bare number, up to 2 decimals: 2.45, 2.5, 0.25.
    static func litresNumber(_ ml: Double) -> String {
        var s = rawDecimal(ml / 1000, 2)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s.displayDigits
    }
}

extension Fmt {
    /// Serving sizes from the built-in dish list or Open Food Facts:
    /// "1 plate (400 g)" → "صحن (400 غ)". Known ones come from the catalog;
    /// unknown ones get their units swapped.
    static func serving(_ s: String) -> String {
        let t = tr(s)
        // tr() may have changed the digits only, so compare in Western digits.
        guard arabic, t.latinDigits == s.latinDigits else { return t }
        var out = s
        for (en, ar) in [("serving", "حصة"), ("ml", "مل"), ("kcal", "سعرة"), ("g", "غ"), ("oz", "أونصة")] {
            out = out.replacingOccurrences(of: "\\b\(en)\\b", with: ar, options: .regularExpression)
        }
        return out.displayDigits
    }
}

extension Fmt {
    /// A value with a unit name from WateenCore ("min", "ms", "bpm", "h", "%").
    static func amount(_ value: Double, unit: String) -> String {
        switch unit {
        case "min": minutes(value)
        case "ms": ms(value)
        case "bpm": bpm(value)
        case "h": duration(hours: value)
        case "%": percent(value)
        case "": number(value)
        default: number(value) + " " + tr(unit)
        }
    }

    /// "→" reads the right way round in Arabic as "←".
    static var arrow: String { arabic ? "←" : "→" }
}

extension Fmt {
    /// File sizes: "12.4 MB" / "12.4 ميجابايت".
    static func bytes(_ count: Int64) -> String {
        // Built by hand: ByteCountFormatter follows the iPhone's locale (Arabic-Indic digits).
        let units = arabic ? ["بايت", "كيلوبايت", "ميجابايت", "جيجابايت"] : ["bytes", "KB", "MB", "GB"]
        var v = Double(count), i = 0
        while v >= 1000 && i < units.count - 1 { v /= 1000; i += 1 }
        return ((i == 0 ? String(Int(v)) : rawDecimal(v, v < 10 ? 1 : 0)) + " " + units[i]).displayDigits
    }
}
