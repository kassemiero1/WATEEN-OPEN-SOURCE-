import SwiftUI
import UIKit

/// Settings > Apple Health: says plainly whether Wateen is connected, with one
/// switch, and a way to remove access (only Health itself can do that).
/// "Connected" = this install can use Health, iOS allows writing, and sync is on.
struct AppleHealthSection: View {
    @Binding var note: String?
    @Binding var weightKg: Double
    @Binding var heightCm: Double
    @AppStorage(SettingsKey.healthSync) private var sync = false
    @Environment(\.scenePhase) private var phase
    @State private var authorized = HealthSync.writeAuthorized
    @State private var busy = false

    private enum HealthState { case connected, off, unavailable }
    private var state: HealthState {
        if !HealthSync.isAvailable { return .unavailable }
        return sync && authorized ? .connected : .off
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: "heart.fill")
                    .font(.w(.title3, .semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(LinearGradient(colors: [Color(red: 1, green: 0.39, blue: 0.51), Color(red: 1, green: 0.18, blue: 0.33)],
                                               startPoint: .top, endPoint: .bottom),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "Apple Health").font(.w(17, .semibold)).foregroundStyle(.wText)
                    Text(statusDetail).font(.w(14)).foregroundStyle(.wText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                StatusPill(state: state)
            }
            .padding(16)
            .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityElement(children: .combine)

            WToggleRow(title: "Sync with Apple Health", isOn: Binding(get: { sync && authorized }, set: { turnOn in
                if turnOn { connect() } else { sync = false; note = nil }
            }), note: "Water, caffeine and meals")
            .disabled(state == .unavailable || busy)

            WOutlinedPill(title: "Use weight and height from Apple Health") {
                Task {
                    _ = await HealthSync.requestAccess()
                    let body = await HealthSync.latestBody()
                    if let w = body.weightKg { weightKg = w.rounded() }
                    if let h = body.heightCm { heightCm = h.rounded() }
                    note = body.weightKg == nil && body.heightCm == nil ? tr("No weight or height found in Apple Health.")
                        : tr("Updated from Apple Health.")
                }
            }
            .disabled(state == .unavailable)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Manage in Apple Health").homeCaps(13)
                        Text("See or remove Wateen's access").font(.w(14)).foregroundStyle(.wText2)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward").font(.w(13, .semibold)).foregroundStyle(.wText2)
                        .flipsForRightToLeftLayoutDirection(true)
                }
                .padding(.horizontal, 18).frame(minHeight: 64)
                .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(state == .unavailable)
            .opacity(state == .unavailable ? 0.4 : 1)

            WSettingsNote(text: note ?? footer)
        }
        .onChange(of: phase) { if phase == .active { authorized = HealthSync.writeAuthorized } }
    }

    private var statusDetail: String {
        switch state {
        case .connected: tr("Your logs are saved to Apple Health as you add them.")
        case .off: tr("Nothing is sent to Apple Health.")
        case .unavailable: tr("This copy of Wateen can't use Apple Health.")
        }
    }

    private var footer: String {
        switch state {
        case .connected: tr("Turning sync off stops Wateen sending data. To remove access completely, use Manage in Apple Health.")
        case .off: tr("Turn it on and iOS will ask which data Wateen may save.")
        case .unavailable: tr("This install was signed without the Apple Health permission. Reinstall Wateen with the iLoader Health build to turn it on.")
        }
    }

    private func connect() {
        busy = true
        Task {
            let ok = await HealthSync.requestAccess()
            authorized = HealthSync.writeAuthorized
            sync = ok && authorized
            note = sync ? nil : (HealthSync.lastProblem.map { tr($0) }
                                 ?? tr("Apple Health didn't allow saving. Allow it in Manage in Apple Health."))
            busy = false
        }
    }

    private struct StatusPill: View {
        let state: HealthState
        var body: some View {
            let (text, color): (String, Color) = switch state {
            case .connected: (tr("Connected"), Palette.recovery)
            case .off: (tr("Not connected"), Palette.textTertiary)
            case .unavailable: (tr("Not available"), Palette.caution)
            }
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(text).font(.w(.caption, .semibold))
            }
            .foregroundStyle(state == .off ? Palette.textSecondary : color)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(color.opacity(0.15), in: Capsule())
            .fixedSize()
        }
    }
}
