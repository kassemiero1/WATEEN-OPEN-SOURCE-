import Foundation
import WateenCore

/// Files under Application Support/band:
///   records-YYYYMMDD.bin  decoded per-second records (RecordCodec), append-only
///   raw-YYYYMMDD.bin      every received frame: u64 ms, u8 channel, u16 length, bytes
///   oxygen-past.bin       possible blood oxygen bytes from before records kept them (OxygenLog), written once
///   nights.json           analysed nights, for baselines (the newest 200; older ones in nights-archive.json)
///   days.json             strain and recovery per day (the newest 400; older ones in days-archive.json)
/// Hello replies and console text are never written raw (they carry the serial
/// and the session token).
final class BandStore: @unchecked Sendable {
    static let shared = BandStore()

    enum Channel: UInt8 { case responses = 3, events = 4, data = 5, diagnostics = 7, standardHR = 0x37 }

    /// Where the band writes. Always the real store, demo mode or not.
    let realFolder: URL
    /// Sample data for demo mode (Settings > Demo mode), kept apart.
    let demoFolder: URL
    /// What the app reads and shows.
    var folder: URL { DemoMode.isOn ? demoFolder : realFolder }
    private var rawBuffer = Data()
    private let lock = NSLock()

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        realFolder = base.appendingPathComponent("band", isDirectory: true)
        demoFolder = base.appendingPathComponent("band-demo", isDirectory: true)
        // A restore the app was closed in the middle of is finished or undone first.
        FolderSwap.recover(realFolder)
        try? FileManager.default.createDirectory(at: realFolder, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: demoFolder, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = false
        var f = realFolder; try? f.setResourceValues(values)
    }

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    private func url(_ prefix: String, _ day: Date, in dir: URL? = nil) -> URL {
        (dir ?? folder).appendingPathComponent("\(prefix)-\(Self.dayFormat.string(from: day)).bin")
    }

    // MARK: Records

    /// Appends and flushes to disk. Returns true only once the bytes are synced,
    /// which is the condition for acknowledging history to the band.
    @discardableResult
    func save(_ records: [BandRecord]) -> Bool {
        guard !records.isEmpty else { return true }
        lock.lock(); defer { lock.unlock() }
        let byDay = Dictionary(grouping: records) { Fmt.calendar.startOfDay(for: $0.time) }
        for (day, recs) in byDay {
            guard append(RecordCodec.encode(recs), to: url("records", day, in: realFolder)) else { return false }
        }
        return true
    }

    func records(from start: Date, to end: Date) -> [BandRecord] {
        // Hold the lock only while reading the bytes: decoding a whole day takes a while,
        // and the band's saves (on the main thread) wait on this lock.
        var files: [Data] = []
        lock.lock()
        var day = Fmt.calendar.startOfDay(for: start)
        while day <= end {
            if let d = try? Data(contentsOf: url("records", day)) { files.append(d) }
            day = Fmt.calendar.date(byAdding: .day, value: 1, to: day)!
        }
        lock.unlock()
        var out: [BandRecord] = []
        for d in files { out += RecordCodec.decode(d, from: start.timeIntervalSince1970, to: end.timeIntervalSince1970) }
        return RecordCodec.merge(out)
    }

    /// Sizes of the record files a stretch covers, so a cached past day is rebuilt
    /// when more of its history arrives (WHOOP's app syncs old frames late).
    func recordsStamp(from start: Date, to end: Date) -> String {
        var parts: [String] = []
        var day = Fmt.calendar.startOfDay(for: start)
        while day <= end {
            let size = (try? FileManager.default.attributesOfItem(atPath: url("records", day).path))?[.size] as? NSNumber
            parts.append(String(size?.intValue ?? 0))
            day = Fmt.calendar.date(byAdding: .day, value: 1, to: day)!
        }
        return parts.joined(separator: ",")
    }

    /// The first day with band records.
    func firstRecordDay() -> Date? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix("records-") && $0.hasSuffix(".bin") }
            .compactMap { Self.dayFormat.date(from: String($0.dropFirst(8).dropLast(4))) }
            .min()
    }

    // MARK: Raw log

    func logRaw(_ bytes: [UInt8], channel: Channel, at time: Date = .now) {
        var b = Data()
        b.append(contentsOf: UInt64(time.timeIntervalSince1970 * 1000).littleEndianArray)
        b.append(channel.rawValue)
        b.append(contentsOf: UInt16(clamping: bytes.count).littleEndianArray)
        b.append(contentsOf: bytes)
        lock.lock(); rawBuffer.append(b); let big = rawBuffer.count > 64_000; lock.unlock()
        if big { io.async { self.flushRaw() } }
    }

    /// Disk work that nothing waits on, kept off the main thread. Serial, so
    /// saves land in order.
    let io = DispatchQueue(label: "wateen.band.store", qos: .utility)

    /// Saves and flushes in the background, then calls `done` on the main thread.
    func saveInBackground(_ records: [BandRecord], done: @escaping @Sendable () -> Void) {
        io.async {
            self.save(records)
            self.flushRaw()
            DispatchQueue.main.async(execute: done)
        }
    }

    func flushRaw() {
        lock.lock(); defer { lock.unlock() }
        guard !rawBuffer.isEmpty else { return }
        if append(rawBuffer, to: url("raw", .now, in: realFolder)) { rawBuffer.removeAll() }
    }

    /// One-time work on past nights. It waits until the app has opened and rests between files:
    /// done all at once as the app opened, it made Wateen lag.
    func catchUp() {
        Task.detached(priority: .background) {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            if await self.updateSkinTemps() > 0 { await MainActor.run { BandInsights.shared.refresh() } }
            await self.keepPastOxygen()
        }
    }

    /// Once: the possible blood oxygen bytes of past nights, out of the raw logs and into a small
    /// file that backups carry. The logs are only read. If one can't be, it tries again next time.
    private func keepPastOxygen() async {
        let target = realFolder.appendingPathComponent("oxygen-past.bin")
        guard !FileManager.default.fileExists(atPath: target.path) else { return }
        var found: [OxygenLog.Sample] = []
        for file in files where file.lastPathComponent.hasPrefix("raw-") {
            let read = autoreleasepool { () -> [OxygenLog.Sample]? in
                (try? Data(contentsOf: file, options: .mappedIfSafe)).map(OxygenLog.samples(inRawLog:))
            }
            guard let read else { return }
            found += read
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        let data = OxygenLog.encode(found)
        guard (try? data.write(to: target, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return }
        let count = data.count / 6
        await MainActor.run { ConnectionLog.add("oxygen byte: \(count) past seconds kept") }
    }

    /// Writes demo records straight into the demo folder.
    func saveDemo(_ records: [BandRecord]) {
        let byDay = Dictionary(grouping: records) { Fmt.calendar.startOfDay(for: $0.time) }
        for (day, recs) in byDay { try? RecordCodec.encode(recs).write(to: url("records", day, in: demoFolder), options: .atomic) }
    }

    func eraseDemo() {
        for u in (try? FileManager.default.contentsOfDirectory(at: demoFolder, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: u)
        }
    }

    // MARK: Nights

    private var nightsURL: URL { folder.appendingPathComponent("nights.json") }

    func nights() -> [SleepNight] { cachedList(nightsURL, as: SleepNight.self) }

    // MARK: Safe saving

    /// One saver at a time for nights.json and days.json: the insights refresh runs in the
    /// background while imports, demo mode and backup restores save from the main thread,
    /// and two read-change-write saves at once could undo each other.
    private let saveLock = NSLock()

    /// Holds saving while `body` replaces the files (a backup restore).
    func whileNotSaving<T>(_ body: () throws -> T) rethrows -> T {
        saveLock.lock(); defer { saveLock.unlock() }
        return try body()
    }

    private func logSave(_ line: String) { SafeFile.report(line) }

    /// Changes the saved nights (see SavedList: an unreadable file is never saved over, and
    /// nights past the newest 200 move to nights-archive.json instead of being dropped).
    /// `edit` gets the nights as saved now and returns the new list, or nil to save nothing.
    @discardableResult
    private func changeNights(_ edit: ([SleepNight]) -> [SleepNight]?) -> SavedList.Outcome {
        saveLock.lock(); defer { saveLock.unlock() }
        let archive = SavedList.Archive<SleepNight>(
            url: folder.appendingPathComponent("nights-archive.json"), keep: 200,
            same: { $0.inBed < $1.outOfBed && $1.inBed < $0.outOfBed }, order: { $0.outOfBed < $1.outOfBed })
        return SavedList.change(nightsURL, as: SleepNight.self, archive: archive, log: logSave, edit)
    }

    @discardableResult
    private func changeDays(_ edit: ([DaySummary]) -> [DaySummary]?) -> SavedList.Outcome {
        saveLock.lock(); defer { saveLock.unlock() }
        let archive = SavedList.Archive<DaySummary>(
            url: folder.appendingPathComponent("days-archive.json"), keep: 400,
            same: { Fmt.calendar.isDate($0.day, inSameDayAs: $1.day) }, order: { $0.day < $1.day })
        return SavedList.change(daysURL, as: DaySummary.self, archive: archive, log: logSave, edit)
    }

    /// Saves a night: the same sleep found again (it overlaps) replaces itself. One main
    /// night per wake-up date, as before, but a shorter sleep no longer replaces a longer
    /// one that day.
    func upsert(_ night: SleepNight) {
        changeNights { current in
            func overlaps(_ n: SleepNight) -> Bool { n.inBed < night.outOfBed && night.inBed < n.outOfBed }
            let sameDay = current.filter { Fmt.calendar.isDate($0.outOfBed, inSameDayAs: night.outOfBed) && !overlaps($0) }
            if sameDay.contains(where: { $0.asleepMinutes > night.asleepMinutes }) { return nil }
            var all = current.filter { !overlaps($0) && !Fmt.calendar.isDate($0.outOfBed, inSameDayAs: night.outOfBed) }
            all.append(night)
            all.sort { $0.outOfBed < $1.outOfBed }
            return all
        }
    }

    /// Once: breathing rate for nights saved before it was stored, so recovery can compare last night's breathing with your usual, as Whoop
    /// does. Band nights are worked out from their own records; Whoop nights take Whoop's
    /// number from the saved export. Nothing else in a night changes. Returns how many changed.
    @discardableResult
    func migrateBreathing() -> Int {
        let key = (DemoMode.isOn ? "demo." : "") + "migration.breathing.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return 0 }
        let whoop = savedImport()?.days ?? []
        // Worked out first (slow), then put into the nights as saved at that moment.
        var found: [Date: Double] = [:]
        for n in nights() where n.respiratoryRate == nil {
            if n.isImported {
                found[n.inBed] = whoop.first { d in
                    d.wakeOnset.map { abs($0.timeIntervalSince(n.outOfBed)) < 3600 } ?? false
                }?.respiratoryRate
            } else {
                found[n.inBed] = SleepAnalyzer.respiratoryRate(of: n, epochs: Epoch.build(from: records(from: n.inBed, to: n.outOfBed)))
            }
        }
        var changed = 0
        let outcome = changeNights { current in
            let after = current.map { n -> SleepNight in
                guard n.respiratoryRate == nil, let r = found[n.inBed] else { return n }
                var m = n; m.respiratoryRate = r; changed += 1
                return m
            }
            return changed > 0 ? after : nil
        }
        guard outcome == .saved || outcome == .unchanged else { return 0 }
        UserDefaults.standard.set(true, forKey: key)
        return changed
    }

    /// Once: breathing worked out again the steadier way
    /// (SleepAnalyzer.breaths), on Whoop's scale. Band nights are worked out from their own
    /// records; a band night whose records are gone keeps its number, moved by what the
    /// screens added to it before, so it sits on the same scale. Whoop nights stay. The
    /// breathing saved for the screens (RespStore) moves the same way. Returns how many
    /// nights changed.
    @discardableResult
    func migrateBreathingSteady() -> Int {
        let key = (DemoMode.isOn ? "demo." : "") + "migration.breathing.v2"
        guard !UserDefaults.standard.bool(forKey: key) else { return 0 }
        let shift = RespStore.offset
        var byDay: [Date: Double] = [:]
        // Worked out first (slow), keyed by each night's old value so a night saved again
        // meanwhile isn't moved twice; then put into the nights as saved at that moment.
        var found: [Date: (old: Double, new: Double)] = [:]
        for n in nights() where !n.isImported {
            guard let old = n.respiratoryRate else { continue }
            let epochs = Epoch.build(from: records(from: n.inBed, to: n.outOfBed))
            found[n.inBed] = (old, SleepAnalyzer.respiratoryRate(of: n, epochs: epochs) ?? old + shift)
        }
        var changed = 0
        let outcome = changeNights { current in
            let after = current.map { n -> SleepNight in
                guard !n.isImported, let f = found[n.inBed], n.respiratoryRate == f.old else { return n }
                var m = n; m.respiratoryRate = f.new
                byDay[Fmt.calendar.startOfDay(for: n.outOfBed)] = f.new
                changed += 1
                return m
            }
            return changed > 0 ? after : nil
        }
        guard outcome == .saved || outcome == .unchanged else { return 0 }
        RespStore.rework { day, saved in byDay[day] ?? saved + shift }
        UserDefaults.standard.set(true, forKey: key)
        return changed
    }

    /// Once: resting HR became the median over the whole sleep, as WHOOP's. Each saved band night is worked out again from its own records,
    /// with its old value kept as `effortHR`, so recovery compares like with like and
    /// strain, zones and calories don't move. Imported nights and nights with no records
    /// are left as they were. Returns how many nights changed.
    @discardableResult
    func migrateRestingHR() -> Int {
        let key = (DemoMode.isOn ? "demo." : "") + "migration.restingHRMedian.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return 0 }
        // Worked out first (slow), then put into the nights as saved at that moment.
        var found: [Date: (old: Double, median: Double)] = [:]
        for n in nights() where !n.isImported && n.effortHR == nil {
            guard let old = n.restingHR else { continue }
            let epochs = Epoch.build(from: records(from: n.inBed, to: n.outOfBed))
            if let median = SleepAnalyzer.restingHR(of: n, epochs: epochs) { found[n.inBed] = (old, median) }
        }
        var changed = 0
        let outcome = changeNights { current in
            let after = current.map { n -> SleepNight in
                guard !n.isImported, n.effortHR == nil, let f = found[n.inBed], n.restingHR == f.old else { return n }
                var m = n.with(rmssd: n.rmssd, restingHR: f.median)
                m.effortHR = f.old
                changed += 1
                return m
            }
            return changed > 0 ? after : nil
        }
        guard outcome == .saved || outcome == .unchanged else { return 0 }
        UserDefaults.standard.set(true, forKey: key)
        return changed
    }

    /// Skin temperature became the middle value of the night, as WHOOP's. A band night saved with the average is worked out again from its own records, its
    /// old value kept as `skinTempMean`; that also marks it as done, so a restored older backup is
    /// put right too. A night whose records are gone keeps its number. Nothing else changes.
    private func updateSkinTemps() async -> Int {
        // Worked out first (slow), then put into the nights as saved at that moment.
        var found: [Date: SleepNight] = [:]
        for n in nights() where !n.isImported && n.skinTemp != nil && n.skinTempMean == nil {
            found[n.inBed] = autoreleasepool {
                SleepAnalyzer.middleSkinTemp(of: n, epochs: Epoch.build(from: records(from: n.inBed, to: n.outOfBed)))
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        guard !found.isEmpty else { return 0 }
        var changed = 0
        changeNights { current in
            let after = current.map { n -> SleepNight in
                guard let f = found[n.inBed], n.skinTempMean == nil, n.skinTemp == f.skinTempMean else { return n }
                var m = n; m.skinTemp = f.skinTemp; m.skinTempMean = f.skinTempMean
                changed += 1
                return m
            }
            return changed > 0 ? after : nil
        }
        return changed
    }

    // MARK: Days (strain and recovery per day)

    private var daysURL: URL { folder.appendingPathComponent("days.json") }

    func days() -> [DaySummary] { cachedList(daysURL, as: DaySummary.self) }

    /// A day's strain for the sleep need: the band's, or WHOOP's from an import for days it has
    /// none.
    func strainOfDay(calendar cal: Calendar) -> (Date) -> Double? {
        var byDay: [Date: Double] = [:]
        for d in savedImport()?.days ?? [] {
            if let s = d.strain { byDay[cal.startOfDay(for: d.wakeOnset ?? d.cycleStart.addingTimeInterval(86400))] = s }
        }
        for d in days() { if let s = d.strain { byDay[cal.startOfDay(for: d.day)] = s } }
        return { byDay[cal.startOfDay(for: $0)] }
    }

    // MARK: Read cache

    /// nights.json and days.json are read by many screens on every draw. Keep the last
    /// decoded copy and read the file again only when its size or modification time
    /// changes, so every writer (here, imports, backups, demo mode) is picked up.
    private var cache: [URL: (stamp: String, value: Any)] = [:]
    private let cacheLock = NSLock()

    private func cached<T: Decodable>(_ url: URL, as type: T.Type) -> T? {
        cached(url) { try? JSONDecoder().decode(T.self, from: $0) }
    }

    /// A saved list, reading every entry it can (one bad entry doesn't hide the rest).
    private func cachedList<T: Decodable>(_ url: URL, as type: T.Type) -> [T] {
        cached(url) { SavedList.decode($0, as: T.self).items } ?? []
    }

    private func cached<T>(_ url: URL, decode: (Data) -> T?) -> T? {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        guard let attrs else { return nil }
        let stamp = "\((attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)|\((attrs[.size] as? NSNumber)?.intValue ?? 0)"
        cacheLock.lock()
        if let hit = cache[url], hit.stamp == stamp, let v = hit.value as? T { cacheLock.unlock(); return v }
        cacheLock.unlock()
        guard let d = try? Data(contentsOf: url), let v = decode(d) else { return nil }
        cacheLock.lock(); cache[url] = (stamp, v); cacheLock.unlock()
        return v
    }

    func upsert(day: DaySummary) {
        changeDays { current in
            var all = current.filter { !Fmt.calendar.isDate($0.day, inSameDayAs: day.day) }
            all.append(day)
            all.sort { $0.day < $1.day }
            return all
        }
    }

    // MARK: Whoop import

    private var importURL: URL { folder.appendingPathComponent("whoop-import.json") }

    /// Keeps the whole import, and adds its nights for baselines without
    /// replacing any night the band measured.
    /// Bumped on every import change, so views showing "Imported" / "Skip" redraw.
    static let importStampKey = "import.whoop.stamp"

    func saveImport(_ data: WhoopImport) {
        SafeFile.save(data, to: importURL)
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: Self.importStampKey)
        // Band nights win over Whoop's, Whoop's over Apple Health's.
        let cal = Fmt.calendar
        changeNights { saved in
            let current = saved.filter { $0.source != "whoop" }
            let measured = current.filter { !$0.isImported }
            let imported = data.nights.filter { n in !measured.contains { cal.isDate($0.outOfBed, inSameDayAs: n.outOfBed) } }
            let apple = current.filter { a in a.source == "apple" && !imported.contains { cal.isDate($0.outOfBed, inSameDayAs: a.outOfBed) } }
            return (measured + imported + apple).sorted { $0.outOfBed < $1.outOfBed }
        }
    }

    /// When the Whoop export was last imported (the saved file's date).
    var importDate: Date? {
        (try? FileManager.default.attributesOfItem(atPath: importURL.path))?[.modificationDate] as? Date
    }

    /// Read once and kept until the file changes: screens ask for it while drawing.
    func savedImport() -> WhoopImport? { cached(importURL, as: WhoopImport.self) }

    func removeImport() {
        try? FileManager.default.removeItem(at: importURL)
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: Self.importStampKey)
        changeNights { $0.filter { $0.source != "whoop" } }
        // Apple Health nights hidden behind Whoop's come back.
        if let apple = savedAppleImport() { saveAppleImport(apple) }
    }

    // MARK: Apple Health import

    private var appleURL: URL { folder.appendingPathComponent("apple-health-import.json") }

    /// Keeps the import, and fills nights only where neither the band nor Whoop has one.
    func saveAppleImport(_ data: AppleHealthImport) {
        SafeFile.save(data, to: appleURL)
        let cal = Fmt.calendar
        changeNights { saved in
            let current = saved.filter { $0.source != "apple" }
            let added = data.nights.filter { n in !current.contains { cal.isDate($0.outOfBed, inSameDayAs: n.outOfBed) } }
            return (current + added).sorted { $0.outOfBed < $1.outOfBed }
        }
    }

    var hasAppleImport: Bool { FileManager.default.fileExists(atPath: appleURL.path) }

    /// Read once and kept until the file changes: screens ask for it while drawing.
    func savedAppleImport() -> AppleHealthImport? { cached(appleURL, as: AppleHealthImport.self) }

    func removeAppleImport() {
        try? FileManager.default.removeItem(at: appleURL)
        changeNights { $0.filter { $0.source != "apple" } }
    }

    // MARK: Files

    var files: [URL] {
        flushRaw()
        let urls = (try? FileManager.default.contentsOfDirectory(at: realFolder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    var totalBytes: Int {
        files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    /// Puts a folder written by FolderSwap.stage in place of the band's (restoring a backup).
    /// If it can't, the band's data stays as it was. No save may land in the middle of the swap.
    func replaceAll(with staged: URL) throws {
        try whileNotSaving {
            lock.lock(); defer { lock.unlock() }
            try FolderSwap.commit(staged, to: realFolder)
            rawBuffer.removeAll()
            cacheLock.lock(); cache.removeAll(); cacheLock.unlock()
        }
    }

    /// Band > Erase, only when asked.
    func eraseAll() {
        lock.lock(); defer { lock.unlock() }
        rawBuffer.removeAll()
        LastInsights.erase()
        NightNeed.forgetNaps()
        for u in (try? FileManager.default.contentsOfDirectory(at: realFolder, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: u)
        }
    }

    private func append(_ data: Data, to url: URL) -> Bool {
        if !FileManager.default.fileExists(atPath: url.path) {
            guard FileManager.default.createFile(atPath: url.path, contents: nil,
                                                 attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]) else {
                SafeFile.report("\(url.lastPathComponent) couldn't be created")
                return false
            }
        }
        do {
            let h = try FileHandle(forWritingTo: url)
            defer { try? h.close() }
            try h.seekToEnd()
            try h.write(contentsOf: data)
            try h.synchronize()
            return true
        } catch {
            SafeFile.report("\(url.lastPathComponent) couldn't be saved (\((error as NSError).domain) \((error as NSError).code))")
            return false
        }
    }
}

extension FixedWidthInteger {
    var littleEndianArray: [UInt8] { withUnsafeBytes(of: littleEndian) { Array($0) } }
}
