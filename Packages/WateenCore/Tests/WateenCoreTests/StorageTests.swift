import XCTest
@testable import WateenCore

final class StorageTests: XCTestCase {
    private struct Item: Codable, Equatable { var id: Int }
    /// A later version that needs a field older files don't have.
    private struct NewerItem: Codable { var id: Int; var extra: String }

    private var dir: URL!
    private var file: URL { dir.appendingPathComponent("items.json") }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: dir) }

    private func copies() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.contains(".damaged-") }
    }

    func testMissingFileIsAnEmptyList() throws {
        XCTAssertEqual(SafeFile.listToChange(of: Item.self, at: file), [])
        XCTAssertTrue(try copies().isEmpty)
    }

    func testSavedListComesBack() {
        XCTAssertTrue(SafeFile.save([Item(id: 1), Item(id: 2)], to: file))
        XCTAssertEqual(SafeFile.listToChange(of: Item.self, at: file), [Item(id: 1), Item(id: 2)])
    }

    /// One bad entry: the file is copied aside (once) and the good entries are kept.
    func testDamagedEntryKeepsTheRest() throws {
        let bytes = Data(#"[{"id":1},{"id":"broken"},{"id":3}]"#.utf8)
        try bytes.write(to: file)
        XCTAssertEqual(SafeFile.list(of: Item.self, at: file), [Item(id: 1), Item(id: 3)])
        XCTAssertTrue(try copies().isEmpty, "showing a list never writes")
        XCTAssertEqual(SafeFile.listToChange(of: Item.self, at: file), [Item(id: 1), Item(id: 3)])
        _ = SafeFile.listToChange(of: Item.self, at: file)
        XCTAssertEqual(try copies().count, 1)
        XCTAssertEqual(try Data(contentsOf: copies()[0]), bytes)
    }

    /// A cut-off file reads as nothing, but its bytes survive the next save.
    func testCutOffFileIsCopiedBeforeItIsReplaced() throws {
        let bytes = Data(#"[{"id":1},{"id":2"#.utf8)
        try bytes.write(to: file)
        let list = try XCTUnwrap(SafeFile.listToChange(of: Item.self, at: file))
        XCTAssertTrue(SafeFile.save(list + [Item(id: 9)], to: file))
        XCTAssertEqual(SafeFile.list(of: Item.self, at: file), [Item(id: 9)])
        XCTAssertEqual(try Data(contentsOf: copies()[0]), bytes)
    }

    func testOlderFileWithoutANewFieldIsCopiedAside() throws {
        SafeFile.save([Item(id: 1)], to: file)
        XCTAssertEqual(SafeFile.listToChange(of: NewerItem.self, at: file)?.count, 0)
        XCTAssertEqual(try copies().count, 1)
    }

    /// Something is there but can't be opened (a folder stands in for a locked file).
    func testUnreadableFileMustNotBeReplaced() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        XCTAssertNil(SafeFile.listToChange(of: Item.self, at: file))
        XCTAssertEqual(SafeFile.list(of: Item.self, at: file), [])
    }

    func testFailedSaveSaysSo() {
        XCTAssertFalse(SafeFile.save([Item(id: 1)], to: dir.appendingPathComponent("no-folder/items.json")))
    }

    func testDamagedSettingIsCopied() throws {
        let name = "storage-tests-" + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        let bytes = Data(#"[{"id":1},{"nope":2}]"#.utf8)
        store.set(bytes, forKey: "k")
        XCTAssertEqual(SafeDefaults.list(of: Item.self, forKey: "k", in: store), [Item(id: 1)])
        XCTAssertEqual(store.data(forKey: "k.damaged"), bytes)
        XCTAssertNil(SafeDefaults.value([String: Int].self, forKey: "k", in: store))
        XCTAssertNil(SafeDefaults.value([Item].self, forKey: "none", in: store))
    }

    // MARK: Restore

    private func names(_ folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    private func oldBand() throws -> URL {
        let band = dir.appendingPathComponent("band", isDirectory: true)
        try FileManager.default.createDirectory(at: band, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: band.appendingPathComponent("old.json"))
        return band
    }

    func testRestoreReplacesTheFolder() throws {
        let band = try oldBand()
        let staged = try FolderSwap.stage([("a.json", Data("a".utf8)), ("b.bin", Data("b".utf8))], for: band)
        XCTAssertEqual(try names(band), ["old.json"], "nothing changes until it's all written")
        try FolderSwap.commit(staged, to: band)
        XCTAssertEqual(try names(band), ["a.json", "b.bin"])
        XCTAssertEqual(try names(dir), ["band"], "no leftovers")
    }

    func testFailedRestoreKeepsTheOldFolder() throws {
        let band = try oldBand()
        XCTAssertThrowsError(try FolderSwap.stage([("a.json", Data()), ("../b.json", Data())], for: band))
        XCTAssertThrowsError(try FolderSwap.commit(dir.appendingPathComponent("not-there"), to: band))
        XCTAssertEqual(try names(band), ["old.json"])
        XCTAssertEqual(try names(dir), ["band"])
    }

    /// The app closed after the old folder was moved away and before the new one was in.
    func testClosedMidSwapBringsTheOldFolderBack() throws {
        let band = try oldBand()
        _ = try FolderSwap.stage([("a.json", Data())], for: band)
        try FileManager.default.moveItem(at: band, to: FolderSwap.old(band))
        FolderSwap.recover(band)
        XCTAssertEqual(try names(band), ["old.json"])
        XCTAssertEqual(try names(dir), ["band"])
        FolderSwap.recover(band)
        XCTAssertEqual(try names(band), ["old.json"], "running it again changes nothing")
    }
}
