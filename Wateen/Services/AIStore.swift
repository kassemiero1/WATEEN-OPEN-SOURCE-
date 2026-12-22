import Foundation
import WateenCore

/// The person's own AI connection. Provider, model and address live in
/// UserDefaults; the key lives only in the Keychain (one per provider).
enum AIStore {
    static var provider: AIProvider {
        get { AIProvider(rawValue: UserDefaults.standard.string(forKey: SettingsKey.aiProvider) ?? "") ?? .anthropic }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: SettingsKey.aiProvider) }
    }

    static func key(for provider: AIProvider) -> String { Keychain.get(provider.rawValue) ?? "" }
    static func setKey(_ key: String, for provider: AIProvider) {
        Keychain.set(key.trimmingCharacters(in: .whitespacesAndNewlines), for: provider.rawValue)
    }

    static func model(for provider: AIProvider) -> String {
        let saved = UserDefaults.standard.string(forKey: SettingsKey.aiModel + "." + provider.rawValue) ?? ""
        return saved.isEmpty ? provider.defaultModel : saved
    }
    static func setModel(_ model: String, for provider: AIProvider) {
        UserDefaults.standard.set(model.trimmingCharacters(in: .whitespaces), forKey: SettingsKey.aiModel + "." + provider.rawValue)
    }

    static var baseURL: String {
        get { UserDefaults.standard.string(forKey: SettingsKey.aiBaseURL) ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespaces), forKey: SettingsKey.aiBaseURL) }
    }

    static func config(for provider: AIProvider) -> AIConfig {
        AIConfig(provider: provider, apiKey: key(for: provider), model: model(for: provider), baseURL: baseURL)
    }

    /// The active client, or nil when nothing is connected.
    static var client: AIClient? {
        guard UserDefaults.standard.bool(forKey: SettingsKey.aiConnected) else { return nil }
        let c = config(for: provider)
        return c.apiKey.isEmpty || c.model.isEmpty ? nil : AIClient(config: c)
    }

    /// Sends a one-line message to check the key and model.
    static func test(_ config: AIConfig) async throws {
        _ = try await AIClient(config: config).complete(system: "Reply with the single word OK.",
                                                        messages: [AIMessage(role: .user, text: "Test")],
                                                        maxTokens: 4000, effort: "low")
    }
}

/// AI errors in the app's language (WateenCore's messages are English only).
func aiErrorText(_ error: Error) -> String {
    if let u = error as? URLError {
        switch u.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
            return tr("No internet connection. Connect to Wi-Fi and try again.")
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return tr("Couldn't reach the AI provider. Check the address and your connection.")
        default: break
        }
    }
    guard let e = error as? AIError else { return error.localizedDescription }
    switch e {
    case .notConfigured: return tr("No AI connected. Add one in Settings.")
    case .badURL: return tr("That address doesn't look right.")
    case .http(401, _), .http(403, _): return tr("The key was rejected. Check it and try again.")
    case .http(429, _): return tr("The provider says you've hit a limit or are out of credit.")
    case .http(let code, let message) where message.contains("chat/completions"):
        return tr("That model can't chat (%lld). Pick a chat model instead, for example with Browse models.", code)
    case .http(let code, let message): return tr("The provider returned an error (%lld).", code) + " " + message
    case .refused: return tr("The model declined to answer that.")
    case .emptyReply: return tr("The provider sent back an empty answer.")
    case .ranOutOfRoom: return tr("The model ran out of room before it finished. Try again, or pick a faster model in Settings > AI.")
    }
}

extension SleepNight {
    /// `qualityNote` in the app's language.
    var localizedQualityNote: String? {
        if let c = coverage, c < 0.7 {
            return tr("The band had a signal for only %lld %% of the night, so this night is not scored.", Int((c * 100).rounded()))
        }
        if let h = hrvCoverage, h < 0.25 {
            return tr("Too little beat-to-beat data for HRV (a loose fit, or movement), so this night is not scored.")
        }
        return nil
    }
}
