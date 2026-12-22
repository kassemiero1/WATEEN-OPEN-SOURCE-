import Foundation

// MARK: - Compact on-disk band records
//
// About 20 bytes per second of data (~1.7 MB a day), append-only. Each record:
//   u8  length of the rest
//   u32 unix time
//   u8  bpm (0 = none)
//   u8  R-R count, then u16 R-R (ms) each
//   u16 steps (0xFFFF = none)
//   u8  activity (0xFF = none)
//   i16 skin temp, 1/100 °C (Int16.min = none)
//   u8  motion (0xFF = none)
//   f32 movement (NaN = none)

public enum RecordCodec {
    public static func encode(_ records: [BandRecord]) -> Data {
        var out = Data()
        for r in records {
            var b: [UInt8] = []
            b += UInt32(max(0, r.time.timeIntervalSince1970)).littleEndianBytes
            b.append(UInt8(clamping: r.bpm ?? 0))
            let rr = r.rr.prefix(8)
            b.append(UInt8(rr.count))
            for v in rr { b += UInt16(clamping: Int(v.rounded())).littleEndianBytes }
            b += UInt16(clamping: r.steps ?? 0xFFFF).littleEndianBytes
            b.append(r.activity.map { UInt8(clamping: $0) } ?? 0xFF)
            let t = r.skinTemp.map { Int16(clamping: Int(($0 * 100).rounded())) } ?? Int16.min
            b += UInt16(bitPattern: t).littleEndianBytes
            b.append(r.motion.map { UInt8($0.rawValue) } ?? 0xFF)
            b += Float(r.accel ?? .nan).bitPattern.littleEndianBytes
            out.append(UInt8(b.count))
            out.append(contentsOf: b)
        }
        return out
    }

    public static func decode(_ data: Data) -> [BandRecord] {
        let d = [UInt8](data)
        var out: [BandRecord] = []
        var i = 0
        while i < d.count {
            let n = Int(d[i]); i += 1
            guard n >= 16, i + n <= d.count else { break }
            let r = Array(d[i..<(i + n)]); i += n
            let rrCount = Int(r[5])
            guard 6 + rrCount * 2 + 10 <= n else { continue }
            let rr = (0..<rrCount).map { Double(r.u16(at: 6 + 2 * $0)) }
            var o = 6 + rrCount * 2
            let steps = r.u16(at: o); o += 2
            let activity = r[o]; o += 1
            let temp = Int16(bitPattern: r.u16(at: o)); o += 2
            let motion = r[o]; o += 1
            let accel = Float(bitPattern: r.u32(at: o))
            out.append(BandRecord(time: Date(timeIntervalSince1970: TimeInterval(r.u32(at: 0))),
                                  bpm: r[4] == 0 ? nil : Int(r[4]), rr: rr,
                                  steps: steps == 0xFFFF ? nil : Int(steps),
                                  activity: activity == 0xFF ? nil : Int(activity),
                                  skinTemp: temp == Int16.min ? nil : Double(temp) / 100,
                                  motion: motion == 0xFF ? nil : MotionState(rawValue: Int(motion)),
                                  accel: accel.isNaN ? nil : Double(accel)))
        }
        return out
    }

    /// One record per second; a history record (has motion) beats a live one.
    public static func merge(_ records: [BandRecord]) -> [BandRecord] {
        var best: [UInt32: BandRecord] = [:]
        for r in records {
            let k = UInt32(max(0, r.time.timeIntervalSince1970))
            if let e = best[k], e.motion != nil, r.motion == nil { continue }
            best[k] = r
        }
        return best.values.sorted { $0.time < $1.time }
    }
}
