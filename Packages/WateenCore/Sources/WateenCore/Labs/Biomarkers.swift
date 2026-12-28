import Foundation

/// A blood test Wateen knows by name. Only the name: whether a value is in range is always
/// the lab's own range, never one of Wateen's.
public struct Biomarker: Identifiable, Hashable, Sendable {
    /// Untranslated.
    public let name: String
    public let group: BiomarkerGroup
    /// Every way a lab may write it, as `key` leaves it.
    let keys: Set<String>
    public var id: String { name }

    init(_ name: String, _ group: BiomarkerGroup, _ also: [String] = []) {
        self.name = name; self.group = group
        var k = Set(also.map(Self.key))
        k.insert(Self.key(name))
        if let (base, inner) = Self.split(name) { k.insert(Self.key(base)); k.insert(Self.key(inner)) }
        keys = k
    }

    /// The test a lab's own name means, if it's one of ours.
    public static func matching(_ name: String, unit: String = "") -> Biomarker? {
        var tries = [key(name)]
        // "Bilirubin (direct)" isn't "Bilirubin", so a word like that in brackets stays part of the name.
        if let (base, inner) = split(name), key(inner).split(separator: " ").allSatisfy({ !kinds.contains(String($0)) }) { tries += [key(base), key(inner)] }
        for t in tries where !t.isEmpty {
            // White cells come as a count and as a share under the same name; the unit tells them apart.
            if unit.trimmingCharacters(in: .whitespaces) == "%", let b = byKey[t + " percent"] { return b }
            if let b = byKey[t] { return b }
        }
        return nil
    }

    /// Whether typed text is part of any of its names.
    public func matches(_ query: String) -> Bool {
        let q = Self.key(query)
        return !q.isEmpty && keys.contains { $0.contains(q) }
    }

    private static let kinds: Set<String> = ["free", "direct", "indirect", "conjugated", "unconjugated", "total", "ratio", "urine", "percent", "absolute", "ionized", "ionised", "reverse", "corrected", "random", "small", "large", "medium"]
    private static let byKey: [String: Biomarker] = {
        var map: [String: Biomarker] = [:]
        for b in all { for k in b.keys where map[k] == nil { map[k] = b } }
        // A test's own full name always wins over another one's short form.
        for b in all { map[key(b.name)] = b }
        return map
    }()

    /// Lower case, without accents or marks, single spaces: "HDL-C" and "hdl c" are the same.
    static func key(_ s: String) -> String {
        s.replacingOccurrences(of: "%", with: " percent ").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: " ")
    }

    /// The name before its brackets, and what is in them.
    private static func split(_ s: String) -> (String, String)? {
        guard let a = s.firstIndex(of: "("), let b = s.lastIndex(of: ")"), a < b, a > s.startIndex else { return nil }
        return (String(s[..<a]), String(s[s.index(after: a)..<b]))
    }
}
