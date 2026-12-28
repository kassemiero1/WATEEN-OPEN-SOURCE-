import SwiftUI
import AVFoundation

/// "Pair your band": five pages, all white in light mode and all black in dark mode. Each clip comes in both, on the page's own colour, so it has no edge.
/// Tapping a band on the last page pairs it. Clips are optional bundle resources
/// (Resources/Pairing); without them each page shows a drawn stand-in.
struct PairingFlow: View {
    var onBack: () -> Void
    var onSkip: () -> Void
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var page: Int = {
        #if DEBUG
        if let p = UITestHook.arg("page").flatMap(Int.init) { return p }
        #endif
        return 0
    }()
    @State private var forward = true
    @State private var help: Help?
    @ObservedObject private var band = BandHub.ble

    struct Page {
        let title: String
        let body: String
        let button: String
        let link: Help?
        let media: String
        /// The clip's height over its width.
        let aspect: CGFloat
        let symbol: String
    }

    enum Help: String, Identifiable {
        case fit, light
        var id: String { rawValue }
        var question: String { self == .fit ? "Need help?" : "Not seeing the blue light?" }
    }

    static let pages: [Page] = [
        Page(title: "Unbox your band",
             body: "Have the sensor, the strap and the charger ready. The charger wakes the sensor up the first time.",
             button: "Get started", link: nil, media: "unbox.jpg", aspect: 912 / 786, symbol: "shippingbox"),
        Page(title: "Put it on",
             body: "Slide the band on so it feels snug but comfortable. Adjust it by opening the clasp and pulling the loose end.",
             button: "Next", link: .fit, media: "puton.mp4", aspect: 912 / 786, symbol: "applewatch.side.right"),
        Page(title: "Wake it up",
             body: "Slide the charger onto the sensor to wake it and start pairing.",
             button: "Next", link: nil, media: "wake.mp4", aspect: 1010 / 786, symbol: "bolt.fill"),
        Page(title: "Check for pairing mode",
             body: "A blinking blue light on the side of the sensor means it is ready to pair with Wateen.",
             button: "Start pairing", link: .light, media: "pairing.mp4", aspect: 1010 / 786, symbol: "light.beacon.max.fill"),
        Page(title: "Select your band",
             body: "If more than one band shows up, match the serial number on the side of your sensor.",
             button: "Continue", link: .light, media: "select.mp4", aspect: 716 / 786, symbol: "dot.radiowaves.left.and.right"),
    ]

    private var current: Page { Self.pages[page] }
    private var last: Bool { page == Self.pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            SetupTop(step: OnboardingView.Step.band.rawValue, steps: OnboardingView.Step.done.rawValue - 1) { back() }
            ZStack {
                SetupPage(title: current.title, subtitle: current.body) {
                    stage(current)
                    if last { bands }
                    if let link = current.link {
                        Button { help = link } label: {
                            Text(verbatim: tr(link.question)).font(.w(14, .medium)).foregroundStyle(Palette.activity)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .id(page)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                    removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            }
            .frame(maxHeight: .infinity)
            bottomRow
                .padding(.horizontal, Spacing.gutter)
                .padding(.bottom, 10)
        }
        .background { Color(light: 0xFFFFFF, dark: 0x000000).ignoresSafeArea() }
        .sensoryFeedback(.selection, trigger: page)
        .onAppear { if last { band.startScanning() } }
        .onChange(of: page) {
            if last { band.startScanning() } else if band.phase == .scanning { band.stopScanning() }
        }
        .sheet(item: $help) { HelpSheet(kind: $0) }
    }

    // MARK: The band

    private func stage(_ p: Page) -> some View {
        // The last clip is cut close, so it gets a little room above and below.
        let above: CGFloat = p.media == "select.mp4" ? 14 : 0
        let name = p.media.replacingOccurrences(of: ".", with: scheme == .dark ? "-dark." : "-light.")
        return PairingMedia(name: name, symbol: p.symbol, still: reduceMotion)
            .id(name)
            .aspectRatio(1 / p.aspect, contentMode: .fit)
            .frame(maxWidth: 420)
            .padding(.top, above)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    // MARK: Bands nearby

    private var bands: some View {
        VStack(spacing: 0) {
            if band.found.isEmpty && band.isPaired {
                // A connected band doesn't advertise, so it would never be "found" again.
                bandRow("Already paired", "Your band is set up.") {
                    Image(systemName: "checkmark").font(.w(14, .bold)).foregroundStyle(Palette.recovery)
                }
            } else if band.found.isEmpty {
                bandRow("Looking for your band…", bluetoothNote ?? "Keep it close, with the blue light blinking") {
                    if bluetoothNote == nil { ProgressView() }
                }
            } else {
                ForEach(Array(band.found.prefix(3).enumerated()), id: \.element.id) { i, f in
                    if i > 0 { Divider().overlay(.wSeparator) }
                    Button { band.connect(id: f.id); onFinish() } label: {
                        bandRow(f.name, "Tap to choose this band", ownTitle: true) {
                            Image(systemName: "chevron.forward").font(.w(14, .semibold)).foregroundStyle(.wText2)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .background(Color(light: 0xF1F3F4, dark: 0x1B1D1F), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func bandRow<T: View>(_ title: String, _ detail: String, ownTitle: Bool = false, @ViewBuilder trailing: () -> T) -> some View {
        HStack(spacing: 8) {
            SetupRow(symbol: "dot.radiowaves.left.and.right", color: Palette.activity, title: title, detail: detail, ownTitle: ownTitle)
            trailing()
        }
        .padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }

    private var bluetoothNote: String? {
        if case .unavailable(let why) = band.phase { return why }
        return nil
    }

    // MARK: Buttons

    private var bottomRow: some View {
        HStack(spacing: 12) {
            if !(last && band.found.isEmpty && band.isPaired) {
                Button { band.stopScanning(); onSkip() } label: { Text(verbatim: tr("Pair later")) }
                    .buttonStyle(SetupButtonStyle(filled: false))
                    .frame(maxWidth: last ? .infinity : 128)
            }
            if !last || (band.found.isEmpty && band.isPaired) {
                Button { next() } label: { Text(verbatim: tr(current.button)) }
                    .buttonStyle(SetupButtonStyle())
            }
        }
    }

    private func next() {
        if last { band.stopScanning(); onFinish(); return }
        forward = true
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.88)) { page += 1 }
    }

    private func back() {
        if page == 0 { onBack(); return }
        forward = false
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.88)) { page -= 1 }
    }
}

// MARK: - Media

/// A looping, muted clip (or a still) from the bundle, with a drawn stand-in.
private struct PairingMedia: View {
    let name: String
    let symbol: String
    let still: Bool

    var body: some View {
        let parts = name.split(separator: ".").map(String.init)
        if parts.count == 2, let url = Bundle.main.url(forResource: parts[0], withExtension: parts[1]) {
            if parts[1] == "mp4" {
                LoopingVideo(url: url, still: still)
            } else if let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image).resizable().scaledToFill()
            }
        } else {
            StandIn(symbol: symbol)
        }
    }
}

private struct StandIn: View {
    let symbol: String
    var body: some View {
        ZStack {
            Color.clear
            Image(systemName: symbol)
                .font(.w(88, .light))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0x9EDCFF), Color(hex: 0x4AA8FF)], startPoint: .top, endPoint: .bottom))
                .symbolEffect(.pulse, options: .repeating)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityHidden(true)
    }
}

private struct LoopingVideo: UIViewRepresentable {
    let url: URL
    let still: Bool

    func makeUIView(context: Context) -> PlayerView {
        let v = PlayerView()
        let item = AVPlayerItem(url: url)
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        v.looper = AVPlayerLooper(player: player, templateItem: item)
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspectFill
        if !still { player.play() }
        return v
    }

    func updateUIView(_ v: PlayerView, context: Context) {}

    static func dismantleUIView(_ v: PlayerView, coordinator: ()) {
        v.playerLayer.player?.pause()
        v.looper = nil
    }

    final class PlayerView: UIView {
        var looper: AVPlayerLooper?
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

private struct HelpSheet: View {
    let kind: PairingFlow.Help
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr(kind == .fit ? "Getting the fit right" : "No blue light?"))
                .font(.w(.title3, .bold)).foregroundStyle(.wText)
            Text(tr(kind == .fit
                 ? "Wear the sensor on top of your wrist, about a finger's width above the wrist bone. It should not slide around when you move your arm, and you should still be able to fit a finger under the strap."
                 : "Charge the sensor for at least 10 minutes, then slide the charger on again. If the band was paired with another phone, remove it from that phone's Bluetooth settings first, and keep it close to this iPhone."))
                .font(.w(.body)).foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.fraction(0.35)])
        .presentationBackground(Color(light: 0xFFFFFF, dark: 0x1A1B1F))
    }
}
