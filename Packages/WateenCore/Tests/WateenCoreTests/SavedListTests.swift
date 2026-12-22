import XCTest
@testable import WateenCore

/// Saved nights and days must never be lost.
final class SavedListTests: XCTestCase {
    private struct Item: Codable, Equatable { var day: Int; var value: Double }

    private var dir: URL!
    private var file: URL { dir.appendingPathComponent("nights.json") }
    private var archiveFile: URL { dir.appendingPathComponent("nights-archive.json") }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("savedlist-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func items(_ url: URL) throws -> [Item] { try JSONDecoder().decode([Item].self, from: Data(contentsOf: url)) }
    private func copies() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.contains(".unreadable-") }.sorted()
    }
    private func add(_ x: Item) -> ([Item]) -> [Item]? { { $0 + [x] } }

    func testNoFileStartsEmpty() throws {
        XCTAssertEqual(SavedList.change(file, as: Item.self, add(Item(day: 1, value: 1))), .saved)
        XCTAssertEqual(try items(file), [Item(day: 1, value: 1)])
    }

    /// The old bug: an unreadable file counted as empty and was written over with one entry.
    func testAWholeFileThatIsntAListIsKeptAside() throws {
        let junk = Data("not a list".utf8)
        try junk.write(to: file)
        var lines: [String] = []
        XCTAssertEqual(SavedList.change(file, as: Item.self, log: { lines.append($0) }, add(Item(day: 9, value: 9))), .saved)
        let kept = try copies()
        XCTAssertEqual(kept.count, 1)
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent(kept[0])), junk, "the original is kept byte for byte")
        XCTAssertEqual(lines.count, 1)
    }

    func testOneBadEntryKeepsTheOthersAndTheOriginal() throws {
        let json = #"[{"day":1,"value":1},{"day":"two","value":2},{"day":3,"value":3}]"#
        try Data(json.utf8).write(to: file)
        SavedList.change(file, as: Item.self, add(Item(day: 4, value: 4)))
        XCTAssertEqual(try items(file).map(\.day), [1, 3, 4])
        let kept = try copies()
        XCTAssertEqual(kept.count, 1)
        XCTAssertEqual(String(decoding: try Data(contentsOf: dir.appendingPathComponent(kept[0])), as: UTF8.self), json)
        // Once saved, the file reads cleanly: no second copy.
        SavedList.change(file, as: Item.self, add(Item(day: 5, value: 5)))
        XCTAssertEqual(try copies().count, 1)
    }

    func testReadingSkipsOnlyTheBadEntry() {
        let r = SavedList.decode(Data(#"[{"day":1,"value":1},{"day":2}]"#.utf8), as: Item.self)
        XCTAssertEqual(r.items, [Item(day: 1, value: 1)])
        XCTAssertTrue(r.damaged)
        XCTAssertFalse(SavedList.decode(Data("[]".utf8), as: Item.self).damaged)
    }

    /// Entries saved before a field existed still read (new fields must be optional).
    func testOlderEntriesWithoutNewOptionalFieldsStillRead() {
        struct Newer: Codable { var day: Int; var value: Double; var added: Double? }
        let r = SavedList.decode(Data(#"[{"day":1,"value":1}]"#.utf8), as: Newer.self)
        XCTAssertEqual(r.items.count, 1)
        XCTAssertFalse(r.damaged)
    }

    /// A file that is there but can't be opened (the iPhone locked since a restart) is left alone.
    func testAFileThatCantBeOpenedIsNotSavedOver() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)  // exists, can't be read as data
        var called = false
        XCTAssertEqual(SavedList.change(file, as: Item.self) { called = true; return $0 + [Item(day: 1, value: 1)] }, .notNow)
        XCTAssertFalse(called)
        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path, isDirectory: &isDir) && isDir.boolValue)
    }

    func testNilFromTheChangeWritesNothing() throws {
        SavedList.change(file, as: Item.self, add(Item(day: 1, value: 1)))
        let before = try Data(contentsOf: file)
        XCTAssertEqual(SavedList.change(file, as: Item.self) { _ in nil }, .unchanged)
        XCTAssertEqual(try Data(contentsOf: file), before)
    }

    private var archive: SavedList.Archive<Item> {
        .init(url: archiveFile, keep: 3, same: { $0.day == $1.day }, order: { $0.day < $1.day })
    }

    /// Past the newest `keep`, entries move to the archive; none are dropped.
    func testOldEntriesMoveToTheArchive() throws {
        for d in 1...5 { SavedList.change(file, as: Item.self, archive: archive, add(Item(day: d, value: Double(d)))) }
        XCTAssertEqual(try items(file).map(\.day), [3, 4, 5])
        XCTAssertEqual(try items(archiveFile).map(\.day), [1, 2])
        // An entry archived again replaces its older copy instead of doubling.
        SavedList.change(file, as: Item.self, archive: archive) { [Item(day: 1, value: 10)] + $0 }
        XCTAssertEqual(try items(archiveFile), [Item(day: 1, value: 10), Item(day: 2, value: 2)])
        XCTAssertEqual(try items(file).map(\.day), [3, 4, 5])
    }

    /// If the archive can't be saved now, everything stays in the list.
    func testUnwritableArchiveKeepsEverythingInTheList() throws {
        try FileManager.default.createDirectory(at: archiveFile, withIntermediateDirectories: true)
        for d in 1...5 { SavedList.change(file, as: Item.self, archive: archive, add(Item(day: d, value: Double(d)))) }
        XCTAssertEqual(try items(file).map(\.day), [1, 2, 3, 4, 5])
    }
}
