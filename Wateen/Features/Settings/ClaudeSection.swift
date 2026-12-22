import SwiftData
import SwiftUI
import UIKit

/// Settings > Claude: send a summary of your data to the Claude app, and set up
/// your own connector so Claude can read Wateen in any chat.
struct ClaudeSection: View {
    @Environment(\.modelContext) private var context
    @AppStorage(ClaudeConnector.lastSyncKey) private var lastSync = 0.0
    @AppStorage(ClaudeConnector.serverKey) private var server = ""
    @State private var range = 7
    @State private var summary = ""
    @State private var copied = false

    private var status: String {
        guard ClaudeConnector.isSetUp else { return tr("Not set up") }
        guard lastSync > 0 else { return tr("Not synced yet") }
        return tr("Synced %@", Fmt.relative(Date(timeIntervalSince1970: lastSync)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            WSettingsGroup(title: "Summary length") {
                WChoiceChips(selection: $range, options: [(7, "Last 7 days"), (30, "Last 30 days")])
            }
            ShareLink(item: summary, preview: SharePreview(tr("My Wateen data"))) {
                WPillLabel(title: "Ask Claude about my data", color: Palette.recoveryHigh)
            }
            .buttonStyle(.plain)
            .disabled(summary.isEmpty)
            WOutlinedPill(title: copied ? "Copied" : "Copy summary") {
                UIPasteboard.general.string = summary
                copied = true
            }
            .disabled(summary.isEmpty)
            WSettingsNote(text: "Ask Claude opens the share sheet: pick the Claude app and your summary starts a new chat on your Claude subscription. The connector lets Claude read your data in any chat.")
            SettingsRow(title: "Claude connector", detail: status, symbol: "point.3.connected.trianglepath.dotted") { ClaudeConnectorView() }
                .padding(.top, 6)
        }
        .task(id: range) {
            summary = ClaudeExport.text(context: context, days: range)
            copied = false
        }
    }
}

/// Setting up your own Claude connector, step by step.
struct ClaudeConnectorView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(ClaudeConnector.serverKey) private var server = ""
    @AppStorage(ClaudeConnector.autoKey) private var autoSync = true
    @AppStorage(ClaudeConnector.lastSyncKey) private var lastSync = 0.0
    @State private var key = ClaudeConnector.key
    @State private var working = false
    @State private var message: String?
    @State private var failed = false
    @State private var copiedKey = false
    @State private var copiedLink = false
    @State private var confirmNewKey = false
    @State private var confirmDelete = false

    var body: some View {
        WSettingsPage(title: "Claude connector") {
            WSettingsGroup(title: "How it works") {
                VStack(alignment: .leading, spacing: 12) {
                    step(1, "Make a free Cloudflare account and create the Wateen worker. The guide walks you through it on your iPhone.")
                    step(2, "Copy your private key below into the worker as WATEEN_KEY, then paste the worker's address here.")
                    step(3, "Tap Sync now, then add the connector link in Claude.")
                }
                Link(destination: ClaudeConnector.guideURL) { WPillLabel(title: "Open the setup guide") }
                    .buttonStyle(.plain)
            }

            WSettingsGroup(title: "Your private key",
                           note: "Anyone with this key can read your data, so keep it to yourself. It stays in this iPhone's Keychain and isn't in backups.") {
                code(key)
                WOutlinedPill(title: copiedKey ? "Copied" : "Copy key") {
                    UIPasteboard.general.string = key
                    copiedKey = true
                }
                WOutlinedPill(title: "Make a new key", color: Palette.alert) { confirmNewKey = true }
            }

            WSettingsGroup(title: "Your server",
                           note: "Wateen sends the last 90 days of sleep, recovery, strain, food, workouts and journal when you open or leave the app, at most every 30 minutes.") {
                TextField(text: $server, prompt: Text(verbatim: "https://wateen.yourname.workers.dev")) { Text("Your server") }
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.w(16)).foregroundStyle(.wText)
                    .padding(.horizontal, 16).frame(minHeight: 52)
                    .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityLabel(tr("Your server"))
                WToggleRow(title: "Sync automatically", isOn: $autoSync)
                WOutlinedPill(title: "Sync now", color: Palette.recoveryHigh) {
                    Task { await run { try await ClaudeConnector.sync(context: context) } success: { tr("Synced the last %lld days.", ClaudeConnector.syncDays) } }
                }
                .disabled(working || server.isEmpty)
                .overlay(alignment: .trailing) { if working { ProgressView().padding(.trailing, 18) } }
                if let message {
                    Text(message).font(.w(15)).foregroundStyle(failed ? Palette.alert : Palette.textSecondary)
                } else if lastSync > 0 {
                    WSettingsNote(text: tr("Last synced %@", Fmt.relative(Date(timeIntervalSince1970: lastSync))))
                }
            }

            if let link = ClaudeConnector.connectorLink.flatMap({ server.isEmpty ? nil : $0 }) {
                WSettingsGroup(title: "Add to Claude",
                               note: "In Claude, open Settings, then Connectors, then Add custom connector. Name it Wateen and paste this link. The key is part of the link, so keep it private.") {
                    code(link)
                    WOutlinedPill(title: copiedLink ? "Copied" : "Copy connector link") {
                        UIPasteboard.general.string = link
                        copiedLink = true
                    }
                }
                WOutlinedPill(title: "Delete my data from the server", color: Palette.alert) { confirmDelete = true }
                    .disabled(working)
            }
        }
        .confirmationDialog("Make a new key?", isPresented: $confirmNewKey, titleVisibility: .visible) {
            Button("Make a new key", role: .destructive) {
                ClaudeConnector.replaceKey()
                key = ClaudeConnector.key
                copiedKey = false; copiedLink = false
                message = tr("New key made. Put it in WATEEN_KEY on Cloudflare, sync again and update the link in Claude.")
                failed = false
            }
        } message: {
            Text("The old key and connector link stop working.")
        }
        .confirmationDialog("Delete your data from the server?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                autoSync = false
                Task { await run { try await ClaudeConnector.deleteFromServer() } success: { tr("Deleted. Automatic sync is off until you turn it back on.") } }
            }
        } message: {
            Text("Claude can't read your Wateen data until you sync again. Your data on this iPhone stays.")
        }
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: Fmt.number(n)).font(.w(15, .bold)).foregroundStyle(Palette.recoveryHigh)
            Text(text).font(.w(15)).foregroundStyle(.wText).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A key or link: monospaced, left to right, selectable, in a filled box.
    private func code(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.footnote.monospaced()).foregroundStyle(.wText)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .environment(\.layoutDirection, .leftToRight)
    }

    private func run(_ action: () async throws -> Void, success: () -> String) async {
        working = true; message = nil
        do { try await action(); message = success(); failed = false }
        catch { message = error.localizedDescription; failed = true }
        working = false
    }
}
