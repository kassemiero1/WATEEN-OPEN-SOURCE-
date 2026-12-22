import SwiftUI

// Wateen has no account or email, so the files come straight to the share sheet.
// Backup and restore sit under it.

struct DataExportView: View {
    @State private var files: [URL] = []
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Export Wateen data").homeCaps(17)
                    .accessibilityAddTraits(.isHeader)
                Text("Export your Sleep, Recovery, Strain, activities, journal and lab results as CSV files you can open in a spreadsheet. This is your data: it goes only where you send it.")
                    .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                Button {
                    do {
                        let dir = try DataExportCSV.make()
                        files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?
                            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
                        error = nil
                    } catch { self.error = error.localizedDescription }
                } label: {
                    Text("Create export").homeCaps(14, color: Palette.recoveryHigh)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .overlay(Capsule().stroke(Palette.recoveryHigh, lineWidth: 2))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                if let error { Text(error).font(.w(.footnote)).foregroundStyle(Palette.alert) }
                if !files.isEmpty {
                    VStack(spacing: 10) {
                        ForEach(files, id: \.self) { f in
                            ShareLink(item: f) {
                                HStack(spacing: 14) {
                                    Image(systemName: "tablecells").font(.w(18)).foregroundStyle(.wText2).accessibilityHidden(true)
                                    Text(verbatim: f.lastPathComponent).font(.w(15, .medium)).foregroundStyle(.wText)
                                    Spacer()
                                    Image(systemName: "square.and.arrow.up").foregroundStyle(.wText2).accessibilityHidden(true)
                                }
                                .padding(.horizontal, 18).frame(minHeight: 52)
                                .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                SettingsHeader(title: "Backup").padding(.top, 24)
                SettingsRow(title: "Backup and restore", detail: "Everything in one file", symbol: "externaldrive") { SettingsForm(page: .backup) }
            }
            .padding(20)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Data export").homeCaps(15) } }
    }
}
