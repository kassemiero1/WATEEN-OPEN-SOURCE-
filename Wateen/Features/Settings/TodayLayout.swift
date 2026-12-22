import SwiftUI
import WateenCore

/// Sections of Today you can hide.
enum TodaySection: String, CaseIterable, Identifiable {
    case briefing, responses, quickLog, body, fuel, timeline
    var id: String { rawValue }
    var key: String { "today.hide." + rawValue }
    /// Settings > App settings > Journal turns My Journal on Today off.
    static let journalKey = "today.hide.journal"
    /// Sections that exist on Today now (quick log buttons live in the + menu, which always shows).
    static let shown: [TodaySection] = [.briefing, .responses, .body, .fuel, .timeline]
    var title: String {
        switch self {
        case .briefing: "Today's briefing"
        case .responses: "How your body responded"
        case .quickLog: "Quick log buttons"
        case .body: "Body: heart rate and HRV"
        case .fuel: "Fuel: nutrition and water"
        case .timeline: "Today's timeline"
        }
    }
}

struct TodayLayoutView: View {
    var body: some View {
        WSettingsPage(title: "Customise Today") {
            ForEach(TodaySection.shown) { s in SectionToggle(section: s) }
            WSettingsNote(text: "Recovery always stays at the top. Hidden sections are still on their own pages.")
        }
    }

    private struct SectionToggle: View {
        let section: TodaySection
        @AppStorage private var hidden: Bool
        init(section: TodaySection) { self.section = section; _hidden = AppStorage(wrappedValue: false, section.key) }
        var body: some View {
            WToggleRow(title: section.title, isOn: Binding(get: { !hidden }, set: { hidden = !$0 }))
        }
    }
}

/// Plain CSV files of your data, for spreadsheets or other apps.
enum DataExportCSV {
    static func make() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Wateen-export-" + stamp(), isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let iso = ISO8601DateFormatter()
        let day = DateFormatter(); day.locale = Locale(identifier: "en_US_POSIX"); day.calendar = Calendar(identifier: .gregorian); day.dateFormat = "yyyy-MM-dd"
        func n(_ v: Double?, _ digits: Int = 1) -> String { v.map { String(format: "%.\(digits)f", $0) } ?? "" }

        var nights = "date,in_bed,out_of_bed,asleep_min,efficiency,latency_min,deep_min,rem_min,light_min,awake_min,hrv_rmssd_ms,resting_hr,skin_temp_c,source\n"
        for x in BandStore.shared.nights() {
            nights += [day.string(from: x.outOfBed), iso.string(from: x.inBed), iso.string(from: x.outOfBed), n(x.asleepMinutes, 0),
                       n(x.efficiency, 3), n(x.latencyMinutes, 0), n(x.minutes[.deep], 0), n(x.minutes[.rem], 0), n(x.minutes[.light], 0),
                       n(x.minutes[.awake], 0), n(x.rmssd), n(x.restingHR), n(x.skinTemp, 2), x.source ?? "band"].joined(separator: ",") + "\n"
        }
        try nights.write(to: dir.appendingPathComponent("sleep.csv"), atomically: true, encoding: .utf8)

        var days = "date,strain,recovery,steps,kcal,source\n"
        for d in BandStore.shared.days() {
            days += [day.string(from: d.day), n(d.strain), d.recovery.map(String.init) ?? "", d.steps.map(String.init) ?? "",
                     n(d.kcal, 0), d.source ?? "band"].joined(separator: ",") + "\n"
        }
        try days.write(to: dir.appendingPathComponent("days.csv"), atomically: true, encoding: .utf8)

        var acts = "start,type,name,minutes,strain,avg_hr,max_hr,kcal,distance_km\n"
        for a in ActivityStore.manual {
            acts += [iso.string(from: a.start), a.type ?? "", "\"" + a.name.replacingOccurrences(of: "\"", with: "'") + "\"", n(a.minutes, 0),
                     n(a.strain), n(a.avgHR, 0), n(a.maxHR, 0), n(a.kcal, 0), n(a.distanceKm, 2)].joined(separator: ",") + "\n"
        }
        try acts.write(to: dir.appendingPathComponent("activities.csv"), atomically: true, encoding: .utf8)

        var labs = "date,lab,marker,value,unit,low,high\n"
        for r in LabStore.reports { for m in r.markers {
            labs += [day.string(from: r.date), "\"\(r.lab)\"", "\"\(m.name)\"", n(m.value, 3), m.unit, n(m.low, 3), n(m.high, 3)].joined(separator: ",") + "\n"
        } }
        try labs.write(to: dir.appendingPathComponent("labs.csv"), atomically: true, encoding: .utf8)
        return dir
    }

    private static func stamp() -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: .now)
    }
}

struct CSVExportRow: View {
    @State private var files: [URL] = []
    @State private var error: String?
    var body: some View {
        Button(tr("Export my data as CSV")) {
            do {
                let dir = try DataExportCSV.make()
                files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            } catch { self.error = error.localizedDescription }
        }
        ForEach(files, id: \.self) { f in
            ShareLink(item: f) { Label(f.lastPathComponent, systemImage: "tablecells") }
        }
        if let error { Text(error).font(.w(.footnote)).foregroundStyle(Palette.alert) }
    }
}
