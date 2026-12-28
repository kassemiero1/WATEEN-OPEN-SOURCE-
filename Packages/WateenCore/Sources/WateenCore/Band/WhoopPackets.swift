import Foundation

// MARK: - Whoop 5.0 receiving side: frame reassembly and decoders
//
// From the public research (NOOP docs, whoop-rs, OpenStrap; firmware
// 50.42.1.0), see research/whoop5-ble-protocol.md sections 4-9. All integers
// little-endian, offsets from the start of the reassembled frame. Unknown layouts are kept raw.

public struct WhoopPacket: Hashable, Sendable {
    public let raw: [UInt8]
    public var type: UInt8 { raw[8] }
    /// Sequence, or the record layout version for history records.
    public var seq: UInt8 { raw[9] }
    public var byte10: UInt8 { raw.count > 10 ? raw[10] : 0 }
    /// Bytes from 8 up to (not including) the CRC32.
    public var inner: ArraySlice<UInt8> { raw[8..<(raw.count - 4)] }

    public enum Kind: UInt8, Sendable {
        case command = 35, commandResponse = 36, realtimeHR = 40, realtimeRaw = 43
        case history = 47, event = 48, metadata = 49, console = 50
    }
    public var kind: Kind? { Kind(rawValue: type) }
}

/// Feeds BLE notification chunks, returns complete frames with both CRCs valid.
public struct FrameAssembler: Sendable {
    public static let maxFrame = 4096
    private var buffer: [UInt8] = []
    public private(set) var droppedBytes = 0
    public private(set) var badFrames = 0

    public init() {}

    public mutating func feed(_ bytes: [UInt8]) -> [WhoopPacket] {
        buffer += bytes
        var out: [WhoopPacket] = []
        while true {
            // Resync to a start byte.
            if let i = buffer.firstIndex(of: 0xAA), i > 0 { droppedBytes += i; buffer.removeFirst(i) }
            else if buffer.first != 0xAA { droppedBytes += buffer.count; buffer.removeAll(); break }
            guard buffer.count >= 8 else { break }
            guard buffer[1] == 0x01,
                  WhoopFrame.crc16Modbus(Array(buffer[0..<6])) == UInt16(buffer[6]) | UInt16(buffer[7]) << 8 else {
                buffer.removeFirst(); droppedBytes += 1; continue
            }
            let total = Int(UInt16(buffer[2]) | UInt16(buffer[3]) << 8) + 8
            guard total >= 16, total <= Self.maxFrame else { buffer.removeFirst(); badFrames += 1; continue }
            guard buffer.count >= total else { break }
            let frame = Array(buffer[0..<total])
            buffer.removeFirst(total)
            let crc = WhoopFrame.crc32(Array(frame[8..<(total - 4)]))
            if crc == frame.u32(at: total - 4) { out.append(WhoopPacket(raw: frame)) } else { badFrames += 1 }
        }
        return out
    }
}

extension Array where Element == UInt8 {
    func u16(at i: Int) -> UInt16 { i + 1 < count ? UInt16(self[i]) | UInt16(self[i + 1]) << 8 : 0 }
    func u32(at i: Int) -> UInt32 {
        guard i + 3 < count else { return 0 }
        return UInt32(self[i]) | UInt32(self[i + 1]) << 8 | UInt32(self[i + 2]) << 16 | UInt32(self[i + 3]) << 24
    }
}

// MARK: Command responses (type 36)

public struct CommandResponse: Hashable, Sendable {
    public enum Result: UInt8, Sendable { case failure = 0, success = 1, pending = 2, unsupported = 3 }
    public let command: UInt8
    public let originSeq: UInt8
    public let result: Result?
    public let resultByte: UInt8
    public let body: [UInt8]

    public init?(_ p: WhoopPacket) {
        guard p.kind == .commandResponse, p.raw.count >= 17 else { return nil }
        command = p.raw[10]; originSeq = p.raw[11]; resultByte = p.raw[12]
        result = Result(rawValue: resultByte)
        body = Array(p.raw[13..<(p.raw.count - 4)])
    }
}

/// GET_HELLO final body: battery tenths at 1, unix at 6, firmware at 91.
public struct HelloInfo: Hashable, Sendable {
    public let batteryPercent: Double?
    public let bandTime: Date?
    public let firmware: String?

    public init(body b: [UInt8]) {
        batteryPercent = b.count > 2 ? Double(b.u16(at: 1)) / 10 : nil
        let t = b.u32(at: 6)
        bandTime = t > 1_500_000_000 ? Date(timeIntervalSince1970: TimeInterval(t)) : nil
        firmware = b.count > 94 ? "\(b[91]).\(b[92]).\(b[93]).\(b[94])" : nil
    }
}

// MARK: Realtime HR (type 40) and the standard Heart Rate Measurement (0x2A37)

public struct HeartBeat: Hashable, Sendable {
    public let time: Date
    public let bpm: Int
    /// Beat-to-beat intervals, milliseconds.
    public let rr: [Double]
}

public enum HeartRateDecoder {
    static func rrMS(_ ticks: UInt16) -> Double { Double((Int(ticks) * 1000 + 512) / 1024) }

    /// Type 40: unix u32 at 10, HR u8 at 16, R-R count at 17, u16 R-R at 18+2i (1/1024 s).
    public static func realtime(_ p: WhoopPacket) -> HeartBeat? {
        guard p.kind == .realtimeHR, p.raw.count >= 22 else { return nil }
        let r = p.raw
        let n = Int(r[17])
        let rr = (0..<n).compactMap { i -> Double? in
            let v = r.u16(at: 18 + 2 * i); return v == 0 ? nil : rrMS(v)
        }
        return HeartBeat(time: Date(timeIntervalSince1970: TimeInterval(r.u32(at: 10))), bpm: Int(r[16]), rr: rr)
    }

    /// Bluetooth SIG Heart Rate Measurement: flags, HR u8/u16, optional energy, R-R in 1/1024 s.
    public static func standard(_ d: [UInt8], at time: Date) -> HeartBeat? {
        guard d.count >= 2 else { return nil }
        let flags = d[0]
        var i = 1
        let bpm: Int
        if flags & 0x01 != 0 { guard d.count >= 3 else { return nil }; bpm = Int(d.u16(at: 1)); i = 3 }
        else { bpm = Int(d[1]); i = 2 }
        if flags & 0x08 != 0 { i += 2 }
        var rr: [Double] = []
        if flags & 0x10 != 0 {
            while i + 1 < d.count { let v = d.u16(at: i); if v > 0 { rr.append(rrMS(v)) }; i += 2 }
        }
        return HeartBeat(time: time, bpm: bpm, rr: rr)
    }
}

// MARK: History records (type 47)

public enum MotionState: Int, Codable, Sendable { case wake = 0, still = 1, sleep = 2, up = 3 }

/// One second of band data (R18 layout on 5.0).
public struct BandRecord: Hashable, Sendable, Codable {
    public var time: Date
    public var bpm: Int?
    public var rr: [Double]
    public var steps: Int?
    /// 0 still, 1 walk, 2 run.
    public var activity: Int?
    public var skinTemp: Double?
    public var motion: MotionState?
    /// Gravity-removed acceleration (g), a movement proxy.
    public var accel: Double?
    /// The band's byte 82, kept only when it isn't 0: possibly its own blood oxygen percentage (a short burst
    /// every 20 minutes asleep). Unproven, so it is stored to be compared with WHOOP and shown nowhere.
    public var oxygen: Int?

    public init(time: Date, bpm: Int?, rr: [Double] = [], steps: Int? = nil, activity: Int? = nil,
                skinTemp: Double? = nil, motion: MotionState? = nil, accel: Double? = nil, oxygen: Int? = nil) {
        self.time = time; self.bpm = bpm; self.rr = rr; self.steps = steps; self.activity = activity
        self.skinTemp = skinTemp; self.motion = motion; self.accel = accel; self.oxygen = oxygen
    }
}

public enum HistoryDecoder {
    /// Layouts this decoder understands. Others are kept raw only.
    public static let known: Set<UInt8> = [18]

    public static func record(_ p: WhoopPacket) -> BandRecord? {
        guard p.kind == .history, p.seq == 18, p.raw.count >= 124 else { return nil }
        let r = p.raw
        let unix = r.u32(at: 15)
        guard unix > 1_500_000_000 else { return nil }
        let n = min(Int(r[23]), 4)
        let rr = (0..<n).compactMap { i -> Double? in
            let v = r.u16(at: 24 + 2 * i); return v == 0 ? nil : HeartRateDecoder.rrMS(v)
        }
        let hr = Int(r[22])
        let temp = Double(r.u16(at: 73)) / 100
        let accelBits = r.u32(at: 41)
        let accel = Double(Float(bitPattern: accelBits))
        return BandRecord(time: Date(timeIntervalSince1970: TimeInterval(unix)),
                          bpm: (25...230).contains(hr) ? hr : nil, rr: rr,
                          steps: Int(r.u16(at: 57)), activity: Int(r[63]),
                          skinTemp: (5...45).contains(temp) ? temp : nil,
                          motion: MotionState(rawValue: Int((r[81] >> 4) & 0x03)),
                          accel: accel.isFinite && abs(accel) < 16 ? abs(accel) : nil,
                          oxygen: r[82] == 0 ? nil : Int(r[82]))
    }
}

// MARK: Metadata (type 49), events (type 48), console (type 50)

public enum HistoryMeta: Hashable, Sendable {
    case start
    /// 8-byte token (trim cursor + wrap state) that must be echoed back after saving.
    case end(token: [UInt8])
    case complete
    case other(UInt8)

    /// verify: metadata kind assumed at byte 10; END token at frame 21...28.
    public init?(_ p: WhoopPacket) {
        guard p.kind == .metadata || p.type == 56 else { return nil }
        switch p.byte10 {
        case 1: self = .start
        case 2: self = p.raw.count >= 33 ? .end(token: Array(p.raw[21...28])) : .other(2)
        case 3: self = .complete
        default: self = .other(p.byte10)
        }
    }
}

public struct BatteryEvent: Hashable, Sendable {
    public let percent: Double
    public let millivolts: Int
    public let charging: Bool

    /// Event 3: SoC tenths at 21, mV at 25, charging bit at 30.
    public init?(_ p: WhoopPacket) {
        guard p.kind == .event, p.byte10 == 3, p.raw.count > 34 else { return nil }
        percent = Double(p.raw.u16(at: 21)) / 10
        millivolts = Int(p.raw.u16(at: 25))
        charging = p.raw[30] & 0x01 != 0
    }
}

public enum ConsoleDecoder {
    /// Printable text from a console frame, with long hex/base64 runs (serials,
    /// tokens) redacted before anything is logged or shown.
    public static func text(_ p: WhoopPacket) -> String? {
        guard p.kind == .console else { return nil }
        let bytes = p.raw[min(10, p.raw.count)..<(p.raw.count - 4)].filter { (0x20...0x7E).contains($0) || $0 == 0x0A }
        let s = String(decoding: bytes, as: UTF8.self)
        return redact(s)
    }

    public static func redact(_ s: String) -> String {
        s.replacingOccurrences(of: "[A-Za-z0-9+/=_-]{16,}", with: "[redacted]", options: .regularExpression)
    }
}

// MARK: Firmware and the membership lock

public struct FirmwareVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let parts: [Int]
    public init?(_ s: String) {
        let p = s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard p.count >= 2 else { return nil }
        parts = p
    }
    public static func < (a: Self, b: Self) -> Bool {
        for i in 0..<max(a.parts.count, b.parts.count) {
            let x = i < a.parts.count ? a.parts[i] : 0, y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }
    public var description: String { parts.map(String.init).joined(separator: ".") }

    /// 50.43 and later need a WHOOP-signed token for history and type-40 HR.
    public var mayNeedToken: Bool { self >= FirmwareVersion("50.43")! }
}

/// Decides whether the band is withholding data. Wateen never forges or
/// replays the token; when locked it falls back to standard live HR.
public struct LockDetector: Sendable {
    public enum State: Equatable, Sendable { case unknown, unlocked, locked(reason: String) }
    public private(set) var state: State = .unknown
    private var historyRequestedAt: Date?
    private var gotHistory = false
    private var consoleSaysLocked = false

    public init() {}

    public mutating func historyRequested(at t: Date) { historyRequestedAt = t; gotHistory = false }
    public mutating func sawHistoryData() { gotHistory = true; state = .unlocked }

    public mutating func console(_ text: String) {
        let t = text.lowercased()
        if t.contains("unlocked") { consoleSaysLocked = false }
        else if t.contains("lock") && (t.contains("locked") || t.contains("status")) { consoleSaysLocked = true }
    }

    /// Call periodically; after `timeout` with no history frames, the band is treated as locked.
    public mutating func evaluate(now: Date, firmware: FirmwareVersion?, timeout: TimeInterval = 45) -> State {
        guard !gotHistory else { state = .unlocked; return state }
        guard let asked = historyRequestedAt, now.timeIntervalSince(asked) >= timeout else { return state }
        if consoleSaysLocked { state = .locked(reason: "The band reports it is locked.") }
        else if firmware?.mayNeedToken == true { state = .locked(reason: "Firmware \(firmware!) holds back history without the official app's token.") }
        else { state = .locked(reason: "The band answered but sent no history.") }
        return state
    }
}
