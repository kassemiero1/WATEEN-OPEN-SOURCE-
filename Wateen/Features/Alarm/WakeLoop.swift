import AudioToolbox
import AVFoundation
import SwiftUI
import VisionKit
import WateenCore

// MARK: - Awake until proven
//
// With the check on, the alarm isn't over when it's stopped. From the alarm time until
// the breathing check (or the scan at the sink) is done:
//   • the band buzzes every few seconds while it's connected,
//   • the iPhone alarm rings again a minute after each Stop,
//   • Wateen itself sounds an alarm while the check is on screen.
// It gives up after an hour, so a phone left at home doesn't ring all day.

@MainActor
final class WakeLoop {
    static let shared = WakeLoop()

    private enum Keys {
        static let since = "alarm.wakingSince"
        static let done = "alarm.lastDone"
        static let armed = "alarm.armedAt"
    }
    static let limit: TimeInterval = 3600

    /// "Try it" from the Alarm page: same sound and buzz, but nothing is scheduled.
    var practice = false { didSet { if practice { run() } } }
    private var loop: Task<Void, Never>?
    private var lastTick = Date.distantPast
    private var turn = 0

    private var since: Date? {
        get { UserDefaults.standard.object(forKey: Keys.since) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: Keys.since) }
    }
    var waking: Bool {
        guard let since, PhoneAlarm.checkApplies else { return false }
        return (0..<Self.limit).contains(Date.now.timeIntervalSince(since))
    }

    /// The alarm was just set or changed: a time already past doesn't count as ringing now.
    static func armed() { UserDefaults.standard.set(Date.now, forKey: Keys.armed) }

    /// Called on each live heartbeat and when Wateen opens, so it also works in the background.
    func tick(now: Date = .now) {
        guard now.timeIntervalSince(lastTick) >= 4 else { return }
        lastTick = now
        if waking { run(); return }
        if since != nil { since = nil }
        let d = UserDefaults.standard
        guard PhoneAlarm.checkApplies, let last = PhoneAlarm.latest(before: now), now.timeIntervalSince(last) < 120 else { return }
        for key in [Keys.armed, Keys.done] {
            if let at = d.object(forKey: key) as? Date, at >= last { return }
        }
        begin()
    }

    func begin() {
        if !waking { since = .now }
        practice = false
        UserDefaults.standard.set(true, forKey: SettingsKey.pendingBreathCheck)
        run()
    }

    /// Awake: everything stops.
    func finish() async {
        let real = since != nil
        since = nil
        practice = false
        if real { UserDefaults.standard.set(Date.now, forKey: Keys.done) }
        await PhoneAlarm.breathCheckCompleted()
        // Twice: a buzz sent just before may still be on its way.
        await BandBuzzer.stopNow()
        try? await Task.sleep(for: .seconds(2))
        if !waking { await BandBuzzer.stopNow() }
    }

    func endPractice() {
        guard practice else { return }
        practice = false
        Task { await BandBuzzer.stopNow() }
    }

    private func run() {
        guard loop == nil else { return }
        loop = Task {
            while waking || practice {
                await buzz()
                if waking { await PhoneAlarm.keepRinging() }
                try? await Task.sleep(for: .seconds(4))
            }
            loop = nil
        }
    }

    /// Short buzzes that end by themselves, sent again and again: if the phone drops out,
    /// the band goes quiet instead of buzzing until its battery is empty.
    private func buzz() async {
        guard UserDefaults.standard.bool(forKey: SettingsKey.alarmOn) else { return }
        turn += 1
        let strength = AlarmStrength.current
        // Nobody has published which pattern is strongest on the band, so take turns.
        let base: HapticPattern = strength == .gentle ? .gentle : turn.isMultiple(of: 2) ? .max : .strong
        try? await BandHub.shared.send(.runHaptics(HapticPattern(effects: base.effects, repeats: min(base.repeats, 6))))
    }
}

/// Wateen's own alarm sound. Plays in Silent mode, at the media volume.
@MainActor
final class WakeSiren {
    private var player: AVAudioPlayer?
    private var timer: Timer?

    func start() {
        guard player == nil else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(data: Self.sound)
        player?.numberOfLoops = -1
        player?.play()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
                // A ringing iPhone alarm or a call pauses it: carry on afterwards.
                if let p = self?.player, !p.isPlaying {
                    try? AVAudioSession.sharedInstance().setActive(true)
                    p.play()
                }
            }
        }
    }

    /// Quieter while a breath is under way, so you can follow it.
    func soften(_ on: Bool) { player?.setVolume(on ? 0.15 : 1, fadeDuration: 0.3) }

    func stop() {
        guard player != nil else { return }
        timer?.invalidate(); timer = nil
        player?.stop(); player = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Four sharp beeps and a short gap, as a WAV made here (no sound file to license).
    static let sound: Data = {
        let rate = 44_100, beep = 0.12, gap = 0.06, total = 1.0
        var samples = [Int16](repeating: 0, count: Int(Double(rate) * total))
        for i in samples.indices {
            let t = Double(i) / Double(rate)
            let n = Int(t / (beep + gap)), into = t - Double(n) * (beep + gap)
            guard n < 4, into < beep else { continue }
            let hz = n.isMultiple(of: 2) ? 2_100.0 : 2_700.0
            let edge = min(1, min(into, beep - into) / 0.004)   // no clicks
            let wave = max(-1, min(1, 1.8 * sin(2 * .pi * hz * t)))
            samples[i] = Int16(wave * edge * 32_000)
        }
        func le<T: FixedWidthInteger>(_ v: T) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
        let bytes = UInt32(samples.count * 2)
        var d = Data("RIFF".utf8); d += le(36 + bytes); d += Data("WAVEfmt ".utf8)
        d += le(UInt32(16)); d += le(UInt16(1)); d += le(UInt16(1))
        d += le(UInt32(rate)); d += le(UInt32(rate * 2)); d += le(UInt16(2)); d += le(UInt16(16))
        d += Data("data".utf8); d += le(bytes)
        for s in samples { d += le(s) }
        return d
    }()
}

/// Scans the thing kept by the sink. `expected` nil: choosing it for the first time.
struct SinkScanSheet: View {
    static let key = "alarm.sinkCode"
    let expected: String?
    let onCode: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var asked = false
    @State private var wrong = false

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                if asked && DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    BarcodeScanner { code in
                        guard let expected else { onCode(code); dismiss(); return }
                        if code == expected { onCode(code); dismiss() } else { wrong = true }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .frame(maxHeight: 420)
                } else if asked {
                    PendingNote(text: tr("The camera isn't available. Allow it for Wateen in iPhone Settings, or do the breathing instead."))
                }
                Text(tr(wrong ? "That's a different barcode. Scan the one you picked."
                        : expected == nil ? "Scan the barcode on something you keep by the sink, like your toothpaste or face wash. Leave it there."
                        : "Wash your face, then scan the barcode you keep by the sink."))
                    .font(.w(.subheadline)).foregroundStyle(.wText2).multilineTextAlignment(.center)
                Spacer()
            }
            .padding(Spacing.gutter)
            .background(.wBackground)
            .navigationTitle(tr(expected == nil ? "Pick your sink item" : "Wash your face"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .task {
            _ = await AVCaptureDevice.requestAccess(for: .video)
            asked = true
        }
    }
}
