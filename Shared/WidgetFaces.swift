import SwiftUI
import WateenCore
import WidgetKit

// Wateen's own mark and words.
// Shared with the app, so the picture check can draw them too.

/// The widget follows the app's language and digit choice (written by the
/// app to the App Group): Western digits unless Arabic digits are picked.
enum WL {
    static var arabic: Bool { UserDefaults(suiteName: TodaySnapshot.appGroup)?.bool(forKey: "widget.arabic") ?? false }
    static var arabicDigits: Bool { arabic && (UserDefaults(suiteName: TodaySnapshot.appGroup)?.bool(forKey: "widget.arabicDigits") ?? false) }
    static var locale: Locale { Locale(identifier: arabic ? "ar_SA@calendar=gregorian;numbers=\(arabicDigits ? "arab" : "latn")" : "en_SA") }
    /// Digits as chosen in the app: 1.25 → ١٫٢٥ with Arabic digits.
    static func d(_ s: String) -> String {
        guard arabicDigits else { return s }
        let chars = Array(s)
        func digit(_ i: Int) -> Bool { i >= 0 && i < chars.count && chars[i].isASCII && chars[i].isNumber }
        var out = ""
        for (i, c) in chars.enumerated() {
            if let v = c.asciiValue, (48...57).contains(v) { out.unicodeScalars.append(Unicode.Scalar(0x0660 + UInt32(v - 48))!) }
            else if c == "." && digit(i - 1) && digit(i + 1) { out.append("٫") }
            else { out.append(c) }
        }
        return out
    }
    static let ar: [String: String] = [
        "Recovery": "التعافي", "Sleep": "النوم", "Strain": "الإجهاد", "Calories": "السعرات", "Wateen Age": "عمر وتين",
        "Same as your age": "نفس عمرك", "Not ready yet": "غير جاهز بعد", "Wear your band tonight.": "ارتدِ السوار الليلة.",
        "Open Wateen after you wake up.": "افتح وتين بعد أن تستيقظ.",
        "kcal left": "سعرة متبقية", "kcal over": "سعرة زائدة", "Iftar": "الإفطار", "Iftar time": "وقت الإفطار", "Done": "انتهى", "HRV": "تقلّب النبض", "Suhoor ends": "ينتهي السحور",
        "Water": "الماء", "Protein": "البروتين", "L": "لتر", "g": "غ",
    ]
    static func t(_ s: String) -> String { arabic ? (ar[s] ?? s) : s }
    /// Litres like the app: 1.25, 2.5, 0.25 (no half-even rounding to 1.2).
    static func litres(_ ml: Double) -> String {
        var s = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), ml / 1000)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
    static func whole(_ v: Double) -> Int { Int(v.rounded()) }
    static func one(_ v: Double) -> String { d(String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), v)) }
    /// 2300 → 2,300, as in WHOOP's.
    static func grouped(_ v: Double) -> String {
        let n = whole(v)
        return d(n >= 1000 ? "\(n / 1000)," + String(format: "%03d", n % 1000) : "\(n)")
    }
}

/// Colours, type and small pieces of the widgets.
enum WF {
    static func ink(_ h: UInt32) -> Color {
        Color(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255)
    }
    static let sleep = ink(0x7097B5), strain = ink(0x0093E7), food = ink(0xFFCC57), water = ink(0x6FCFF5)
    static func recovery(_ s: Int) -> Color { ink(s >= 67 ? 0x16EC06 : s >= 34 ? 0xFFDE00 : 0xFF0026) }
    static let track = Color.white.opacity(0.14), soft = Color.white.opacity(0.55)
    static let glass = LinearGradient(stops: [.init(color: ink(0x3A4249), location: 0), .init(color: ink(0x26292E), location: 0.45), .init(color: ink(0x181B1E), location: 1)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)

    static func number(_ size: CGFloat) -> Font { WL.arabic ? .system(size: size, weight: .bold) : .custom("Barlow-Bold", fixedSize: size) }
    static func words(_ size: CGFloat) -> Font { WL.arabic ? .system(size: size, weight: .semibold) : .custom("Figtree-Bold", fixedSize: size) }
}

/// WHOOP's arc: flat ends with slightly rounded corners. Filled, then outlined by `round` on each side.
private struct ArcShape: Shape {
    var to: Double, width: CGFloat, round: CGFloat = 1.4
    func path(in r: CGRect) -> Path {
        let radius = min(r.width, r.height) / 2 - width / 2, end = Double(round / radius) / 2 / Double.pi
        var line = Path()
        line.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: radius, startAngle: .degrees(end * 360 - 90),
                    endAngle: .degrees(max(end + 0.002, to - end) * 360 - 90), clockwise: false)
        return line.strokedPath(StrokeStyle(lineWidth: width - round * 2, lineCap: .butt))
    }
}

struct WidgetRing<Middle: View>: View {
    let share: Double?
    let color: Color
    let size: CGFloat
    let width: CGFloat
    /// The Strain target on the ring: a lighter stretch with a white mark in its middle.
    var target: ClosedRange<Double>? = nil
    @ViewBuilder var middle: Middle

    var body: some View {
        ZStack {
            Circle().inset(by: width / 2).stroke(WF.track, lineWidth: width)
            if let target {
                Circle().inset(by: width / 2).trim(from: target.lowerBound, to: target.upperBound)
                    .stroke(Color.white.opacity(0.24), lineWidth: width).rotationEffect(.degrees(-90))
            }
            if let share, share > 0 {
                if share >= 0.995 { Circle().inset(by: width / 2).stroke(color, lineWidth: width).widgetAccent() }
                else {
                    let arc = ArcShape(to: max(0.02, share), width: width)
                    arc.fill(color).widgetAccent()
                    arc.stroke(color, style: StrokeStyle(lineWidth: arc.round * 2, lineJoin: .round)).widgetAccent()
                }
            }
            if let target {
                Rectangle().fill(.white).frame(width: 1.6, height: width)
                    .offset(y: -size / 2 + width / 2)
                    .rotationEffect(.degrees((target.lowerBound + target.upperBound) * 180))
            }
            middle
        }
        .frame(width: size, height: size)
        .environment(\.layoutDirection, .leftToRight)   // rings fill clockwise in both languages
    }
}

/// "82%" with a smaller percent sign.
struct WidgetNumber: View {
    let value: String?
    var percent = false
    let size: CGFloat
    var color: Color = .white
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(verbatim: value ?? "–").font(WF.number(size))
            if percent, value != nil { Text(verbatim: "%").font(WF.number(size * 0.6)) }
        }
        .foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The bare mark, where WHOOP has its W.
private struct WidgetMark: View {
    let size: CGFloat
    var body: some View {
        WateenMark().stroke(.white, style: StrokeStyle(lineWidth: size / 10, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size).accessibilityHidden(true)
    }
}

private struct WidgetFlame: View {
    let size: CGFloat
    var body: some View {
        ZStack(alignment: .bottom) {
            FlameShape().fill(LinearGradient(colors: [WF.ink(0xEE8450), WF.ink(0xE9632C)], startPoint: .top, endPoint: .bottom))
            InnerFlameShape().fill(WF.ink(0xF6BE8A)).frame(width: size * 0.26, height: size * 0.45).padding(.bottom, size * 0.03)
        }
        .frame(width: size * 0.62, height: size)
    }
}

private struct WidgetBattery: View {
    let percent: Int
    let k: CGFloat
    var body: some View {
        HStack(spacing: 0.4 * k) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.6 * k).stroke(.white, lineWidth: 1.2 * k)
                Rectangle().fill(percent <= 20 ? WF.ink(0xFF0026) : Color.white.opacity(0.62))
                    .frame(width: max(1, 11.6 * k * CGFloat(min(100, max(0, percent))) / 100), height: 6.2 * k).padding(.leading, 0.9 * k)
            }
            .frame(width: 13.4 * k, height: 8 * k)
            RoundedRectangle(cornerRadius: 0.6 * k).fill(.white).frame(width: 1.3 * k, height: 3.4 * k)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The dark Wateen Age orb, still: black glass, a glowing uneven rim.
private struct OrbOutline: Shape {
    func path(in r: CGRect) -> Path {
        let R = Double(min(r.width, r.height)) / 2 * 0.93
        var p = Path()
        p.addLines((0..<120).map { i in
            let g = Double(i) / 120 * 2 * Double.pi
            let e = 1 + 0.075 * (0.55 * sin(3 * g + 1.9) + 0.42 * sin(5 * g + 0.6) + 0.3 * sin(2 * g + 2.4))
            return CGPoint(x: Double(r.midX) + sin(g) * R * e, y: Double(r.midY) - cos(g) * R * e)
        })
        p.closeSubpath()
        return p
    }
}

private struct WidgetOrb: View {
    let gap: Double?
    let size: CGFloat
    var body: some View {
        // The same colours as the orb on the Wateen Age page.
        let c: (Int, Int) = gap.map { $0 <= -0.25 ? (0x1FA86C, 0x35E69A) : $0 < 0.25 ? (0x4A8FCB, 0x3FD0BC) : (0xB8701F, 0xE0AE34) } ?? (0x74787E, 0xA9ADB3)
        let rim = LinearGradient(colors: [WF.ink(UInt32(c.0)), WF.ink(UInt32(c.1))], startPoint: .top, endPoint: .bottom)
        ZStack {
            OrbOutline().fill(.black)
            OrbOutline().stroke(rim, lineWidth: size * 0.15).blur(radius: size * 0.05).opacity(0.75).clipShape(OrbOutline())
            OrbOutline().stroke(rim, lineWidth: 1.2)
        }
        .frame(width: size, height: size)
        .widgetAccent()
        .environment(\.layoutDirection, .leftToRight)
    }
}

private extension View {
    /// Keeps its shape when the phone tints its widgets.
    func widgetAccent() -> some View { widgetAccentable() }
    /// Tracked capitals in English; Arabic has no capitals and must not be spaced.
    func caps(_ size: CGFloat) -> some View { font(WF.words(size)).tracking(WL.arabic ? 0 : size * 0.1).textCase(.uppercase).lineLimit(1).minimumScaleFactor(0.6) }
}

/// Flame and streak in one top corner, the band's battery in the other.
private struct WidgetCorners: ViewModifier {
    let streak: Int?, battery: Int?
    let wide: Bool
    let k: CGFloat
    func body(content: Content) -> some View {
        let row = wide ? AnyLayout(HStackLayout(spacing: 5 * k)) : AnyLayout(VStackLayout(spacing: 3.5 * k))
        content
            .overlay(alignment: .topLeading) {
                if let streak, streak > 0 {
                    row { WidgetFlame(size: 13 * k); Text(verbatim: WL.d("\(streak)")).font(WF.number(11.5 * k)) }
                        .padding(.leading, wide ? 18 * k : 15 * k).padding(.top, wide ? 15 * k : 12 * k)
                        .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: WL.arabic ? "أيام متتالية: \(streak)" : "Day streak: \(streak)"))
                }
            }
            .overlay(alignment: .topTrailing) {
                if let battery {
                    row {
                        if wide { Text(verbatim: WL.d("\(battery)") + "%").font(WF.number(11.5 * k)) }
                        WidgetBattery(percent: battery, k: k).frame(height: 13 * k)
                        if !wide { Text(verbatim: WL.d("\(battery)") + "%").font(WF.number(11.5 * k)) }
                    }
                    .padding(.trailing, wide ? 18 * k : 13 * k).padding(.top, wide ? 15 * k : 12 * k)
                    .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: WL.arabic ? "بطارية السوار \(battery)%" : "Band battery \(battery)%"))
                }
            }
            .foregroundStyle(.white)
    }
}

enum WidgetFace: String, CaseIterable { case overview, sleep, recovery, strain, rings, age }

/// One widget, edge to edge. `s` is nil without scores for today.
struct WidgetFaceView: View {
    let face: WidgetFace
    var wide = false
    let snapshot: BodySnapshot?
    var now: Date = .now

    var body: some View {
        // Yesterday's recovery shouldn't read as this morning's; the age changes slowly.
        let s = snapshot.flatMap { $0.isToday(now) ? $0 : nil }
        GeometryReader { g in
            let k = min(g.size.height, wide ? g.size.width / 2.12 : g.size.width) / 164
            Group {
                switch face {
                case .overview: if wide { overviewWide(s, k) } else { overview(s, k) }
                case .sleep: single(s, k, "Sleep", s?.sleepScore.map { Double($0) / 100 }, WF.sleep, s?.sleepScore.map { WL.d("\($0)") }, percent: true)
                case .recovery: single(s, k, "Recovery", s?.recovery.map { Double($0) / 100 }, s?.recovery.map(WF.recovery) ?? .white, s?.recovery.map { WL.d("\($0)") }, percent: true)
                case .strain: single(s, k, "Strain", s?.strain.map { $0 / 21 }, WF.strain, s?.strain.map(WL.one), target: target(s))
                case .rings: three(s, k)
                case .age: age(k)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .modifier(WidgetCorners(streak: s?.streak, battery: s?.battery, wide: wide, k: k))
        }
        .environment(\.layoutDirection, WL.arabic ? .rightToLeft : .leftToRight)
        .environment(\.locale, WL.locale)
    }

    private func target(_ s: BodySnapshot?) -> ClosedRange<Double>? {
        guard let a = s?.targetLow, let b = s?.targetHigh, a < b else { return nil }
        return min(1, max(0, a / 21))...min(1, max(0, b / 21))
    }
    private func empty(_ s: BodySnapshot?) -> Bool { s?.recovery == nil && s?.sleepScore == nil && s?.strain == nil }
    private func hint(_ s: BodySnapshot?, _ k: CGFloat) -> some View {
        Text(verbatim: WL.t(s == nil && snapshot != nil ? "Open Wateen after you wake up." : "Wear your band tonight.")).font(WF.words(10 * k)).foregroundStyle(WF.soft)
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7).padding(.horizontal, 16 * k)
    }

    private func double(_ s: BodySnapshot?, _ k: CGFloat, _ size: CGFloat, _ width: CGFloat) -> some View {
        WidgetRing(share: s?.strain.map { $0 / 21 }, color: WF.strain, size: size * k, width: width * k, target: target(s)) {
            WidgetRing(share: s?.recovery.map { Double($0) / 100 }, color: s?.recovery.map(WF.recovery) ?? .white, size: size * 0.775 * k, width: width * k) { WidgetMark(size: size * 0.24 * k) }
        }
    }

    private func overview(_ s: BodySnapshot?, _ k: CGFloat) -> some View {
        ZStack {
            double(s, k, 108, 6.7).offset(y: -4 * k)
            VStack {
                Spacer()
                if empty(s) { hint(s, k).padding(.bottom, 10 * k) } else {
                    HStack(alignment: .firstTextBaseline) {
                        WidgetNumber(value: s?.recovery.map { WL.d("\($0)") }, percent: true, size: 15.5 * k, color: s?.recovery.map(WF.recovery) ?? WF.soft)
                            .accessibilityLabel(Text(verbatim: WL.t("Recovery") + " " + (s?.recovery.map { "\($0)%" } ?? "–")))
                        Spacer()
                        WidgetNumber(value: s?.strain.map(WL.one), size: 15.5 * k, color: WF.strain)
                            .accessibilityLabel(Text(verbatim: WL.t("Strain") + " " + (s?.strain.map(WL.one) ?? "–")))
                    }
                    .padding(.horizontal, 16 * k).padding(.bottom, 14 * k)
                }
            }
        }
    }

    private func overviewWide(_ s: BodySnapshot?, _ k: CGFloat) -> some View {
        HStack(spacing: 16 * k) {
            VStack(alignment: .trailing, spacing: 0) {
                WidgetNumber(value: s?.recovery.map { WL.d("\($0)") }, percent: true, size: 17.5 * k, color: s?.recovery.map(WF.recovery) ?? WF.soft)
                Text(verbatim: WL.t("Recovery")).caps(10.5 * k).foregroundStyle(s?.recovery.map(WF.recovery) ?? WF.soft)
                Text(verbatim: WL.t("HRV")).caps(10.5 * k).foregroundStyle(WF.soft).padding(.top, 9 * k)
                WidgetNumber(value: s?.hrv.map { WL.d("\(WL.whole($0))") }, size: 16 * k, color: WF.soft)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            double(s, k, 98, 6)
            VStack(alignment: .leading, spacing: 0) {
                WidgetNumber(value: s?.strain.map(WL.one), size: 17.5 * k, color: WF.strain)
                Text(verbatim: WL.t("Strain")).caps(10.5 * k).foregroundStyle(WF.strain)
                Text(verbatim: WL.t("Calories")).caps(10.5 * k).foregroundStyle(WF.soft).padding(.top, 9 * k)
                WidgetNumber(value: s?.calories.map(WL.grouped), size: 16 * k, color: WF.soft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12 * k)
        .offset(y: -3 * k)
        .overlay(alignment: .bottom) { if empty(s) { hint(s, k).padding(.bottom, 9 * k) } }
    }

    private func single(_ s: BodySnapshot?, _ k: CGFloat, _ name: String, _ share: Double?, _ color: Color, _ value: String?,
                        percent: Bool = false, target: ClosedRange<Double>? = nil) -> some View {
        ZStack {
            WidgetRing(share: share, color: color, size: 108 * k, width: 6.7 * k, target: target) {
                WidgetNumber(value: value, percent: percent, size: 35 * k).frame(maxWidth: 84 * k)
            }
            .offset(y: -5 * k)
            VStack { Spacer(); Text(verbatim: WL.t(name)).caps(11 * k).padding(.bottom, 13 * k) }
            VStack { Spacer(); HStack { WidgetMark(size: 19 * k).opacity(0.65); Spacer() }.padding(.leading, 13 * k).padding(.bottom, 11 * k) }
        }
        .accessibilityElement(children: .combine)
    }

    private func three(_ s: BodySnapshot?, _ k: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 5 * k) {
                ZStack {
                    Circle().stroke(.white, lineWidth: 0.8 * k)
                    WateenMark().stroke(.white, style: StrokeStyle(lineWidth: 0.9 * k, lineCap: .round, lineJoin: .round)).frame(width: 8 * k, height: 8 * k)
                }
                .frame(width: 13 * k, height: 13 * k)
                WateenNameView(size: 13 * k, fixed: true)
            }
            .opacity(0.75).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
            .padding(.top, 13 * k)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                small(k, "Sleep", s?.sleepScore.map { Double($0) / 100 }, WF.sleep, s?.sleepScore.map { WL.d("\($0)") }, percent: true)
                small(k, "Recovery", s?.recovery.map { Double($0) / 100 }, s?.recovery.map(WF.recovery) ?? .white, s?.recovery.map { WL.d("\($0)") }, percent: true)
                small(k, "Strain", s?.strain.map { $0 / 21 }, WF.strain, s?.strain.map(WL.one), target: target(s))
            }
            .padding(.horizontal, 12 * k)
            Spacer(minLength: 0)
            if empty(s) { hint(s, k).padding(.bottom, 8 * k) }
        }
    }

    private func small(_ k: CGFloat, _ name: String, _ share: Double?, _ color: Color, _ value: String?, percent: Bool = false,
                       target: ClosedRange<Double>? = nil) -> some View {
        VStack(spacing: 7 * k) {
            WidgetRing(share: share, color: color, size: 72 * k, width: 4.7 * k, target: target) {
                WidgetNumber(value: value, percent: percent, size: 22 * k).frame(maxWidth: 56 * k)
            }
            Text(verbatim: WL.t(name)).caps(10 * k)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func age(_ k: CGFloat) -> some View {
        let gap = snapshot?.age.flatMap { _ in snapshot?.ageGap }
        let line: String = gap.map { v in
            if abs(v) < 0.25 { return WL.t("Same as your age") }
            let n = WL.one(abs(v))
            return WL.arabic ? (v < 0 ? "أصغر بـ \(n) سنة" : "أكبر بـ \(n) سنة") : (v < 0 ? "\(n) years younger" : "\(n) years older")
        } ?? WL.t("Not ready yet")
        let tint = gap.map { $0 <= -0.25 ? WF.ink(0x2FE79A) : $0 < 0.25 ? WF.ink(0x6FD9E8) : WF.ink(0xF0BC4A) } ?? WF.soft
        return ZStack {
            WidgetOrb(gap: gap, size: 122 * k)
            VStack(spacing: 0) {
                WidgetNumber(value: snapshot?.age.map(WL.one), size: 23 * k)
                Text(verbatim: WL.t("Wateen Age")).caps(8.5 * k).foregroundStyle(WF.soft)
                Text(verbatim: line).font(WF.words(10.5 * k)).foregroundStyle(tint).padding(.top, 4 * k).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 96 * k)
            }
            VStack { Spacer(); HStack { WidgetMark(size: 19 * k).opacity(0.65); Spacer() }.padding(.leading, 13 * k).padding(.bottom, 11 * k) }
        }
        .accessibilityElement(children: .combine)
    }
}

extension BodySnapshot {
    /// What the widget gallery shows.
    static let preview = BodySnapshot(date: .now, recovery: 87, asleepMinutes: 433, strain: 15.6, hrv: 54, restingHR: 56, notScored: false,
                                      sleepScore: 82, calories: 2300, streak: 30, battery: 80, targetLow: 15.2, targetHigh: 17.6, age: 25.6, ageGap: -5.5)
}
