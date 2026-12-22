import SwiftUI
import UserNotifications

// MARK: - Notifications (WHOOP-SCR-43)
//
// WHOOP's toggle page: caps title, switch, one line under it. Each row is a notification
// Wateen already sends; this page only turns them on or off.

struct NotificationsView<Extra: View>: View {
    /// Shown as a sheet (from the Stress Monitor gear): an X closes it.
    let modal: Bool
    let extra: () -> Extra
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage(MorningSummary.notifyKey) private var recoveryReady = false
    @AppStorage(StressSummary.key) private var stressSummary = false
    @AppStorage(SettingsKey.windDownReminder) private var windDown = false
    @State private var offWrist = OffWristReminder.isOn

    init(modal: Bool = false, @ViewBuilder extra: @escaping () -> Extra) {
        self.modal = modal
        self.extra = extra
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                // WHOOP's order: daily stress summary first, device off-body last.
                row("Daily stress summary", $stressSummary,
                    "A notification at 9 PM with today's time in high stress.")
                row("Recovery ready", $recoveryReady,
                    "One quiet notification when last night has synced and your recovery is scored.")
                row("Time to wind down", $windDown,
                    "A reminder 30 minutes before the bedtime in your Sleep planner.")
                row("Device off-body", $offWrist,
                    "A silent notification when the band is connected but off your body for over 10 minutes.")
                ForEach(SmartNotices.Kind.allCases, id: \.self) { k in SmartRow(kind: k) }
                extra()
            }
            .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Text("Notifications").homeCaps(15) }
            if modal {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.w(17, .semibold)) }
                        .accessibilityLabel(tr("Close"))
                }
            }
        }
        .tint(.wText)
        .onChange(of: recoveryReady) { _, on in if on { ask() } }
        .onChange(of: stressSummary) { _, on in
            if on { ask() }
            StressSummary.scheduleIfNeeded(insights.stress)
        }
        .onChange(of: windDown) { _, on in
            if on { ask() }
            SleepPlanner.syncReminder()
        }
        .onChange(of: offWrist) { _, on in
            OffWristReminder.isOn = on
            if on { ask() } else { OffWristReminder.shared.cancel() }
        }
    }

    private func ask() {
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    private func row(_ title: String, _ isOn: Binding<Bool>, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: isOn) { Text(tr(title)).homeCaps(14) }
                .tint(Palette.recoveryHigh)
            Text(tr(note)).font(.w(15)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One of the band-based notifications, on by default.
private struct SmartRow: View {
    let kind: SmartNotices.Kind
    @AppStorage private var on: Bool

    init(kind: SmartNotices.Kind) {
        self.kind = kind
        _on = AppStorage(wrappedValue: true, kind.key)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $on) { Text(tr(kind.title)).homeCaps(14) }
                .tint(Palette.recoveryHigh)
            Text(tr(kind.note)).font(.w(15)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: on) { _, isOn in
            if isOn { Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) } }
        }
    }
}

extension NotificationsView where Extra == EmptyView {
    init(modal: Bool = false) { self.init(modal: modal, extra: { EmptyView() }) }
}
