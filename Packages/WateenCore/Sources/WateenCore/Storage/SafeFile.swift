import Foundation

/// Reading and saving the person's own data without ever writing over something that
/// couldn't be read. "Can't read it" used to look the same as "nothing saved yet", so the
/// next save would have replaced every saved night with one.
///
/// - A file that isn't there is an empty list.
/// - A file iOS won't open now (the phone is locked) is left alone: nothing is saved over it.
/// - A damaged file is copied beside itself first; the entries that still read are kept.
public enum SafeFile {
    public enum Contents<T> {
        case missing
        case value(T)
        /// It's there, but its bytes can't be read now.
        case locked
        /// Its bytes read, but they aren't what was expected.
        case damaged(Data)
    }

    /// Told about every read or save that goes wrong (file names only, no content).
    public static var onProblem: (String) -> Void = { _ in }

    private static let lock = NSLock()
    private static var lastReport: [String: Date] = [:]

    /// The same problem is reported at most once an hour: a full phone fails on every save.
    public static func report(_ text: String, now: Date = Date()) {
        lock.lock()
        let recent = lastReport[text].map { now.timeIntervalSince($0) < 3600 } ?? false
        if !recent { lastReport[text] = now }
        lock.unlock()
        if !recent { onProblem(text) }
    }

    public static func read<T: Decodable>(_ type: T.Type, at url: URL, decoder: JSONDecoder = JSONDecoder()) -> Contents<T> {
        guard FileManager.default.fileExists(atPath: url.path) else { return .missing }
        guard let data = try? Data(contentsOf: url) else { return .locked }
        guard let value = try? decoder.decode(type, from: data) else { return .damaged(data) }
        return .value(value)
    }

    /// The entries that can be read, for showing.
    public static func list<T: Decodable>(of type: T.Type, at url: URL, decoder: JSONDecoder = JSONDecoder()) -> [T] {
        switch read([T].self, at: url, decoder: decoder) {
        case .missing, .locked: return []
        case .value(let all): return all
        case .damaged(let data): return salvage(type, from: data, decoder: decoder)
        }
    }

    /// The list to change and save back, or nil when the file must not be written over:
    /// it's locked, or it's damaged and couldn't be copied aside.
    public static func listToChange<T: Decodable>(of type: T.Type, at url: URL, decoder: JSONDecoder = JSONDecoder(),
                                                  options: Data.WritingOptions = .atomic) -> [T]? {
        switch read([T].self, at: url, decoder: decoder) {
        case .missing: return []
        case .value(let all): return all
        case .locked:
            report("\(url.lastPathComponent) can't be read now, left as it is")
            return nil
        case .damaged(let data):
            guard setAside(data, of: url, options: options) else { return nil }
            let kept = salvage(type, from: data, decoder: decoder)
            report("\(url.lastPathComponent) is damaged, copied aside, \(kept.count) entries kept")
            return kept
        }
    }

    /// Entries of a JSON list that still decode, skipping the ones that don't.
    public static func salvage<T: Decodable>(_ type: T.Type, from data: Data, decoder: JSONDecoder = JSONDecoder()) -> [T] {
        ((try? decoder.decode([Entry<T>].self, from: data)) ?? []).compactMap(\.value)
    }

    private struct Entry<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }

    /// Copies a damaged file's bytes to "<name>.damaged-<seconds>.<extension>" in the same folder.
    /// The same bytes are copied only once.
    static func setAside(_ data: Data, of url: URL, options: Data.WritingOptions = .atomic) -> Bool {
        let folder = url.deletingLastPathComponent()
        let prefix = url.deletingPathExtension().lastPathComponent + ".damaged-"
        let copies = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(prefix) }
        if copies.contains(where: { (try? Data(contentsOf: $0)) == data }) { return true }
        var seconds = Int(Date().timeIntervalSince1970)
        var copy: URL
        repeat {
            copy = folder.appendingPathComponent("\(prefix)\(seconds).\(url.pathExtension)")
            seconds += 1
        } while FileManager.default.fileExists(atPath: copy.path)
        return write(data, to: copy, options: options)
    }

    @discardableResult
    public static func write(_ data: Data, to url: URL, options: Data.WritingOptions = .atomic) -> Bool {
        do {
            try data.write(to: url, options: options)
            return true
        } catch {
            report("\(url.lastPathComponent) couldn't be saved (\((error as NSError).domain) \((error as NSError).code))")
            return false
        }
    }

    @discardableResult
    public static func save<T: Encodable>(_ value: T, to url: URL, encoder: JSONEncoder = JSONEncoder(),
                                          options: Data.WritingOptions = .atomic) -> Bool {
        guard let data = try? encoder.encode(value) else {
            report("\(url.lastPathComponent) couldn't be prepared for saving")
            return false
        }
        return write(data, to: url, options: options)
    }
}

/// The same care for what is kept in UserDefaults: a value that no longer decodes is copied to
/// "<key>.damaged" when it's read, so the next save can't be the end of it.
public enum SafeDefaults {
    public static func value<T: Decodable>(_ type: T.Type, forKey key: String, in store: UserDefaults = .standard) -> T? {
        guard let data = store.data(forKey: key) else { return nil }
        if let v = try? JSONDecoder().decode(type, from: data) { return v }
        setAside(data, key: key, in: store)
        return nil
    }

    public static func list<T: Decodable>(of type: T.Type, forKey key: String, in store: UserDefaults = .standard) -> [T] {
        guard let data = store.data(forKey: key) else { return [] }
        if let v = try? JSONDecoder().decode([T].self, from: data) { return v }
        setAside(data, key: key, in: store)
        return SafeFile.salvage(type, from: data)
    }

    private static func setAside(_ data: Data, key: String, in store: UserDefaults) {
        let copy = key + ".damaged"
        guard store.data(forKey: copy) != data else { return }
        store.set(data, forKey: copy)
        SafeFile.report("setting \(key) is damaged, copied aside")
    }
}
