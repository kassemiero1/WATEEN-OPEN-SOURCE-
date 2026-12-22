import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - Bring-your-own AI
//
// Wateen has no server. The person pastes their own API key (stored in the
// iPhone Keychain by the app) and requests go straight from the phone to the
// provider. Three native APIs plus any OpenAI-compatible endpoint (OpenRouter,
// Groq, DeepSeek, a local server...).

public enum AIProvider: String, CaseIterable, Identifiable, Sendable, Codable {
    case anthropic, openAI, gemini, compatible
    public var id: Self { self }

    public var title: String {
        switch self {
        case .anthropic: "Claude"
        case .openAI: "ChatGPT"
        case .gemini: "Gemini"
        case .compatible: "Other"
        }
    }
    public var company: String {
        switch self {
        case .anthropic: "Anthropic"
        case .openAI: "OpenAI"
        case .gemini: "Google"
        case .compatible: "OpenAI-compatible API"
        }
    }
    /// Where to create a key.
    public var keyURL: URL? {
        switch self {
        case .anthropic: URL(string: "https://console.anthropic.com/settings/keys")
        case .openAI: URL(string: "https://platform.openai.com/api-keys")
        case .gemini: URL(string: "https://aistudio.google.com/app/apikey")
        case .compatible: nil
        }
    }
    public var keyPrefixHint: String {
        switch self {
        case .anthropic: "sk-ant-…"
        case .openAI: "sk-…"
        case .gemini: "AIza…"
        case .compatible: "API key"
        }
    }
    public var models: [String] {
        switch self {
        case .anthropic: ["claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5"]
        case .openAI: ["gpt-5", "gpt-5-mini"]
        case .gemini: ["gemini-2.5-pro", "gemini-2.5-flash"]
        case .compatible: []
        }
    }
    public var defaultModel: String { models.first ?? "" }
    public var supportsImages: Bool { true }
}

public struct AIConfig: Sendable, Equatable {
    public var provider: AIProvider
    public var apiKey: String
    public var model: String
    /// Only for .compatible, e.g. https://openrouter.ai/api/v1
    public var baseURL: String

    public init(provider: AIProvider, apiKey: String, model: String, baseURL: String = "") {
        self.provider = provider; self.apiKey = apiKey; self.model = model; self.baseURL = baseURL
    }
}

public struct AIMessage: Sendable, Equatable, Codable, Identifiable {
    public enum Role: String, Sendable, Codable { case user, assistant }
    public var id = UUID()
    public var role: Role
    public var text: String
    /// JPEG bytes, user messages only.
    public var image: Data?

    public init(role: Role, text: String, image: Data? = nil) {
        self.role = role; self.text = text; self.image = image
    }
}

public enum AIError: LocalizedError, Equatable {
    case notConfigured
    case badURL
    case http(Int, String)
    case refused
    case emptyReply
    /// The model used its whole allowance (thinking included) before writing an answer.
    case ranOutOfRoom

    public var errorDescription: String? {
        switch self {
        case .notConfigured: "No AI connected. Add one in Settings."
        case .badURL: "That address doesn't look right."
        case .http(401, _), .http(403, _): "The key was rejected. Check it and try again."
        case .http(429, _): "The provider says you've hit a limit or are out of credit."
        case .http(let code, let message) where message.contains("chat/completions"):
            "That model can't chat (\(code)). Pick a chat model instead, for example with Browse models."
        case .http(let code, let message): "The provider returned an error (\(code)). \(message)"
        case .refused: "The model declined to answer that."
        case .emptyReply: "The provider sent back an empty answer."
        case .ranOutOfRoom: "The model ran out of room before it finished. Try again, or pick a faster model in Settings > AI."
        }
    }
}

public struct AIClient: Sendable {
    public let config: AIConfig
    public init(config: AIConfig) { self.config = config }

    /// One request, whole answer back (no streaming).
    public func complete(system: String, messages: [AIMessage], maxTokens: Int = 8000, effort: String = "medium", session: URLSession = .shared) async throws -> String {
        guard !config.apiKey.isEmpty else { throw AIError.notConfigured }
        let request = try makeRequest(system: system, messages: messages, maxTokens: maxTokens, effort: effort)
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw AIError.http(status, AIClient.errorMessage(from: data))
        }
        return try AIClient.parseReply(provider: config.provider, data: data)
    }

    /// One request, the answer arriving piece by piece: each element is the next bit of
    /// text. Ends normally when the model is done; throws the same errors as `complete`.
    public func stream(system: String, messages: [AIMessage], maxTokens: Int = 16000, effort: String = "medium",
                       session: URLSession = .shared) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard !config.apiKey.isEmpty else { throw AIError.notConfigured }
                    #if canImport(FoundationNetworking)
                    // No byte streams here: hand over the whole answer at once.
                    continuation.yield(try await complete(system: system, messages: messages, maxTokens: maxTokens, effort: effort, session: session))
                    #else
                    let request = try makeRequest(system: system, messages: messages, maxTokens: maxTokens, effort: effort, stream: true)
                    let (bytes, response) = try await session.bytes(for: request)
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard (200..<300).contains(status) else {
                        var body = Data()
                        for try await b in bytes { body.append(b); if body.count > 64_000 { break } }
                        throw AIError.http(status, AIClient.errorMessage(from: body))
                    }
                    var parser = AIStreamParser(provider: config.provider)
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        if let piece = try parser.feed(line), !piece.isEmpty { continuation.yield(piece) }
                    }
                    try parser.finish()
                    #endif
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Request building (pure, tested)

    public func makeRequest(system: String, messages: [AIMessage], maxTokens: Int, effort: String = "medium", stream: Bool = false) throws -> URLRequest {
        var body: [String: Any]
        var request: URLRequest
        switch config.provider {
        case .anthropic:
            request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
            request.setValue(config.apiKey, forHTTPHeaderField: "x-api-key")
            request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body = [
                "model": config.model,
                "max_tokens": maxTokens,
                "system": system,
                "fallbacks": "default",
                "output_config": ["effort": effort],
                "messages": messages.map { m -> [String: Any] in
                    var content: [[String: Any]] = []
                    if let image = m.image {
                        content.append(["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": image.base64EncodedString()]])
                    }
                    content.append(["type": "text", "text": m.text])
                    return ["role": m.role.rawValue, "content": content]
                },
            ]
        case .openAI, .compatible:
            let base = config.provider == .openAI ? "https://api.openai.com/v1" : config.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            guard let url = URL(string: base + "/chat/completions"), url.scheme?.hasPrefix("http") == true else { throw AIError.badURL }
            request = URLRequest(url: url)
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
            var list: [[String: Any]] = [["role": "system", "content": system]]
            for m in messages {
                if let image = m.image {
                    list.append(["role": m.role.rawValue, "content": [
                        ["type": "text", "text": m.text],
                        ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + image.base64EncodedString()]],
                    ]])
                } else {
                    list.append(["role": m.role.rawValue, "content": m.text])
                }
            }
            body = ["model": config.model, "messages": list]
            body[config.provider == .openAI ? "max_completion_tokens" : "max_tokens"] = maxTokens
        case .gemini:
            let model = config.model.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? config.model
            let method = stream ? "streamGenerateContent?alt=sse" : "generateContent"
            guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):\(method)") else { throw AIError.badURL }
            request = URLRequest(url: url)
            request.setValue(config.apiKey, forHTTPHeaderField: "x-goog-api-key")
            body = [
                "systemInstruction": ["parts": [["text": system]]],
                "contents": messages.map { m -> [String: Any] in
                    var parts: [[String: Any]] = []
                    if let image = m.image { parts.append(["inline_data": ["mime_type": "image/jpeg", "data": image.base64EncodedString()]]) }
                    parts.append(["text": m.text])
                    return ["role": m.role == .user ? "user" : "model", "parts": parts]
                },
                "generationConfig": ["maxOutputTokens": maxTokens],
            ]
        }
        if stream && config.provider != .gemini { body["stream"] = true }
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.timeoutInterval = 120
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    // MARK: Response parsing (pure, tested)

    public static func parseReply(provider: AIProvider, data: Data) throws -> String {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw AIError.emptyReply }
        var text: String?
        var cutOff = false
        switch provider {
        case .anthropic:
            if root["stop_reason"] as? String == "refusal" { throw AIError.refused }
            cutOff = root["stop_reason"] as? String == "max_tokens"
            let blocks = root["content"] as? [[String: Any]] ?? []
            text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
        case .openAI, .compatible:
            let choice = (root["choices"] as? [[String: Any]])?.first
            cutOff = choice?["finish_reason"] as? String == "length"
            text = (choice?["message"] as? [String: Any])?["content"] as? String
        case .gemini:
            let cand = (root["candidates"] as? [[String: Any]])?.first
            cutOff = cand?["finishReason"] as? String == "MAX_TOKENS"
            let parts = (cand?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
            text = parts.compactMap { $0["text"] as? String }.joined()
        }
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw cutOff ? AIError.ranOutOfRoom : AIError.emptyReply
        }
        return text
    }

    static func errorMessage(from data: Data) -> String {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "" }
        if let e = root["error"] as? [String: Any], let m = e["message"] as? String { return m }
        return ""
    }
}

/// Reads a provider's server-sent events line by line and gives back the text in them
/// (pure, tested). Anthropic: text_delta events; OpenAI and compatible: choices[0].delta;
/// Gemini: each event is a small generateContent answer.
public struct AIStreamParser: Sendable {
    public let provider: AIProvider
    public private(set) var text = ""
    private var stop: String?

    public init(provider: AIProvider) { self.provider = provider }

    /// One line of the stream; returns the new text it carries, if any.
    public mutating func feed(_ line: String) throws -> String? {
        let line = line.trimmingCharacters(in: .whitespaces)
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        guard payload != "[DONE]", let data = payload.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let e = root["error"] as? [String: Any] {
            throw AIError.http((e["code"] as? Int) ?? 0, (e["message"] as? String) ?? "")
        }
        var piece: String?
        switch provider {
        case .anthropic:
            switch root["type"] as? String {
            case "content_block_delta":
                let delta = root["delta"] as? [String: Any]
                if delta?["type"] as? String == "text_delta" { piece = delta?["text"] as? String }
            case "message_delta":
                if let r = (root["delta"] as? [String: Any])?["stop_reason"] as? String { stop = r }
            default: break
            }
        case .openAI, .compatible:
            let choice = (root["choices"] as? [[String: Any]])?.first
            piece = (choice?["delta"] as? [String: Any])?["content"] as? String
            if let r = choice?["finish_reason"] as? String { stop = r }
        case .gemini:
            let cand = (root["candidates"] as? [[String: Any]])?.first
            let parts = (cand?["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
            // Thought summaries are marked "thought": true; only the answer is shown.
            piece = parts.filter { ($0["thought"] as? Bool) != true }.compactMap { $0["text"] as? String }.joined()
            if let r = cand?["finishReason"] as? String { stop = r }
        }
        if let piece { text += piece }
        return piece
    }

    /// The stream ended: throws when nothing usable came.
    public func finish() throws {
        if stop == "refusal" && text.isEmpty { throw AIError.refused }
        guard text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        throw ["max_tokens", "length", "MAX_TOKENS"].contains(stop ?? "") ? AIError.ranOutOfRoom : AIError.emptyReply
    }
}

// MARK: - Meal estimates from text or a photo

public struct MealEstimate: Sendable, Equatable, Codable {
    public var name: String
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double
    public var note: String?

    public static let instructions = """
    You estimate the nutrition of a meal for a food log. The person lives in Saudi Arabia, so expect Saudi, Gulf and Arabic dishes and Arabic names, and typical local portion sizes. Use metric units.
    Reply with ONLY one JSON object, no other text, in this shape:
    {"name": "short English name of the whole meal", "kcal": number, "protein": grams, "carbs": grams, "fat": grams, "note": "one short sentence on what you assumed, e.g. portion size"}
    Totals are for everything described or shown. If it isn't food, use kcal 0 and say so in note.
    """

    /// Pulls the first {...} JSON object out of a model reply.
    public static func parse(_ reply: String) -> MealEstimate? {
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"), start < end else { return nil }
        let json = String(reply[start...end])
        guard let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { return nil }
        func num(_ k: String) -> Double {
            if let d = obj[k] as? Double { return d }
            if let i = obj[k] as? Int { return Double(i) }
            // First number only: "450-600" is 450, not 450600.
            if let s = obj[k] as? String, let r = s.range(of: #"[0-9]+(\.[0-9]+)?"#, options: .regularExpression) { return Double(s[r]) ?? 0 }
            return 0
        }
        return MealEstimate(name: (obj["name"] as? String) ?? "Meal", kcal: num("kcal").rounded(),
                            protein: num("protein").rounded(), carbs: num("carbs").rounded(), fat: num("fat").rounded(),
                            note: obj["note"] as? String)
    }
}
