import CoreBluetooth
import Foundation
import WateenCore

// MARK: - Whoop 5.0 over CoreBluetooth
//
// Follows research/whoop5-ble-protocol.md (sections 2-11):
//   scan for service fd4b0001, connect, read Device Information first (it
//   tells the firmware), subscribe to 0003/0004/0005/0007 and the standard
//   Heart Rate Measurement 0x2A37, write CLIENT_HELLO once per connection,
//   ask for battery and history. History chunks are written to disk and only
//   then acknowledged. Every received frame goes to the raw log (minus hello
//   replies and console text, which carry the serial and the session token).
// Wateen never forges, replays or extracts the WHOOP token. On firmware that
// withholds data it falls back to the standard live heart rate.
// Everything runs on the main queue.

enum WhoopUUID {
    static func whoop(_ n: Int) -> CBUUID { CBUUID(string: String(format: "FD4B%04X-CCE1-4033-93CE-002D5875F58A", n)) }
    static let service = whoop(1)
    static let command = whoop(2), responses = whoop(3), events = whoop(4), data = whoop(5), diagnostics = whoop(7)
    static let deviceInfo = CBUUID(string: "180A")
    static let heartRate = CBUUID(string: "180D"), hrMeasurement = CBUUID(string: "2A37")
    static let battery = CBUUID(string: "180F"), batteryLevel = CBUUID(string: "2A19")
    static let model = CBUUID(string: "2A24"), serial = CBUUID(string: "2A25")
    static let firmware = CBUUID(string: "2A26"), hardware = CBUUID(string: "2A27")
}

final class WhoopBLETransport: NSObject, ObservableObject, BandTransport, @unchecked Sendable {
    enum Phase: Equatable {
        case unavailable(String)
        case idle
        case scanning
        case connecting
        case connected
    }

    enum SyncStatus: Equatable {
        case idle
        case syncing(records: Int)
        case done(records: Int, at: Date)
        case failed(String)
    }

    struct Found: Identifiable, Equatable {
        let id: UUID
        let name: String
        let rssi: Int
    }

    // Published state for the UI.
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var found: [Found] = []
    @Published private(set) var firmware: String?
    @Published private(set) var model: String?
    @Published private(set) var serialSuffix: String?
    @Published private(set) var battery: Double?
    @Published private(set) var charging = false
    /// Live heart rate, about once a second, in its own object: each beat redraws only the views
    /// that show it, not every page watching the band.
    let pulse = LivePulse()
    var liveBPM: Int? { pulse.bpm }
    var liveAt: Date? { pulse.at }
    @Published private(set) var lock: LockDetector.State = .unknown
    @Published private(set) var sync: SyncStatus = .idle
    @Published private(set) var problem: String?
    @Published private(set) var lastSync: Date? = UserDefaults.standard.object(forKey: Keys.lastSync) as? Date
    @Published private(set) var savedID: UUID? = UserDefaults.standard.string(forKey: Keys.peripheral).flatMap(UUID.init)

    var isPaired: Bool { savedID != nil }
    /// When the sync count on screen last moved.
    private var syncShown = Date.distantPast

    /// Benchmark mode (the Whoop membership month): Wateen only listens. It
    /// writes nothing to the band (no hello, no history request, no ack, no
    /// alarms), so the Whoop app keeps every night to score. Live heart rate
    /// comes from the standard 0x2A37 stream next to the Whoop app.
    @Published var benchmark: Bool = WhoopBLETransport.benchmarkDefault {
        didSet {
            UserDefaults.standard.set(benchmark, forKey: Keys.benchmark)
            if !benchmark && phase == .connected { sendHelloIfReady() }
        }
    }

    /// When unsure, Wateen never acks: on unless the person turned it off.
    private static var benchmarkDefault: Bool {
        (UserDefaults.standard.object(forKey: "band.benchmark") as? Bool) ?? true
    }

    /// The Mac test band (Tools/FakeBand). Nothing it sends is saved, and it
    /// leaves no trace in the real band's state (saved band, firmware, lock).
    var isFake: Bool {
        (firmware?.hasPrefix("FAKE") ?? false) || (peripheral?.name?.localizedCaseInsensitiveContains("fake") ?? false)
    }

    /// Signs that the Whoop membership just started: switch to listening.
    private func protectWhoopHistory(_ why: String) {
        guard !benchmark else { return }
        benchmark = true
        sync = .failed(tr("Switched to benchmark mode: %@. Wateen won't touch history so the Whoop app keeps every night.", tr(why)))
    }

    // BandTransport streams.
    let states: AsyncStream<BandConnectionState>
    let samples: AsyncStream<BandSample>
    private let stateOut: AsyncStream<BandConnectionState>.Continuation
    private let sampleOut: AsyncStream<BandSample>.Continuation

    private enum Keys {
        static let peripheral = "band.peripheralID"
        static let lastSync = "band.lastSync"
        static let restore = "com.wateen.band.central"
        static let benchmark = "band.benchmark"
    }

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var discovered: [UUID: CBPeripheral] = [:]
    private var chars: [CBUUID: CBCharacteristic] = [:]
    private var assemblers: [CBUUID: FrameAssembler] = [:]
    private var wantScan = false
    private var userDisconnected = false
    private var helloSent = false
    private var sequence: UInt8 = 1
    private var offload = HistoryOffload()
    private var detector = LockDetector()
    private var lastType40: Date?
    private var liveBuffer: [BandRecord] = []
    private var timer: Timer?
    private var helloFallback: DispatchWorkItem?
    /// Keeps the connection alive: runs while a band is paired, connected or not.
    private var watchdog: Timer?
    private var connectingSince: Date?
    private var lastValueAt: Date?
    private var lastStallKick: Date?
    private var failStreak = 0

    /// iOS 17: iOS itself reconnects a bonded band after a drop, even while
    /// Wateen is suspended, instead of waiting for Wateen to ask again.
    private static let connectOptions: [String: Any] = [CBConnectPeripheralOptionEnableAutoReconnect: true]

    private struct PendingKey: Hashable { let command: UInt8; let sequence: UInt8 }
    private var pending: [PendingKey: CheckedContinuation<Void, Error>] = [:]

    /// Called with the new records after each saved chunk and when a sync ends.
    var onNewData: (() -> Void)?

    override init() {
        let s = AsyncStream<BandConnectionState>.makeStream()
        states = s.stream; stateOut = s.continuation
        let m = AsyncStream<BandSample>.makeStream()
        samples = m.stream; sampleOut = m.continuation
        super.init()
        stateOut.yield(savedID == nil ? .unpaired : .disconnected(reason: nil))
    }

    /// Creating the central asks for Bluetooth permission, so it waits until
    /// the person pairs, or the app starts with a band already paired.
    private func ensureCentral() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main, options: [
            CBCentralManagerOptionRestoreIdentifierKey: Keys.restore,
            CBCentralManagerOptionShowPowerAlertKey: true,
        ])
    }

    /// App launch, or the Connect button: reconnect to the saved band, if any.
    /// Also called from the app's init so the central exists at launch, which
    /// iOS needs to hand a background relaunch back to Wateen.
    func resume() {
        guard isPaired else { return }
        userDisconnected = false
        ensureCentral()
        startWatchdog()
        if central?.state == .poweredOn { reconnectSaved(force: phase != .connected) }
    }

    /// Coming back to the app: check the link without overriding a manual disconnect.
    func checkConnection() {
        DispatchQueue.main.async { [self] in
            guard isPaired, !userDisconnected else { return }
            ensureCentral()
            startWatchdog()
            watch()
        }
    }

    // MARK: BandTransport

    func startScanning() {
        DispatchQueue.main.async { [self] in
            wantScan = true
            found = []
            ensureCentral()
            if central?.state == .poweredOn { beginScan() }
        }
    }

    func stopScanning() {
        DispatchQueue.main.async { [self] in
            wantScan = false
            central?.stopScan()
            if phase == .scanning { phase = .idle }
        }
    }

    /// Connects to the strongest band found, or the saved one.
    func connect() {
        DispatchQueue.main.async { [self] in
            if let best = found.max(by: { $0.rssi < $1.rssi }) { connect(id: best.id) } else { reconnectSaved() }
        }
    }

    func connect(id: UUID) {
        DispatchQueue.main.async { [self] in
            guard let central, let p = discovered[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else { return }
            wantScan = false
            central.stopScan()
            userDisconnected = false
            peripheral = p
            savedID = id
            // The Mac test band is remembered for this session only.
            if !(p.name?.localizedCaseInsensitiveContains("fake") ?? false) {
                UserDefaults.standard.set(id.uuidString, forKey: Keys.peripheral)
            }
            p.delegate = self
            phase = .connecting
            connectingSince = .now
            stateOut.yield(.connecting)
            ConnectionLog.add("pair/connect \(p.state.text)")
            central.connect(p, options: Self.connectOptions)
            startWatchdog()
        }
    }

    func disconnect() {
        DispatchQueue.main.async { [self] in
            userDisconnected = true
            ConnectionLog.add("disconnect tapped")
            if let p = peripheral { central?.cancelPeripheralConnection(p) }
        }
    }

    /// Disconnects and forgets the band (data on the iPhone is kept).
    func forget() {
        DispatchQueue.main.async { [self] in
            userDisconnected = true
            if let p = peripheral { central?.cancelPeripheralConnection(p) }
            peripheral = nil
            savedID = nil
            UserDefaults.standard.removeObject(forKey: Keys.peripheral)
            firmware = nil; model = nil; serialSuffix = nil; battery = nil; pulse.clear()
            lock = .unknown; problem = nil
            phase = .idle
            stateOut.yield(.unpaired)
        }
    }

    func requestHistory(since: Date) { syncNow() }

    func syncNow() {
        DispatchQueue.main.async { [self] in
            guard !benchmark, phase == .connected, helloSent else { return }
            offload = HistoryOffload()
            detector.historyRequested(at: .now)
            sync = .syncing(records: 0)
            fire(.startHistory)
        }
    }

    func send(_ command: BandCommand) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            DispatchQueue.main.async { [self] in
                // Benchmark: only a buzz (and its stop) may go out, and only if the person allowed it.
                let buzzOnly = benchmark && BandBuzzer.mayBuzzInBenchmark(command)
                if benchmark && !buzzOnly { c.resume(throwing: BandError.listenOnly); return }
                guard let p = peripheral, p.state == .connected, let ch = chars[WhoopUUID.command], helloSent || buzzOnly else {
                    c.resume(throwing: BandError.notConnected); return
                }
                let seq = nextSequence()
                let key = PendingKey(command: command.number, sequence: seq)
                pending[key] = c
                p.writeValue(Data(command.frame(sequence: seq)), for: ch, type: .withResponse)
                DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [self] in
                    pending.removeValue(forKey: key)?.resume(throwing: BandError.timeout)
                }
            }
        }
    }

    // MARK: Internals

    private func nextSequence() -> UInt8 {
        sequence = sequence == 255 ? 2 : sequence + 1
        return sequence
    }

    /// Writes a command without waiting for its reply.
    private func fire(_ command: BandCommand, sequence fixed: UInt8? = nil) {
        guard !benchmark, let p = peripheral, let ch = chars[WhoopUUID.command] else { return }
        let seq = fixed ?? nextSequence()
        p.writeValue(Data(command.frame(sequence: seq)), for: ch, type: .withResponse)
    }

    private func beginScan() {
        guard let central else { return }
        phase = .scanning
        stateOut.yield(.scanning)
        // Bands already connected to iOS don't advertise; list those too.
        for p in central.retrieveConnectedPeripherals(withServices: [WhoopUUID.service]) {
            discovered[p.identifier] = p
            if !found.contains(where: { $0.id == p.identifier }) {
                found.append(Found(id: p.identifier, name: p.name ?? "Whoop 5.0", rssi: -40))
            }
        }
        central.scanForPeripherals(withServices: [WhoopUUID.service], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    /// `force` drops a connect request that has been pending too long and asks
    /// again; a stale request otherwise sits there forever (the Connect button
    /// did nothing in that state).
    private func reconnectSaved(force: Bool = false) {
        guard let central, central.state == .poweredOn, let id = savedID, !userDisconnected else { return }
        let p = peripheral ?? central.retrievePeripherals(withIdentifiers: [id]).first
        guard let p else { ConnectionLog.add("saved band not known to iOS"); return }
        peripheral = p
        p.delegate = self
        switch p.state {
        case .connected:
            if phase != .connected { ConnectionLog.add("attach to live link"); didConnect(p) }
        case .connecting where !force:
            if phase != .connecting { phase = .connecting; connectingSince = .now }
        default:
            if p.state == .connecting || p.state == .disconnecting { central.cancelPeripheralConnection(p) }
            phase = .connecting
            connectingSince = .now
            ConnectionLog.add("connect request (was \(p.state.text))")
            // A pending connect has no timeout; iOS completes it when the band is in range.
            central.connect(p, options: Self.connectOptions)
        }
    }

    private func startWatchdog() {
        guard watchdog == nil else { return }
        watchdog = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.watch() }
    }

    /// Runs every 15 s while Wateen is awake (live heart rate keeps it awake
    /// in the background). Catches the cases where CoreBluetooth goes quiet
    /// instead of reporting a disconnect.
    private func watch() {
        guard let central, central.state == .poweredOn, isPaired, !userDisconnected, !wantScan else { return }
        let now = Date()
        let id = savedID
        let iosHasIt = central.retrieveConnectedPeripherals(withServices: [WhoopUUID.service]).contains { $0.identifier == id }
        switch phase {
        case .idle, .unavailable:
            ConnectionLog.add("watchdog: idle, reconnecting")
            reconnectSaved(force: true)
        case .connecting:
            let waited = now.timeIntervalSince(connectingSince ?? now)
            if iosHasIt, let p = peripheral, p.state == .connected {
                ConnectionLog.add("watchdog: link up but no didConnect")
                didConnect(p)
            } else if (iosHasIt && waited > 20) || waited > 300 {
                // iOS has the band (the Whoop app holds the link), so a connect
                // should finish in a second. Ask again.
                ConnectionLog.add("watchdog: connect pending \(Int(waited)) s, iOS link \(iosHasIt ? "up" : "down"), retrying")
                reconnectSaved(force: true)
            }
        case .connected:
            guard let p = peripheral else { return }
            if p.state != .connected {
                ConnectionLog.add("watchdog: marked connected but iOS says \(p.state.text)")
                reconnectSaved(force: true)
                return
            }
            let quiet = now.timeIntervalSince(lastValueAt ?? now)
            guard quiet > 120, now.timeIntervalSince(lastStallKick ?? .distantPast) > 120 else { return }
            lastStallKick = now
            if quiet > 300 {
                // Nothing at all for 5 minutes: drop Wateen's side of the link
                // (the Whoop app's side stays) and connect again.
                ConnectionLog.add("watchdog: no data for \(Int(quiet)) s, reconnecting")
                central.cancelPeripheralConnection(p)
            } else {
                ConnectionLog.add("watchdog: no data for \(Int(quiet)) s, resubscribing")
                for ch in chars.values where [WhoopUUID.hrMeasurement, WhoopUUID.responses, WhoopUUID.events, WhoopUUID.data].contains(ch.uuid) {
                    p.setNotifyValue(true, for: ch)
                }
            }
        case .scanning:
            break
        }
    }

    private func didConnect(_ p: CBPeripheral) {
        phase = .connected
        connectingSince = nil
        lastValueAt = .now
        failStreak = 0
        ConnectionLog.add("connected (firmware \(firmware ?? "?"))")
        problem = nil
        chars = [:]
        assemblers = [:]
        helloSent = false
        sequence = 1
        detector = LockDetector()
        lock = .unknown
        stateOut.yield(.connected(BandInfo(name: p.name ?? "Whoop 5.0", firmware: firmware, batteryPercent: battery.map { Int($0) })))
        p.discoverServices([WhoopUUID.service, WhoopUUID.deviceInfo, WhoopUUID.heartRate, WhoopUUID.battery])
        startTimer()
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.tick() }
    }

    /// Battery from the standard service (0x2A19) wins when the Whoop-protocol
    /// value disagrees by more than 15 points (night 2: 10% vs the real 95%).
    private var standardBattery: Double?
    private func setBattery(_ v: Double, standard: Bool) {
        if standard { standardBattery = v; showBattery(v); return }
        if let s = standardBattery, abs(v - s) > 15 { showBattery(s); return }
        showBattery(v)
    }
    /// Battery and charging change rarely but arrive often: publish a change only, since each
    /// publish redraws every page that watches the band.
    private func showBattery(_ v: Double) { if battery != v { battery = v } }
    private func showCharging(_ c: Bool) { if charging != c { charging = c } }

    private func tick() {
        let now = Date()
        let fw = firmware.flatMap(FirmwareVersion.init)
        let state = detector.evaluate(now: now, firmware: fw)
        if state != lock {
            lock = state
            // Noting a quiet band as locked made its next history look like a new Whoop
            // membership, and switched Wateen to listening.
            if case .locked = state, !isFake, !UnlockWindow.recentlyUnlocked(now: now) { UserDefaults.standard.set(true, forKey: "band.wasLocked") }
        }
        if case .locked = state, case .syncing = sync {
            let n = offload.totalRecords  // the count on screen can lag half a second behind
            // Night 3: a band the Whoop app had just synced sent nothing new and
            // looked "locked". If history came through recently on this
            // firmware, silence most likely means nothing new, not a lock.
            if UnlockWindow.recentlyUnlocked(now: now) {
                if n > 0 { finishSync(records: n) } else { sync = .done(records: 0, at: now) }
            } else {
                sync = .failed("The band didn't send history. Live heart rate still works.")
            }
        }
        if case .syncing = sync, offload.isIdle(now: now) {
            finishSync(records: offload.totalRecords)
        }
        flushLive()
    }

    private func flushLive() {
        if isFake { liveBuffer.removeAll(); return }
        guard !liveBuffer.isEmpty else { return }
        if BandStore.shared.save(liveBuffer) { liveBuffer.removeAll() }
        BandStore.shared.flushRaw()
    }

    /// The hello goes out once per connection, after the firmware is known
    /// (or after 2 s if Device Information doesn't answer).
    private func sendHelloIfReady() {
        guard !benchmark, !helloSent, chars[WhoopUUID.command] != nil,
              chars[WhoopUUID.data]?.isNotifying ?? false else { return }
        helloSent = true
        helloFallback?.cancel()
        fire(.hello, sequence: 1)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            fire(.battery)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in syncNow() }
        }
    }

    private func finishSync(records: Int) {
        BandStore.shared.flushRaw()
        lastSync = .now
        UserDefaults.standard.set(lastSync, forKey: Keys.lastSync)
        sync = .done(records: records, at: .now)
        if records > 0 { ConnectionLog.add("oxygen byte: \(offload.oxygenSamples) of \(records) seconds") }
        onNewData?()
        // The band clears an alarm once it fires, and alarms set before pairing
        // never reached it: re-arm after every sync.
        if UserDefaults.standard.bool(forKey: SettingsKey.alarmOn) {
            Task { @MainActor in _ = await BandAlarmSync.apply() }
        }
    }

    // MARK: Incoming frames

    private func handle(_ p: WhoopPacket, channel: BandStore.Channel) {
        let isHello = p.kind == .commandResponse && p.byte10 == BandCommand.hello.number
        if isFake {
            // Test band: show live heart rate and battery only.
            if p.kind == .realtimeHR, let beat = HeartRateDecoder.realtime(p) { lastType40 = .now; live(beat) }
            if p.kind == .event, let e = BatteryEvent(p) { showBattery(e.percent); showCharging(e.charging) }
            return
        }
        if !isHello && p.kind != .console { BandStore.shared.logRaw(p.raw, channel: channel) }
        if p.kind == .event || p.kind == .console { BandTaps.observe(p) }

        switch p.kind {
        case .commandResponse:
            guard let r = CommandResponse(p) else { return }
            if isHello, r.result == .success {
                let info = HelloInfo(body: r.body)
                if let b = info.batteryPercent, b > 0, b <= 100 { setBattery(b, standard: false) }
                if firmware == nil { firmware = info.firmware }
            }
            if r.command == BandCommand.battery.number, r.result == .success, r.body.count >= 2 {
                let tenths = Double(r.body.u16le(at: 0)) / 10
                if tenths > 0 && tenths <= 100 { setBattery(tenths, standard: false) }
            }
            let key = PendingKey(command: r.command, sequence: r.originSeq)
            switch r.result {
            case .pending: break
            case .success: pending.removeValue(forKey: key)?.resume()
            default: pending.removeValue(forKey: key)?.resume(throwing: BandError.rejected(detail: r.resultByte))
            }
        case .realtimeHR:
            if let beat = HeartRateDecoder.realtime(p) { lastType40 = .now; live(beat) }
        case .history:
            // History arriving after the band was locked means a WHOOP token
            // was written (membership activated): stop before any ack.
            if UserDefaults.standard.bool(forKey: "band.wasLocked") {
                UserDefaults.standard.set(false, forKey: "band.wasLocked")
                // An older build may have left this note on a band that was only quiet.
                if !UnlockWindow.recentlyUnlocked() { protectWhoopHistory(tr("the band unlocked after being locked")) }
            }
            detector.sawHistoryData()
            UnlockWindow.sawUnlocked()
            // Hundreds of history frames a second: a change only, or every page redraws each frame.
            if lock != .unlocked { lock = .unlocked }
            _ = offload.handle(p)
        case .event:
            if let e = BatteryEvent(p) { setBattery(e.percent, standard: false); showCharging(e.charging) }
        case .console:
            if let text = ConsoleDecoder.text(p) { detector.console(text) }
        default:
            break
        }

        if p.kind != .history, HistoryMeta(p) != nil, let event = offload.handle(p) {
            switch event {
            case .persist(let chunk):
                // Benchmark: these are the Whoop app's history frames. Keep a
                // copy, never ack (the Whoop app does that itself).
                if benchmark {
                    BandStore.shared.saveInBackground(chunk.records) { [weak self] in self?.onNewData?() }
                    return
                }
                // Save first; the ack lets the band delete these records.
                guard BandStore.shared.save(chunk.records) else {
                    sync = .failed("Couldn't save to the iPhone. The band keeps the data until next time.")
                    return
                }
                BandStore.shared.flushRaw()
                if let ack = offload.saved(token: chunk.token) { fire(ack) }
                // The count on screen moves at most twice a second; each publish redraws every page watching the band.
                let now = Date()
                if now.timeIntervalSince(syncShown) >= 0.5 { syncShown = now; sync = .syncing(records: offload.totalRecords) }
                onNewData?()
            case .finished(let total):
                finishSync(records: total)
            }
        }
    }

    private func live(_ beat: HeartBeat) {
        pulse.beat(beat.bpm, at: beat.time)
        sampleOut.yield(.heartRate(bpm: beat.bpm, at: beat.time))
        if !beat.rr.isEmpty { sampleOut.yield(.rrIntervals(milliseconds: beat.rr, at: beat.time)) }
        if (25...230).contains(beat.bpm) {
            liveBuffer.append(BandRecord(time: beat.time, bpm: beat.bpm, rr: beat.rr))
        }
    }

    private static func string(_ c: CBCharacteristic) -> String? {
        c.value.flatMap { String(data: $0, encoding: .utf8) }?.trimmingCharacters(in: .controlCharacters.union(.whitespaces))
    }
}

private extension Array where Element == UInt8 {
    func u16le(at i: Int) -> UInt16 { i + 1 < count ? UInt16(self[i]) | UInt16(self[i + 1]) << 8 : 0 }
}

// MARK: - CBCentralManagerDelegate

extension WhoopBLETransport: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        ConnectionLog.add("bluetooth state \(c.state.rawValue)")
        switch c.state {
        case .poweredOn:
            if phase != .connecting && phase != .connected { phase = .idle }
            if wantScan { beginScan() } else { reconnectSaved() }
        case .unauthorized:
            phase = .unavailable(tr("Bluetooth is off for Wateen. Turn it on in Settings > Wateen."))
        case .poweredOff:
            phase = .unavailable("Bluetooth is off. Turn it on in Control Center.")
        case .unsupported:
            phase = .unavailable("This iPhone doesn't support Bluetooth LE.")
        default:
            break
        }
    }

    func centralManager(_ c: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let ps = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral],
           let p = ps.first(where: { $0.identifier == savedID }) ?? ps.first {
            peripheral = p
            p.delegate = self
            // iOS relaunched Wateen in the background for the band. The link (or
            // the pending connect) is picked up once Bluetooth reports powered on.
            ConnectionLog.add("restored by iOS, band \(p.state.text)")
            if p.state == .connecting { phase = .connecting; connectingSince = .now }
        } else {
            ConnectionLog.add("restored by iOS, no band")
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        discovered[p.identifier] = p
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? "Whoop 5.0"
        let item = Found(id: p.identifier, name: name, rssi: rssi.intValue)
        if let i = found.firstIndex(where: { $0.id == p.identifier }) { found[i] = item } else { found.append(item) }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        didConnect(p)
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        ConnectionLog.add("connect failed: \(ConnectionLog.describe(error))")
        stateOut.yield(.disconnected(reason: error?.localizedDescription))
        failStreak += 1
        if failStreak >= 3 { problem = "Couldn't connect to the band. Keep it close and try again." }
        // This used to stop here with the band "not connected" for good. Try again.
        guard !userDisconnected, savedID == p.identifier else { phase = .idle; return }
        phase = .connecting
        connectingSince = .now
        DispatchQueue.main.asyncAfter(deadline: .now() + min(60, 3 * Double(failStreak))) { [self] in
            if phase == .connecting, peripheral?.state != .connecting { reconnectSaved(force: true) }
        }
    }

    // iOS 17 calls this one instead of didDisconnectPeripheral(_:error:).
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, timestamp: CFAbsoluteTime, isReconnecting: Bool, error: Error?) {
        ConnectionLog.add("disconnected: \(ConnectionLog.describe(error))\(isReconnecting ? ", iOS reconnecting" : "")")
        timer?.invalidate()
        flushLive()
        for (_, cont) in pending { cont.resume(throwing: BandError.notConnected) }
        pending.removeAll()
        if case .syncing = sync { sync = .failed("The band disconnected. Sync resumes next time.") }
        helloSent = false
        pulse.clear()
        phase = .idle
        stateOut.yield(.disconnected(reason: error?.localizedDescription))
        // Stay connected: queue a reconnect unless the person disconnected.
        guard !userDisconnected, savedID == p.identifier else { return }
        phase = .connecting
        connectingSince = .now
        // With auto-reconnect iOS is already on it; asking again would cancel that.
        if !isReconnecting { c.connect(p, options: Self.connectOptions) }
    }
}

// MARK: - CBPeripheralDelegate

extension WhoopBLETransport: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] { p.discoverCharacteristics(nil, for: s) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            chars[ch.uuid] = ch
            switch ch.uuid {
            case WhoopUUID.model, WhoopUUID.serial, WhoopUUID.firmware, WhoopUUID.hardware:
                p.readValue(for: ch)
            case WhoopUUID.responses, WhoopUUID.events, WhoopUUID.data, WhoopUUID.diagnostics, WhoopUUID.hrMeasurement:
                p.setNotifyValue(true, for: ch)
            case WhoopUUID.batteryLevel:
                p.readValue(for: ch)
                if ch.properties.contains(.notify) { p.setNotifyValue(true, for: ch) }
            default:
                break
            }
        }
        if s.uuid == WhoopUUID.service {
            helloFallback?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.sendHelloIfReady() }
            helloFallback = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        if let error = error as NSError?, error.domain == CBATTErrorDomain,
           error.code == CBATTError.Code.insufficientAuthentication.rawValue || error.code == CBATTError.Code.insufficientEncryption.rawValue {
            problem = tr("The band and this iPhone are out of step. In Settings > Bluetooth, tap ⓘ next to the band and choose Forget This Device. Make sure no other app is using the band, then pair again here.")
            return
        }
        if ch.uuid == WhoopUUID.data && firmware != nil { sendHelloIfReady() }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard error == nil, let value = ch.value else { return }
        lastValueAt = .now
        let bytes = [UInt8](value)
        switch ch.uuid {
        case WhoopUUID.firmware:
            firmware = Self.string(ch)
            if let fw = firmware, !isFake {
                let last = UserDefaults.standard.string(forKey: "band.lastFirmware")
                if let last, last != fw { protectWhoopHistory(tr("the band's firmware changed (%@ to %@)", last, fw)) }
                UserDefaults.standard.set(fw, forKey: "band.lastFirmware")
            }
            sendHelloIfReady()
        case WhoopUUID.model:
            model = Self.string(ch)
        case WhoopUUID.serial:
            // Only the last four characters are kept, for matching the sensor.
            serialSuffix = Self.string(ch).map { String($0.suffix(4)) }
        case WhoopUUID.hardware:
            break
        case WhoopUUID.batteryLevel:
            if let b = bytes.first, b <= 100 { setBattery(Double(b), standard: true) }
        case WhoopUUID.hrMeasurement:
            if !isFake { BandStore.shared.logRaw(bytes, channel: .standardHR) }
            // Type 40 is richer; use the standard one when it's absent (locked firmware).
            if lastType40.map({ Date().timeIntervalSince($0) > 5 }) ?? true,
               let beat = HeartRateDecoder.standard(bytes, at: .now) { live(beat) }
        case WhoopUUID.responses, WhoopUUID.events, WhoopUUID.data, WhoopUUID.diagnostics:
            let channel: BandStore.Channel = ch.uuid == WhoopUUID.responses ? .responses
                : ch.uuid == WhoopUUID.events ? .events : ch.uuid == WhoopUUID.data ? .data : .diagnostics
            // Diagnostics (Memfault) can carry identifiers: subscribed, never stored.
            if channel == .diagnostics { return }
            var a = assemblers[ch.uuid] ?? FrameAssembler()
            let packets = a.feed(bytes)
            assemblers[ch.uuid] = a
            for packet in packets { handle(packet, channel: channel) }
        default:
            break
        }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        if let error { problem = tr("The band refused a command: %@", error.localizedDescription) }
    }
}

/// The one band connection the app uses.
enum BandHub {
    static let ble = WhoopBLETransport()
    static var shared: BandTransport { ble }
}

private extension CBPeripheralState {
    var text: String {
        switch self {
        case .disconnected: "disconnected"
        case .connecting: "connecting"
        case .connected: "connected"
        case .disconnecting: "disconnecting"
        @unknown default: "unknown"
        }
    }
}

/// Plain-text log of every connect, drop and retry, with the reason iOS gave.
/// Kept next to the raw band files (Band > raw data export), capped at ~256 KB.
/// It holds no band data, serial or token.
enum ConnectionLog {
    private static let url = BandStore.shared.realFolder.appendingPathComponent("connection-log.txt")
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss ZZZZZ"
        return f
    }()

    static func add(_ line: String) {
        let text = "\(stamp.string(from: .now)) \(line)\n"
        guard let data = text.data(using: .utf8) else { return }
        let fm = FileManager.default
        if let size = (try? fm.attributesOfItem(atPath: url.path)[.size] as? Int), size > 256_000 {
            let old = url.deletingLastPathComponent().appendingPathComponent("connection-log-old.txt")
            try? fm.removeItem(at: old)
            try? fm.moveItem(at: url, to: old)
        }
        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }

    static func describe(_ error: Error?) -> String {
        guard let e = error as NSError? else { return "no error" }
        return "\(e.domain) \(e.code) \(e.localizedDescription)"
    }
}

/// The band's live heart rate. Views that show it watch this; the rest watch the band.
final class LivePulse: ObservableObject {
    @Published fileprivate(set) var bpm: Int?
    @Published fileprivate(set) var at: Date?

    fileprivate func beat(_ bpm: Int, at time: Date) {
        if self.bpm != bpm { self.bpm = bpm }
        at = time
    }

    fileprivate func clear() {
        if bpm != nil { bpm = nil }
    }
}
