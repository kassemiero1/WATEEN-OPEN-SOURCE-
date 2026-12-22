import Foundation
import Security
import SwiftData
import UIKit

/// Keeps your own Wateen connector (a free Cloudflare Worker, see connector/
/// in the repo) up to date, so Claude can read your data during any chat.
/// The phone sends the last 90 days to the server, protected by a private key
/// that only this iPhone and your server know.
enum ClaudeConnector {
    static let serverKey = "claude.connector.server"
    static let autoKey = "claude.connector.auto"
    static let lastSyncKey = "claude.connector.lastSync"
    private static let keychainAccount = "claude-connector"
    static let syncDays = 90
    static let guideURL = URL(string: "https://github.com/kassemiero1/WATEEN-OPEN-SOURCE-/blob/main/connector/README.md")!

    enum SyncError: LocalizedError {
        case noServer, badReply(Int), unreachable(String)
        var errorDescription: String? {
            switch self {
            case .noServer: tr("Add your server address first.")
            case .badReply(401): tr("The server didn't accept the key. Check that WATEEN_KEY on Cloudflare matches the key here.")
            case .badReply(let code): tr("The server answered with an error (%lld). Check the setup steps.", code)
            case .unreachable(let why): tr("Couldn't reach the server: %@", why)
            }
        }
    }

    /// The server address, like https://wateen.yourname.workers.dev
    static var server: URL? {
        var raw = (UserDefaults.standard.string(forKey: serverKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if !raw.lowercased().hasPrefix("http") { raw = "https://" + raw }
        while raw.hasSuffix("/") { raw.removeLast() }
        guard let url = URL(string: raw), url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    static var isSetUp: Bool { server != nil }
    static var autoSync: Bool { UserDefaults.standard.object(forKey: autoKey) as? Bool ?? true }

    static var lastSync: Date? {
        let t = UserDefaults.standard.double(forKey: lastSyncKey)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    /// The private key, made on first use. Kept in the Keychain on this iPhone only.
    static var key: String {
        if let k = Keychain.get(keychainAccount), !k.isEmpty { return k }
        let k = newKey()
        Keychain.set(k, for: keychainAccount)
        return k
    }

    static func replaceKey() {
        Keychain.set(newKey(), for: keychainAccount)
        UserDefaults.standard.removeObject(forKey: lastSyncKey)
    }

    private static func newKey() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// The address you add in Claude > Settings > Connectors.
    static var connectorLink: String? { server.map { $0.absoluteString + "/mcp/" + key } }

    // MARK: Sync

    /// Sends the last 90 days now.
    @MainActor static func sync(context: ModelContext) async throws {
        guard let server else { throw SyncError.noServer }
        let payload = ClaudeExport.payload(context: context, days: syncDays)
        var request = URLRequest(url: server.appendingPathComponent("sync"))
        request.httpMethod = "PUT"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(payload)
        try await send(request)
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: lastSyncKey)
    }

    /// Deletes everything Wateen stored on your server.
    @MainActor static func deleteFromServer() async throws {
        guard let server else { throw SyncError.noServer }
        var request = URLRequest(url: server.appendingPathComponent("sync"))
        request.httpMethod = "DELETE"
        request.timeoutInterval = 30
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        try await send(request)
        UserDefaults.standard.removeObject(forKey: lastSyncKey)
    }

    private static func send(_ request: URLRequest) async throws {
        let response: URLResponse
        do { (_, response) = try await URLSession.shared.data(for: request) }
        catch { throw SyncError.unreachable(error.localizedDescription) }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw SyncError.badReply(code) }
    }

    @MainActor private static var running = false

    /// Quiet automatic sync: at most every `minutes`, only when set up and on.
    /// Errors are ignored here; Settings shows them on "Sync now".
    @MainActor static func syncIfDue(context: ModelContext, minutes: Double = 30) {
        guard isSetUp, autoSync, !running, !DemoMode.isOn else { return }
        if let last = lastSync, Date.now.timeIntervalSince(last) < minutes * 60 { return }
        running = true
        // Finish the upload even if you leave the app right away.
        let task = UIApplication.shared.beginBackgroundTask(withName: "Claude sync")
        Task { @MainActor in
            try? await sync(context: context)
            running = false
            if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
        }
    }
}
