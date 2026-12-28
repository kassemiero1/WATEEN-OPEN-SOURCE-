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

struct WateenWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        FuelFaceView(wide: family != .systemSmall, snapshot: entry.snapshot, now: entry.date)
            .containerBackground(for: .widget) { WF.glass }
            .widgetURL(URL(string: "wateen://nutrition"))
    }
}

struct WateenTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WateenToday", provider: Provider()) { entry in
            WateenWidgetView(entry: entry)
        }
        .configurationDisplayName(WL.arabic ? "طعام وماء اليوم" : "Today's fuel")
        .description(WL.arabic ? "السعرات المتبقية والماء والكافيين الذي ما زال مفعوله." : "Calories left, water and caffeine still active.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

@main
struct WateenWidgets: WidgetBundle {
    var body: some Widget {
        OverviewWidget()
        SleepWidget()
        RecoveryWidget()
        StrainWidget()
        RingsWidget()
        AgeWidget()
        WateenTodayWidget()
        WateenLiveActivity()
    }
}
