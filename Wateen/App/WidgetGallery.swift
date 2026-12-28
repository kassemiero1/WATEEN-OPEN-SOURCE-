#if DEBUG
import SwiftUI
import WateenCore

/// Every home-screen widget at its real size, for the picture check.
struct WidgetGallery: View {
    init() {
        let d = UserDefaults(suiteName: TodaySnapshot.appGroup)
        d?.set(AppLanguage.isArabic, forKey: "widget.arabic")
        d?.set(AppDigits.useArabic, forKey: "widget.arabicDigits")
    }

    var body: some View {
        let s = BodySnapshot.preview
        let older = BodySnapshot(date: .now, recovery: 48, asleepMinutes: 380, strain: 6.1, hrv: 41, restingHR: 60, notScored: false,
                                 sleepScore: 64, calories: 980, streak: 4, battery: 15, targetLow: 9.2, targetHigh: 12.4, age: 34.2, ageGap: 2.2)
        ScrollView {
            VStack(spacing: 14) {
                pair { WidgetFaceView(face: .overview, snapshot: s) } _: { WidgetFaceView(face: .sleep, snapshot: s) }
                pair { WidgetFaceView(face: .recovery, snapshot: s) } _: { WidgetFaceView(face: .strain, snapshot: s) }
                box(true) { WidgetFaceView(face: .overview, wide: true, snapshot: s) }
                box(true) { WidgetFaceView(face: .rings, wide: true, snapshot: s) }
                pair { WidgetFaceView(face: .age, snapshot: s) } _: { WidgetFaceView(face: .age, snapshot: older) }
                pair { WidgetFaceView(face: .recovery, snapshot: older) } _: { WidgetFaceView(face: .overview, snapshot: nil) }
                box(true) { WidgetFaceView(face: .rings, wide: true, snapshot: nil) }
                pair { FuelFaceView(snapshot: .preview) } _: { WidgetFaceView(face: .age, snapshot: nil) }
                box(true) { FuelFaceView(wide: true, snapshot: .preview) }
            }
            .padding(.vertical, 20).frame(maxWidth: .infinity)
        }
        .background(Color(white: 0.35))
    }

    private func pair<A: View, B: View>(@ViewBuilder _ a: () -> A, @ViewBuilder _ b: () -> B) -> some View {
        HStack(spacing: 14) { box(false, a); box(false, b) }
    }
    private func box<V: View>(_ wide: Bool, @ViewBuilder _ v: () -> V) -> some View {
        v().frame(width: wide ? 354 : 170, height: 170).background(WF.glass).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}
#endif
