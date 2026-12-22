import SwiftUI
import WateenCore
import WidgetKit

// MARK: - Home-screen widget: today's fuel at a glance
//
// Small: calories ring with water and caffeine. Medium adds protein and, in
// Ramadan, the fasting countdown. Reads the snapshot the app writes to the
// App Group; redraws every 15 minutes so the caffeine estimate keeps falling.

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: TodaySnapshot?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: .preview) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, snapshot: context.isPreview ? .preview : (TodaySnapshot.load() ?? .preview)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let snap = TodaySnapshot.load()
        let now = Date.now
        let entries = (0..<8).map { i in Entry(date: now.addingTimeInterval(Double(i) * 900), snapshot: snap) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

extension TodaySnapshot {
    static let preview = TodaySnapshot(day: .now, kcal: 1240, kcalGoal: 2300, protein: 72, proteinGoal: 140,
                                       waterML: 1250, waterGoalML: 2500,
                                       caffeine: [CaffeineDose(milligrams: 95, time: .now.addingTimeInterval(-7200))],
                                       caffeineHalfLife: 5, ramadan: false, suhoorEndMinutes: 290, iftarMinutes: 1065)
}

private enum W {
    static let nutrition = [Color(red: 1, green: 0.91, blue: 0.63), Color(red: 1, green: 0.80, blue: 0.34), Color(red: 0.91, green: 0.64, blue: 0.23)]
    static let water = [Color(red: 0.71, green: 0.93, blue: 1), Color(red: 0.31, green: 0.76, blue: 0.97)]
    static let ai = [Color(red: 0.66, green: 0.55, blue: 1), Color(red: 0.49, green: 0.49, blue: 1), Color(red: 0.29, green: 0.61, blue: 1)]
}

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
        "kcal left": "سعرة باقية", "kcal over": "سعرة زيادة", "Iftar time": "وقت الإفطار", "Done": "انتهى", "Iftar": "الإفطار", "Suhoor ends": "ينتهي السحور",
        "Water": "الموية", "Protein": "البروتين", "L": "لتر", "g": "غ",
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
    /// Readable text colours in both modes (the bright gradient stops are for fills only).
    static let waterText = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.50, green: 0.83, blue: 0.96, alpha: 1) : UIColor(red: 0.04, green: 0.48, blue: 0.69, alpha: 1) })
    static let caffeineText = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 1, green: 0.80, blue: 0.34, alpha: 1) : UIColor(red: 0.62, green: 0.40, blue: 0.05, alpha: 1) })
}

struct WateenWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.snapshot
        let today = s?.isToday(entry.date) ?? false
        let kcal = today ? (s?.kcal ?? 0) : 0
        let goal = max(s?.kcalGoal ?? 2300, 1)
        let water = today ? (s?.waterML ?? 0) : 0
        let waterGoal = max(s?.waterGoalML ?? 2500, 1)
        let caffeine = s.map { CaffeineModel(halfLifeHours: $0.caffeineHalfLife).amount(at: entry.date, doses: $0.caffeine) } ?? 0

        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.08), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: min(1, kcal / goal))
                    .stroke(AngularGradient(colors: W.nutrition, center: .center), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    // Over the goal shows the overage (+15), like the app, not 0.
                    let over = kcal.rounded() > goal.rounded()
                    Text(verbatim: WL.d((over ? "+" : "") + "\(WL.whole(abs(goal - kcal)))")).font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
                        .minimumScaleFactor(0.6)
                    Text(verbatim: WL.t(over ? "kcal over" : "kcal left")).font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(width: family == .systemSmall ? 84 : 96, height: family == .systemSmall ? 84 : 96)
            .frame(maxWidth: family == .systemSmall ? .infinity : nil)
            .padding(.bottom, family == .systemSmall ? 16 : 0)

            if family != .systemSmall {
                VStack(alignment: .leading, spacing: 8) {
                    if let s, s.ramadan {
                        let f = FastingDay(now: entry.date, suhoorEndMinutes: s.suhoorEndMinutes, iftarMinutes: s.iftarMinutes)
                        Label {
                            Text(verbatim: WL.t(f.state == .fasting ? "Iftar" : "Suhoor ends") + " ") + Text(f.nextChange, style: .relative)
                        } icon: { Image(systemName: "moon.stars.fill").foregroundStyle(LinearGradient(colors: W.ai, startPoint: .leading, endPoint: .trailing)) }
                        .font(.caption.weight(.semibold))
                    }
                    row(WL.t("Water"), "\(WL.litres(water)) / \(WL.litres(waterGoal)) \(WL.t("L"))", value: water / waterGoal, colors: W.water)
                    row(WL.t("Protein"), "\(WL.whole(today ? (s?.protein ?? 0) : 0)) / \(WL.whole(s?.proteinGoal ?? 140)) \(WL.t("g"))",
                        value: (today ? (s?.protein ?? 0) : 0) / max(s?.proteinGoal ?? 140, 1), colors: W.nutrition)
                    HStack(spacing: 4) {
                        Image(systemName: "cup.and.saucer.fill").foregroundStyle(WL.caffeineText)
                        Text(verbatim: WL.d(WL.arabic ? "\(WL.whole(caffeine)) ملغ كافيين نشط" : "\(WL.whole(caffeine)) mg caffeine active")).foregroundStyle(.secondary)
                    }
                    .font(.caption2)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if family == .systemSmall {
                HStack(spacing: 8) {
                    Label { Text(verbatim: WL.d("\(WL.litres(water)) \(WL.t("L"))")) } icon: { Image(systemName: "drop.fill") }.foregroundStyle(WL.waterText)
                    Label { Text(verbatim: WL.d("\(WL.whole(caffeine))")) } icon: { Image(systemName: "cup.and.saucer.fill") }.foregroundStyle(WL.caffeineText)
                }
                .font(.caption2.weight(.semibold))
                .labelStyle(.titleAndIcon)
            }
        }
        .environment(\.layoutDirection, WL.arabic ? .rightToLeft : .leftToRight)
        .environment(\.locale, WL.locale)
        .containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
    }

    private func row(_ title: String, _ value: String, value v: Double, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(verbatim: title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(verbatim: WL.d(value)).font(.caption2.weight(.semibold)).monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * min(1, max(0, v)))
                }
            }
            .frame(height: 5)
        }
    }
}

struct WateenTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WateenToday", provider: Provider()) { entry in
            WateenWidgetView(entry: entry)
        }
        .configurationDisplayName(WL.arabic ? "أكلك وموية اليوم" : "Today's fuel")
        .description(WL.arabic ? "السعرات الباقية والموية والكافيين اللي باقي مفعوله." : "Calories left, water and caffeine still active.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct WateenWidgets: WidgetBundle {
    var body: some Widget {
        WateenTodayWidget()
        WateenBodyWidget()
        WateenLiveActivity()
    }
}
