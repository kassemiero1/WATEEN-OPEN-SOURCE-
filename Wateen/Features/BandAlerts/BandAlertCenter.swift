import Combine
import Foundation
import WateenCore

// MARK: - Band alerts
//
// Wateen's own alerts buzz the band: wind-down before bed, high stress,
// today's strain target reached, a workout detected, and low band battery.
// Checks run on the live heart-rate ticks, which also keep Wateen awake in the
// background while the band is connected. Nothing buzzes while you sleep.

/// Plays buzzes on the band one at a time, and always stops them.
@MainActor
enum BandBuzzer {
    static let benchmarkKey = "bandAlerts.benchmarkBuzz"
    private static var queue: Task<Void, Never>?
    /// When the current buzz will have finished (for double-tap stop).
    private(set) static var buzzingUntil: Date?

    /// Benchmark mode sends nothing to the band, except a buzz and its stop
    /// when the person switched that on in Band alerts.
    nonisolated static func mayBuzzInBenchmark(_ command: BandCommand) -> Bool {
        guard UserDefaults.standard.bool(forKey: benchmarkKey) else { return false }
        switch command {
        case .runHaptics, .stopHaptics: return true
        default: return false
        }
    }

    /// Plays `pattern` for `seconds`, then sends stop (the band can loop
    /// forever without it). Throws the band's error for the first command.
    static func play(_ pattern: HapticPattern, seconds: Double) async throws {
        let previous = queue
        let result = Task { () -> BandError? in
            await previous?.value
            do { try await BandHub.shared.send(.runHaptics(pattern)) } catch { return (error as? BandError) ?? .notConnected }
            buzzingUntil = .now.addingTimeInterval(seconds)
            try? await Task.sleep(for: .seconds(seconds))
            try? await BandHub.shared.send(.stopHaptics)
            buzzingUntil = nil
            return nil
        }
        queue = Task { _ = await result.value }
        if let error = await result.value { throw error }
    }

    static func play(_ style: BuzzStyle) async throws {
        try await play(style.pattern, seconds: style.seconds)
    }

    static func stopNow() async {
        buzzingUntil = nil
        try? await BandHub.shared.send(.stopHaptics)
    }
}

@MainActor
final class BandAlertCenter: ObservableObject {
    static let shared = BandAlertCenter()

    struct Fired: Codable, Hashable, Identifiable {
        let kind: BandAlertKind
        let at: Date
        let sent: Bool
        var id: Date { at }
    }

    @Published private(set) var recent: [Fired] = []

    private var bag: Set<AnyCancellable> = []
    private var lastCheck: Date?
    private var lastRefresh: Date?
    private var started = false

    private enum Keys {
        static let memory = "bandAlerts.memory"
        static let recent = "bandAlerts.recent"
        static func on(_ k: BandAlertKind) -> String { "bandAlerts.on.\(k.rawValue)" }
        static func style(_ k: BandAlertKind) -> String { "bandAlerts.style.\(k.rawValue)" }
    }

    static func onKey(_ k: BandAlertKind) -> String { Keys.on(k) }
    static func styleKey(_ k: BandAlertKind) -> String { Keys.style(k) }

    static func style(for k: BandAlertKind) -> BuzzStyle {
        BuzzStyle(rawValue: UserDefaults.standard.string(forKey: Keys.style(k)) ?? "") ?? k.defaultStyle
    }

    var enabled: Set<BandAlertKind> {
        Set(BandAlertKind.allCases.filter { UserDefaults.standard.bool(forKey: Keys.on($0)) })
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: Keys.recent),
           let list = try? JSONDecoder().decode([Fired].self, from: data) { recent = list }
    }

    func start() {
        guard !started else { return }
        started = true
        let ble = BandHub.ble
        // Each live heart-rate beat: check at most once a minute.
        ble.pulse.$at.compactMap { $0 }
            .sink { [weak self] _ in self?.tick() }
            .store(in: &bag)
        ble.$battery.compactMap { $0 }
            .sink { [weak self] _ in self?.check(force: true) }
            .store(in: &bag)
        // New stress, strain or workouts after a refresh.
        BandInsights.shared.$updated.compactMap { $0 }
            .sink { [weak self] _ in self?.check(force: true) }
            .store(in: &bag)
    }

    private func tick(now: Date = .now) {
        WakeLoop.shared.tick(now: now)
        let data: Set<BandAlertKind> = [.stress, .strainTarget, .workout]
        if !enabled.isDisjoint(with: data), lastRefresh.map({ now.timeIntervalSince($0) >= 300 }) ?? true {
            lastRefresh = now
            BandInsights.shared.refresh(now: now)   // check follows through $updated
        }
        check()
    }

    /// Looks at today's data and buzzes the one alert that's due, if any.
    func check(force: Bool = false, now: Date = .now) {
        let on = enabled
        guard !on.isEmpty else { return }
        if !force, let last = lastCheck, now.timeIntervalSince(last) < 60 { return }
        lastCheck = now
        var memory = loadMemory()
        let before = memory
        let kind = BandAlertRules.due(inputs(now: now), enabled: on, memory: &memory, calendar: Fmt.calendar)
        if memory != before { saveMemory(memory) }
        guard let kind else { return }
        Task { await buzz(kind) }
    }

    func buzz(_ kind: BandAlertKind, test: Bool = false) async -> String {
        do {
            try await BandBuzzer.play(Self.style(for: kind))
            if !test { log(kind, sent: true) }
            return "Sent to the band."
        } catch {
            if !test { log(kind, sent: false) }
            if (error as? BandError) == .listenOnly {
                return "Benchmark mode is on, so Wateen sends nothing to the band. Turn on \"Buzz during benchmark mode\" below."
            }
            return BandAlarmSync.message(for: error)
        }
    }

    private func log(_ kind: BandAlertKind, sent: Bool) {
        recent = Array(([Fired(kind: kind, at: .now, sent: sent)] + recent).prefix(10))
        if let data = try? JSONEncoder().encode(recent) { UserDefaults.standard.set(data, forKey: Keys.recent) }
    }

    // MARK: Inputs

    /// Tonight's bed time and wake, in minutes after midnight (same math as the wind-down reminder).
    static func sleepWindow(now: Date = .now) -> (bed: Int, wake: Int) {
        let need = SleepPlanner.targetHours(now: now)
        let wake = SleepPlanner.wakeMinutes(now: now)
        var bed = (wake - Int(need * 60) - 15) % 1440
        if bed < 0 { bed += 1440 }
        return (bed, wake)
    }

    private func inputs(now: Date) -> BandAlertInputs {
        let ins = BandInsights.shared
        let window = Self.sleepWindow(now: now)
        let minute = Fmt.calendar.component(.hour, from: now) * 60 + Fmt.calendar.component(.minute, from: now)
        let windDown = (window.bed - 30 + 1440) % 1440
        return BandAlertInputs(
            now: now,
            windDownMinutes: windDown,
            stress: ins.stress?.points ?? [],
            strain: ins.strain?.strain,
            strainTarget: StrainTarget.range(recovery: ins.recovery?.score),  // off when the Strain target is switched off
            workouts: ins.workouts,
            battery: BandHub.ble.battery,
            charging: BandHub.ble.charging,
            quiet: BandAlertRules.inQuietHours(minute: minute, start: window.bed, end: window.wake))
    }

    private func loadMemory() -> BandAlertMemory {
        UserDefaults.standard.data(forKey: Keys.memory).flatMap { try? JSONDecoder().decode(BandAlertMemory.self, from: $0) } ?? BandAlertMemory()
    }

    private func saveMemory(_ m: BandAlertMemory) {
        if let data = try? JSONEncoder().encode(m) { UserDefaults.standard.set(data, forKey: Keys.memory) }
    }
}

// MARK: - Double-tap on the band
//
// Whoop's own app stops its alarm with a double-tap, but how the band reports
// a tap isn't documented. Wateen learns it: in Band alerts > Learn double-tap,
// the band buzzes while you keep still, then buzzes again while you double-tap. The event that shows up
// only while tapping is saved, and from then on that event stops the band's
// buzz and a ringing iPhone alarm.

@MainActor
final class BandTaps: ObservableObject {
    static let shared = BandTaps()
    static let signatureKey = "bandTaps.signature"

    enum Phase: Equatable { case idle, baseline, tapping }

    @Published private(set) var phase: Phase = .idle
    /// Every event or console signature seen during learning, in order.
    @Published private(set) var log: [String] = []
    @Published private(set) var lastTap: Date?

    private var baselineSeen: [String] = []
    private var tappingSeen: [String] = []

    static var learned: String? {
        get { UserDefaults.standard.string(forKey: signatureKey) }
        set { UserDefaults.standard.set(newValue, forKey: signatureKey) }
    }

    /// Called by the Bluetooth layer for every event and console frame.
    nonisolated static func observe(_ p: WhoopPacket) {
        let sig = TapLearner.signature(p)
        Task { @MainActor in shared.saw(sig) }
    }

    private func saw(_ sig: String?) {
        guard let sig else { return }
        switch phase {
        case .baseline: baselineSeen.append(sig); log.append("still  " + sig)
        case .tapping: tappingSeen.append(sig); log.append("tap    " + sig)
        case .idle:
            if sig == Self.learned { tapped() }
        }
    }

    /// Learned double-tap: stop the band's buzz and any ringing iPhone alarm.
    private func tapped() {
        lastTap = .now
        // The wake alarm only ends with the check: a tap half asleep doesn't count.
        if WakeLoop.shared.waking || (PhoneAlarm.checkApplies && Self.phoneAlarmRinging) { return }
        Task {
            await BandBuzzer.stopNow()
            if await Self.stopRingingPhoneAlarm() { await PhoneAlarm.alarmStopped() }
        }
    }

    private static var phoneAlarmRinging: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) { return AlarmKitBridge.isRinging }
        #endif
        return false
    }

    /// Stops a Wateen alarm that is ringing right now. True if one was.
    static func stopRingingPhoneAlarm() async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            guard AlarmKitBridge.isRinging else { return false }
            AlarmKitBridge.stopRinging()
            return true
        }
        #endif
        return false
    }

    /// Runs the whole learning flow. Returns a line for the screen.
    func learn() async -> String {
        guard phase == .idle else { return "" }
        log = []; baselineSeen = []; tappingSeen = []
        // Both halves buzz the same way, so events the buzz itself causes show
        // up in both and are never mistaken for a tap.
        phase = .baseline
        await buzzFor(seconds: 10)
        try? await Task.sleep(for: .seconds(2))
        phase = .tapping
        await buzzFor(seconds: 15)
        try? await Task.sleep(for: .seconds(1))
        phase = .idle
        if let sig = TapLearner.learn(still: baselineSeen, tapping: tappingSeen) {
            Self.learned = sig
            return tr("Learned. Double-tap now stops the band's buzz and a ringing iPhone alarm (event %@).", sig)
        }
        return tappingSeen.isEmpty
            ? "The band sent nothing while you tapped. It may only report taps during its own alarm. Try again after a band alarm test, or keep the Stop button."
            : "No event showed up only while tapping, so nothing was saved. Try again, tapping firmly 3 times."
    }

    /// A long buzz to tap against, like a real alarm; always stopped.
    private func buzzFor(seconds: Double) async {
        do {
            try await BandBuzzer.play(HapticPattern(effects: [47, 152], repeats: 7), seconds: seconds)
        } catch {
            // Taps may still be reported without a buzz: keep listening.
            try? await Task.sleep(for: .seconds(seconds))
        }
    }

    func forget() { Self.learned = nil; lastTap = nil }
}
