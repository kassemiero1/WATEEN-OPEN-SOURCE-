import Foundation

// MARK: - Tonight's sleep plan (works before band data)
//
// From the wake time (alarm or usual), the sleep need and the caffeine model:
//   bedtime      = wake - need - time to fall asleep (default 15 min)
//   wind down    = bedtime - 30 min
//   last meal    = bedtime - 3 h
//   coffee cut-off = latest time a standard coffee (95 mg) still leaves you
//                    under the sleep-safe level at bedtime, given what you've had.
// Once the band is paired, the need comes from measured sleep debt and strain.

public struct SleepPlan: Sendable, Equatable {
    public let wake: Date
    public let bedtime: Date
    public let windDown: Date
    public let lastMeal: Date
    /// nil = a coffee from now on would still be above the threshold at bedtime.
    public let coffeeCutoff: Date?
    /// Caffeine expected at bedtime from what's already logged.
    public let caffeineAtBedtime: Double

    public init(now: Date, wakeMinutes: Int, needHours: Double, latencyMinutes: Double = 15,
                caffeine: CaffeineModel, doses: [CaffeineDose], threshold: Double,
                coffeeMG: Double = 95, calendar: Calendar = .current) {
        // Next wake time after now (+ at least 3 h, so at 02:00 it's this morning, not tomorrow's).
        let day = calendar.startOfDay(for: now)
        var wake = calendar.date(byAdding: .minute, value: wakeMinutes, to: day)!
        if wake <= now.addingTimeInterval(3 * 3600) { wake = calendar.date(byAdding: .day, value: 1, to: wake)! }
        self.wake = wake
        let bed = wake.addingTimeInterval(-(needHours * 3600 + latencyMinutes * 60))
        bedtime = bed
        windDown = bed.addingTimeInterval(-30 * 60)
        lastMeal = bed.addingTimeInterval(-3 * 3600)
        caffeineAtBedtime = caffeine.amount(at: bed, doses: doses)

        var cutoff: Date?
        var t = bed.addingTimeInterval(-300)
        while t >= now {
            // Check bedtime and the next 90 minutes (cheap, and safe if the model ever adds absorption).
            let all = doses + [CaffeineDose(milligrams: coffeeMG, time: t)]
            let peak = [0.0, 1800, 3600, 5400].map { caffeine.amount(at: bed.addingTimeInterval($0), doses: all) }.max() ?? 0
            if peak <= threshold { cutoff = t; break }
            t = t.addingTimeInterval(-300)
        }
        // Round down to 5 minutes for display.
        coffeeCutoff = cutoff.map { Date(timeIntervalSinceReferenceDate: ($0.timeIntervalSinceReferenceDate / 300).rounded(.down) * 300) }
    }
}
