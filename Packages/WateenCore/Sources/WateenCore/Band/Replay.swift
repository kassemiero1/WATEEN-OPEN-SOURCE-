import Foundation

// MARK: - Replay harness
//
// Feeds a recorded log back through the same decoders the app uses, with no
// Bluetooth and nothing sent to a band. Two formats are read:
//   - Wateen's raw log (raw-YYYYMMDD.bin): u64 ms, u8 channel, u16 length, bytes
//   - plain text, one hex chunk per line (as in public captures). Lines may
//     start with a timestamp or label; only the last hex run is used.
// The result counts frames by type, CRC failures, unknown layouts, and decodes
// records and beats into epochs, so a capture can be checked end to end.

public struct RawLogEntry: Hashable, Sendable {
    public let time: Date
    public let channel: UInt8
    public let bytes: [UInt8]

    public init(time: Date, channel: UInt8, bytes: [UInt8]) {
        self.time = time; self.channel = channel; self.bytes = bytes
    }
}

public enum RawLog {
    public static let standardHR: UInt8 = 0x37

    public static func encode(_ entries: [RawLogEntry]) -> Data {
        var d = Data()
        for e in entries {
            d.append(contentsOf: UInt64(e.time.timeIntervalSince1970 * 1000).littleEndianBytes)
            d.append(e.channel)
            d.append(contentsOf: UInt16(clamping: e.bytes.count).littleEndianBytes)
            d.append(contentsOf: e.bytes)
        }
        return d
    }

    /// Parses Wateen's binary log. Stops at the first truncated entry.
    public static func decode(_ data: Data) -> [RawLogEntry] {
        let b = [UInt8](data)
        var out: [RawLogEntry] = []
        var i = 0
        while i + 11 <= b.count {
            var ms: UInt64 = 0
            for k in 0..<8 { ms |= UInt64(b[i + k]) << (8 * UInt64(k)) }
            let ch = b[i + 8]
            let n = Int(b[i + 9]) | Int(b[i + 10]) << 8
            guard i + 11 + n <= b.count else { break }
            out.append(RawLogEntry(time: Date(timeIntervalSince1970: Double(ms) / 1000), channel: ch,
                                   bytes: Array(b[(i + 11)..<(i + 11 + n)])))
            i += 11 + n
        }
        return out
    }

    /// Parses a text capture: one hex chunk per line, channel "data".
    public static func decodeHex(_ text: String, start: Date = Date(timeIntervalSince1970: 0)) -> [RawLogEntry] {
        var out: [RawLogEntry] = []
        for (n, line) in text.split(whereSeparator: \.isNewline).enumerated() {
            let cleaned = line.replacingOccurrences(of: "0x", with: "")
            let runs = cleaned.split(whereSeparator: { !$0.isHexDigit && $0 != " " && $0 != ":" })
            guard let last = runs.map({ $0.filter(\.isHexDigit) }).filter({ $0.count >= 8 && $0.count % 2 == 0 }).last
            else { continue }
            var bytes: [UInt8] = []
            var idx = last.startIndex
            while idx < last.endIndex {
                let next = last.index(idx, offsetBy: 2)
                if let v = UInt8(last[idx..<next], radix: 16) { bytes.append(v) }
                idx = next
            }
            out.append(RawLogEntry(time: start.addingTimeInterval(Double(n)), channel: 5, bytes: bytes))
        }
        return out
    }

    /// Reads either format.
    public static func read(_ data: Data) -> [RawLogEntry] {
        // Text only if every byte is printable ASCII or whitespace.
        let isText = !data.isEmpty && data.allSatisfy { ($0 >= 0x20 && $0 < 0x7F) || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }
        if isText, let s = String(data: data, encoding: .utf8) { return decodeHex(s) }
        return decode(data)
    }
}

public struct ReplayResult: Sendable {
    public var entries = 0
    public var frames = 0
    public var framesByType: [UInt8: Int] = [:]
    public var badFrames = 0
    public var droppedBytes = 0
    /// History frames with a layout the decoder doesn't know, by layout version.
    public var unknownLayouts: [UInt8: Int] = [:]
    public var historyStarts = 0
    public var historyEnds = 0
    public var records: [BandRecord] = []
    public var beats = 0
    public var epochs: [Epoch] = []
    public var night: SleepNight?
    public var first: Date?
    public var last: Date?

    public var summary: [String] {
        var out = ["\(entries) log entries, \(frames) valid frames, \(badFrames) failed CRC, \(droppedBytes) stray bytes"]
        if !framesByType.isEmpty {
            out.append("Frame types: " + framesByType.keys.sorted().map { "\($0)×\(framesByType[$0]!)" }.joined(separator: ", "))
        }
        if !unknownLayouts.isEmpty {
            out.append("Unknown history layouts: " + unknownLayouts.keys.sorted().map { "R\($0)×\(unknownLayouts[$0]!)" }.joined(separator: ", "))
        }
        out.append("\(records.count) history seconds, \(beats) live beats, \(epochs.count) epochs")
        if historyStarts + historyEnds > 0 { out.append("History batches: \(historyStarts) started, \(historyEnds) ended") }
        if let n = night {
            out.append(String(format: "Sleep found: %.1f h asleep, efficiency %.0f %%", n.asleepMinutes / 60, n.efficiency * 100))
            if let note = n.qualityNote { out.append(note) }
        }
        return out
    }
}

public enum Replay {
    public static func run(_ entries: [RawLogEntry]) -> ReplayResult {
        var r = ReplayResult()
        r.entries = entries.count
        var assemblers: [UInt8: FrameAssembler] = [:]
        var beats: [BandRecord] = []
        for e in entries {
            if r.first == nil || e.time < r.first! { r.first = e.time }
            if r.last == nil || e.time > r.last! { r.last = e.time }
            if e.channel == RawLog.standardHR {
                if let b = HeartRateDecoder.standard(e.bytes, at: e.time) {
                    beats.append(BandRecord(time: b.time, bpm: b.bpm, rr: b.rr)); r.beats += 1
                }
                continue
            }
            var a = assemblers[e.channel] ?? FrameAssembler()
            let packets = a.feed(e.bytes)
            assemblers[e.channel] = a
            for p in packets {
                r.frames += 1
                r.framesByType[p.type, default: 0] += 1
                switch p.kind {
                case .history:
                    if let rec = HistoryDecoder.record(p) { r.records.append(rec) }
                    else if !HistoryDecoder.known.contains(p.seq) { r.unknownLayouts[p.seq, default: 0] += 1 }
                case .realtimeHR:
                    if let b = HeartRateDecoder.realtime(p) {
                        beats.append(BandRecord(time: b.time, bpm: b.bpm, rr: b.rr)); r.beats += 1
                    }
                default:
                    switch HistoryMeta(p) {
                    case .start?: r.historyStarts += 1
                    case .end?: r.historyEnds += 1
                    default: break
                    }
                }
            }
        }
        for a in assemblers.values { r.badFrames += a.badFrames; r.droppedBytes += a.droppedBytes }
        let all = r.records.isEmpty ? beats : RecordCodec.merge(r.records)
        r.epochs = Epoch.build(from: all)
        r.night = SleepAnalyzer.analyze(r.epochs)
        return r
    }

    public static func run(_ data: Data) -> ReplayResult { run(RawLog.read(data)) }
}
