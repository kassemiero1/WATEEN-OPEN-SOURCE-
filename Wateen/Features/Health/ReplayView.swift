import SwiftUI
import UniformTypeIdentifiers
import WateenCore

/// Runs a recorded log (Wateen's own raw files, or a public hex capture)
/// through the decoders and shows what came out. Nothing is sent to a band and
/// nothing is saved.
struct ReplayView: View {
    @State private var picking = false
    @State private var result: ReplayResult?
    @State private var name = ""
    @State private var busy = false

    private var ownLogs: [URL] { BandStore.shared.files.filter { $0.lastPathComponent.hasPrefix("raw-") } }

    var body: some View {
        List {
            Section {
                Text("Plays a recorded log through the same decoders the app uses, to check them. Nothing is sent to the band, and nothing is saved.")
                    .font(.w(.footnote)).foregroundStyle(.wText2)
                Button { picking = true } label: { Label("Choose a log file", systemImage: "doc.badge.plus") }
            }
            if !ownLogs.isEmpty {
                Section("This iPhone's logs") {
                    ForEach(ownLogs, id: \.self) { url in
                        Button(url.lastPathComponent) { run(url) }
                    }
                }
            }
            if busy { Section { ProgressView("Replaying…") } }
            if let r = result {
                Section(name) {
                    ForEach(r.summary, id: \.self) { Text($0).font(.w(.footnote)).monospacedDigit() }
                    if let f = r.first, let l = r.last {
                        Text(tr("%@ to %@", f.wDateTime, l.wTime))
                            .font(.w(.footnote)).foregroundStyle(.wText2)
                    }
                }
            }
        }
        .navigationTitle("Replay a log")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data, .plainText, .text]) { res in
            if case .success(let url) = res { run(url) }
        }
    }

    private func run(_ url: URL) {
        busy = true; result = nil; name = url.lastPathComponent
        Task.detached(priority: .userInitiated) {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = (try? Data(contentsOf: url)) ?? Data()
            let r = Replay.run(data)
            await MainActor.run { result = r; busy = false }
        }
    }
}
