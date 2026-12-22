import SwiftUI
import WateenCore

/// Band status: pair, connection, firmware, battery, data lock, live heart
/// rate, sync, and the raw data files for export.
struct BandView: View {
    @ObservedObject private var band = BandHub.ble
    /// Live heart rate lives apart from the band; this page shows it beat by beat.
    @ObservedObject private var pulse = BandHub.ble.pulse
    @ObservedObject private var insights = BandInsights.shared
    @State private var confirmForget = false
    @State private var confirmErase = false
    @State private var storage = ""
    @AppStorage("band.membershipAsked") private var membershipAsked = false
    @State private var membershipStart = UnlockWindow.membershipStart ?? .now
    @State private var advanced = false
    @Environment(\.dismiss) private var dismiss

    /// Why live heart rate is blank, instead of a bare dash (night 3).
    private var liveBlankReason: String? {
        switch band.phase {
        case .unavailable: return "Bluetooth is off or not allowed for Wateen."
        case .idle: return band.isPaired ? "Wateen isn't connected to the band right now." : "Pair the band to see live heart rate."
        case .scanning, .connecting: return "Connecting to the band…"
        case .connected:
            return "Connected, but the band isn't sending heart rate. Check the band is on your wrist, and in the Whoop app that Broadcast Heart Rate is on."
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
            if band.isPaired { deviceHeader } else { unpairedHeader }
            if let problem = band.problem {
                Card {
                    Label { Text(tr(problem)).font(.w(.subheadline)) } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.caution)
                    }
                    .foregroundStyle(.wText)
                }
            }
            if case .unavailable(let why) = band.phase {
                Card { Text(tr(why)).font(.w(.subheadline)).foregroundStyle(.wText) }
            }

            if band.isPaired {
                if advanced { advancedTab } else { statusTab }
            } else { pairCard }
            }
            .padding(.horizontal, Spacing.gutter).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        // WHOOP: an X to close at the top left and an outlined (i) at the top right.
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: { Image(systemName: "xmark").font(.w(18, .semibold)).foregroundStyle(.wText) }
                    .accessibilityLabel(tr("Close"))
            }
            ToolbarItem(placement: .principal) { Text("Device settings").homeCaps(15) }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { DeviceGuideView() } label: {
                    Image(systemName: "info").font(.w(15, .semibold)).foregroundStyle(.wText)
                        .frame(width: 30, height: 30).overlay(Circle().stroke(Palette.textPrimary, lineWidth: 1.5))
                }
                .accessibilityLabel(tr("Device and battery guide"))
            }
        }
        .onAppear { refreshStorage() }
    }

    // MARK: WHOOP-096: connected to, last sync, Status | Advanced

    /// The band's name on this page, editable with the pencil.
    @AppStorage("band.displayName") private var bandName = ""
    @State private var renaming = false
    @State private var draftName = ""

    private var shownName: String {
        if !bandName.isEmpty { return bandName }
        let first = (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "").split(separator: " ").first.map(String.init)
        return first.map { tr("%@'s WHOOP", $0) } ?? "WHOOP"
    }

    /// WHOOP's battery colour: green when full enough, yellow in the middle, red when low.
    private var batteryColor: Color {
        let b = band.battery ?? 0
        return b < 20 ? Palette.recoveryLow : b < 60 ? Color(hex: 0xF5D63D) : Palette.recoveryHigh
    }

    // WHOOP's Device Settings: CONNECTED TO and the band's
    // name with a pencil, LAST SYNC with a cloud, STATUS | ADVANCED, then the band itself
    // with the battery beside it.
    private var deviceHeader: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr(band.phase == .connected ? "Connected to" : "Paired with"))
                        .homeCaps(12, color: band.phase == .connected ? Palette.recoveryHigh : Palette.textSecondary)
                    Button { draftName = shownName; renaming = true } label: {
                        HStack(spacing: 8) {
                            Text(verbatim: shownName).homeCaps(19).lineLimit(1).minimumScaleFactor(0.7)
                            Image(systemName: "pencil").font(.w(16)).foregroundStyle(.wText)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(tr("Rename the band"))
                }
                Spacer(minLength: 8)
                HStack(spacing: 12) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Last sync").homeCaps(11, color: Palette.textSecondary)
                        Text((band.lastSync.map { Fmt.calendar.isDateInToday($0) ? $0.wTime : $0.wDateTime } ?? "—").displayDigits)
                            .font(.wNum(15, .bold)).foregroundStyle(.wText)
                    }
                    Image(systemName: band.lastSync == nil ? "icloud.slash" : "checkmark.icloud").font(.w(26)).foregroundStyle(.wText)
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 34) {
                tabButton("Status", on: !advanced) { advanced = false }
                tabButton("Advanced", on: advanced) { advanced = true }
            }
            if !advanced {
                HStack(alignment: .center, spacing: 0) {
                    Image("BandRender").resizable().scaledToFit()
                        .frame(height: 300)
                        .padding(.leading, -Spacing.gutter)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom, spacing: 18) {
                        VStack(alignment: .trailing, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 1) {
                                Text(band.battery.map { "\(Int($0.rounded()))" } ?? "—").font(.wNum(44, .bold)).monospacedDigit()
                                if band.battery != nil { Text(verbatim: "%").font(.wNum(20, .bold)) }
                            }
                            .foregroundStyle(.wText)
                            Text(verbatim: band.charging ? tr("Charging") : "WHOOP 5.0").homeCaps(13, color: Palette.textSecondary)
                        }
                        GeometryReader { g in
                            Capsule().fill(Palette.textTertiary.opacity(0.35))
                                .overlay(alignment: .bottom) {
                                    Capsule().fill(batteryColor)
                                        .frame(height: g.size.height * min(1, max(0, (band.battery ?? 0) / 100)))
                                }
                        }
                        .frame(width: 6, height: 150)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tr("Battery"))
                    .accessibilityValue(band.battery.map { Fmt.percent($0) } ?? "—")
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.vertical, 12)
            }
        }
        .padding(.top, 8)
        .alert(tr("Band name"), isPresented: $renaming) {
            TextField(tr("Band name"), text: $draftName)
            Button(tr("Save")) { bandName = draftName.trimmingCharacters(in: .whitespaces) }
            Button(tr("Cancel"), role: .cancel) {}
        }
    }

    /// No band yet: the band itself, and the pairing card under it.
    private var unpairedHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Not paired").homeCaps(12, color: Palette.textSecondary)
            Text(verbatim: "WHOOP 5.0").homeCaps(19)
            // The render bleeds off the left edge in both languages, as WHOOP's does.
            HStack(spacing: 0) {
                Image("BandRender").resizable().scaledToFit()
                    .frame(height: 260)
                    .padding(.leading, -Spacing.gutter)
                Spacer(minLength: 0)
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.top, 10)
            .accessibilityHidden(true)
        }
        .padding(.top, 8)
    }

    private func tabButton(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // WHOOP: tabs sit at the leading edge, underlined to the word's width.
            VStack(spacing: 10) {
                Text(tr(title)).homeCaps(13, color: on ? Palette.textPrimary : Palette.textSecondary)
                    .fixedSize()
                Rectangle().fill(on ? Color.wText : .clear).frame(height: 2.5)
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// WHOOP-097: a squarer action row with a helper line under it.
    private func actionRow(_ title: String, _ symbol: String, _ helper: String, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(role: role, action: action) {
                HStack(spacing: 16) {
                    Image(systemName: symbol).font(.w(18)).frame(width: 26).accessibilityHidden(true)
                    Text(tr(title)).homeCaps(13.5, color: role == .destructive ? Palette.recoveryLow : Palette.textPrimary)
                    Spacer()
                }
                .foregroundStyle(role == .destructive ? Palette.recoveryLow : Palette.textPrimary)
                .padding(.horizontal, 18).frame(minHeight: 54)
                .background(Color(light: 0xF0F1F3, dark: 0x2E3237), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            Text(tr(helper)).font(.w(14)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Not paired

    private var pairCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                CardTitle(title: "Pair your Whoop 5.0", symbol: "dot.radiowaves.left.and.right", color: Palette.activity)
                Text("Put the band in pairing mode (blinking blue light) and keep it close to this iPhone.")
                    .font(.w(.footnote)).foregroundStyle(.wText2)
                FoundBands(band: band)
                Button(tr(band.phase == .scanning ? "Searching…" : "Search for bands")) { band.startScanning() }
                    .buttonStyle(.wSecondary)
                    .disabled(band.phase == .scanning)
            }
        }
    }

    // MARK: Paired

    @ViewBuilder private var advancedTab: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    CardTitle(title: "Whoop 5.0", symbol: "applewatch.side.right", color: Palette.activity)
                    Spacer()
                    StatusDot(phase: band.phase)
                }
                row("Connection", connectionText)
                row("Battery", band.battery.map { Fmt.percent($0) + (band.charging ? "، " + tr("charging") : "") })
                row("Firmware", band.firmware)
                row("Serial", band.serialSuffix.map { tr("ending %@", $0) })
                row("Data", lockText)
                if band.firmware.flatMap(FirmwareVersion.init)?.mayNeedToken == true {
                    Text(tr("Firmware 50.43 and later may hold back history until the official app has set the band up. Wateen never forges or copies that token. Live heart rate keeps working either way."))
                        .font(.w(.caption)).foregroundStyle(.wText3)
                }
            }
        }
        actionRow(band.phase == .connected ? "Disconnect" : "Connect", "dot.radiowaves.left.and.right",
                  band.phase == .connected ? "Stop talking to the band until you connect again. Nothing is deleted." : "Connect to your band again.") {
            band.phase == .connected ? band.disconnect() : band.resume()
        }
        actionRow("Sync now", "arrow.triangle.2.circlepath", band.benchmark ? "Off in Benchmark mode: Wateen only listens." : "Download what the band has stored since the last sync.") {
            band.syncNow()
        }
        .disabled(band.phase != .connected || band.benchmark)
        NavigationLink { BandAlertsView() } label: {
            HStack(spacing: 16) {
                Image(systemName: "waveform").font(.w(18)).frame(width: 26).accessibilityHidden(true)
                Text("Band alerts").homeCaps(13.5)
                Spacer()
                Image(systemName: "chevron.forward").font(.w(14, .semibold)).foregroundStyle(.wText2)
            }
            .padding(.horizontal, 18).frame(minHeight: 54)
            .background(Color(light: 0xF0F1F3, dark: 0x2E3237), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        rawDataCard
        actionRow("Unpair device", "minus.circle", "Forget the band on this iPhone. Your data stays. To pair again, also forget it in Settings > Bluetooth.", role: .destructive) {
            confirmForget = true
        }
        .confirmationDialog("Forget this band?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget", role: .destructive) { band.forget() }
        } message: { Text("Your data stays on this iPhone. To pair again, also forget it in Settings > Bluetooth.") }
        actionRow("Erase band data", "trash", "Delete the nights, baselines and raw files on this iPhone. This can't be undone.", role: .destructive) {
            confirmErase = true
        }
        .confirmationDialog("Erase all band data on this iPhone?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Erase", role: .destructive) { BandStore.shared.eraseAll(); refreshStorage(); insights.refresh() }
        } message: { Text("Nights, baselines and raw files are deleted. This can't be undone.") }
    }

    @ViewBuilder private var statusTab: some View {
        if !membershipAsked {
            AICard(title: "Whoop membership") {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Did you activate the Whoop membership?").font(.w(.subheadline, .semibold))
                    Text("While it's active, Wateen should only listen, so the Whoop app scores every night.")
                        .font(.w(.footnote)).foregroundStyle(.wText2)
                    HStack {
                        Button("Yes, keep listening") {
                            band.benchmark = true; membershipAsked = true
                            if UnlockWindow.membershipStart == nil { UnlockWindow.membershipStart = Fmt.calendar.startOfDay(for: .now) }
                            membershipStart = UnlockWindow.membershipStart ?? .now
                        }
                            .buttonStyle(.wPrimary)
                        Button("No Whoop app") { band.benchmark = false; membershipAsked = true }
                            .buttonStyle(.wSecondary)
                    }
                }
            }
        }

        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Toggle(isOn: $band.benchmark) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Benchmark mode").font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                        Text("For the Whoop membership month").font(.w(.caption)).foregroundStyle(.wText2)
                    }
                }
                .tint(Palette.brand)
                Text(tr(band.benchmark
                     ? "Wateen only listens: it records live heart rate next to the Whoop app and sends nothing to the band. It never downloads or clears history, so Whoop scores every night and you can compare. Turn on \"Broadcast Heart Rate\" in the Whoop app so the live stream is available."
                     : "Wateen talks to the band itself and downloads history, which removes it from the band. Don't use this while the Whoop app is scoring your nights."))
                    .font(.w(.caption)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        if UnlockWindow.membershipStart != nil || UnlockWindow.firstUnlocked != nil {
            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    CardTitle(title: "Whoop month", symbol: "calendar", color: Palette.ai)
                    if UnlockWindow.membershipStart != nil {
                        WDatePicker("Membership started", selection: Binding(get: { membershipStart }, set: {
                            membershipStart = $0; UnlockWindow.membershipStart = Fmt.calendar.startOfDay(for: $0)
                        }))
                        .font(.w(.subheadline))
                        if let end = UnlockWindow.membershipEnd, let left = UnlockWindow.daysLeft(until: end) {
                            row("Membership ends", tr(left == 1 ? "%@ · %lld day left" : "%@ · %lld days left", end.wDate, left))
                        }
                    }
                    if let end = UnlockWindow.windowEnd, let left = UnlockWindow.daysLeft(until: end) {
                        row("Unlock window", tr(left == 1 ? "about %lld day left" : "about %lld days left", left))
                        row("Last seen unlocked", UnlockWindow.lastUnlocked?.wDateTime)
                    }
                    Text(tr("You'll get a reminder the day before and on the last day to sync the Whoop app and export your data. The unlock window is an estimate (about 45 days from when the band first unlocked)."))
                        .font(.w(.caption)).foregroundStyle(.wText3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }

        Card {
            HStack(spacing: Spacing.m) {
                Image(systemName: "heart.fill").font(.w(.title2)).foregroundStyle(Palette.heartRate)
                    .accessibilityHidden(true)
                    .symbolEffect(.pulse, options: .repeating, isActive: band.liveBPM != nil)
                VStack(alignment: .leading, spacing: 2) {
                    Text(band.liveBPM.map { Fmt.bpm($0) } ?? "—")
                        .font(.w(.title2, .bold)).monospacedDigit().foregroundStyle(.wText)
                        .contentTransition(.numericText())
                    Text("Live heart rate").font(.w(.caption)).foregroundStyle(.wText2)
                    if band.liveBPM == nil, let why = liveBlankReason {
                        Text(tr(why)).font(.w(.caption)).foregroundStyle(.wText3).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                ClaimChip(kind: .measured)
            }
            .animation(.snappy, value: band.liveBPM)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Live heart rate")
            .accessibilityValue(band.liveBPM.map { Fmt.bpm($0) } ?? tr(liveBlankReason ?? "No data yet"))
        }

        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                CardTitle(title: "Sync", symbol: "arrow.triangle.2.circlepath", color: Palette.recovery)
                row("Status", syncText)
                row("Last sync", band.lastSync?.wDateTime)
                row("Nights recorded", String(insights.baseline.nights + (insights.night == nil ? 0 : 1)))
                Button("Sync now") { band.syncNow() }
                    .buttonStyle(.wSecondary)
                    .disabled(band.phase != .connected || band.benchmark)
            }
        }

    }

    private var rawDataCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                CardTitle(title: "Raw data", symbol: "doc.zipper", color: Palette.ai)
                Text("Every frame from the band is kept on this iPhone so the algorithms can be checked and improved. Hello replies and console text are never saved, because they hold the serial and session token. \(storage)")
                    .font(.w(.footnote)).foregroundStyle(.wText2)
                ShareLink(items: BandStore.shared.files) {
                    Label("Export files", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.wSecondary)
                NavigationLink { ReplayView() } label: {
                    Label("Replay a log", systemImage: "play.rectangle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.wSecondary)
            }
        }
    }

    private var connectionText: String {
        switch band.phase {
        case .connected: "Connected"
        case .connecting: "Waiting for the band"
        case .scanning: "Searching"
        case .idle: "Not connected"
        case .unavailable: "Bluetooth unavailable"
        }
    }

    private var lockText: String {
        switch band.lock {
        case .unknown: "Checking"
        case .unlocked: "History available"
        case .locked: "Live heart rate only"
        }
    }

    private var syncText: String {
        switch band.sync {
        case .idle: tr("Idle")
        case .syncing(let n): tr("Syncing, %lld seconds saved", n)
        case .done(let n, _): tr("Done, %lld seconds saved", n)
        case .failed(let why): why
        }
    }

    private func refreshStorage() {
        let bytes = BandStore.shared.totalBytes
        storage = bytes == 0 ? "" : tr("Using %@.", Fmt.bytes(Int64(bytes)))
    }

    private func row(_ label: String, _ value: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(tr(label)).font(.w(.subheadline)).foregroundStyle(.wText2)
            Spacer()
            Text(value.map { tr($0) } ?? "—").font(.w(.subheadline, .semibold)).foregroundStyle(value == nil ? Palette.textTertiary : Palette.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }
}

/// Bands found while scanning; tap one to pair.
struct FoundBands: View {
    @ObservedObject var band: WhoopBLETransport
    var onPick: ((UUID) -> Void)? = nil

    var body: some View {
        ForEach(band.found) { f in
            Button {
                band.connect(id: f.id)
                onPick?(f.id)
            } label: {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "dot.radiowaves.right").foregroundStyle(Palette.activity)
                    Text(f.name).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                    Spacer()
                    Text(tr(band.savedID == f.id && band.phase == .connecting ? "Connecting…" : "Pair"))
                        .font(.w(.footnote, .semibold)).foregroundStyle(Palette.activity)
                }
                .padding(.vertical, 8)
            }
            .buttonStyle(.plain)
        }
    }
}

struct StatusDot: View {
    let phase: WhoopBLETransport.Phase
    var body: some View {
        Circle()
            .fill(phase == .connected ? Palette.recovery : phase == .connecting || phase == .scanning ? Palette.caution : Palette.textTertiary)
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }
}
