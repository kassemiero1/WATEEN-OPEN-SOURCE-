import Foundation

/// The band's possible blood oxygen byte (`BandRecord.oxygen`) for seconds that arrived before
/// Wateen kept it, read back out of the raw logs once. Six bytes a sample, by time:
///   u32 unix time, u8 motion flag, u8 the byte
public enum OxygenLog {
    public struct Sample: Hashable, Sendable {
        public let unix: UInt32, motion: UInt8, value: UInt8
        public init(unix: UInt32, motion: UInt8, value: UInt8) { self.unix = unix; self.motion = motion; self.value = value }
    }

    /// Every history second in one raw log that carries the byte. The log holds whole frames whose
    /// checksums were already checked; it stops at the first truncated entry.
    public static func samples(inRawLog data: Data) -> [Sample] {
        data.withUnsafeBytes { (b: UnsafeRawBufferPointer) -> [Sample] in
            var out: [Sample] = []
            var i = 0
            while i + 11 <= b.count {
                let n = Int(b[i + 9]) | Int(b[i + 10]) << 8, f = i + 11
                guard f + n <= b.count else { break }
                i = f + n
                guard n >= 124, b[f] == 0xAA, b[f + 8] == WhoopPacket.Kind.history.rawValue, b[f + 9] == 18, b[f + 82] != 0 else { continue }
                let unix = UInt32(b[f + 15]) | UInt32(b[f + 16]) << 8 | UInt32(b[f + 17]) << 16 | UInt32(b[f + 18]) << 24
                if unix > 1_500_000_000 { out.append(Sample(unix: unix, motion: (b[f + 81] >> 4) & 0x03, value: b[f + 82])) }
            }
            return out
        }
    }

    /// In time order, one a second (a chunk can arrive twice).
    public static func encode(_ samples: [Sample]) -> Data {
        var out = Data(), last: UInt32?
        for s in samples.sorted(by: { $0.unix < $1.unix }) where s.unix != last {
            last = s.unix
            out.append(contentsOf: s.unix.littleEndianBytes)
            out.append(s.motion); out.append(s.value)
        }
        return out
    }
}
