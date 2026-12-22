import SwiftUI
import AVFoundation

/// "Pair your band": five pages on an always-dark stage, like Apple's product
/// setup cards. Each page has a looping clip over its own matched gradient so the
/// clip edge disappears, and the next button's ring fills before it can be tapped.
/// Clips are optional bundle resources (Resources/Pairing); without them each page
/// shows a drawn stand-in over the same gradient.
struct PairingFlow: View {
    var onBack: () -> Void
    var onSkip: () -> Void
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Int = {
        #if DEBUG
        if let p = UITestHook.arg("page").flatMap(Int.init) { return p }
        #endif
        return 0
    }()
    @State private var forward = true
    @State private var fill: CGFloat = 0
    @State private var ready = false
    @State private var help: Help?
    @State private var chosen: UUID?
    @ObservedObject private var band = BandHub.ble

    struct Page {
        let title: String
        let body: String
        let button: String
        let link: String?
        let media: String
        let top: CGFloat, height: CGFloat
        let stops: [(UInt32, CGFloat)]
        let fadeTop: Bool
        let symbol: String
    }

    enum Help: String, Identifiable {
        case fit, light
        var id: String { rawValue }
    }

    static let pages: [Page] = [
        Page(title: "Unbox your band",
             body: "Have the sensor, the strap and the charger ready. The charger wakes the sensor up the first time.",
             button: "Get started", link: nil, media: "unbox.jpg", top: 129, height: 456,
             stops: [(0x283036, 0), (0x1F282D, 129), (0x1E2326, 175), (0x14171C, 357), (0x13171A, 585)],
             fadeTop: true, symbol: "shippingbox"),
        Page(title: "Put it on",
             body: "Slide the band on so it feels snug but comfortable. Adjust it by opening the clasp and pulling the loose end.",
             button: "Next", link: "Need help?", media: "puton.mp4", top: 98, height: 456,
             stops: [(0x283036, 0), (0x1E242A, 98), (0x1A2026, 144), (0x161A1E, 235), (0x13171B, 372), (0x12161A, 554)],
             fadeTop: true, symbol: "applewatch.side.right"),
        Page(title: "Wake it up",
             body: "Slide the charger onto the sensor to wake it and start pairing.",
             button: "Next", link: nil, media: "wake.mp4", top: 49, height: 505,
             stops: [(0x262C32, 0), (0x21272D, 49), (0x1E242A, 99), (0x191D21, 200), (0x13171B, 352), (0x12161A, 553)],
             fadeTop: true, symbol: "bolt.fill"),
        Page(title: "Check for pairing mode",
             body: "A blinking blue light on the side of the sensor means it is ready to pair with Wateen.",
             button: "Start pairing", link: "Not seeing the blue light?", media: "pairing.mp4", top: 49, height: 505,
             stops: [(0x262D33, 0), (0x22282E, 49), (0x1E242A, 99), (0x171D21, 200), (0x13171B, 352), (0x12161A, 553)],
             fadeTop: true, symbol: "light.beacon.max.fill"),
        Page(title: "Select your band",
             body: "If more than one band shows up, match the serial number on the side of your sensor.",
             button: "Pair", link: nil, media: "select.mp4", top: 196, height: 358,
             stops: [(0x283036, 0), (0x21252B, 196), (0x1B2127, 231), (0x171D21, 303), (0x13171B, 410), (0x101114, 554)],
             fadeTop: false, symbol: "dot.radiowaves.left.and.right"),
    ]

    private var current: Page { Self.pages[page] }

    var body: some View {
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top, bottom = geo.safeAreaInsets.bottom
            let w = geo.size.width, h = geo.size.height + top + bottom
            let k = w / 393
            ZStack(alignment: .topLeading) {
                stage(current, width: w, k: k)
                    .frame(width: w, height: h, alignment: .top)
                    .id(page)
                    .transition(.opacity.animation(.easeInOut(duration: 0.6)))

                copy(k: h / 852)
                    .frame(width: w)
                    .offset(y: 572 * h / 852)

                topRow
                    .frame(width: w)
                    .offset(y: max(top, 20) + 4)

                bottomRow
                    .padding(.horizontal, 24)
                    .frame(width: w, height: 64)
                    .offset(y: h - max(bottom, 16) - 24 - 64)
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .ignoresSafeArea()
        }
        .background(Color(hex: 0x13171A).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task(id: page) { await runRing() }
        .onChange(of: page) {
            if page == Self.pages.count - 1 { band.startScanning() } else if band.phase == .scanning { band.stopScanning() }
        }
        .sheet(item: $help) { HelpSheet(kind: $0) }
    }

    // MARK: Stage (gradient + media, one layer)

    private func stage(_ p: Page, width w: CGFloat, k: CGFloat) -> some View {
        ZStack(alignment: .top) {
            LinearGradient(stops: p.stops.map { .init(color: Color(hex: $0.0), location: min(1, $0.1 / 852)) },
                           startPoint: .top, endPoint: .bottom)
            PairingMedia(name: p.media, symbol: p.symbol, still: reduceMotion)
                .frame(width: w, height: p.height * k)
                .clipped()
                .mask {
                    LinearGradient(stops: [
                        .init(color: p.fadeTop ? .clear : .black, location: 0),
                        .init(color: .black, location: p.fadeTop ? 0.06 : 0),
                        .init(color: .black, location: p.fadeTop ? 0.90 : 0.88),
                        .init(color: .clear, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
                .modifier(Settle(active: !reduceMotion))
                .offset(y: p.top * k)
        }
    }

    // MARK: Copy

    private func copy(k: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr(current.title))
                .font(.w(28, .bold))
                .tracking(-0.56)
                .foregroundStyle(.wText)
                .accessibilityAddTraits(.isHeader)
            Text(tr(current.body))
                .font(.w(16))
                .lineSpacing(16 * 0.45 - 4)
                .foregroundStyle(.wText2)
                .fixedSize(horizontal: false, vertical: true)
            if let link = current.link {
                Button(tr(link)) { help = page == 1 ? .fit : .light }
                    .font(.w(14, .semibold))
                    .foregroundStyle(Color(hex: 0x6FB4FF))
                    .frame(minHeight: 44)
            }
            if page == 4 { foundRow.padding(.top, 4) }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(page)
        .transition(reduceMotion ? .opacity : .asymmetric(
            insertion: .offset(x: forward ? 24 : -24).combined(with: .opacity),
            removal: .opacity))
    }

    @ViewBuilder private var foundRow: some View {
        if band.found.isEmpty && band.isPaired {
            // A connected band doesn't advertise, so it would never be "found" again.
            bandRow(title: "Already paired", detail: "Your band is set up. Tap the arrow to continue.", trailing: "Paired", selected: true)
        } else if band.found.isEmpty {
            bandRow(title: "Looking for your band…",
                    detail: bluetoothNote ?? "Keep it close, with the blue light blinking", trailing: nil, selected: false)
        } else {
            VStack(spacing: 8) {
                ForEach(band.found.prefix(3)) { f in
                    Button { chosen = f.id } label: {
                        bandRow(title: f.name, detail: band.found.count > 1 ? "Tap to choose this band" : "Ready to pair",
                                trailing: "Found", selected: (chosen ?? band.found.first?.id) == f.id)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var bluetoothNote: String? {
        if case .unavailable(let why) = band.phase { return why }
        return nil
    }

    private func bandRow(title: String, detail: String, trailing: String?, selected: Bool) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(red: 74 / 255, green: 168 / 255, blue: 1).opacity(0.14))
                .frame(width: 40, height: 40)
                .overlay { Image(systemName: "dot.radiowaves.right").font(.w(17, .semibold)).foregroundStyle(Color(hex: 0x4AA8FF)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(title)).font(.w(15, .semibold)).foregroundStyle(.wText)
                Text(tr(detail)).font(.w(13)).foregroundStyle(.wText2)
            }
            Spacer(minLength: 0)
            if let trailing {
                Text(tr(trailing)).font(.w(13, .semibold)).foregroundStyle(Color(hex: 0x6FB4FF))
            } else {
                ProgressView().tint(.wText2)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .modifier(GlassCard())
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color(hex: 0x4AA8FF).opacity(selected && band.found.count > 1 ? 0.8 : 0), lineWidth: 1.5)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Top and bottom rows

    private var topRow: some View {
        HStack {
            Button { back() } label: {
                Image(systemName: "chevron.backward")
                    .font(.w(17, .semibold))
                    .foregroundStyle(.wText)
                    .frame(width: 44, height: 44)
                    .modifier(GlassCircle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back")
            Spacer()
            Button("Pair later") { band.stopScanning(); onSkip() }
                .font(.w(15, .semibold))
                .foregroundStyle(.wText2)
                .frame(minHeight: 44)
        }
        .padding(.leading, 16)
        .padding(.trailing, 20)
    }

    private var bottomRow: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                ForEach(Self.pages.indices, id: \.self) { i in
                    Capsule()
                        .fill(i == page ? Color.wText : Color.wText.opacity(0.28))
                        .frame(width: i == page ? 18 : 6, height: 6)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: page)
            .accessibilityElement()
            .accessibilityLabel("Page \(page + 1) of \(Self.pages.count)")
            Spacer()
            Text(tr(current.button).uppercased())
                .font(.w(13, .bold))
                .tracking(1.04)
                .foregroundStyle(.wText)
                .opacity(ready ? 1 : 0.45)
                .contentTransition(.opacity)
                .accessibilityHidden(true)
            NextRing(fill: fill, ready: ready && (page < Self.pages.count - 1 || !band.found.isEmpty || band.isPaired)) { next() }
                .accessibilityLabel(tr(current.button))
        }
    }

    // MARK: Behaviour

    private func runRing() async {
        ready = false
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { fill = 0 }
        if reduceMotion { fill = 1; ready = true; return }
        try? await Task.sleep(for: .milliseconds(400))
        withAnimation(.linear(duration: 2.4)) { fill = 1 }
        try? await Task.sleep(for: .milliseconds(2400))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.35)) { ready = true }
    }

    private func next() {
        guard ready else { return }
        // Pairing with nothing found would finish as if it worked; "Pair later" is for skipping.
        if page == Self.pages.count - 1 && band.found.isEmpty && !band.isPaired { return }
        if page == Self.pages.count - 1 {
            if let id = chosen ?? band.found.first?.id { band.connect(id: id) } else { band.stopScanning() }
            onFinish(); return
        }
        forward = true
        withAnimation(.easeInOut(duration: 0.55)) { page += 1 }
    }

    private func back() {
        if page == 0 { onBack(); return }
        forward = false
        withAnimation(.easeInOut(duration: 0.55)) { page -= 1 }
    }
}

/// New media settles from 102.5 % to 100 % over 0.9 s.
private struct Settle: ViewModifier {
    let active: Bool
    @State private var settled = false
    func body(content: Content) -> some View {
        content
            .scaleEffect(active && !settled ? 1.025 : 1)
            .onAppear {
                guard active else { return }
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.9)) { settled = true }
            }
    }
}

/// 52 pt button inside a 64 pt ring that fills clockwise from 12 o'clock.
private struct NextRing: View {
    let fill: CGFloat
    let ready: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.10), lineWidth: 2.5).frame(width: 64, height: 64)
                Circle()
                    .trim(from: 0, to: fill)
                    .stroke(Color(hex: 0x3C8DFF), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 64, height: 64)
                    .opacity(ready ? 0 : 1)
                Circle()
                    .fill(LinearGradient(colors: [Color(hex: 0x5AB0FF), Color(hex: 0x2F6BEF)],
                                         startPoint: UnitPoint(x: 0.16, y: 0.13), endPoint: UnitPoint(x: 0.84, y: 0.87)))
                    .opacity(ready ? 1 : 0)
                    .frame(width: 52, height: 52)
                    .shadow(color: Color(red: 47 / 255, green: 107 / 255, blue: 239 / 255).opacity(ready ? 0.35 : 0), radius: 10, y: 8)
                Circle().strokeBorder(Color.white.opacity(ready ? 0 : 0.28), lineWidth: 1.5).frame(width: 52, height: 52)
                Image(systemName: "arrow.forward")
                    .font(.w(18, .semibold))
                    .foregroundStyle(ready ? Color.white : Color.wText.opacity(0.6))
            }
            .frame(width: 64, height: 64)
            .contentShape(Circle())
        }
        .buttonStyle(RingPress())
        .allowsHitTesting(ready)
        .sensoryFeedback(.impact(weight: .light), trigger: ready) { _, now in now }
    }
}

private struct RingPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

private struct GlassCircle: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: Circle())
        } else {
            content.background(.ultraThinMaterial, in: Circle())
                .overlay { Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 1) }
        }
    }
}

private struct GlassCard: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
                .overlay { shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
        }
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
            PairingPulse().frame(height: 220)
                .opacity(symbol == "dot.radiowaves.left.and.right" || symbol == "light.beacon.max.fill" ? 1 : 0)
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
        .presentationBackground(Color(hex: 0x1A1B1F))
        .environment(\.colorScheme, .dark)
    }
}
