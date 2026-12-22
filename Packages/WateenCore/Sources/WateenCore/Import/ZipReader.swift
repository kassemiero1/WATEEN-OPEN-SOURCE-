import Foundation
#if canImport(Compression)
import Compression
#endif

/// Minimal ZIP reader for the Whoop data export: reads the central directory
/// and returns stored or deflated files. No encryption, no ZIP64.
public enum ZipReader {
    public enum ZipError: Error, Equatable { case notZip, unsupported, corrupt, tooLarge }

    public static func files(in data: Data, maxFileSize: Int = 200_000_000,
                             only: ((String) -> Bool)? = nil) throws -> [String: Data] {
        let b = [UInt8](data)
        guard b.count >= 22, b[0] == 0x50, b[1] == 0x4B else { throw ZipError.notZip }
        // End of central directory: signature 50 4B 05 06, searched from the end.
        var eocd = -1
        var i = b.count - 22
        while i >= max(0, b.count - 22 - 65_535) {
            if b[i] == 0x50 && b[i + 1] == 0x4B && b[i + 2] == 0x05 && b[i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.corrupt }
        let count = Int(b.u16(at: eocd + 10))
        var p = Int(b.u32(at: eocd + 16))
        var out: [String: Data] = [:]
        for _ in 0..<count {
            guard p + 46 <= b.count, b.u32(at: p) == 0x0201_4B50 else { throw ZipError.corrupt }
            let method = b.u16(at: p + 10)
            let compressed = Int(b.u32(at: p + 20))
            let size = Int(b.u32(at: p + 24))
            let nameLen = Int(b.u16(at: p + 28)), extraLen = Int(b.u16(at: p + 30)), commentLen = Int(b.u16(at: p + 32))
            let local = Int(b.u32(at: p + 42))
            guard p + 46 + nameLen <= b.count else { throw ZipError.corrupt }
            let name = String(decoding: b[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self)
            p += 46 + nameLen + extraLen + commentLen
            if name.hasSuffix("/") { continue }
            if let only, !only(name) { continue }
            if size > maxFileSize {
                // Say so when the file asked for is too big, instead of "not an export".
                if only != nil { throw ZipError.tooLarge }
                continue
            }
            guard local + 30 <= b.count, b.u32(at: local) == 0x0403_4B50 else { throw ZipError.corrupt }
            let start = local + 30 + Int(b.u16(at: local + 26)) + Int(b.u16(at: local + 28))
            guard start + compressed <= b.count else { throw ZipError.corrupt }
            let raw = Data(b[start..<(start + compressed)])
            switch method {
            case 0: out[name] = raw
            case 8: out[name] = try inflate(raw, size: size)
            default: continue
            }
        }
        return out
    }

    static func inflate(_ data: Data, size: Int) throws -> Data {
        #if canImport(Compression)
        if size == 0 { return Data() }
        guard !data.isEmpty else { throw ZipError.corrupt }
        // Decode straight into the result: one copy of the file, not two.
        var out = Data(count: size)
        let n = out.withUnsafeMutableBytes { dst -> Int in
            data.withUnsafeBytes { src -> Int in
                guard let d = dst.bindMemory(to: UInt8.self).baseAddress,
                      let s = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(d, size, s, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard n == size else { throw ZipError.corrupt }
        return out
        #else
        throw ZipError.unsupported
        #endif
    }
}
