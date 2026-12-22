import CoreBluetooth
import Foundation
import WateenCore

// fakeband: advertises like a Whoop 5.0 so Wateen can find, pair and show
// live heart rate. It never imitates Whoop's security: there is no token, the
// hello is not answered, so Wateen treats it as a band that only shares live
// heart rate. Wateen spots the "FAKE" firmware and saves nothing it sends.
//
//   fakeband                    resting heart rate (about 62 bpm with breathing)
//   fakeband --workout          ramps to about 150 bpm and back over 10 minutes
//   fakeband --replay raw.bin   plays a Wateen raw log (Band > Raw data > Export)
//   fakeband --speed 10         plays a replay 10x faster
//   fakeband --battery 80

struct Options {
    var mode = "rest"
    var replay: String?
    var speed = 1.0
    var battery: UInt8 = 87

    init(_ args: [String]) {
        var i = 1
        while i < args.count {
            switch args[i] {
            case "--workout": mode = "workout"
            case "--replay": i += 1; if i < args.count { replay = args[i]; mode = "replay" }
            case "--speed": i += 1; if i < args.count { speed = max(0.1, Double(args[i]) ?? 1) }
            case "--battery": i += 1; if i < args.count { battery = UInt8(min(100, max(0, Int(args[i]) ?? 87))) }
            case "-h", "--help":
                print("fakeband [--workout] [--replay raw.bin] [--speed N] [--battery N]"); exit(0)
            default: print("Unknown option \(args[i])"); exit(2)
            }
            i += 1
        }
    }
}

func uuid(_ n: Int) -> CBUUID { CBUUID(string: String(format: "FD4B%04X-CCE1-4033-93CE-002D5875F58A", n)) }

final class FakeBand: NSObject, CBPeripheralManagerDelegate {
    let opts: Options
    var manager: CBPeripheralManager!
    var chars: [UInt8: CBMutableCharacteristic] = [:]   // by raw-log channel
    var hr: CBMutableCharacteristic!
    var battery: CBMutableCharacteristic!
    var subscribers = 0
    var started = Date()
    var timer: Timer?
    var replayQueue: [RawLogEntry] = []
    var pending: [(CBMutableCharacteristic, Data)] = []

    init(_ opts: Options) {
        self.opts = opts
        super.init()
        if let path = opts.replay {
            guard let data = FileManager.default.contents(atPath: path) else { print("Can't read \(path)"); exit(1) }
            // Diagnostics are never replayed; Wateen doesn't store them either.
            replayQueue = RawLog.read(data).filter { $0.channel != 7 }
            print("Loaded \(replayQueue.count) frames from \(path)")
        }
        manager = CBPeripheralManager(delegate: self, queue: .main)
    }

    func peripheralManagerDidUpdateState(_ p: CBPeripheralManager) {
        switch p.state {
        case .poweredOn: setUp()
        case .unauthorized: print("Bluetooth permission denied. Allow Terminal in System Settings > Privacy & Security > Bluetooth.")
        case .poweredOff: print("Turn Bluetooth on.")
        case .unsupported: print("This Mac can't act as a Bluetooth peripheral.")
        default: break
        }
    }

    func setUp() {
        func info(_ id: String, _ value: String) -> CBMutableCharacteristic {
            CBMutableCharacteristic(type: CBUUID(string: id), properties: .read, value: Data(value.utf8), permissions: .readable)
        }
        let device = CBMutableService(type: CBUUID(string: "180A"), primary: true)
        device.characteristics = [info("2A24", "Wateen Fake Band"), info("2A25", "FAKE0000"),
                                  info("2A26", "FAKE-1.0"), info("2A27", "sim")]

        let whoop = CBMutableService(type: uuid(1), primary: true)
        let command = CBMutableCharacteristic(type: uuid(2), properties: [.write, .writeWithoutResponse], value: nil, permissions: .writeable)
        var list: [CBMutableCharacteristic] = [command]
        for n in [3, 4, 5, 7] {
            let c = CBMutableCharacteristic(type: uuid(n), properties: .notify, value: nil, permissions: .readable)
            chars[UInt8(n)] = c; list.append(c)
        }
        whoop.characteristics = list

        let heart = CBMutableService(type: CBUUID(string: "180D"), primary: true)
        hr = CBMutableCharacteristic(type: CBUUID(string: "2A37"), properties: .notify, value: nil, permissions: .readable)
        heart.characteristics = [hr]
        chars[RawLog.standardHR] = hr

        let bat = CBMutableService(type: CBUUID(string: "180F"), primary: true)
        battery = CBMutableCharacteristic(type: CBUUID(string: "2A19"), properties: [.read, .notify], value: nil, permissions: .readable)
        bat.characteristics = [battery]

        for s in [device, whoop, heart, bat] { manager.add(s) }
        manager.startAdvertising([CBAdvertisementDataLocalNameKey: "WHOOP Fake",
                                  CBAdvertisementDataServiceUUIDsKey: [uuid(1)]])
        print("Advertising as \"WHOOP Fake\". In Wateen: Band > Search for bands. Ctrl-C to stop.")
    }

    func peripheralManagerDidStartAdvertising(_ p: CBPeripheralManager, error: Error?) {
        if let error { print("Advertising failed: \(error.localizedDescription)") }
    }

    func peripheralManager(_ p: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        if request.characteristic.uuid == battery.uuid {
            request.value = Data([opts.battery]); p.respond(to: request, withResult: .success)
        } else {
            p.respond(to: request, withResult: .attributeNotFound)
        }
    }

    func peripheralManager(_ p: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for r in requests {
            // Only the command number is shown; nothing is answered.
            let b = [UInt8](r.value ?? Data())
            let cmd = b.count > 7 ? String(b[7]) : "?"
            print("Wateen wrote a command (\(b.count) bytes, command byte \(cmd)). Not answered.")
        }
        if let first = requests.first { p.respond(to: first, withResult: .success) }
    }

    func peripheralManager(_ p: CBPeripheralManager, central: CBCentral, didSubscribeTo c: CBCharacteristic) {
        print("Subscribed: \(c.uuid)")
        if c.uuid == hr.uuid {
            subscribers += 1
            if timer == nil { start() }
        }
    }

    func peripheralManager(_ p: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom c: CBCharacteristic) {
        if c.uuid == hr.uuid { subscribers = max(0, subscribers - 1); print("Wateen disconnected.") }
    }

    func peripheralManagerIsReady(toUpdateSubscribers p: CBPeripheralManager) { flush() }

    func send(_ c: CBMutableCharacteristic, _ d: Data) {
        pending.append((c, d)); flush()
    }

    func flush() {
        while let (c, d) = pending.first {
            guard manager.updateValue(d, for: c, onSubscribedCentrals: nil) else { return }
            pending.removeFirst()
        }
    }

    func start() {
        started = Date()
        if opts.mode == "replay" { startReplay(); return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    }

    /// One standard Heart Rate Measurement per second, with R-R intervals.
    func tick() {
        guard subscribers > 0 else { return }
        let t = Date().timeIntervalSince(started)
        var bpm = 62 + 3 * sin(t / 60 * 2 * .pi * 0.25) + Double.random(in: -1...1)
        if opts.mode == "workout" {
            let x = t.truncatingRemainder(dividingBy: 600) / 600
            bpm = 62 + 88 * sin(x * .pi)
        }
        let rrMs = 60000 / bpm
        let rrs = (0..<max(1, Int(bpm / 60))).map { _ in rrMs + Double.random(in: -25...25) }
        var b: [UInt8] = [0x10, UInt8(clamping: Int(bpm.rounded()))]
        for r in rrs {
            let v = UInt16(clamping: Int((r / 1000 * 1024).rounded()))
            b += [UInt8(v & 0xFF), UInt8(v >> 8)]
        }
        send(hr, Data(b))
        if Int(t) % 10 == 0 { print(String(format: "Sent %.0f bpm", bpm)) }
    }

    func startReplay() {
        guard let first = replayQueue.first?.time else { print("Nothing to replay."); return }
        let origin = Date()
        func next(_ i: Int) {
            guard i < replayQueue.count else { print("Replay finished."); return }
            let e = replayQueue[i]
            let due = origin.addingTimeInterval(e.time.timeIntervalSince(first) / opts.speed)
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, due.timeIntervalSinceNow)) { [self] in
                if let c = chars[e.channel] { send(c, Data(e.bytes)) }
                if i % 500 == 0 { print("Replayed \(i)/\(replayQueue.count)") }
                next(i + 1)
            }
        }
        next(0)
    }
}

let band = FakeBand(Options(CommandLine.arguments))
signal(SIGINT) { _ in print("\nStopped."); exit(0) }
RunLoop.main.run()
