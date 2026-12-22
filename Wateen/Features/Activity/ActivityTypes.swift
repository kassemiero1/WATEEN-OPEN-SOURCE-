import SwiftUI

/// Activity types for logging and live workouts. KSA favourites first.
struct ActivityType: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let group: Group
    /// Distance makes sense (GPS route offered on live workouts).
    var outdoorDistance = false

    enum Group: String, CaseIterable { case popular = "Popular", cardio = "Cardio", strength = "Strength and gym", sports = "Sports", water = "Water", mind = "Mind and body", other = "Everyday" }

    /// WHOOP's tabs in Select activity: what the activity is for.
    enum Kind: String, CaseIterable { case strain = "Strain", recovery = "Recovery", sleep = "Sleep" }

    var kind: Kind {
        if id == "nap" { return .sleep }
        return Self.recoveryIDs.contains(id) ? .recovery : .strain
    }
    private static let recoveryIDs: Set<String> = ["breathwork", "stretch", "mobility", "meditation", "sauna", "coldplunge",
                                                   "coldshower", "massage", "hotbath", "physio"]

    static let all: [ActivityType] = [
        // Popular in KSA
        .init(id: "walk", name: "Walk", symbol: "figure.walk", group: .popular, outdoorDistance: true),
        .init(id: "run", name: "Run", symbol: "figure.run", group: .popular, outdoorDistance: true),
        .init(id: "padel", name: "Padel", symbol: "figure.tennis", group: .popular),
        .init(id: "football", name: "Football", symbol: "figure.soccer", group: .popular),
        .init(id: "gym", name: "Weightlifting", symbol: "figure.strengthtraining.traditional", group: .popular),
        .init(id: "cycle", name: "Cycling", symbol: "figure.outdoor.cycle", group: .popular, outdoorDistance: true),
        .init(id: "swim", name: "Swimming", symbol: "figure.pool.swim", group: .popular),
        .init(id: "hike", name: "Hiking", symbol: "figure.hiking", group: .popular, outdoorDistance: true),
        // Cardio
        .init(id: "treadmill", name: "Treadmill", symbol: "figure.run.treadmill", group: .cardio),
        .init(id: "indoorcycle", name: "Indoor cycling", symbol: "figure.indoor.cycle", group: .cardio),
        .init(id: "elliptical", name: "Elliptical", symbol: "figure.elliptical", group: .cardio),
        .init(id: "stairs", name: "Stair climber", symbol: "figure.stair.stepper", group: .cardio),
        .init(id: "rowing", name: "Rowing machine", symbol: "figure.indoor.rowing", group: .cardio),
        .init(id: "hiit", name: "HIIT", symbol: "figure.highintensity.intervaltraining", group: .cardio),
        .init(id: "jumprope", name: "Jump rope", symbol: "figure.jumprope", group: .cardio),
        .init(id: "dance", name: "Dance", symbol: "figure.dance", group: .cardio),
        .init(id: "aerobics", name: "Aerobics", symbol: "figure.step.training", group: .cardio),
        .init(id: "trailrun", name: "Trail run", symbol: "figure.run", group: .cardio, outdoorDistance: true),
        .init(id: "sprint", name: "Sprints", symbol: "figure.run", group: .cardio, outdoorDistance: true),
        // Strength
        .init(id: "functional", name: "Functional training", symbol: "figure.cross.training", group: .strength),
        .init(id: "crossfit", name: "CrossFit", symbol: "figure.cross.training", group: .strength),
        .init(id: "calisthenics", name: "Calisthenics", symbol: "figure.core.training", group: .strength),
        .init(id: "powerlifting", name: "Powerlifting", symbol: "figure.strengthtraining.traditional", group: .strength),
        .init(id: "core", name: "Core training", symbol: "figure.core.training", group: .strength),
        .init(id: "pilates", name: "Pilates", symbol: "figure.pilates", group: .strength),
        .init(id: "boxing", name: "Boxing", symbol: "figure.boxing", group: .strength),
        .init(id: "kickboxing", name: "Kickboxing", symbol: "figure.kickboxing", group: .strength),
        .init(id: "martial", name: "Martial arts", symbol: "figure.martial.arts", group: .strength),
        .init(id: "wrestling", name: "Wrestling", symbol: "figure.wrestling", group: .strength),
        .init(id: "climbing", name: "Climbing", symbol: "figure.climbing", group: .strength),
        // Sports
        .init(id: "basketball", name: "Basketball", symbol: "figure.basketball", group: .sports),
        .init(id: "volleyball", name: "Volleyball", symbol: "figure.volleyball", group: .sports),
        .init(id: "tennis", name: "Tennis", symbol: "figure.tennis", group: .sports),
        .init(id: "squash", name: "Squash", symbol: "figure.squash", group: .sports),
        .init(id: "badminton", name: "Badminton", symbol: "figure.badminton", group: .sports),
        .init(id: "tabletennis", name: "Table tennis", symbol: "figure.table.tennis", group: .sports),
        .init(id: "golf", name: "Golf", symbol: "figure.golf", group: .sports, outdoorDistance: true),
        .init(id: "handball", name: "Handball", symbol: "figure.handball", group: .sports),
        .init(id: "cricket", name: "Cricket", symbol: "figure.cricket", group: .sports),
        .init(id: "baseball", name: "Baseball", symbol: "figure.baseball", group: .sports),
        .init(id: "americanfootball", name: "American football", symbol: "figure.american.football", group: .sports),
        .init(id: "rugby", name: "Rugby", symbol: "figure.rugby", group: .sports),
        .init(id: "hockey", name: "Hockey", symbol: "figure.hockey", group: .sports),
        .init(id: "skating", name: "Skating", symbol: "figure.skating", group: .sports),
        .init(id: "skiing", name: "Skiing", symbol: "figure.skiing.downhill", group: .sports, outdoorDistance: true),
        .init(id: "snowboard", name: "Snowboarding", symbol: "figure.snowboarding", group: .sports),
        .init(id: "horse", name: "Horse riding", symbol: "figure.equestrian.sports", group: .sports, outdoorDistance: true),
        .init(id: "archery", name: "Archery", symbol: "figure.archery", group: .sports),
        .init(id: "fencing", name: "Fencing", symbol: "figure.fencing", group: .sports),
        .init(id: "sandboard", name: "Sandboarding", symbol: "figure.snowboarding", group: .sports),
        // Water
        .init(id: "openwater", name: "Open water swim", symbol: "figure.open.water.swim", group: .water, outdoorDistance: true),
        .init(id: "surf", name: "Surfing", symbol: "figure.surfing", group: .water),
        .init(id: "kayak", name: "Kayaking", symbol: "figure.water.fitness", group: .water, outdoorDistance: true),
        .init(id: "paddle", name: "Paddleboarding", symbol: "figure.water.fitness", group: .water, outdoorDistance: true),
        .init(id: "diving", name: "Diving", symbol: "figure.open.water.swim", group: .water),
        .init(id: "sailing", name: "Sailing", symbol: "sailboat.fill", group: .water),
        // Mind and body
        .init(id: "yoga", name: "Yoga", symbol: "figure.yoga", group: .mind),
        .init(id: "stretch", name: "Stretching", symbol: "figure.flexibility", group: .mind),
        .init(id: "mobility", name: "Mobility", symbol: "figure.cooldown", group: .mind),
        .init(id: "breathwork", name: "Breathwork", symbol: "wind", group: .mind),
        .init(id: "taichi", name: "Tai chi", symbol: "figure.taichi", group: .mind),
        .init(id: "meditation", name: "Meditation", symbol: "figure.mind.and.body", group: .mind),
        .init(id: "sauna", name: "Sauna", symbol: "flame", group: .mind),
        .init(id: "coldplunge", name: "Ice bath", symbol: "snowflake", group: .mind),
        .init(id: "coldshower", name: "Cold shower", symbol: "shower", group: .mind),
        .init(id: "hotbath", name: "Hot bath", symbol: "bathtub", group: .mind),
        .init(id: "massage", name: "Massage", symbol: "hands.sparkles", group: .mind),
        .init(id: "physio", name: "Physiotherapy", symbol: "cross.case", group: .mind),
        .init(id: "nap", name: "Nap", symbol: "bed.double", group: .mind),
        // Everyday
        .init(id: "housework", name: "Housework", symbol: "house.fill", group: .other),
        .init(id: "gardening", name: "Gardening", symbol: "leaf.fill", group: .other),
        .init(id: "kids", name: "Playing with kids", symbol: "figure.and.child.holdinghands", group: .other),
        .init(id: "tawaf", name: "Tawaf and sa'i", symbol: "figure.walk.motion", group: .other),
        .init(id: "physical", name: "Physical work", symbol: "hammer.fill", group: .other),
        .init(id: "other", name: "Other", symbol: "figure.mixed.cardio", group: .other),
    ]

    static func find(_ id: String?) -> ActivityType? { id.flatMap { i in all.first { $0.id == i } } }
    static func named(_ name: String) -> ActivityType? { all.first { $0.name == name || tr($0.name) == name } }
}

/// Where the band was worn: changes how much to trust the heart rate.
enum WearLocation: String, CaseIterable, Identifiable, Codable {
    case wrist, bicep, other
    var id: String { rawValue }
    var title: String {
        switch self { case .wrist: "Wrist"; case .bicep: "Upper arm"; case .other: "Other (body garment)" }
    }
    var note: String {
        switch self {
        case .wrist: "Fine for most activities. Grip-heavy sessions (weights, padel) can disturb wrist heart rate."
        case .bicep: "Usually steadier during weights and racket sports."
        case .other: "Chest or waist garments read well too."
        }
    }
}

/// Select activity, laid out like WHOOP's: a search field, caps tabs with an
/// underline (All, Strain, Recovery, Sleep), and caps rows in filled boxes, A to Z.
struct ActivityTypePicker: View {
    @Binding var selection: String?
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var kind: ActivityType.Kind?

    private var items: [ActivityType] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let found = ActivityType.all.filter { t in
            (kind == nil || t.kind == kind) && (q.isEmpty || tr(t.name).localizedCaseInsensitiveContains(q) || t.name.localizedCaseInsensitiveContains(q))
        }
        return found.sorted { tr($0.name).localizedCompare(tr($1.name)) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").font(.w(18)).foregroundStyle(.wText2).accessibilityHidden(true)
                    TextField(tr("Search for activities"), text: $query)
                        .font(.w(17)).foregroundStyle(.wText)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 18).frame(minHeight: 54)
                .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.textPrimary.opacity(0.12), lineWidth: 1))

                HStack(spacing: 30) {
                    tab(nil, "All")
                    ForEach(ActivityType.Kind.allCases, id: \.self) { k in tab(k, k.rawValue) }
                }
                .padding(.horizontal, 2)

                HStack(spacing: 14) {
                    Text(kind == nil ? tr("All A-Z") : tr(kind!.rawValue)).homeCaps(12, color: Palette.textSecondary)
                    Rectangle().fill(Palette.separator).frame(height: 1)
                }

                if items.isEmpty {
                    Text("No activity by that name.").font(.w(16)).foregroundStyle(.wText2)
                }
                LazyVStack(spacing: 12) {
                    ForEach(items) { t in
                        Button { selection = t.id; dismiss() } label: {
                            HStack(spacing: 18) {
                                Image(systemName: t.symbol).font(.w(24)).foregroundStyle(.wText2).frame(width: 34)
                                    .accessibilityLabel(tr(t.name)).accessibilityHidden(true)
                                Text(tr(t.name)).homeCaps(14).multilineTextAlignment(.leading)
                                Spacer()
                                if selection == t.id {
                                    Image(systemName: "checkmark").font(.w(15, .bold)).foregroundStyle(Palette.recoveryHigh)
                                }
                            }
                            .padding(.horizontal, 20).frame(minHeight: 64)
                            .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection == t.id ? .isSelected : [])
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Select activity").homeCaps(15) } }
    }

    private func tab(_ k: ActivityType.Kind?, _ title: String) -> some View {
        Button { kind = k } label: {
            VStack(spacing: 8) {
                Text(tr(title)).homeCaps(13, color: kind == k ? Palette.textPrimary : Palette.textSecondary)
                Rectangle().fill(kind == k ? Palette.textPrimary : .clear).frame(height: 3)
            }
            .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(kind == k ? .isSelected : [])
    }
}
