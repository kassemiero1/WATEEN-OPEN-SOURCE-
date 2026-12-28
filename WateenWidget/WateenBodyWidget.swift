import SwiftUI
import WateenCore
import WidgetKit

// MARK: - Home-screen widgets: recovery, sleep, strain and Wateen Age
//
// WHOOP's set: Today's Overview small and wide, Sleep, Recovery,
// Strain, all three rings, and the age. They read the scores the app writes to the App Group;
// before the first scored night, or once the scores are a day old, they say so.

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
        // The app reloads this when a number changes; the hourly entry only rolls the day over.
        completion(Timeline(entries: [BodyEntry(date: .now, snapshot: BodySnapshot.load())],
                            policy: .after(.now.addingTimeInterval(3600))))
    }
}

private struct FaceView: View {
    let face: WidgetFace
    let entry: BodyEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        WidgetFaceView(face: face, wide: family == .systemMedium, snapshot: entry.snapshot, now: entry.date)
            .containerBackground(for: .widget) { WF.glass }
            .widgetURL(URL(string: "wateen://\(face.rawValue)"))
    }
}

private func faceWidget(_ kind: String, _ face: WidgetFace, _ families: [WidgetFamily], _ name: String, _ about: String) -> some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: BodyProvider()) { FaceView(face: face, entry: $0) }
        .configurationDisplayName(name)
        .description(about)
        .supportedFamilies(families)
        .contentMarginsDisabled()
}

/// Keeps its old kind, so one already on a home screen turns into this.
struct OverviewWidget: Widget {
    var body: some WidgetConfiguration {
        faceWidget("WateenBody", .overview, [.systemSmall, .systemMedium], WL.arabic ? "ملخص اليوم" : "Today's Overview",
                   WL.arabic ? "تعافيك وإجهادك وبطارية السوار." : "Your Recovery, Strain and band battery.")
    }
}

struct SleepWidget: Widget {
    var body: some WidgetConfiguration {
        faceWidget("WateenSleep", .sleep, [.systemSmall], WL.arabic ? "نوم اليوم" : "Today's Sleep", WL.arabic ? "أداء نومك وبطارية السوار." : "Your Sleep score and band battery.")
    }
}

struct RecoveryWidget: Widget {
    var body: some WidgetConfiguration {
        faceWidget("WateenRecovery", .recovery, [.systemSmall], WL.arabic ? "تعافي اليوم" : "Today's Recovery", WL.arabic ? "تعافيك وبطارية السوار." : "Your Recovery and band battery.")
    }
}

struct StrainWidget: Widget {
    var body: some WidgetConfiguration {
        faceWidget("WateenStrain", .strain, [.systemSmall], WL.arabic ? "إجهاد اليوم" : "Today's Strain", WL.arabic ? "إجهادك وهدفه وبطارية السوار." : "Your Strain, its target and band battery.")
    }
}

struct RingsWidget: Widget {
    var body: some WidgetConfiguration {
        faceWidget("WateenRings", .rings, [.systemMedium], WL.arabic ? "الحلقات الثلاث" : "Your Three Rings", WL.arabic ? "النوم والتعافي والإجهاد معًا." : "Sleep, Recovery and Strain together.")
    }
}

struct AgeWidget: Widget {
    var body: some WidgetConfiguration {
        faceWidget("WateenAge", .age, [.systemSmall], WL.arabic ? "عمر وتين" : "Wateen Age", WL.arabic ? "عمر وتين الحالي." : "Your current Wateen Age.")
    }
}
