import Foundation

// MARK: - Whoop 5.0 command framing ("Format 1")
//
// Protocol facts from the public NOOP / whoop-rs research (firmware 50.42.1.0),
// see research/whoop5-ble-protocol.md. Little-endian throughout.
//
//   0     AA            start byte
//   1     01            format
//   2..3  u16           declared length = total length - 8
//   4..5  00 01         header (requests)
//   6..7  u16           CRC16-Modbus over bytes 0...5
//   8     23            packet type 35 = command
//   9     seq
//   10    command number
//   11... body, zero-padded so that (type..body) is a multiple of 4
//   end-4 u32           CRC32 (zlib) over byte 8 up to the CRC
//
// The test suite checks this against the known 16-byte CLIENT_HELLO.

public enum WhoopFrame {
    public static let commandPacketType: UInt8 = 35

    public static func command(_ number: UInt8, sequence: UInt8, body: [UInt8]) -> [UInt8] {
        var inner: [UInt8] = [commandPacketType, sequence, number] + body
        while inner.count % 4 != 0 { inner.append(0) }
        let declared = UInt16(inner.count + 4)
        var frame: [UInt8] = [0xAA, 0x01]
        frame += declared.littleEndianBytes
        frame += [0x00, 0x01]
        frame += crc16Modbus(frame).littleEndianBytes
        frame += inner
        frame += crc32(inner).littleEndianBytes
        return frame
    }

    /// CRC16-Modbus: reflected, poly 0xA001, init 0xFFFF.
    public static func crc16Modbus(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for b in bytes {
            crc ^= UInt16(b)
            for _ in 0..<8 { crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : crc >> 1 }
        }
        return crc
    }

    /// Standard zlib CRC32 (poly 0xEDB88320).
    public static func crc32(_ bytes: [UInt8]) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for b in bytes {
            crc ^= UInt32(b)
            for _ in 0..<8 { crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1 }
        }
        return ~crc
    }
}

extension FixedWidthInteger {
    var littleEndianBytes: [UInt8] {
        withUnsafeBytes(of: littleEndian) { Array($0) }
    }
}
