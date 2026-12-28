import SwiftUI
import WateenCore

// MARK: - Connect your own AI
//
// Used in setup (optional) and in Settings > AI. Pick a provider, paste a key,
// pick a model, then "Test and connect" sends one tiny request. The key goes to
// the Keychain; nothing passes through any Wateen server (there isn't one).

struct AIConnectPanel: View {
    /// Setup shows the same panel in its own look, as a card with a note under it.
    var setup = false
    @AppStorage(SettingsKey.aiConnected) private var connected = false
    @Environment(\.openURL) private var openURL

    @State private var provider: AIProvider = AIStore.provider
    @State private var key = AIStore.key(for: AIStore.provider)
    @State private var model = AIStore.model(for: AIStore.provider)
    @State private var baseURL = AIStore.baseURL
    @State private var testing = false
    @State private var status: Status?
    @State private var reveal = false
    @State private var showModels = false

    enum Status: Equatable { case ok, failed(String) }

    var body: some View {
        if setup {
            controls
                .setupCard()
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .strokeBorder(CategoryGradient.diagonal(CategoryGradient.ai), lineWidth: 1.5)
                }
            Text(privacy).setupNote()
        } else {
            controls
        }
    }

    private var privacy: String {
        tr("Your key is stored in this iPhone's Keychain and only sent to %@. Coach sends your logged numbers with each question; you pay the provider for what you use.", provider == .compatible ? tr("the address above") : provider.company)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            // Provider
            if setup {
                VStack(alignment: .leading, spacing: 11) {
                    Text(verbatim: tr("Provider")).homeCaps(12)
                    SetupChoices(options: AIProvider.allCases, selected: provider, title: { tr($0.title) }, pick: select)
                }
            } else { HStack(spacing: Spacing.xs) {
                ForEach(AIProvider.allCases) { p in
                    Button { select(p) } label: {
                        VStack(spacing: 4) {
                            Image(systemName: icon(p)).font(.w(.title3, .semibold))
                            Text(tr(p.title)).font(.w(.caption, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .foregroundStyle(provider == p ? Palette.onInk : Palette.textPrimary)
                        .background(provider == p ? Palette.ink : Palette.raised,
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(tr(p.title)), \(tr(p.company))")
                    .accessibilityAddTraits(provider == p ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: provider) }

            VStack(alignment: .leading, spacing: Spacing.s) {
                if provider == .compatible {
                    field("Address") {
                        TextField("https://openrouter.ai/api/v1", text: $baseURL)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                }
                field("API key") {
                    HStack {
                        Group {
                            if reveal { TextField(provider.keyPrefixHint, text: $key) }
                            else { SecureField(provider.keyPrefixHint, text: $key) }
                        }
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .font(.body.monospaced())
                        Button { reveal.toggle() } label: { Image(systemName: reveal ? "eye.slash" : "eye") }
                            .foregroundStyle(.wText2)
                            .accessibilityLabel(tr(reveal ? "Hide key" : "Show key"))
                    }
                }
                field("Model") {
                    HStack {
                        TextField(tr(provider == .compatible ? "e.g. openai/gpt-4o-mini" : "model name"), text: $model)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .font(.body.monospaced())
                        if !provider.models.isEmpty {
                            Menu {
                                ForEach(provider.models, id: \.self) { m in Button(m) { model = m } }
                            } label: { Image(systemName: "chevron.up.chevron.down") }
                            .foregroundStyle(.wText2)
                            .accessibilityLabel(tr("Choose a model"))
                        }
                    }
                }
            }

            if provider == .compatible {
                Button { showModels = true } label: {
                    Label("Browse models", systemImage: "list.bullet.rectangle")
                        .font(.w(.footnote, .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.wBrand)
                .sheet(isPresented: $showModels) {
                    ModelBrowser(baseURL: baseURL.isEmpty ? "https://openrouter.ai/api/v1" : baseURL, apiKey: key) { picked in
                        model = picked
                        if baseURL.isEmpty { baseURL = "https://openrouter.ai/api/v1" }
                        status = nil
                    }
                }
            }

            if let url = provider.keyURL {
                Button { openURL(url) } label: {
                    Label(tr("Get an API key from %@", provider.company), systemImage: "arrow.up.right.square")
                        .font(.w(.footnote, .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.wBrand)
            }

            if setup {
                testButton.buttonStyle(SetupButtonStyle(filled: false, height: 46)).disabled(testing)
            } else {
                testButton.buttonStyle(.wPrimary).disabled(testing)
            }

            Group {
                switch status {
                case .ok:
                    Label(tr("Connected to %@. Coach and AI meal logging are on.", tr(provider.title)), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Palette.recovery)
                case .failed(let message):
                    Label(tr(message), systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.alert)
                case nil:
                    if connected {
                        Label(tr("Connected to %@ · %@", tr(AIStore.provider.title), AIStore.model(for: AIStore.provider)), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Palette.recovery)
                    }
                }
            }
            .font(.w(.footnote, .semibold))
            .transition(.opacity)

            if connected {
                Button("Unlink", role: .destructive) {
                    // Unlink the provider in use, even if another tile is selected.
                    AIStore.setKey("", for: AIStore.provider)
                    if provider == AIStore.provider { key = "" }
                    connected = false
                    status = nil
                }
                .font(.w(.footnote, .semibold))
            }

            if !setup {
                Text(privacy)
                    .font(.w(.caption)).foregroundStyle(.wText3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(.snappy, value: status)
        .animation(.snappy, value: provider)
    }

    private var testButton: some View {
        Button { Task { await test() } } label: {
            HStack {
                if testing { ProgressView().tint(setup ? Palette.textPrimary : Palette.onInk) }
                Text(tr(testing ? "Testing…" : (connected && status == nil ? "Test again" : "Test and connect")))
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func field<C: View>(_ label: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: setup ? 9 : 4) {
            if setup { Text(verbatim: tr(label)).homeCaps(12) } else { Text(tr(label)).capsLabel() }
            content()
                .padding(.horizontal, Spacing.s)
                .frame(minHeight: 44)
                .background(setup ? SetupLook.well : Palette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func icon(_ p: AIProvider) -> String {
        switch p {
        case .anthropic: "sparkle"
        case .openAI: "bubble.left.and.bubble.right.fill"
        case .gemini: "diamond.fill"
        case .compatible: "server.rack"
        }
    }

    private func select(_ p: AIProvider) {
        provider = p
        key = AIStore.key(for: p)
        model = AIStore.model(for: p)
        status = nil
    }

    private func test() async {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if provider == .compatible && baseURL.trimmingCharacters(in: .whitespaces).isEmpty {
            baseURL = "https://openrouter.ai/api/v1"
        }
        // Say what's missing instead of doing nothing.
        if key.trimmingCharacters(in: .whitespaces).isEmpty {
            status = .failed("Paste your API key first."); return
        }
        if model.trimmingCharacters(in: .whitespaces).isEmpty {
            status = .failed(provider == .compatible
                             ? "Type a model name. On OpenRouter it looks like openai/gpt-4o-mini (copy it from the model's page)."
                             : "Choose a model."); return
        }
        status = nil
        testing = true
        defer { testing = false }
        let config = AIConfig(provider: provider, apiKey: key.trimmingCharacters(in: .whitespacesAndNewlines),
                              model: model.trimmingCharacters(in: .whitespaces), baseURL: baseURL)
        do {
            try await AIStore.test(config)
            AIStore.provider = provider
            AIStore.setKey(config.apiKey, for: provider)
            AIStore.setModel(config.model, for: provider)
            AIStore.baseURL = baseURL
            connected = true
            status = .ok
        } catch {
            status = .failed(aiErrorText(error))
        }
    }
}

/// Searchable list of the models at an OpenAI-compatible address.
struct ModelBrowser: View {
    let baseURL: String
    let apiKey: String
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var models: [AIModelInfo] = []
    @State private var loading = true
    @State private var error: String?
    @State private var search = ""
    @State private var freeOnly = true
    @State private var imagesOnly = true

    private var shown: [AIModelInfo] {
        let list = models.filter { m in
            (!freeOnly || m.free) && (!imagesOnly || m.images)
                && (search.isEmpty || m.name.localizedCaseInsensitiveContains(search) || m.id.localizedCaseInsensitiveContains(search))
        }
        // Stable: Arabic-capable families first, otherwise the provider's order.
        return list.enumerated().sorted { a, b in
            let x = Self.goodAtArabic(a.element.id), y = Self.goodAtArabic(b.element.id)
            return x != y ? x : a.offset < b.offset
        }.map { $0.element }
    }

    /// Model families known to write Arabic well (a rule of thumb, not a test).
    static func goodAtArabic(_ id: String) -> Bool {
        let s = id.lowercased()
        return ["anthropic/", "openai/", "google/gemini", "google/gemma-3", "qwen/qwen3", "qwen/qwen-2.5-72", "deepseek/",
                "meta-llama/llama-4", "meta-llama/llama-3.3", "mistralai/mistral-large", "mistralai/mistral-medium", "mistralai/mistral-saba",
                "cohere/command-a", "cohere/command-r", "jais", "allam", "fanar"].contains { s.contains($0) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Free only", isOn: $freeOnly)
                    Toggle("Reads photos (for meal logging)", isOn: $imagesOnly)
                }
                Section {
                    if loading {
                        HStack { ProgressView(); Text("Loading models…").foregroundStyle(.wText2) }
                    } else if let error {
                        Text(tr(error)).foregroundStyle(Palette.alert)
                    } else if shown.isEmpty {
                        Text("No models match.").foregroundStyle(.wText2)
                    }
                    ForEach(shown) { m in
                        Button {
                            onPick(m.id)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(m.name).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                                    if Self.goodAtArabic(m.id) {
                                        Text("Good at Arabic").font(.w(.caption2, .semibold)).foregroundStyle(Palette.recovery)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Palette.recovery.opacity(0.15), in: Capsule())
                                    }
                                }
                                Text(m.id).font(.caption.monospaced()).foregroundStyle(.wText2)
                            }
                        }
                    }
                } footer: {
                    if !loading && error == nil { Text(tr("%lld of %lld models. Free models have daily limits.", shown.count, models.count)) }
                }
            }
            .searchable(text: $search, prompt: "Search models")
            .navigationTitle("Models")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task {
                do {
                    models = try await AIClient.listModels(baseURL: baseURL, apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                    if models.isEmpty { error = "That address didn't return a model list." }
                } catch {
                    self.error = aiErrorText(error)
                }
                loading = false
            }
        }
    }
}

/// Settings > AI.
struct AISettingsView: View {
    var body: some View {
        Screen(title: "AI", glow: .coach) {
            Text("Bring your own AI. Wateen works with Claude, ChatGPT, Gemini, or any OpenAI-compatible service.")
                .font(.w(.footnote, .semibold)).foregroundStyle(.wText2)
                .padding(.top, -Spacing.xs)
            Card { AIConnectPanel() }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
