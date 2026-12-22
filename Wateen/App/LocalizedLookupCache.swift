import Foundation
import ObjectiveC

/// Keeps translated text in memory.
///
/// Wateen shows its own language, not the iPhone's, so SwiftUI looks up every `Text`
/// for that language by name. iOS doesn't keep those lookups: each one opened the
/// translation file again and read the whole table, on the main thread, for every label
/// on screen. The text in the app's files never changes while it
/// runs, so the first answer for a key, table and language is kept and given again.
enum LocalizedLookupCache {
    private struct Key: Hashable {
        let bundle: String
        let key: String
        let value: String
        let table: String
        let localization: String
    }

    private static let lock = NSLock()
    private static var store: [Key: AnyObject] = [:]
    private static var installed = false
    private static let appPath = Bundle.main.bundlePath

    /// The lookups by language that iOS doesn't keep (NSBundle).
    private static let selectors = [
        "localizedAttributedStringForKey:value:table:localization:",
        "localizedStringForKey:value:table:localization:",
        "localizedAttributedStringForKey:value:table:localizations:",
        "localizedStringForKey:value:table:localizations:",
    ]

    /// Selectors that were found and now go through the cache (for the profile check).
    private(set) static var active: [String] = []

    static func install() {
        lock.lock(); defer { lock.unlock() }
        guard !installed else { return }
        installed = true
        for name in selectors {
            let sel = NSSelectorFromString(name)
            guard let method = class_getInstanceMethod(Bundle.self, sel),
                  method_getNumberOfArguments(method) == 6 else { continue }
            // Four object arguments and an object result, as the cache's block expects.
            guard let types = method_getTypeEncoding(method).map({ String(cString: $0) }),
                  types.filter({ $0 == "@" }).count == 6 else { continue }
            typealias Lookup = @convention(c) (AnyObject, Selector, AnyObject?, AnyObject?, AnyObject?, AnyObject?) -> AnyObject?
            let original = unsafeBitCast(method_getImplementation(method), to: Lookup.self)
            let cached: @convention(block) (AnyObject, AnyObject?, AnyObject?, AnyObject?, AnyObject?) -> AnyObject? = {
                bundle, key, value, table, localization in
                // Only Wateen's own text. iOS's (such as the names it reads out for icons) is
                // left as it was: keeping those changed which language some of them came in.
                guard let path = (bundle as? Bundle)?.bundlePath, path.hasPrefix(appPath) else {
                    return original(bundle, sel, key, value, table, localization)
                }
                let k = Key(bundle: path, key: text(key), value: text(value),
                            table: text(table), localization: text(localization))
                lock.lock()
                if let hit = store[k] { lock.unlock(); return hit }
                lock.unlock()
                let result = original(bundle, sel, key, value, table, localization)
                if let result {
                    // Keep an unchangeable copy, in case a caller edits what it was given.
                    let keep: AnyObject = (result as? NSMutableAttributedString)?.copy() as AnyObject? ?? result
                    lock.lock()
                    // Text built from changing values has its own keys; keep the store bounded.
                    if store.count > 20_000 { store.removeAll() }
                    store[k] = keep
                    lock.unlock()
                }
                return result
            }
            method_setImplementation(method, imp_implementationWithBlock(cached))
            active.append(name)
        }
    }

    private static func text(_ object: AnyObject?) -> String {
        guard let object else { return "\u{0}" }
        if let s = object as? String { return s }
        if let a = object as? [String] { return a.joined(separator: "\u{1}") }
        return String(describing: object)
    }
}
