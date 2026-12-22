import SwiftUI
import WateenCore

// MARK: - Settings > Band alerts

extension BuzzStyle {
    var title: String {
        switch self {
        case .single: "One buzz"
        case .double: "Two buzzes"
        case .triple: "Three buzzes"
        case .long: "Long buzz"
        }
    }
}

extension BandAlertKind {
    var title: String {
        switch self {
        case .bedtime: "Wind-down"
        case .stress: "High stress"
        case .strainTarget: "Strain target reached"
        case .workout: "Workout detected"
        case .lowBattery: "Low band battery"
        }
    }

    var detail: String {
        switch self {
        case .bedtime: "30 minutes before bed, from your sleep goal and wake time."
        case .stress: "When stress stays high for 10 minutes while you're still. At most once every 2 hours."
        case .strainTarget: "Once a day, when today's strain reaches your target."
        case .workout: "When Wateen finds a workout in your heart rate."
        case .lowBattery: "When the band drops to 20%. Again only after it's charged."
        }
    }

    var symbol: String {
        switch self {
        case .bedtime: "bed.double.fill"
        case .stress: "waveform.path.ecg"
        case .strainTarget: "flame.fill"
        case .workout: "figure.run"
        case .lowBattery: "battery.25"
        }
    }

    var color: Color {
        switch self {
        case .bedtime: Palette.sleep
        case .stress: Palette.ai
        case .strainTarget: Palette.strain
        case .workout: Palette.activity
        case .lowBattery: Palette.alert
        }
    }
}

struct BandAlertsView: View {
    @ObservedObject private var center = BandAlertCenter.shared
    @ObservedObject private var ble = BandHub.ble
    @AppStorage(BandBuzzer.benchmarkKey) private var benchmarkBuzz = false

    var body: some View {
        Screen(title: "Band alerts") {
            Text(tr("Your band buzzes for Wateen's own alerts. Each one has its own pattern, so you know which it is without looking."))
                .font(.w(.footnote)).foregroundStyle(.wText2)

            ForEach(BandAlertKind.allCases) { kind in
                AlertRow(kind: kind)
            }

            Text(tr("Quiet while you sleep: nothing buzzes between bedtime and your wake time. Wateen has to be connected to the band, so leave it in the background."))
                .font(.w(.caption)).foregroundStyle(.wText3)

            SectionHeader("Phone reminders")
            OffWristCard()

            if ble.benchmark {
                SectionHeader("Benchmark mode")
                Card {
                    Toggle(isOn: $benchmarkBuzz) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr("Buzz during benchmark mode")).font(.w(.subheadline, .semibold))
                            Text(tr("Benchmark mode keeps Wateen from writing to the band. This lets buzzes through, and nothing else. Night data and the Whoop app aren't touched."))
                                .font(.w(.caption)).foregroundStyle(.wText2)
                        }
                    }
                    .tint(Palette.brand)
                }
            }

            SectionHeader("Double-tap")
            DoubleTapCard()

            SectionHeader("Try a pattern")
            PatternLab()

            if !center.recent.isEmpty {
                SectionHeader("Recent buzzes")
                Card {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        ForEach(center.recent) { f in
                            HStack {
                                Text(tr(f.kind.title)).font(.w(.subheadline))
                                Spacer()
                                Text(f.at.wFormatted(.dateTime.weekday(.abbreviated).hour().minute()))
                                    .font(.w(.footnote)).foregroundStyle(.wText2).monospacedDigit()
                                if !f.sent {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.caution)
                                        .accessibilityLabel(tr("Not sent"))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct AlertRow: View {
    let kind: BandAlertKind
    @AppStorage private var isOn: Bool
    @AppStorage private var styleRaw: String
    @State private var status: String?
    @State private var testing = false

    init(kind: BandAlertKind) {
        self.kind = kind
        _isOn = AppStorage(wrappedValue: false, BandAlertCenter.onKey(kind))
        _styleRaw = AppStorage(wrappedValue: kind.defaultStyle.rawValue, BandAlertCenter.styleKey(kind))
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    CardTitle(title: kind.title, symbol: kind.symbol, color: kind.color)
                    Spacer()
                    Toggle(tr(kind.title), isOn: $isOn.animation(.snappy)).labelsHidden().tint(kind.color)
                }
                Text(tr(kind.detail)).font(.w(.footnote)).foregroundStyle(.wText2)
                if isOn {
                    HStack(spacing: Spacing.s) {
                        Picker(tr("Pattern"), selection: $styleRaw) {
                            ForEach(BuzzStyle.allCases) { Text(tr($0.title)).tag($0.rawValue) }
                        }
                        .pickerStyle(.menu)
                        .tint(Palette.textPrimary)
                        Spacer()
                        Button {
                            Task {
                                testing = true
                                status = await BandAlertCenter.shared.buzz(kind, test: true)
                                testing = false
                            }
                        } label: { Text(tr(testing ? "Buzzing…" : "Test")) }
                        .buttonStyle(.wWell)
                        .frame(width: 110)
                        .disabled(testing)
                    }
                    .transition(.opacity)
                    if let status {
                        Text(tr(status)).font(.w(.caption)).foregroundStyle(.wText2)
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: isOn)
    }
}

private struct DoubleTapCard: View {
    @ObservedObject private var taps = BandTaps.shared
    @State private var result: String?
    @State private var learned = BandTaps.learned

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                CardTitle(title: "Double-tap to stop", symbol: "hand.tap.fill", color: Palette.brand)
                Text(tr(learned == nil
                        ? "Teach Wateen your band's double-tap. Then a double-tap stops a buzz and a ringing iPhone alarm."
                        : "Learned. A double-tap stops a buzz and a ringing iPhone alarm."))
                    .font(.w(.footnote)).foregroundStyle(.wText2)

                switch taps.phase {
                case .baseline:
                    Label { Text(tr("The band is buzzing. Keep still, don't tap.")) } icon: { ProgressView() }
                        .font(.w(.subheadline, .semibold))
                case .tapping:
                    Label { Text(tr("Now double-tap the band, 3 times.")) } icon: { Image(systemName: "hand.tap.fill").foregroundStyle(Palette.brand) }
                        .font(.w(.subheadline, .semibold))
                case .idle:
                    HStack(spacing: Spacing.s) {
                        Button {
                            Task {
                                result = await taps.learn()
                                learned = BandTaps.learned
                            }
                        } label: { Text(tr(learned == nil ? "Learn double-tap" : "Learn again")) }
                        .buttonStyle(.wSolid)
                        if learned != nil {
                            Button { taps.forget(); learned = nil; result = nil } label: { Text(tr("Forget")) }
                                .buttonStyle(.wWell)
                        }
                    }
                }
                if let result { Text(tr(result)).font(.w(.caption)).foregroundStyle(.wText2) }
                if let last = taps.lastTap {
                    Text(tr("Last double-tap: %@", last.wFormatted(.dateTime.hour().minute().second())))
                        .font(.w(.caption)).foregroundStyle(.wText3)
                }
                if !taps.log.isEmpty {
                    DisclosureGroup(tr("What the band sent")) {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(taps.log.enumerated()), id: \.offset) { _, line in
                                Text(verbatim: line).font(.caption.monospaced()).foregroundStyle(.wText2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, .leftToRight)
                    }
                    .font(.w(.footnote))
                }
            }
        }
    }
}

/// Plays any effect bytes on the band, to find new patterns. Always stops after 5 s.
private struct PatternLab: View {
    @State private var effects = "47, 152"
    @State private var repeats = 1
    @State private var status: String?
    @State private var playing = false

    private var pattern: HapticPattern? {
        let bytes = effects.split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { UInt8($0) }
        let p = HapticPattern(effects: bytes, repeats: UInt8(repeats))
        return bytes.isEmpty || !p.isValid ? nil : p
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(tr("Effect numbers (0 to 251, up to 8). Wateen sends stop after 5 seconds."))
                    .font(.w(.footnote)).foregroundStyle(.wText2)
                TextField("47, 152", text: $effects)
                    .keyboardType(.numbersAndPunctuation)
                    .font(.body.monospaced())
                    .padding(10)
                    .background(Palette.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .environment(\.layoutDirection, .leftToRight)
                Stepper(value: $repeats, in: 0...7) {
                    Text(tr("Repeats: %lld", repeats)).font(.w(.subheadline))
                }
                HStack(spacing: Spacing.s) {
                    Button {
                        guard let p = pattern else { status = "Those numbers aren't valid."; return }
                        Task {
                            playing = true
                            do { try await BandBuzzer.play(p, seconds: 5); status = "Played." }
                            catch { status = BandAlarmSync.message(for: error) }
                            playing = false
                        }
                    } label: { Text(tr(playing ? "Buzzing…" : "Play")) }
                    .buttonStyle(.wSolid)
                    .disabled(playing)
                    Button { Task { await BandBuzzer.stopNow() } } label: { Text(tr("Stop")) }
                        .buttonStyle(.wWell)
                }
                if let status { Text(tr(status)).font(.w(.caption)).foregroundStyle(.wText2) }
            }
        }
    }
}

/// The off-wrist phone reminder: on by default.
private struct OffWristCard: View {
    @State private var on = OffWristReminder.isOn
    var body: some View {
        Card {
            Toggle(isOn: $on) {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "applewatch.slash").foregroundStyle(Palette.alert).frame(width: 26).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tr("Band off your wrist")).font(.w(.subheadline, .semibold))
                        Text(tr("A silent phone notification when the band is connected but hasn't felt your pulse for 10 minutes. Once, until you put it back on. Not while it charges."))
                            .font(.w(.caption)).foregroundStyle(.wText2)
                    }
                }
            }
            .tint(Palette.brand)
            .onChange(of: on) {
                OffWristReminder.isOn = on
                if !on { OffWristReminder.shared.cancel() }
            }
        }
    }
}
