import SwiftUI
import WateenCore

// MARK: - Ramadan mode
//
// On automatically during Ramadan (from the Hijri date), or forced on/off in
// Settings. The person sets when suhoor ends and when iftar is; iftar defaults
// to sunset in Riyadh. Today shows the fast, and the hours left to drink.

enum RamadanSchedule {
    static let riyadh = Coordinates(latitude: 24.7136, longitude: 46.6753)

    static func isActive(now: Date = .now) -> Bool {
        let d = UserDefaults.standard
        let mode = RamadanMode(rawValue: d.string(forKey: SettingsKey.ramadanMode) ?? "") ?? .automatic
        switch mode {
        case .on: return true
        case .off: return false
        case .automatic:
            let adj = d.integer(forKey: SettingsKey.hijriAdjustment)
            guard HijriDate(now, adjustmentDays: adj).isRamadan else { return false }
            // After iftar on the last day the next morning is Eid: no suhoor countdown.
            let day = FastingDay(now: now, suhoorEndMinutes: suhoorEnd, iftarMinutes: iftar(on: now), calendar: Fmt.calendar)
            return day.state == .fasting || HijriDate(day.fastStart, adjustmentDays: adj).isRamadan
        }
    }

    static var suhoorEnd: Int {
        let v = UserDefaults.standard.object(forKey: SettingsKey.suhoorEnd) as? Int ?? -1
        return v >= 0 ? v : 4 * 60 + 50
    }

    /// Saved iftar, or sunset in Riyadh today.
    static func iftar(on date: Date = .now) -> Int {
        let v = UserDefaults.standard.object(forKey: SettingsKey.iftarTime) as? Int ?? -1
        if v >= 0 { return v }
        let comps = Fmt.calendar.dateComponents([.year, .month, .day], from: date)
        if let sunset = SunTimes(coordinates: riyadh, date: comps).sunset {
            let c = Fmt.calendar.dateComponents([.hour, .minute], from: sunset)
            return (c.hour ?? 17) * 60 + (c.minute ?? 45)
        }
        return 17 * 60 + 45
    }

    static func day(now: Date = .now) -> FastingDay {
        FastingDay(now: now, suhoorEndMinutes: suhoorEnd, iftarMinutes: iftar(on: now), calendar: Fmt.calendar)
    }
}

struct RamadanCard: View {
    let now: Date
    let waterToday: Double
    @AppStorage(SettingsKey.waterGoal) private var waterGoal = 2500.0
    @State private var onLockScreen = LiveActivities.isRunning(.fasting)

    var body: some View { bodyCore.featureIntro(.ra) }

    @ViewBuilder private var bodyCore: some View {
        let day = RamadanSchedule.day(now: now)
        let left = max(0, day.nextChange.timeIntervalSince(now))
        let h = Int(left) / 3600, m = Int(left) % 3600 / 60
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                CardTitle(title: day.state == .fasting ? "Fasting" : "Ramadan · eating window", symbol: "moon.stars.fill", color: Palette.ai)
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text(Fmt.duration(minutes: Double(h * 60 + m))).metric(MetricSize.card).foregroundStyle(.wText)
                        .contentTransition(.numericText())
                    Text(tr(day.state == .fasting ? "to iftar" : "until suhoor ends"))
                        .font(.w(.subheadline)).foregroundStyle(.wText2)
                }
                if let p = day.progress {
                    Meter(value: p, stops: CategoryGradient.ai, height: 8)
                    Text(tr("Iftar at %@.", day.iftar.wTime))
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                } else {
                    let need = max(0, waterGoal - waterToday)
                    Text(need > 0
                         ? tr("Suhoor ends at %@. About %@ of water to go, spread across the evening.", day.fastStart.wTime, Fmt.water(need))
                         : tr("Suhoor ends at %@. Water goal reached.", day.fastStart.wTime))
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button {
                    Task {
                        if onLockScreen { await LiveActivities.stop(.fasting); onLockScreen = false }
                        else { onLockScreen = await LiveActivities.startFasting(day) }
                    }
                } label: {
                    Label(tr(onLockScreen ? "Remove from Lock Screen" : "Show on Lock Screen"),
                          systemImage: onLockScreen ? "xmark" : "lock.iphone")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.wSecondary)
                .disabled(!onLockScreen && !LiveActivities.enabled)
                if !LiveActivities.enabled {
                    Text("Turn on Live Activities for Wateen in the iPhone's Settings to show this on the Lock Screen.")
                        .font(.w(.caption)).foregroundStyle(.wText3)
                }
            }
        }
        // The activity can end on its own (iftar, or swiped away): keep the button honest.
        .onAppear { onLockScreen = LiveActivities.isRunning(.fasting) }
        .onChange(of: now) { onLockScreen = LiveActivities.isRunning(.fasting) }
    }
}
