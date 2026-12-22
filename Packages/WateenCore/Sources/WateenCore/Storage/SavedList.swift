import Foundation

/// A list saved as one JSON array in a file (the band's nights.json and days.json).
///
/// Saving used to read the list, change it and write it back, and a list that couldn't be
/// read counted as empty, so one unreadable file meant every saved night was written over
/// with just the newest one. The list was also cut to its
/// newest 200 nights / 400 days, dropping older ones for good (A2). Here:
/// - a file that is there but can't be opened right now is never saved over;
/// - entries that can't be read are skipped, and the file as it was is first copied aside
///   (`<name>.unreadable-<time>.json`), so nothing is thrown away;
/// - entries past the newest `keep` move to an archive file instead of being dropped.
public enum SavedList {

    /// What reading the file found.
    public enum Contents<T> {
        /// No file yet: the list starts empty.
        case missing
        /// The file is there but can't be opened now (for example, the iPhone hasn't been
        /// unlocked since it restarted). Try again later; never save over it.
        case unavailable
        /// The entries that could be read; `damaged` when some (or the whole file) couldn't.
        case items([T], damaged: Bool)
    }

    /// How a change ended.
    public enum Outcome: Equatable, Sendable {
        case saved
        /// The change asked for nothing to be saved.
        case unchanged
        /// The file couldn't be opened now; nothing was written.
        case notNow
        case failed(String)
    }

    /// Where entries past the newest `keep` go, and how to tell two entries apart and order them.
    public struct Archive<T> {
        public let url: URL
        public let keep: Int
        public let same: (T, T) -> Bool
        public let order: (T, T) -> Bool
        public init(url: URL, keep: Int, same: @escaping (T, T) -> Bool, order: @escaping (T, T) -> Bool) {
            self.url = url; self.keep = keep; self.same = same; self.order = order
        }
    }

    /// Reads every entry it can; one bad entry doesn't hide the others.
    public static func decode<T: Decodable>(_ data: Data, as type: T.Type) -> (items: [T], damaged: Bool) {
        guard let all = try? JSONDecoder().decode([Lenient<T>].self, from: data) else { return ([], true) }
        let items = all.compactMap(\.value)
        return (items, items.count != all.count)
    }

    public static func read<T: Decodable>(_ url: URL, as type: T.Type) -> Contents<T> {
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        guard let data = try? Data(contentsOf: url) else { return .unavailable }
        let r = decode(data, as: T.self)
        return .items(r.items, damaged: r.damaged)
    }

    /// Reads the list, lets `edit` change it (nil: save nothing) and saves the result.
    /// Callers that can run at the same time must hold one lock around this.
    @discardableResult
    public static func change<T: Codable>(_ url: URL, as type: T.Type, archive: Archive<T>? = nil,
                                          log: (String) -> Void = { _ in },
                                          _ edit: ([T]) -> [T]?) -> Outcome {
        guard let current = load(url, as: T.self, log: log) else { return .notNow }
        guard var after = edit(current) else { return .unchanged }
        if let archive, after.count > archive.keep {
            let old = Array(after.prefix(after.count - archive.keep))
            let moved = change(archive.url, as: T.self, log: log) { kept in
                (kept.filter { k in !old.contains { archive.same(k, $0) } } + old).sorted(by: archive.order)
            }
            // If the archive can't be saved now, keep everything in the list this time.
            if moved == .saved { after = Array(after.suffix(archive.keep)) }
        }
        return write(after, to: url, log: log)
    }

    /// The list as it is now, or nil when the file mustn't be saved over.
    private static func load<T: Decodable>(_ url: URL, as type: T.Type, log: (String) -> Void) -> [T]? {
        switch read(url, as: T.self) {
        case .missing:
            return []
        case .unavailable:
            log("\(url.lastPathComponent) can't be opened now; not saved over")
            return nil
        case .items(let items, let damaged):
            guard damaged else { return items }
            guard let copy = keepCopy(of: url) else {
                log("\(url.lastPathComponent) has entries that can't be read and couldn't be copied aside; not saved over")
                return nil
            }
            log("\(url.lastPathComponent) had entries that can't be read; the whole file is kept as \(copy.lastPathComponent)")
            return items
        }
    }

    private static func write<T: Encodable>(_ list: [T], to url: URL, log: (String) -> Void) -> Outcome {
        do {
            try JSONEncoder().encode(list).write(to: url, options: .atomic)
            return .saved
        } catch {
            log("\(url.lastPathComponent) couldn't be saved: \(error.localizedDescription)")
            return .failed(error.localizedDescription)
        }
    }

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()

    /// Copies the file next to itself, untouched, and returns the copy's address.
    static func keepCopy(of url: URL) -> URL? {
        let base = url.deletingPathExtension().lastPathComponent
        let name = "\(base).unreadable-\(stamp.string(from: .now))-\(UUID().uuidString.prefix(4)).json"
        let copy = url.deletingLastPathComponent().appendingPathComponent(name)
        do { try FileManager.default.copyItem(at: url, to: copy); return copy } catch { return nil }
    }
}

/// One entry of a saved list; nil when it can't be read, instead of failing the whole list.
private struct Lenient<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}
