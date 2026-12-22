import Foundation
import WateenCore

// MARK: - Strength Trainer data
//
// Workouts you build (templates) and sessions you log: exercises, sets, weight and reps.
// A finished session is also saved as a Weightlifting activity, so it counts towards
// Strength activity time. It never changes Strain: Strain stays heart-rate only.

struct StrengthSet: Codable, Hashable, Identifiable {
    var id = UUID()
    var kg: Double?
    var reps: Int?
    var done = false
}

struct StrengthExercise: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var sets: [StrengthSet]

    static func plain(_ name: String, sets: Int = 3, reps: Int? = 10) -> StrengthExercise {
        StrengthExercise(name: name, sets: (0..<sets).map { _ in StrengthSet(reps: reps) })
    }
}

struct StrengthTemplate: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var exercises: [StrengthExercise]
}

struct StrengthSession: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var start: Date
    var minutes: Double = 0
    var exercises: [StrengthExercise]

    var doneSets: [StrengthSet] { exercises.flatMap(\.sets).filter(\.done) }
    /// Weight × reps over every finished set, in kg.
    var volume: Double { doneSets.reduce(0) { $0 + ($1.kg ?? 0) * Double($1.reps ?? 0) } }
}

/// A personal record: the heaviest finished set of an exercise.
struct StrengthRecord: Hashable {
    var exercise: String
    var kg: Double
    var reps: Int
    var date: Date
}

@MainActor
final class StrengthStore: ObservableObject {
    static let shared = StrengthStore()

    @Published var templates: [StrengthTemplate] { didSet { put(templates, "strength.templates") } }
    @Published private(set) var sessions: [StrengthSession] { didSet { put(sessions, "strength.sessions") } }

    private init() {
        templates = Self.get("strength.templates") ?? []
        sessions = Self.get("strength.sessions") ?? []
    }

    func save(_ t: StrengthTemplate) {
        if let i = templates.firstIndex(where: { $0.id == t.id }) { templates[i] = t } else { templates.append(t) }
    }

    func delete(_ t: StrengthTemplate) { templates.removeAll { $0.id == t.id } }

    func delete(_ s: StrengthSession) {
        sessions.removeAll { $0.id == s.id }
        var all = ActivityStore.manual
        all.removeAll { $0.notes == Self.tag(s) }
        ActivityStore.manual = all
    }

    /// Saves a finished session and logs it as a Weightlifting activity (no strain).
    /// Returns the records it set.
    @discardableResult
    func finish(_ s: StrengthSession) -> [StrengthRecord] {
        var s = s
        s.exercises = s.exercises.map { e in var e = e; e.sets = e.sets.filter(\.done); return e }.filter { !$0.sets.isEmpty }
        guard !s.exercises.isEmpty else { return [] }
        let before = records()
        sessions.append(s)
        var m = ActivityStore.Manual(name: s.name, start: s.start, minutes: max(1, s.minutes.rounded()))
        m.type = "gym"
        m.notes = Self.tag(s)
        ActivityStore.manual.append(m)
        Achievements.shared.refresh()
        return records().values.filter { r in
            r.date == s.start && (before[r.exercise].map { r.kg > $0.kg || (r.kg == $0.kg && r.reps > $0.reps) } ?? true)
        }.sorted { $0.exercise < $1.exercise }
    }

    /// Heaviest finished set per exercise (ties go to more reps).
    func records() -> [String: StrengthRecord] {
        var out: [String: StrengthRecord] = [:]
        for s in sessions {
            for e in s.exercises {
                for set in e.sets where set.done {
                    guard let kg = set.kg, kg > 0, let reps = set.reps, reps > 0 else { continue }
                    let key = e.name
                    if let old = out[key], old.kg > kg || (old.kg == kg && old.reps >= reps) { continue }
                    out[key] = StrengthRecord(exercise: key, kg: kg, reps: reps, date: s.start)
                }
            }
        }
        return out
    }

    /// Last finished sets of an exercise, to pre-fill the next session.
    /// Most reps in one finished set without weight (pull-ups, push-ups), as a record with 0 kg.
    func bestReps(_ exercise: String) -> StrengthRecord? {
        var best: StrengthRecord?
        for s in sessions {
            for e in s.exercises where e.name == exercise {
                for set in e.sets where set.done && (set.kg ?? 0) == 0 {
                    guard let reps = set.reps, reps > (best?.reps ?? 0) else { continue }
                    best = StrengthRecord(exercise: exercise, kg: 0, reps: reps, date: s.start)
                }
            }
        }
        return best
    }

    func last(_ exercise: String) -> [StrengthSet]? {
        sessions.last { s in s.exercises.contains { $0.name == exercise } }?
            .exercises.first { $0.name == exercise }?.sets.map { StrengthSet(kg: $0.kg, reps: $0.reps) }
    }

    /// Volume per week for the last `weeks` weeks, oldest first.
    func weeklyVolume(_ weeks: Int = 8) -> [(week: Date, kg: Double)] {
        let cal = Fmt.calendar
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        return (0..<weeks).reversed().map { i in
            let start = cal.date(byAdding: .weekOfYear, value: -i, to: thisWeek)!
            let end = cal.date(byAdding: .weekOfYear, value: 1, to: start)!
            return (start, sessions.filter { $0.start >= start && $0.start < end }.reduce(0) { $0 + $1.volume })
        }
    }

    private static func tag(_ s: StrengthSession) -> String { "strength:" + s.id.uuidString }

    private func put<T: Encodable>(_ v: T, _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(v), forKey: key)
    }

    private static func get<T: Decodable>(_ key: String) -> T? {
        SafeDefaults.value(T.self, forKey: key)
    }
}

// MARK: - Exercise library and ready-made workouts

enum StrengthLibrary {
    struct Group: Identifiable { let id: String; let exercises: [String] }

    static let groups: [Group] = [
        Group(id: "Chest", exercises: ["Bench press", "Incline bench press", "Dumbbell bench press", "Push-up", "Chest fly", "Dips"]),
        Group(id: "Back", exercises: ["Deadlift", "Pull-up", "Lat pulldown", "Barbell row", "Seated cable row", "Dumbbell row"]),
        Group(id: "Legs", exercises: ["Back squat", "Front squat", "Leg press", "Romanian deadlift", "Lunge", "Leg curl", "Leg extension", "Hip thrust", "Calf raise"]),
        Group(id: "Shoulders", exercises: ["Overhead press", "Dumbbell shoulder press", "Lateral raise", "Rear delt fly", "Face pull"]),
        Group(id: "Arms", exercises: ["Barbell curl", "Dumbbell curl", "Hammer curl", "Triceps pushdown", "Skull crusher"]),
        Group(id: "Core", exercises: ["Plank", "Hanging leg raise", "Cable crunch"]),
    ]

    static var all: [String] { groups.flatMap(\.exercises) }

    /// Wateen Workouts: ready-made plans to start or copy.
    static let workouts: [StrengthTemplate] = [
        StrengthTemplate(name: "Push day", exercises: [.plain("Bench press", reps: 8), .plain("Overhead press", reps: 8), .plain("Incline bench press"), .plain("Lateral raise", reps: 12), .plain("Triceps pushdown", reps: 12)]),
        StrengthTemplate(name: "Pull day", exercises: [.plain("Deadlift", reps: 5), .plain("Pull-up", reps: 8), .plain("Barbell row", reps: 8), .plain("Face pull", reps: 15), .plain("Barbell curl", reps: 12)]),
        StrengthTemplate(name: "Leg day", exercises: [.plain("Back squat", reps: 8), .plain("Romanian deadlift", reps: 8), .plain("Leg press", reps: 12), .plain("Leg curl", reps: 12), .plain("Calf raise", reps: 15)]),
        StrengthTemplate(name: "Full body", exercises: [.plain("Back squat", reps: 8), .plain("Bench press", reps: 8), .plain("Barbell row", reps: 8), .plain("Overhead press", reps: 10), .plain("Plank", reps: nil)]),
        StrengthTemplate(name: "Upper body", exercises: [.plain("Dumbbell bench press"), .plain("Lat pulldown"), .plain("Dumbbell shoulder press"), .plain("Seated cable row"), .plain("Hammer curl", reps: 12)]),
        StrengthTemplate(name: "Lower body", exercises: [.plain("Front squat", reps: 8), .plain("Hip thrust"), .plain("Lunge"), .plain("Leg extension", reps: 12), .plain("Hanging leg raise", reps: 12)]),
    ]

    /// Instructions for "Generate with AI": reply with one workout as JSON.
    static func aiInstructions() -> String {
        """
        You build one gym workout from a short request. Use these exercise names where they fit:
        \(all.joined(separator: ", ")).
        Reply with ONLY a JSON object: {"name": "short workout name", "exercises": [{"name": "exercise", "sets": 3, "reps": 10}]}.
        4 to 7 exercises, 2 to 5 sets each, reps 1 to 20. No weights. The request may be in English or Arabic (including Saudi dialect);
        write the workout name in the request's language and keep exercise names in English exactly as listed.
        """
    }

    static func parse(_ reply: String) -> StrengthTemplate? {
        guard let a = reply.firstIndex(of: "{"), let b = reply.lastIndex(of: "}"),
              let data = String(reply[a...b]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["exercises"] as? [[String: Any]] else { return nil }
        let exercises: [StrengthExercise] = list.compactMap { e in
            guard let name = e["name"] as? String, !name.isEmpty else { return nil }
            let sets = min(6, max(1, (e["sets"] as? Int) ?? Int(e["sets"] as? Double ?? 3)))
            let reps = (e["reps"] as? Int) ?? (e["reps"] as? Double).map { Int($0) }
            return .plain(name, sets: sets, reps: reps.map { min(30, max(1, $0)) })
        }
        guard !exercises.isEmpty else { return nil }
        return StrengthTemplate(name: (obj["name"] as? String) ?? "Workout", exercises: exercises)
    }
}
