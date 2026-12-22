import SwiftUI
import WateenCore

/// Strain > Movement: calories burned, steps, distance and active time for today.
/// The band comes first (heart-rate calories, its step count); Apple Health
/// fills what the band doesn't give, and everything before the band is on.
struct MovementSection: View {
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage(SettingsKey.healthSync) private var healthSync = false
    @AppStorage(SettingsKey.heightCm) private var heightCm = 175.0
    @State private var health: HealthSync.Movement?

    private let columns = [GridItem(.flexible(), spacing: Spacing.xs), GridItem(.flexible(), spacing: Spacing.xs),
                           GridItem(.flexible(), spacing: Spacing.xs)]

    var body: some View {
        let m = values
        VStack(alignment: .leading, spacing: Spacing.xs) {
            SectionHeader(title: "Movement") {
                if let kind = m.claim { ClaimChip(kind: kind) }
            }
            LazyVGrid(columns: columns, spacing: Spacing.xs) {
                StatTile(value: m.totalKcal.map { Fmt.number($0) }, label: "Calories burned")
                StatTile(value: m.activeKcal.map { Fmt.number($0) }, label: "Active calories")
                StatTile(value: m.steps.map { Fmt.number($0) }, label: "Steps")
                StatTile(value: m.km.map { tr("%@ km", Fmt.decimal($0)) }, label: "Distance")
                StatTile(value: m.activeMinutes.map { Fmt.duration(minutes: $0) }, label: "Active time")
                StatTile(value: m.flights.map { Fmt.number($0) }, label: "Floors climbed")
            }
            Text(tr(m.note))
                .font(.w(.caption)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task(id: healthSync) {
            health = healthSync ? await HealthSync.movementToday() : nil
        }
    }

    private struct Values {
        var totalKcal: Double?
        var activeKcal: Double?
        var steps: Double?
        var km: Double?
        var activeMinutes: Double?
        var flights: Double?
        var claim: ClaimChip.Kind?
        var note: String
    }

    private var values: Values {
        let burn = insights.burn
        let h = health
        let bandSteps = insights.steps.map(Double.init)
        let steps = bandSteps ?? h?.steps
        // Distance: Apple Health's, else a stride estimate from the band's steps (height × 0.415).
        let km = h?.distanceKm ?? bandSteps.map { $0 * heightCm * 0.415 / 100_000 }
        let manual = ActivityStore.manual.filter { Fmt.calendar.isDateInToday($0.start) }.map(\.minutes).reduce(0, +)
        let bandActive = insights.workouts.map(\.minutes).reduce(0, +) + manual
        let active: Double? = bandActive > 0 ? bandActive : h?.exerciseMin
        let total = burn?.totalKcal ?? h.flatMap { a -> Double? in
            guard a.activeKcal != nil || a.restingKcal != nil else { return nil }
            return (a.activeKcal ?? 0) + (a.restingKcal ?? 0)
        }
        let activeKcal = burn?.activeKcal ?? h?.activeKcal

        let note: String
        let claim: ClaimChip.Kind?
        if burn != nil {
            claim = .estimate
            note = h == nil
                ? "Calories are estimated from your band's heart rate, your body and your age. Distance is estimated from your steps."
                : "Calories are estimated from your band's heart rate. Distance and floors come from Apple Health."
        } else if let h, !h.isEmpty {
            claim = .measured
            note = "From Apple Health (your iPhone's own counts) until the band is on."
        } else if !healthSync && HealthSync.isAvailable {
            claim = nil
            note = "Wear the band, or turn on Apple Health in Settings to see your iPhone's steps and distance here."
        } else {
            claim = nil
            note = "Calories, steps and distance appear here once the band is on."
        }
        return Values(totalKcal: total, activeKcal: activeKcal, steps: steps, km: km, activeMinutes: active,
                      flights: h?.flights, claim: claim, note: note)
    }
}
