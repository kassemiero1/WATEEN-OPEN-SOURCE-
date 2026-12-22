import Foundation

/// The shared App Group between the app and the widget. Sideloading tools
/// (iLoader with a free Apple ID) re-register it under a new name, such as
/// "group.com.wateen.app.ABCDE12345", so the real name is read from the
/// provisioning profile embedded in this bundle, falling back to the default.
public enum AppGroup {
    public static let base = "group.com.wateen.app"

    public static let identifier: String = {
        let url = Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")
        guard let data = try? Data(contentsOf: url) else { return base }
        return pick(from: groups(fromProvision: data)) ?? base
    }()

    /// App groups listed in a provisioning profile's Entitlements.
    public static func groups(fromProvision data: Data) -> [String] {
        // The profile is CMS-signed; the plist sits inside as plain XML.
        let text = String(decoding: data, as: UTF8.self)
        guard let start = text.range(of: "<?xml"), let end = text.range(of: "</plist>", range: start.upperBound..<text.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: Data(text[start.lowerBound..<end.upperBound].utf8), format: nil) as? [String: Any],
              let ent = plist["Entitlements"] as? [String: Any] else { return [] }
        return ent["com.apple.security.application-groups"] as? [String] ?? []
    }

    /// Our group: the exact default name, or one that starts with it.
    public static func pick(from groups: [String]) -> String? {
        if groups.contains(base) { return base }
        return groups.first { $0.hasPrefix(base) } ?? groups.first { $0.contains("wateen") }
    }
}
