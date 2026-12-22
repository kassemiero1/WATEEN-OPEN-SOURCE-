import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One model from an OpenAI-compatible `GET {base}/models` list (OpenRouter
/// adds names, pricing and input types).
public struct AIModelInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let free: Bool
    public let images: Bool

    /// Only models that answer on /chat/completions: no decision, embedding,
    /// reranking, moderation, speech or image-generation models.
    public static func isChat(id: String, name: String) -> Bool {
        let text = (id + " " + name).lowercased()
        let excluded = ["decision", "decider", "embed", "rerank", "moderation", "guard", "tts", "voice",
                        "whisper", "transcri", "speech", "audio", "image-gen", "dall-e", "imagen", "flux", "stable-diffusion"]
        return !excluded.contains { text.contains($0) }
    }

    public static func parseList(_ data: Data) -> [AIModelInfo] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["data"] as? [[String: Any]] else { return [] }
        return list.compactMap { m in
            guard let id = m["id"] as? String else { return nil }
            let pricing = m["pricing"] as? [String: Any]
            func zero(_ k: String) -> Bool { (pricing?[k] as? String).flatMap(Double.init) == 0 }
            let inputs = (m["architecture"] as? [String: Any])?["input_modalities"] as? [String] ?? []
            let outputs = (m["architecture"] as? [String: Any])?["output_modalities"] as? [String] ?? ["text"]
            guard outputs.contains("text"), isChat(id: id, name: m["name"] as? String ?? "") else { return nil }
            return AIModelInfo(id: id, name: m["name"] as? String ?? id,
                               free: id.hasSuffix(":free") || (zero("prompt") && zero("completion")),
                               images: inputs.contains("image"))
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

extension AIClient {
    /// Models offered at an OpenAI-compatible address (OpenRouter's list is public).
    public static func listModels(baseURL: String, apiKey: String, session: URLSession = .shared) async throws -> [AIModelInfo] {
        let base = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: base + "/models"), url.scheme?.hasPrefix("http") == true else { throw AIError.badURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode >= 400 {
            throw AIError.http(http.statusCode, errorMessage(from: data))
        }
        return AIModelInfo.parseList(data)
    }
}
