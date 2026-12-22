import SwiftUI
import UniformTypeIdentifiers

/// Settings > Backup: everything in one file in Files, and restore from it, in WHOOP's settings style.
struct BackupSection: View {
    @Environment(\.modelContext) private var context
    @State private var includeRaw = false
    @State private var file: URL?
    @State private var working = false
    @State private var picking = false
    @State private var pendingRestore: URL?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            WToggleRow(title: "Include raw frame logs", isOn: $includeRaw)
            WOutlinedPill(title: "Make a backup", color: Palette.recoveryHigh) {
                working = true; message = nil
                do { file = try Backup.export(context: context, includeRaw: includeRaw) }
                catch { message = error.localizedDescription }
                working = false
            }
            .disabled(working)
            if let file {
                ShareLink(item: file) {
                    HStack(spacing: 14) {
                        Image(systemName: "doc.zipper").font(.w(18)).foregroundStyle(.wText2).accessibilityHidden(true)
                        Text(verbatim: file.lastPathComponent).font(.w(15, .medium)).foregroundStyle(.wText)
                            .lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Image(systemName: "square.and.arrow.up").foregroundStyle(.wText2).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 18).frame(minHeight: 52)
                    .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Save %@", file.lastPathComponent))
            }
            WOutlinedPill(title: "Restore from a backup") { picking = true }
            if let message { WSettingsNote(text: message) }
            WSettingsNote(text: "Your logs, saved foods, band data, imports and settings in one file. Save it to Files so a reinstall never loses anything. AI keys stay in the Keychain and aren't included.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.zip]) { r in
            if case .success(let url) = r { pendingRestore = url }
        }
        .confirmationDialog("Replace everything on this iPhone with the backup?",
                            isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                            titleVisibility: .visible) {
            Button("Restore", role: .destructive) {
                guard let url = pendingRestore else { return }
                do {
                    let m = try Backup.restore(from: url, context: context)
                    message = tr("Restored the backup from %@.", m.created.wDateTime)
                    BandInsights.shared.refresh()
                } catch {
                    message = error.localizedDescription
                }
                pendingRestore = nil
            }
        } message: {
            Text("Logs, foods, band data and settings are replaced. This can't be undone.")
        }
    }
}
