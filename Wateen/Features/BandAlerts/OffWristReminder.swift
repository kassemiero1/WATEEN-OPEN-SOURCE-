import Combine
import Foundation
import UserNotifications

// MARK: - Off-wrist reminder (WHOOP's "band is off your body" notification)
//
// Shown only on proof, never on silence. The band has to keep sending heart-rate frames
// that carry no pulse (outside 25-230 bpm) for 10 minutes straight, with no frame more
// than 2 minutes after the one before, while Wateen is running to see them. Then the
// notification goes out at once, and not again until a pulse is seen.
//
// Silence says nothing about the
// wrist, so it no longer counts.
//
// Charging or disconnecting starts over. Silent, so it never wakes anyone. On by
// default; Settings > Band alerts turns it off.

@MainActor
final class OffWristReminder {
    static let shared = OffWristReminder()
    static let key = "offWrist.reminder"
    static let id = "band.offWrist"
    static let delay: TimeInterval = 10 * 60
    /// The most time between two frames that still counts as watching the band throughout.
    static let maxGap: TimeInterval = 2 * 60

    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    private var bag: Set<AnyCancellable> = []
    /// Start of the current unbroken run of pulseless frames.
    private var noPulseSince: Date?
    private var lastFrame: Date?
    private var shown = false
    private var asked = false

    func start() {
        guard bag.isEmpty else { return }
        // The old version queued the notification ahead of time; one may still be waiting.
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.id])
        let ble = BandHub.ble
        ble.pulse.$at.compactMap { $0 }
            .sink { [weak self] _ in self?.frame(bpm: ble.liveBPM, charging: ble.charging) }
            .store(in: &bag)
        ble.$charging.removeDuplicates().filter { $0 }
            .sink { [weak self] _ in self?.cancel() }
            .store(in: &bag)
        ble.$phase.removeDuplicates()
            .sink { [weak self] p in if p != .connected { self?.cancel() } }
            .store(in: &bag)
    }

    private func frame(bpm: Int?, charging: Bool, now: Date = .now) {
        guard Self.isOn, !charging else { return cancel() }
        defer { lastFrame = now }
        if let bpm, (25...230).contains(bpm) {
            noPulseSince = nil
            shown = false
            return
        }
        // A gap means Wateen wasn't watching: the 10 minutes start again.
        if let last = lastFrame, now.timeIntervalSince(last) > Self.maxGap { noPulseSince = nil }
        let since = noPulseSince ?? now
        noPulseSince = since
        guard !shown, now.timeIntervalSince(since) >= Self.delay else { return }
        shown = true
        post()
    }

    private func post() {
        let center = UNUserNotificationCenter.current()
        if !asked {
            asked = true
            center.requestAuthorization(options: [.alert]) { _, _ in }
        }
        let c = UNMutableNotificationContent()
        c.title = tr("Your band is off your wrist")
        c.body = tr("Put it back on so tonight's sleep and tomorrow's recovery stay complete.")
        c.sound = nil
        center.add(UNNotificationRequest(identifier: Self.id, content: c, trigger: nil))
    }

    /// Starts over; `shown` stays, so the same stretch off the wrist isn't announced twice.
    func cancel() {
        noPulseSince = nil
        lastFrame = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.id])
    }
}
