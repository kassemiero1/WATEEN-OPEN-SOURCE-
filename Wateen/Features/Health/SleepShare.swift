import SwiftUI
import WateenCore

/// One tap on the Sleep page sends last night to Claude: a short text file with
/// Wateen's numbers for the night, plus the band's saved nights and days
/// (nights.json, days.json), so they can be checked against Whoop's. The raw
/// band records stay on the phone (they are large; Band > Raw data shares them).
/// Labels are English on purpose, as in ClaudeExport.
enum SleepShare {
    /// The files to share, written fresh each time (nil before the first night).
    @MainActor static func files(_ i: BandInsights) -> [URL]? {
        guard let n = i.night else { return nil }
        let name = "Wateen sleep \(day.string(from: n.outOfBed)).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        guard (try? summary(i, night: n).write(to: url, atomically: true, encoding: .utf8)) != nil else { return nil }
        let saved = BandStore.shared.files.filter { ["nights.json", "days.json"].contains($0.lastPathComponent) }
        return [url] + saved
    }

    @MainActor static func summary(_ i: BandInsights, night n: SleepNight) -> String {
        func hm(_ minutes: Double) -> String {
            let m = Int(minutes.rounded())
            return "\(m / 60):" + String(format: "%02d", m % 60)
        }
        func num(_ v: Double?, _ digits: Int = 0) -> String {
            v.map { String(format: "%.\(digits)f", $0) } ?? "-"
        }
        var lines = ["Wateen, night ending \(day.string(from: n.outOfBed))", ""]
        lines.append("In bed \(clock.string(from: n.inBed)) to \(clock.string(from: n.outOfBed)), fell asleep \(clock.string(from: n.fellAsleep))")
        lines.append("Asleep \(hm(n.asleepMinutes)), efficiency \(num(n.efficiency * 100)) %, wake-ups \(n.wakeups)")
        lines.append("Light \(hm(n.minutes[.light] ?? 0)), deep \(hm(n.minutes[.deep] ?? 0)), REM \(hm(n.minutes[.rem] ?? 0)), awake \(hm(n.minutes[.awake] ?? 0))")
        lines.append("Resting HR \(num(n.restingHR)) bpm, HRV \(num(n.rmssd)) ms, breathing \(num(n.respiratoryRate.map { n.isImported ? $0 : RespStore.shown($0) } ?? i.respiratoryRate, 1)) /min")
        if let s = SleepNumbers.score(i), let score = s.score {
            lines.append("Sleep performance \(score) % (hours vs need \(num(s.hours)) %, consistency \(num(s.regularity)) %, efficiency \(num(s.efficiency)) %)")
        }
        if let need = i.lastNightNeed {
            lines.append("Sleep need \(hm(need.total * 60)) (baseline \(hm(need.base * 60)) + strain \(hm(need.strain * 60)) + debt \(hm(need.debt * 60)) - nap \(hm(need.nap * 60)))")
        }
        if let r = i.recovery { lines.append("Recovery \(r.score) %") }
        let cal = Fmt.calendar
        if let before = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: n.outOfBed)),
           let s = BandStore.shared.days().first(where: { cal.isDate($0.day, inSameDayAs: before) })?.strain {
            lines.append("Strain the day before \(num(s, 1))")
        }
        if let s = i.strain?.strain { lines.append("Strain so far today \(num(s, 1))") }
        if n.liveOnly == true { lines.append("Note: measured from live heart rate only.") }
        if let q = n.qualityNote { lines.append("Note: \(q)") }
        return lines.joined(separator: "\n") + "\n"
    }

    private static let day: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
    }()
    private static let clock: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"; return f
    }()
}

/// The share button at the top of today's Sleep page.
struct SleepShareButton: View {
    @ObservedObject var insights: BandInsights
    @State private var files: [URL]?

    var body: some View {
        Group {
            if let files {
                ShareLink(items: files) { icon }
            } else {
                icon.opacity(0.35)
            }
        }
        .accessibilityLabel(tr("Share last night"))
        .task(id: insights.updated) { files = SleepShare.files(insights) }
    }

    private var icon: some View {
        Image(systemName: "square.and.arrow.up").font(.w(14, .semibold)).foregroundStyle(.wText2)
            .offset(y: -1)
            .frame(width: 30, height: 30)
            .overlay(Circle().stroke(Palette.textSecondary, lineWidth: 1.5))
            .frame(width: 44, height: 44)
    }
}
