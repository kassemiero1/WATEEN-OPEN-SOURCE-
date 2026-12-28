import Foundation

// MARK: - Band alarm and haptics (Whoop 5.0)
//
// From NOOP docs PROTOCOL_ALARMS.md / PROTOCOL_COMMANDS.md, firmware 50.42.1.0.
// The command numbers and body layouts are documented and validated by the
// band's own range checks, but nobody has published a verified physical wake on
// a 5.0 yet. Everything here gets tested on the real band.
//
//   66 SET_ALARM_TIME   rev 4, 21-byte record (below)
//   67 GET_ALARM_TIME   [4, id]
//   68 RUN_ALARM        [2, id]  (fires now, and clears that slot)
//   69 DISABLE_ALARM    [2, id] or [2, 255] for all six
//   19 RUN_HAPTIC_PATTERN (5.0 only; on 4.0, 19 is something else)
//  122 STOP_HAPTICS     [1]
//
// Alarms on the band are one-shot: the band clears a slot when it fires, so the
// app re-arms the next occurrence for repeating alarms.

/// Vibration shape: up to eight waveform-effect bytes (each <= 251), a loop
/// control word and a repeat count (< 8). The effect vocabulary is not public;
/// [47, 152] is the observed single-notification buzz.
public struct HapticPattern: Hashable, Sendable {
    public var effects: [UInt8]
    public var loopControl: UInt16
    /// Repetitions after the first pulse (N pulses = N - 1).
    public var repeats: UInt8

    public init(effects: [UInt8], loopControl: UInt16 = 0, repeats: UInt8) {
        self.effects = effects; self.loopControl = loopControl; self.repeats = repeats
    }

    public static let notification = HapticPattern(effects: [47, 152], repeats: 0)
    public static let gentle = HapticPattern(effects: [47, 152], repeats: 3)
    public static let strong = HapticPattern(effects: [47, 152], repeats: 7)
    /// The same buzz with no pauses. Not yet felt on a real band.
    public static let max = HapticPattern(effects: Array(repeating: 47, count: 8), repeats: 7)

    public var isValid: Bool { effects.count <= 8 && effects.allSatisfy { $0 <= 251 } && repeats < 8 }

    var effectBytes: [UInt8] { Array((effects + Array(repeating: 0, count: 8)).prefix(8)) }
}

/// One alarm slot on the band.
public struct BandAlarmRecord: Hashable, Sendable {
    public var id: UInt8          // 1...6
    public var fireAt: Date
    public var pattern: HapticPattern
    /// Required to be 30...120 when repeats == 7.
    public var duration: UInt8
    public var crescendo: Bool

    public init(id: UInt8 = 1, fireAt: Date, pattern: HapticPattern = .strong, duration: UInt8 = 60, crescendo: Bool = false) {
        self.id = id; self.fireAt = fireAt; self.pattern = pattern; self.duration = duration; self.crescendo = crescendo
    }

    public var isValid: Bool {
        (1...6).contains(id) && pattern.isValid && (pattern.repeats != 7 || (30...120).contains(duration))
    }
}

public enum BandCommand: Hashable, Sendable {
    case setAlarm(BandAlarmRecord)
    case readAlarm(id: UInt8)
    case disableAlarm(id: UInt8)
    case disableAllAlarms
    case runHaptics(HapticPattern)
    case stopHaptics
    // Session and data (safe commands only; nothing that can wipe, reboot or
    // load firmware is in this enum, by design).
    case hello
    case battery
    case dataRange
    case startHistory
    case historyAck(token: [UInt8])
    case realtimeHR(on: Bool)

    public var number: UInt8 {
        switch self {
        case .setAlarm: 66
        case .readAlarm: 67
        case .disableAlarm, .disableAllAlarms: 69
        case .runHaptics: 19
        case .stopHaptics: 122
        case .hello: 145
        case .battery: 26
        case .dataRange: 34
        case .startHistory: 22
        case .historyAck: 23
        case .realtimeHR: 3
        }
    }

    public var body: [UInt8] {
        switch self {
        case .setAlarm(let a):
            let seconds = UInt32(max(0, a.fireAt.timeIntervalSince1970.rounded(.down)))
            var b: [UInt8] = [4, a.id]
            b += seconds.littleEndianBytes
            b += UInt16(0).littleEndianBytes            // 1/32768 s ticks
            b += a.pattern.effectBytes
            b += a.pattern.loopControl.littleEndianBytes
            b += [a.pattern.repeats, a.duration, a.crescendo ? 1 : 0]
            return b                                    // 21 bytes
        case .readAlarm(let id): return [4, id]
        case .disableAlarm(let id): return [2, id]
        case .disableAllAlarms: return [2, 255]
        case .runHaptics(let p):
            return [1] + p.effectBytes + p.loopControl.littleEndianBytes + [p.repeats]   // 12 bytes
        case .stopHaptics: return [1]
        case .hello: return [1]                    // revision 1 -> the known CLIENT_HELLO
        case .battery: return [0]                  // verify on the band
        case .dataRange: return [0]                // verify on the band
        case .startHistory: return [0]
        case .historyAck(let token): return [1] + token
        case .realtimeHR(let on): return [on ? 1 : 0]
        }
    }

    public func frame(sequence: UInt8) -> [UInt8] {
        WhoopFrame.command(number, sequence: sequence, body: body)
    }
}

// MARK: - Repeating wake alarm (app side)

/// What the person sets in the app. The band only holds the next occurrence.
public struct WakeAlarm: Hashable, Sendable {
    public var hour: Int
    public var minute: Int
    /// Calendar weekdays (1 = Sunday ... 7 = Saturday). Empty = once.
    public var weekdays: Set<Int>

    public init(hour: Int, minute: Int, weekdays: Set<Int> = []) {
        self.hour = hour; self.minute = minute; self.weekdays = weekdays
    }

    /// The next time strictly after `date` (the band rejects times not later
    /// than its current whole second).
    public func nextOccurrence(after date: Date, calendar: Calendar = .current) -> Date? {
        let start = calendar.startOfDay(for: date)
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  let candidate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
            else { continue }
            guard candidate > date.addingTimeInterval(1) else { continue }
            if weekdays.isEmpty || weekdays.contains(calendar.component(.weekday, from: candidate)) {
                return candidate
            }
        }
        return nil
    }
}
