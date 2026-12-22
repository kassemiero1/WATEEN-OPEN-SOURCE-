import SwiftUI
import WateenCore

/// Names an auto-detected workout when the band's step cadence makes it plain
/// (walk, run); otherwise it stays "Activity" until you pick the type, which is kept.
enum WorkoutTypeGuess {
    private static let key = "activities.types"   // [minuteStamp: ActivityType.id]

    /// The type you confirmed, or Wateen's guess.
    static func type(for w: DetectedWorkout) -> ActivityType {
        if let id = confirmed(w), let t = ActivityType.find(id) { return t }
        return ActivityType.find(guess(w)) ?? ActivityType.find("other")!
    }

    static func isConfirmed(_ w: DetectedWorkout) -> Bool { confirmed(w) != nil }

    static func confirm(_ id: String, for w: DetectedWorkout) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        all[stamp(w.start)] = id
        UserDefaults.standard.set(all, forKey: key)
    }

    /// Display name: your own name first, then the type.
    static func title(for w: DetectedWorkout) -> String {
        if let own = ActivityStore.name(for: w) { return own }
        let t = type(for: w)
        // WHOOP names an activity it can't place "Activity", not "Other".
        return t.id == "other" && !isConfirmed(w) ? tr("Activity") : tr(t.name)
    }

    /// Only what the steps make plain, like WHOOP: 140+ steps a minute is a
    /// run (sprints when short and very hard), 80-140 a walk (a hike when it's
    /// long; was 95, which missed steady walks). Anything else stays "Activity" until you name it: heart rate alone
    /// can't tell padel from lifting from cycling, and guessing put wrong names
    /// on sessions.
    static func guess(_ w: DetectedWorkout) -> String {
        let spm = w.stepsPerMinute ?? 0
        switch spm {
        case 140...:
            return (w.minutes < 15 && w.maxHR - w.avgHR > 30) ? "sprint" : "run"
        case 80..<140:
            return w.minutes >= 75 ? "hike" : "walk"
        default:
            return "other"
        }
    }

    private static func confirmed(_ w: DetectedWorkout) -> String? {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String])?[stamp(w.start)]
    }

    private static func stamp(_ t: Date) -> String { String(Int(t.timeIntervalSince1970 / 60)) }
}

/// "Was this a run?" sheet for an auto-detected workout.
struct ConfirmWorkoutSheet: View {
    let workout: DetectedWorkout
    var onDone: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var picked: String?
    @State private var picking = false

    var body: some View {
        let guess = WorkoutTypeGuess.type(for: workout)
        let unknown = guess.id == "other"
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Image(systemName: guess.symbol).font(.w(26, .semibold)).foregroundStyle(Palette.activity)
                        .frame(width: 52, height: 52)
                        .background(Palette.activity.opacity(0.15), in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text("AUTO-DETECTED").trackedCaps(11, color: Palette.textSecondary)
                        Text(unknown ? tr("What was this activity?") : tr("Was this %@?", tr(guess.name)))
                            .font(.w(.title3, .semibold)).foregroundStyle(.wText)
                    }
                }
                Text(tr("%@ to %@ · %@ · avg %@ · strain %@",
                        workout.start.wTime, workout.end.wTime, Fmt.duration(minutes: workout.minutes),
                        Fmt.bpm(workout.avgHR), Fmt.decimal(workout.strain)))
                    .font(.w(.subheadline)).foregroundStyle(.wText2)
                Text(unknown
                     ? "Your steps don't show what this was. Pick the type so the right name stays on your history."
                     : "Wateen names a walk or a run from your steps per minute. Confirming keeps the right name on your history.")
                    .font(.w(.footnote)).foregroundStyle(.wText3)
                Spacer()
                if unknown {
                    Button { picking = true } label: { Text("Choose the type").frame(maxWidth: .infinity) }
                        .buttonStyle(.wSolid)
                } else {
                    Button {
                        WorkoutTypeGuess.confirm(guess.id, for: workout); onDone(); dismiss()
                    } label: { Text(tr("Yes, %@", tr(guess.name))).frame(maxWidth: .infinity) }
                        .buttonStyle(.wSolid)
                    Button { picking = true } label: { Text("Choose another type").frame(maxWidth: .infinity) }
                        .buttonStyle(.wWell)
                }
            }
            .padding(20)
            .navigationDestination(isPresented: $picking) { ActivityTypePicker(selection: $picked) }
            .onChange(of: picked) { _, id in
                if let id { WorkoutTypeGuess.confirm(id, for: workout); onDone(); dismiss() }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
