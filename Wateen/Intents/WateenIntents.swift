import AppIntents
import SwiftData
import WateenCore

// MARK: - Siri and Shortcuts
//
// Log water, caffeine and meals by voice or from Shortcuts, and ask for
// today's recovery. Everything runs on the iPhone, in the same store as the app.

@MainActor
private enum IntentStore {
    static let container: ModelContainer? = try? ModelContainer(for: IntakeEntry.self, SavedFood.self)
    static var logger: IntakeLogger? { container.map { IntakeLogger(context: $0.mainContext) } }
}

struct LogWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Log water"
    static let description = IntentDescription("Adds water to today's log in Wateen.")

    @Parameter(title: "Millilitres", default: 250, inclusiveRange: (50, 2000))
    var millilitres: Int

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let logger = IntentStore.logger else { throw IntentError.storeUnavailable }
        logger.logWater(Double(millilitres))
        return .result(dialog: IntentDialog(stringLiteral: tr("Logged %@ of water.", Fmt.ml(Double(millilitres)))))
    }
}

struct LogCaffeineIntent: AppIntent {
    static let title: LocalizedStringResource = "Log caffeine"
    static let description = IntentDescription("Adds a caffeinated drink to today's log in Wateen.")

    @Parameter(title: "Milligrams", default: 95, inclusiveRange: (5, 600))
    var milligrams: Int

    @Parameter(title: "Drink", default: "Coffee")
    var drink: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let logger = IntentStore.logger else { throw IntentError.storeUnavailable }
        logger.logCaffeine(Double(milligrams), label: drink)
        return .result(dialog: IntentDialog(stringLiteral: tr("Logged %@, %@ of caffeine.", tr(drink), Fmt.mg(Double(milligrams)))))
    }
}

struct LogMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a meal"
    static let description = IntentDescription("Adds a meal with its calories (and protein, if you know it) to Wateen.")

    @Parameter(title: "Meal")
    var name: String

    @Parameter(title: "Calories", inclusiveRange: (1, 5000))
    var kcal: Int

    @Parameter(title: "Protein (g)")
    var protein: Int?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let logger = IntentStore.logger else { throw IntentError.storeUnavailable }
        logger.logMeal(name, kcal: Double(kcal), protein: protein.map(Double.init), carbs: nil, fat: nil)
        return .result(dialog: IntentDialog(stringLiteral: tr("Logged %@, %@.", name, Fmt.kcal(Double(kcal)))))
    }
}

struct TodayRecoveryIntent: AppIntent {
    static let title: LocalizedStringResource = "Today's recovery"
    static let description = IntentDescription("Tells you this morning's recovery, sleep and strain from Wateen.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Int> {
        // Only this morning's record: an old score must not be read out as today's.
        guard let r = MorningSummary.latest, Fmt.calendar.isDateInToday(r.date) else {
            return .result(value: 0, dialog: IntentDialog(stringLiteral: tr("No recovery yet. Wear the band tonight.")))
        }
        if r.notScored { return .result(value: 0, dialog: IntentDialog(stringLiteral: tr("Last night wasn't scored: the band had too little data."))) }
        guard let score = r.recovery, let level = r.level.flatMap(RecoveryScore.Level.init(rawValue:)) else {
            return .result(value: 0, dialog: IntentDialog(stringLiteral: tr("No recovery yet. Wateen needs a few nights to learn your baseline.")))
        }
        let text = MorningSummary.sentence(score: score, level: level, asleep: r.asleepMinutes ?? 0)
        return .result(value: score, dialog: IntentDialog(stringLiteral: text))
    }
}

struct WateenSummaryIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Wateen summary"
    static let description = IntentDescription("Gives your sleep, recovery, strain, food and workouts for the last days as text, ready to send to Claude or any other app.")

    @Parameter(title: "Days", default: 7, inclusiveRange: (1, 90))
    var days: Int

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard let container = IntentStore.container else { throw IntentError.storeUnavailable }
        return .result(value: ClaudeExport.text(context: container.mainContext, days: days))
    }
}

enum IntentError: Error, CustomLocalizedStringResourceConvertible {
    case storeUnavailable
    var localizedStringResource: LocalizedStringResource { LocalizedStringResource(String.LocalizationValue(tr("Wateen couldn't open its log. Open the app once and try again."))) }
}

struct WateenShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogWaterIntent(), phrases: ["Log water in \(.applicationName)", "Add water to \(.applicationName)"],
                    shortTitle: "Log water", systemImageName: "drop.fill")
        AppShortcut(intent: LogCaffeineIntent(), phrases: ["Log coffee in \(.applicationName)", "Log caffeine in \(.applicationName)"],
                    shortTitle: "Log caffeine", systemImageName: "cup.and.saucer.fill")
        AppShortcut(intent: LogMealIntent(), phrases: ["Log a meal in \(.applicationName)"],
                    shortTitle: "Log a meal", systemImageName: "fork.knife")
        AppShortcut(intent: TodayRecoveryIntent(), phrases: ["What's my recovery in \(.applicationName)", "\(.applicationName) recovery"],
                    shortTitle: "Today's recovery", systemImageName: "heart.fill")
        AppShortcut(intent: WateenSummaryIntent(), phrases: ["Get my \(.applicationName) summary", "\(.applicationName) summary for Claude"],
                    shortTitle: "Wateen summary", systemImageName: "text.bubble")
    }
}
