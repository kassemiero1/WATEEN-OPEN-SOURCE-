import Foundation

/// Replaces a whole folder without a moment where the old one is gone and the new one isn't
/// complete: restoring a backup used to erase the band data first and
/// then write file by file, so a full phone would have lost it.
///
/// `stage` writes everything beside the folder, `commit` swaps it in, and `recover` (at launch)
/// finishes or undoes a swap the app was closed in the middle of.
public enum FolderSwap {
    public struct BadName: Error {}

    static func staging(_ folder: URL) -> URL { beside(folder, ".restoring") }
    static func old(_ folder: URL) -> URL { beside(folder, ".before-restore") }

    private static func beside(_ folder: URL, _ suffix: String) -> URL {
        folder.deletingLastPathComponent().appendingPathComponent(folder.lastPathComponent + suffix, isDirectory: true)
    }

    /// Writes the new files beside `folder`. If one can't be written, nothing has changed.
    public static func stage(_ files: [(name: String, data: Data)], for folder: URL) throws -> URL {
        let fm = FileManager.default
        let new = staging(folder)
        if fm.fileExists(atPath: new.path) { try fm.removeItem(at: new) }
        do {
            try fm.createDirectory(at: new, withIntermediateDirectories: true)
            for f in files {
                // Plain file names only: no "../" out of the folder.
                guard !f.name.isEmpty, (f.name as NSString).lastPathComponent == f.name, f.name != "..", f.name != ".", f.name != "/" else { throw BadName() }
                try f.data.write(to: new.appendingPathComponent(f.name), options: .atomic)
            }
        } catch {
            try? fm.removeItem(at: new)
            throw error
        }
        return new
    }

    /// Puts the staged folder in place. If it can't be, the old one stays.
    public static func commit(_ staged: URL, to folder: URL) throws {
        let fm = FileManager.default
        let before = old(folder)
        if fm.fileExists(atPath: folder.path) {
            if fm.fileExists(atPath: before.path) { try fm.removeItem(at: before) }
            try fm.moveItem(at: folder, to: before)
        }
        do { try fm.moveItem(at: staged, to: folder) } catch {
            if fm.fileExists(atPath: before.path) { try? fm.moveItem(at: before, to: folder) }
            throw error
        }
        try? fm.removeItem(at: before)
    }

    /// Call before the folder is used or created.
    public static func recover(_ folder: URL) {
        let fm = FileManager.default
        let before = old(folder)
        if !fm.fileExists(atPath: folder.path), fm.fileExists(atPath: before.path) {
            try? fm.moveItem(at: before, to: folder)
        }
        // Only once the folder is there: until then the copies are all there is.
        guard fm.fileExists(atPath: folder.path) else { return }
        try? fm.removeItem(at: before)
        try? fm.removeItem(at: staging(folder))
    }
}
