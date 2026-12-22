import SwiftUI
import WateenCore
import WidgetKit

// MARK: - Home-screen widget: recovery, sleep and strain
//
// Small: the recovery ring with last night's sleep and today's strain.
// Medium adds HRV and resting heart rate. Reads the scores the app writes to
// the App Group after each band sync; before the first scored night, or once
// the scores are a day old, it says so instead of showing stale numbers.

struct BodyEntry: TimelineEntry {
    let date: Date
    let snapshot: BodySnapshot?
}

struct BodyProvider: TimelineProvider {
    func placeholder(in context: Context) -> BodyEntry { BodyEntry(date: .now, snapshot: .preview) }
    func getSnapshot(in context: Context, completion: @escaping (BodyEntry) -> Void) {
        completion(BodyEntry(date: .now, snapshot: context.isPreview ? .preview : BodySnapshot.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<BodyEntry>) -> Void) {
        // The app reloads this after each sync; the hourly entry only rolls the day over.
        completion(Timeline(entries: [BodyEntry(date: .now, snapshot: BodySnapshot.load())],
                            policy: .after(.now.addingTimeInterval(3600))))
    }
}

extension BodySnapshot {
    static let preview = BodySnapshot(date: .now, recovery: 72, asleepMinutes: 433, strain: 8.4,
                                      hrv: 54, restingHR: 56, notScored: false)
}

private enum BW {
    static let recovery = [Color(red: 0.55, green: 0.95, blue: 0.83), Color(red: 0.23, green: 0.82, blue: 0.77), Color(red: 0.10, green: 0.62, blue: 0.66)]
    static let strain = [Color(red: 0.29, green: 0.66, blue: 1), Color(red: 0.24, green: 0.81, blue: 0.77)]
    /// Readable text colours in both modes.
    static let sleepText = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 1, green: 0.66, blue: 0.58, alpha: 1) : UIColor(red: 0.74, green: 0.30, blue: 0.24, alpha: 1) })
    static let strainText = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.47, green: 0.74, blue: 1, alpha: 1) : UIColor(red: 0.08, green: 0.42, blue: 0.78, alpha: 1) })
    static let hrvText = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.74, green: 0.66, blue: 1, alpha: 1) : UIColor(red: 0.36, green: 0.25, blue: 0.80, alpha: 1) })
    static let hrText = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 1, green: 0.70, blue: 0.40, alpha: 1) : UIColor(red: 0.72, green: 0.36, blue: 0.05, alpha: 1) })

    static let ar: [String: String] = [
        "Recovery": "التعافي", "Sleep": "النوم", "Strain": "الإجهاد", "HRV": "HRV", "Resting HR": "نبض الراحة",
        "Not scored": "بدون تقييم", "No scores yet": "ما فيه نتائج للحين", "Wear your band tonight.": "البس السوار الليلة.",
        "Open Wateen after you wake up.": "افتح وتين بعد ما تصحى.", "ms": "مللي ث", "bpm": "نبضة/د",
    ]
    static func t(_ s: String) -> String { WL.arabic ? (ar[s] ?? s) : s }

    /// "7h 13m" / "7 س 13 د", like the app.
    static func duration(_ minutes: Double) -> String {
        let total = max(0, Int(minutes.rounded())), h = total / 60, m = total % 60
        if WL.arabic { return WL.d(h == 0 ? "\(m) د" : m == 0 ? "\(h) س" : "\(h) س \(m) د") }
        return h == 0 ? "\(m)m" : m == 0 ? "\(h)h" : "\(h)h \(String(format: "%02d", m))m"
    }
    static func one(_ v: Double) -> String { WL.d(String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), v)) }
}

struct WateenBodyWidgetView: View {
    let entry: BodyEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.snapshot.flatMap { $0.isToday(entry.date) ? $0 : nil }
        Group {
            if let s, s.recovery != nil || s.asleepMinutes != nil || s.strain != nil {
                scores(s)
            } else {
                empty(hasEver: entry.snapshot != nil)
            }
        }
        .environment(\.layoutDirection, WL.arabic ? .rightToLeft : .leftToRight)
        .environment(\.locale, WL.locale)
        .containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
    }

    @ViewBuilder private func scores(_ s: BodySnapshot) -> some View {
        let small = family == .systemSmall
        HStack(spacing: 14) {
            ring(s, size: small ? 84 : 96)
                .frame(maxWidth: small ? .infinity : nil)
                .padding(.bottom, small ? 16 : 0)
            if !small {
                VStack(alignment: .leading, spacing: 7) {
                    line("moon.fill", BW.t("Sleep"), s.asleepMinutes.map(BW.duration) ?? "–", BW.sleepText)
                    line("bolt.fill", BW.t("Strain"), s.strain.map(BW.one) ?? "–", BW.strainText)
                    line("waveform.path.ecg", BW.t("HRV"), s.hrv.map { WL.d("\(WL.whole($0)) ") + BW.t("ms") } ?? "–", BW.hrvText)
                    line("heart.fill", BW.t("Resting HR"), s.restingHR.map { WL.d("\(WL.whole($0)) ") + BW.t("bpm") } ?? "–", BW.hrText)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if small {
                HStack(spacing: 8) {
                    if let a = s.asleepMinutes {
                        Label { Text(verbatim: BW.duration(a)) } icon: { Image(systemName: "moon.fill") }.foregroundStyle(BW.sleepText)
                    }
                    if let st = s.strain {
                        Label { Text(verbatim: BW.one(st)) } icon: { Image(systemName: "bolt.fill") }.foregroundStyle(BW.strainText)
                    }
                }
                .font(.caption2.weight(.semibold))
                .labelStyle(.titleAndIcon)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
    }

    private func ring(_ s: BodySnapshot, size: CGFloat) -> some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: 9)
            Circle()
                .trim(from: 0, to: Double(s.recovery ?? 0) / 100)
                .stroke(AngularGradient(colors: BW.recovery, center: .center), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                if let r = s.recovery {
                    Text(verbatim: WL.d("\(r)") + "%").font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
                        .minimumScaleFactor(0.6)
                    Text(verbatim: BW.t("Recovery")).font(.caption2).foregroundStyle(.secondary)
                } else {
                    Text(verbatim: BW.t("Not scored")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).minimumScaleFactor(0.7)
                }
            }
            .padding(10)
        }
        .frame(width: size, height: size)
    }

    private func line(_ icon: String, _ title: String, _ value: String, _ tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(tint).frame(width: 14)
            Text(verbatim: title).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            Text(verbatim: value).monospacedDigit().lineLimit(1)
        }
        .font(.caption.weight(.semibold))
    }

    private func empty(hasEver: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "heart.text.square.fill")
                .font(.title2)
                .foregroundStyle(LinearGradient(colors: BW.recovery, startPoint: .topLeading, endPoint: .bottomTrailing))
            Spacer(minLength: 0)
            Text(verbatim: BW.t("No scores yet")).font(.subheadline.weight(.semibold))
            Text(verbatim: BW.t(hasEver ? "Open Wateen after you wake up." : "Wear your band tonight."))
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct WateenBodyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WateenBody", provider: BodyProvider()) { entry in
            WateenBodyWidgetView(entry: entry)
        }
        .configurationDisplayName(WL.arabic ? "التعافي والنوم" : "Recovery & sleep")
        .description(WL.arabic ? "تعافيك ونومك البارحة وإجهادك اليوم." : "Your recovery, last night's sleep and today's strain.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
