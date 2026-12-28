import Foundation

// MARK: - History offload with save-then-ack
//
// The band sends START, records, END (with an 8-byte token), repeated, then
// COMPLETE. The ack (command 23 + token) lets the band delete that chunk, so it
// is only released after the app confirms the chunk is saved. Records are
// de-duplicated by timestamp (chunks can repeat after a disconnect).

public struct HistoryChunk: Sendable, Equatable {
    public let records: [BandRecord]
    /// Every frame of the chunk, decoded or not, for the raw log.
    public let rawFrames: [[UInt8]]
    public let token: [UInt8]
}

public struct HistoryOffload: Sendable {
    public enum Event: Equatable, Sendable {
        /// Save this chunk, then call `saved(token:)` and send the returned ack.
        case persist(HistoryChunk)
        case finished(totalRecords: Int)
    }

    private var records: [BandRecord] = []
    private var raw: [[UInt8]] = []
    private var seen = Set<TimeInterval>()
    private var awaitingSave: [UInt8]?
    public private(set) var totalRecords = 0
    public private(set) var unknownLayouts = 0
    /// Seconds that carried the possible blood oxygen byte.
    public private(set) var oxygenSamples = 0
    public private(set) var lastFrameAt: Date?

    public init() {}

    public mutating func handle(_ p: WhoopPacket, now: Date = .now) -> Event? {
        lastFrameAt = now
        if p.kind == .history {
            raw.append(p.raw)
            if let r = HistoryDecoder.record(p) {
                if seen.insert(r.time.timeIntervalSince1970).inserted { records.append(r); if r.oxygen != nil { oxygenSamples += 1 } }
            } else { unknownLayouts += 1 }
            return nil
        }
        guard let meta = HistoryMeta(p) else { return nil }
        raw.append(p.raw)
        switch meta {
        case .start, .other: return nil
        case .end(let token):
            // Ack even an empty END, or the offload never moves on.
            let chunk = HistoryChunk(records: records, rawFrames: raw, token: token)
            totalRecords += records.count
            records = []; raw = []
            awaitingSave = token
            return .persist(chunk)
        case .complete:
            return .finished(totalRecords: totalRecords)
        }
    }

    /// The app saved the chunk with this token: returns the ack command to send.
    public mutating func saved(token: [UInt8]) -> BandCommand? {
        guard awaitingSave == token else { return nil }
        awaitingSave = nil
        return .historyAck(token: token)
    }

    /// 60 s with no data frames ends the session (resume next time).
    public func isIdle(now: Date, limit: TimeInterval = 60) -> Bool {
        guard let last = lastFrameAt else { return false }
        return now.timeIntervalSince(last) > limit
    }
}
