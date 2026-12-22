import SwiftUI
import UniformTypeIdentifiers
import WateenCore

/// Settings > Import from Apple Health: reads the Health app's export (the
/// ZIP, or export.xml inside it) on this iPhone. Works even when the sideloaded
/// build can't use HealthKit.
enum AppleHealthImporter {
    static func read(_ url: URL) throws -> AppleHealthImport {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if url.pathExtension.lowercased() == "zip" {
            let files = try ZipReader.files(in: Data(contentsOf: url, options: .mappedIfSafe), maxFileSize: 1_500_000_000) {
                $0.hasSuffix("export.xml") && !$0.contains("cda")
            }
            guard let xml = files.values.first else { throw AppleHealthExport.ImportError.notHealthExport }
            return try AppleHealthExport.parse(xml)
        }
        return try AppleHealthExport.parse(contentsOf: url)
    }
}

struct AppleHealthImportView: View {
    @State private var picking = false
    @State private var working = false
    @State private var result: AppleHealthImport? = BandStore.shared.savedAppleImport()
    @State private var error: String?
    @State private var confirmRemove = false

    var body: some View {
        WSettingsPage(title: "Import from Apple Health") {
            VStack(alignment: .leading, spacing: 14) {
                step(1, "Open the Health app, tap your picture, then Export All Health Data.")
                step(2, "Save the ZIP to Files. For a very large export, unzip it in Files first and choose export.xml.")
                step(3, "Choose it here. Wateen reads it on this iPhone; nothing is sent anywhere.")
            }
            VStack(alignment: .leading, spacing: 12) {
                WOutlinedPill(title: working ? "Reading your export… this can take a minute" : result == nil ? "Choose the Health export" : "Import a newer export",
                              color: Palette.recoveryHigh) { error = nil; picking = true }
                    .disabled(working || DemoMode.isOn)
                if working { ProgressView().frame(maxWidth: .infinity) }
                if DemoMode.isOn { WSettingsNote(text: "Turn off Demo mode in Settings to import your own.") }
                if let error {
                    Label(tr(error), systemImage: "exclamationmark.triangle.fill")
                        .font(.w(15, .semibold)).foregroundStyle(Palette.alert)
                }
            }
            if let r = result {
                WSettingsGroup(title: "Imported") {
                    if let a = r.first, let b = r.last {
                        Text(tr("%lld days from %@ to %@, %lld nights of sleep.", r.days.count, a.wDate, b.wDate, r.nights.count))
                            .font(.w(16, .medium)).foregroundStyle(.wText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    WSettingsNote(text: "Sleep nights fill your history where the band and Whoop have none. Apple's HRV is a different measure (SDNN), so it's kept apart and doesn't set your recovery baseline.")
                    WOutlinedPill(title: "Remove imported Health data", color: Palette.alert) { confirmRemove = true }
                        .padding(.top, 6)
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.zip, .xml]) { r in
            guard case .success(let url) = r else { return }
            working = true
            Task.detached(priority: .userInitiated) {
                do {
                    let data = try AppleHealthImporter.read(url)
                    BandStore.shared.saveAppleImport(data)
                    await MainActor.run { result = data; working = false; BandInsights.shared.refresh() }
                } catch {
                    await MainActor.run {
                        working = false
                        self.error = (error as? ZipReader.ZipError) == .tooLarge
                            ? tr("This export is too big to open inside the zip. Unzip it in Files, then choose export.xml.")
                            : (error as? AppleHealthExport.ImportError) != nil || (error as? ZipReader.ZipError) != nil
                            ? "That doesn't look like an Apple Health export. Choose export.zip, or export.xml inside it."
                            : tr("Couldn't read it: %@", error.localizedDescription)
                    }
                }
            }
        }
        .confirmationDialog("Remove the imported Health data?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                BandStore.shared.removeAppleImport(); result = nil; BandInsights.shared.refresh()
            }
        } message: { Text("Nights measured by your band, and Whoop's, stay.") }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(verbatim: String(n).displayDigits).font(.w(15, .bold)).foregroundStyle(Palette.recoveryHigh)
            Text(tr(text)).font(.w(15)).foregroundStyle(.wText).fixedSize(horizontal: false, vertical: true)
        }
    }
}
