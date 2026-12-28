import SwiftUI
import UniformTypeIdentifiers
import WateenCore

/// Moving from the Whoop app: read its data export (the ZIP, or the CSVs
/// inside it) from Files. Nothing logs in to Whoop.
enum WhoopImporter {
    static func read(_ urls: [URL]) throws -> WhoopImport {
        var files: [String: Data] = [:]
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
                for f in items where f.pathExtension.lowercased() == "csv" { files[f.lastPathComponent] = try Data(contentsOf: f) }
            } else if url.pathExtension.lowercased() == "zip" {
                files.merge(try ZipReader.files(in: Data(contentsOf: url))) { a, _ in a }
            } else {
                files[url.lastPathComponent] = try Data(contentsOf: url)
            }
        }
        return try WhoopExport.parse(files: files)
    }
}

struct WhoopImportPanel: View {
    var compact = false
    /// Setup shows the same panel in its own look, the button under the card.
    var setup = false
    @State private var picking = false
    @State private var working = false
    @State private var result: WhoopImport? = BandStore.shared.savedImport()
    @State private var error: String?
    @State private var confirmRemove = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if setup {
                Group {
                    if let result { setupSummary(result) } else { steps }
                }
                .setupCard()
            } else if let result {
                summary(result)
            } else if !compact {
                steps
            }

            // An import made in demo mode would land in the demo store and be deleted with it.
            if setup {
                pickButton.buttonStyle(SetupButtonStyle(filled: false, height: 46)).disabled(working || DemoMode.isOn)
            } else {
                pickButton.buttonStyle(.wSecondary).disabled(working || DemoMode.isOn)
            }
            if DemoMode.isOn {
                Text("Turn off Demo mode in Settings to import your own.").font(.w(.footnote)).foregroundStyle(.wText2)
            }

            if let error {
                Label(tr(error), systemImage: "exclamationmark.triangle.fill")
                    .font(.w(.footnote, .semibold)).foregroundStyle(Palette.alert)
            }

            if result != nil && !compact {
                Button("Remove imported data", role: .destructive) { confirmRemove = true }
                    .font(.w(.footnote, .semibold))
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.zip, .commaSeparatedText, .folder], allowsMultipleSelection: true) { r in
            guard case .success(let urls) = r, !urls.isEmpty else { return }
            working = true
            Task.detached(priority: .userInitiated) {
                do {
                    let data = try WhoopImporter.read(urls)
                    BandStore.shared.saveImport(data)
                    await MainActor.run {
                        result = data
                        working = false
                        // A Whoop user: listen-only by default during the membership.
                        if UserDefaults.standard.object(forKey: "band.benchmark") == nil { BandHub.ble.benchmark = true }
                        BandInsights.shared.refresh()
                    }
                } catch {
                    await MainActor.run {
                        working = false
                        self.error = (error as? WhoopExport.ImportError) == .noWhoopFiles || (error as? ZipReader.ZipError) != nil
                            ? "That doesn't look like a Whoop export. Choose the ZIP Whoop emailed you, or the CSV files inside it."
                            : tr("Couldn't read it: %@", error.localizedDescription)
                    }
                }
            }
        }
        .confirmationDialog("Remove the imported Whoop data?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                BandStore.shared.removeImport()
                result = nil
                BandInsights.shared.refresh()
            }
        } message: { Text("Nights measured by your band stay.") }
    }

    private var pickButton: some View {
        Button {
            error = nil
            picking = true
        } label: {
            HStack(spacing: Spacing.xs) {
                if working { ProgressView() }
                Label(tr(working ? "Reading your export…" : result == nil ? "Choose the Whoop export" : "Import a newer export"),
                      systemImage: "square.and.arrow.down")
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// The import at a glance: three counts, then what they're used for.
    private func setupSummary(_ r: WhoopImport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(verbatim: tr("Whoop data imported")).homeCaps(12)
                Spacer()
                Image(systemName: "checkmark").font(.w(14, .bold)).foregroundStyle(Palette.recovery).accessibilityHidden(true)
            }
            HStack {
                count(r.days.count, "Days"); count(r.nights.count, "Nights"); count(r.workouts.count, "Workouts")
            }
            Text(verbatim: tr(baselineNote(r))).font(.w(13)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func count(_ n: Int, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: String(n).displayDigits).font(.wNum(34, .bold)).monospacedDigit().foregroundStyle(.wText)
            Text(verbatim: tr(title)).font(.w(13)).foregroundStyle(.wText2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func baselineNote(_ r: WhoopImport) -> String {
        r.nights.filter { $0.rmssd != nil && $0.restingHR != nil }.count >= 3
            ? "Your recent nights set your starting baseline, so recovery works from your first night with the band."
            : "Not enough nights with HRV and resting heart rate to set a baseline yet."
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            step(1, "In the Whoop app, find Data Export in the app settings and request your data.")
            step(2, "Whoop emails you a ZIP file. Save it to Files.")
            step(3, "Choose that ZIP here. Wateen reads it on this iPhone; nothing is sent anywhere.")
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(verbatim: String(n).displayDigits).font(.w(.footnote, .bold)).foregroundStyle(Palette.onInk)
                .frame(width: 22, height: 22).background(Palette.ink, in: Circle())
            Text(tr(text)).font(.w(.subheadline)).foregroundStyle(.wText).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func summary(_ r: WhoopImport) -> some View {
        let nights = r.nights
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            Label("Whoop data imported", systemImage: "checkmark.circle.fill")
                .font(.w(.subheadline, .semibold)).foregroundStyle(Palette.recovery)
            if let a = r.first, let b = r.last {
                Text(tr("%lld days from %@ to %@, %lld nights and %lld workouts.", r.days.count, a.wDate, b.wDate, nights.count, r.workouts.count))
                    .font(.w(.footnote)).foregroundStyle(.wText2)
            }
            Text(tr(baselineNote(r)))
                .font(.w(.footnote)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Settings > Import from Whoop.
struct WhoopImportView: View {
    var body: some View { bodyCore.featureIntro(.ix) }

    @ViewBuilder private var bodyCore: some View {
        Screen(title: "Import from Whoop", glow: .sleep) {
            Text("Bring your history from the Whoop app: recovery, sleep, HRV, resting heart rate, strain and workouts. Imported data is marked as Whoop's, and Wateen uses it as your starting baseline.")
                .font(.w(.footnote, .semibold)).foregroundStyle(.wText2)
                .padding(.top, -Spacing.xs)
            Card { WhoopImportPanel() }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
