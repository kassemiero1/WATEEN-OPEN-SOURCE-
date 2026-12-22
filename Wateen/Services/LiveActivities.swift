import ActivityKit
import Foundation
import WateenCore

/// Starts and ends Wateen's Live Activities. Local only, no push server.
enum LiveActivities {
    static var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    static func isRunning(_ kind: WateenActivityAttributes.Kind) -> Bool {
        Activity<WateenActivityAttributes>.activities.contains { $0.attributes.kind == kind && $0.activityState == .active }
    }

    @discardableResult
    static func start(_ kind: WateenActivityAttributes.Kind, title: String, detail: String, start: Date, end: Date) async -> Bool {
        await stop(kind)
        guard enabled, end > .now else { return false }
        let state = WateenActivityAttributes.ContentState(title: title, detail: detail, start: start, end: end)
        do {
            _ = try Activity.request(attributes: WateenActivityAttributes(kind: kind),
                                     content: ActivityContent(state: state, staleDate: end.addingTimeInterval(60)),
                                     pushType: nil)
            return true
        } catch {
            return false
        }
    }

    static func stop(_ kind: WateenActivityAttributes.Kind) async {
        for activity in Activity<WateenActivityAttributes>.activities where activity.attributes.kind == kind {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    // Convenience starters

    static func startFasting(_ day: FastingDay) async -> Bool {
        if day.state == .fasting {
            return await start(.fasting, title: tr("Iftar"), detail: tr("Fasting since %@", day.fastStart.wTime),
                               start: day.fastStart, end: day.iftar)
        }
        return await start(.fasting, title: tr("Suhoor ends"), detail: tr("Eat and drink before %@", day.fastStart.wTime),
                           start: .now, end: day.fastStart)
    }
}
