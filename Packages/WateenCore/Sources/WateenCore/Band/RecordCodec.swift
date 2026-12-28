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
//   u8  oxygen byte, only when there is one (older files and most seconds end before it;
//       older versions of the app skip it)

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
            if let x = r.oxygen { b.append(UInt8(clamping: x)) }
            out.append(UInt8(b.count))
            out.append(contentsOf: b)
        }
        return out
    }

    /// The records from `from` to `to` (unix time); the others are skipped before they cost anything,
    /// as a day holds up to 86,400 of them and the app reads many days when it opens.
    public static func decode(_ data: Data, from: TimeInterval = -.infinity, to: TimeInterval = .infinity) -> [BandRecord] {
        data.withUnsafeBytes { (d: UnsafeRawBufferPointer) -> [BandRecord] in
            func u16(_ i: Int) -> UInt16 { UInt16(d[i]) | UInt16(d[i + 1]) << 8 }
            func u32(_ i: Int) -> UInt32 { UInt32(u16(i)) | UInt32(u16(i + 2)) << 16 }
            var out: [BandRecord] = []
            var i = 0
            while i < d.count {
                let n = Int(d[i]); i += 1
                guard n >= 16, i + n <= d.count else { break }
                let r = i; i += n
                let rrCount = Int(d[r + 5])
                guard 6 + rrCount * 2 + 10 <= n else { continue }
                let time = TimeInterval(u32(r))
                guard time >= from, time <= to else { continue }
                var o = r + 6 + rrCount * 2
                let steps = u16(o); o += 2
                let activity = d[o]; o += 1
                let temp = Int16(bitPattern: u16(o)); o += 2
                let motion = d[o]; o += 1
                let accel = Float(bitPattern: u32(o)); o += 4
                let oxygen = o < r + n ? Int(d[o]) : 0
                out.append(BandRecord(time: Date(timeIntervalSince1970: time),
                                      bpm: d[r + 4] == 0 ? nil : Int(d[r + 4]), rr: (0..<rrCount).map { Double(u16(r + 6 + 2 * $0)) },
                                      steps: steps == 0xFFFF ? nil : Int(steps),
                                      activity: activity == 0xFF ? nil : Int(activity),
                                      skinTemp: temp == Int16.min ? nil : Double(temp) / 100,
                                      motion: motion == 0xFF ? nil : MotionState(rawValue: Int(motion)),
                                      accel: accel.isNaN ? nil : Double(accel),
                                      oxygen: oxygen == 0 ? nil : oxygen))
            }
            return out
        }
    }

    /// One record per second; a history record (has motion) beats a live one, else the last one wins.
    public static func merge(_ records: [BandRecord]) -> [BandRecord] {
        let seconds = records.map { UInt32(max(0, $0.time.timeIntervalSince1970)) }
        // Usually already in order, one a second.
        if zip(seconds, seconds.dropFirst()).allSatisfy({ $0 < $1 }) { return records }
        let order = records.indices.sorted { seconds[$0] == seconds[$1] ? $0 < $1 : seconds[$0] < seconds[$1] }
        var out: [BandRecord] = []
        out.reserveCapacity(records.count)
        var last: UInt32?
        for i in order {
            let r = records[i]
            if last == seconds[i] {
                if out[out.count - 1].motion != nil, r.motion == nil { continue }
                out[out.count - 1] = r
            } else {
                out.append(r)
                last = seconds[i]
            }
        }
        return out
    }
}
