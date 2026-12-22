import Foundation

// MARK: - Minimal ZIP writer (stored, no compression)
//
// Enough for Wateen's backup: files are written one after another to a file
// handle, so a large backup never sits in memory twice. ZIP32 limits apply
// (4 GB per file and in total), far above a personal backup.

public final class ZipWriter {
    private struct Entry { let name: [UInt8]; let crc: UInt32; let size: UInt32; let offset: UInt32 }
    private let handle: FileHandle
    private var entries: [Entry] = []
    private var offset: UInt32 = 0

    public init(url: URL) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try FileHandle(forWritingTo: url)
    }

    public func add(name: String, data: Data) throws {
        let n = Array(name.utf8)
        let crc = Self.crc32(data)
        let size = UInt32(clamping: data.count)
        var h = Data()
        h.append(le32(0x0403_4B50)); h.append(le16(20)); h.append(le16(0x0800)); h.append(le16(0))
        h.append(le16(0)); h.append(le16(0x21))           // time, date (1980-01-01)
        h.append(le32(crc)); h.append(le32(size)); h.append(le32(size))
        h.append(le16(UInt16(n.count))); h.append(le16(0)); h.append(contentsOf: n)
        try handle.write(contentsOf: h)
        try handle.write(contentsOf: data)
        entries.append(Entry(name: n, crc: crc, size: size, offset: offset))
        offset &+= UInt32(h.count) &+ size
    }

    public func finish() throws {
        var cd = Data()
        for e in entries {
            cd.append(le32(0x0201_4B50)); cd.append(le16(20)); cd.append(le16(20)); cd.append(le16(0x0800)); cd.append(le16(0))
            cd.append(le16(0)); cd.append(le16(0x21))
            cd.append(le32(e.crc)); cd.append(le32(e.size)); cd.append(le32(e.size))
            cd.append(le16(UInt16(e.name.count))); cd.append(le16(0)); cd.append(le16(0))
            cd.append(le16(0)); cd.append(le16(0)); cd.append(le32(0)); cd.append(le32(e.offset))
            cd.append(contentsOf: e.name)
        }
        var end = Data()
        end.append(le32(0x0605_4B50)); end.append(le16(0)); end.append(le16(0))
        end.append(le16(UInt16(entries.count))); end.append(le16(UInt16(entries.count)))
        end.append(le32(UInt32(cd.count))); end.append(le32(offset)); end.append(le16(0))
        try handle.write(contentsOf: cd)
        try handle.write(contentsOf: end)
        try handle.close()
    }

    private func le16(_ v: UInt16) -> Data { Data(v.littleEndianBytes) }
    private func le32(_ v: UInt32) -> Data { Data(v.littleEndianBytes) }

    private static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? (c >> 1) ^ 0xEDB8_8320 : c >> 1 }
        return c
    }

    public static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
            for b in p { crc = table[Int((crc ^ UInt32(b)) & 0xFF)] ^ (crc >> 8) }
        }
        return crc ^ 0xFFFF_FFFF
    }
}
