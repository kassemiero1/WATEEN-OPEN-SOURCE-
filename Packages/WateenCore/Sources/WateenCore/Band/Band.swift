import Foundation

// MARK: - Band layer (placeholder)
//
// This is the seam between Wateen and the Whoop 5.0 strap. The real Bluetooth
// transport is not written yet: the protocol details (services, packet
// framing, commands) are being researched separately and will be verified on
// the actual band once it arrives. Everything above this layer (storage,
// algorithms, UI) talks only to `BandTransport`, so the real implementation can
// drop in without touching the rest of the app. `MockBand` produces synthetic
// data so screens can be built and tested before then.

public struct BandInfo: Hashable, Sendable {
    public var name: String
    public var firmware: String?
    public var batteryPercent: Int?
    public init(name: String, firmware: String? = nil, batteryPercent: Int? = nil) {
        self.name = name; self.firmware = firmware; self.batteryPercent = batteryPercent
    }
}

public enum BandConnectionState: Hashable, Sendable {
    case unpaired
    case scanning
    case connecting
    case connected(BandInfo)
    case disconnected(reason: String?)
}

/// Raw measurements coming off the band. Derived metrics (HRV, sleep stages,
/// strain, recovery) are computed above this layer, never inside it.
public enum BandSample: Hashable, Sendable {
    case heartRate(bpm: Int, at: Date)
    /// Beat-to-beat intervals in milliseconds, the input for HRV.
    case rrIntervals(milliseconds: [Double], at: Date)
    case accelerometer(x: Double, y: Double, z: Double, at: Date)
    case skinTemperature(celsius: Double, at: Date)
    case spo2(percent: Double, at: Date)
    case battery(percent: Int, at: Date)
}

/// What the app needs from any band connection: the real Bluetooth one, a
/// recorded-log replay for testing algorithms, or the mock.
public protocol BandTransport: AnyObject, Sendable {
    var states: AsyncStream<BandConnectionState> { get }
    var samples: AsyncStream<BandSample> { get }
    func startScanning()
    func connect()
    func disconnect()
    /// Ask the band for stored history since a date (the strap buffers data offline).
    func requestHistory(since: Date)
    /// Write a command (alarm, haptics) to the band. Throws if not connected
    /// or the band rejects it.
    func send(_ command: BandCommand) async throws
}

public enum BandError: Error, Hashable, Sendable {
    case notConnected
    case notImplemented
    case rejected(detail: UInt8)
    case invalidCommand
    case timeout
    /// Benchmark mode: Wateen only listens and sends nothing to the band.
    case listenOnly
}

/// Synthetic heart-rate stream for building UI without the band.
public final class MockBand: BandTransport, @unchecked Sendable {
    public let states: AsyncStream<BandConnectionState>
    public let samples: AsyncStream<BandSample>
    private let stateContinuation: AsyncStream<BandConnectionState>.Continuation
    private let sampleContinuation: AsyncStream<BandSample>.Continuation
    private var task: Task<Void, Never>?

    public init() {
        let s = AsyncStream<BandConnectionState>.makeStream()
        states = s.stream
        stateContinuation = s.continuation
        let m = AsyncStream<BandSample>.makeStream()
        samples = m.stream
        sampleContinuation = m.continuation
        stateContinuation.yield(.unpaired)
    }

    public func startScanning() { stateContinuation.yield(.scanning) }

    public func connect() {
        stateContinuation.yield(.connected(BandInfo(name: "Mock band", firmware: "mock", batteryPercent: 82)))
        task?.cancel()
        task = Task { [sampleContinuation] in
            var phase = 0.0
            while !Task.isCancelled {
                phase += 0.1
                let bpm = Int(62 + 6 * sin(phase) + Double.random(in: -2...2))
                sampleContinuation.yield(.heartRate(bpm: bpm, at: .now))
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    public func disconnect() {
        task?.cancel()
        stateContinuation.yield(.disconnected(reason: nil))
    }

    public func requestHistory(since: Date) {}

    /// Mock accepts valid commands and does nothing.
    public private(set) var sentCommands: [BandCommand] = []
    public func send(_ command: BandCommand) async throws {
        if case .setAlarm(let a) = command, !a.isValid { throw BandError.invalidCommand }
        if case .runHaptics(let p) = command, !p.isValid { throw BandError.invalidCommand }
        sentCommands.append(command)
    }
}
