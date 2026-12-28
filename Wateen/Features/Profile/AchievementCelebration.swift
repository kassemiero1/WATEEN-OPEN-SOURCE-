import SwiftUI
import WateenCore

// MARK: - A new achievement, over Home
//
// Home stays behind, blurred. The medal spins in with rays, confetti and a tap you feel;
// then Share, See details, or carry on. Several earned at once come one after another.

struct AchievementCelebrationView: View {
    let badges: [AchievementBadge]
    let done: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The app's look: this screen is always dark, over a light Home too.
    @Environment(\.colorScheme) private var scheme
    @State private var index = 0
    @State private var shown = false
    @State private var landed = false
    @State private var shine = false
    @State private var turn = false
    @State private var burst = Date.distantPast
    @State private var shareImage: Image?
    @State private var details = false

    private var badge: AchievementBadge { badges[index] }
    private var last: Bool { index == badges.count - 1 }

    var body: some View {
        let b = badge
        let accent = AchievementLook.accent(b.category)
        ZStack {
            Rectangle().fill(.ultraThinMaterial).ignoresSafeArea()
            Color.black.opacity(scheme == .light ? 0.9 : 0.62).ignoresSafeArea()
            RadialGradient(colors: [accent.opacity(0.5), .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: 330)
                .ignoresSafeArea()
                .opacity(landed ? 1 : 0)
            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
                medal(b, accent)
                words(b, accent).padding(.top, 54)
                Spacer(minLength: 0)
                buttons(b)
            }
            .padding(.horizontal, 24).padding(.bottom, 12)
            if !reduceMotion {
                Confetti(start: burst, colors: [accent, Color(hex: 0xFFD35C), .white, AchievementLook.accent(.activities), Color(hex: 0xFF7A8C)])
                    .ignoresSafeArea()
            }
        }
        .opacity(shown ? 1 : 0)
        .environment(\.colorScheme, .dark)
        .statusBarHidden(scheme == .light)   // its clock would be black on black
        .sensoryFeedback(.success, trigger: landed) { _, now in now }
        .task(id: index) { await present() }
        .sheet(isPresented: $details) {
            NavigationStack {
                AchievementDetailView(id: b.id)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button { details = false } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("Close")) } }
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button(action: close) {
                Image(systemName: "xmark").font(.w(17, .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(.white.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Close"))
            Spacer()
            if badges.count > 1 {
                Text(tr("%lld of %lld", index + 1, badges.count)).font(.w(14, .semibold)).foregroundStyle(.white.opacity(0.75))
            }
        }
        .padding(.top, 8)
    }

    private func medal(_ b: AchievementBadge, _ accent: Color) -> some View {
        AchievementArt(badge: b, scale: 3)
            .overlay {
                // A glint that crosses the medal once it lands.
                LinearGradient(colors: [.clear, .white.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 70, height: 420).rotationEffect(.degrees(24))
                    .offset(x: shine ? 260 : -260)
                    .blendMode(.plusLighter)
                    .mask { AchievementArt(badge: b, scale: 3) }
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                if b.kind != .state {
                    Text(Fmt.number(b.reached)).font(.wNum(78, .bold)).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.75), radius: 6, y: 2).fixedSize()
                        .offset(y: 40)
                        .scaleEffect(landed ? 1 : 0.4).opacity(landed ? 1 : 0)
                }
            }
            .scaleEffect(landed ? 1 : 0.15)
            .rotation3DEffect(.degrees(landed || reduceMotion ? 0 : -540), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .background {
                AchievementRays()
                    .fill(RadialGradient(colors: [accent.opacity(0.55), .clear], center: .center, startRadius: 60, endRadius: 290))
                    .frame(width: 580, height: 580)
                    .rotationEffect(.degrees(turn ? 360 : 0))
                    .opacity(landed ? 1 : 0)
                    .allowsHitTesting(false)
            }
            .frame(height: 230)
            .accessibilityHidden(true)
    }

    private func words(_ b: AchievementBadge, _ accent: Color) -> some View {
        VStack(spacing: 10) {
            Text("Achievement unlocked").homeCaps(13, color: accent)
            Text(b.shownTitle).font(.w(32, .bold)).foregroundStyle(.white)
                .multilineTextAlignment(.center).minimumScaleFactor(0.7).lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            Text(b.shownDetail).font(.w(16)).foregroundStyle(.white.opacity(0.78))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Text(tr(AchievementMetal.of(b).medalName)).font(.w(13, .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).frame(height: 30)
                    .background(.white.opacity(0.16), in: Capsule())
                if b.kind == .milestones {
                    Text(tr("Next at %lld", b.next)).font(.w(13)).foregroundStyle(.white.opacity(0.7))
                }
            }
            .padding(.top, 4)
        }
        .id(index)
        .opacity(landed ? 1 : 0)
        .offset(y: landed || reduceMotion ? 0 : 24)
        .accessibilityElement(children: .combine)
    }

    private func buttons(_ b: AchievementBadge) -> some View {
        VStack(spacing: 10) {
            ShareLink(item: shareImage ?? Image(systemName: "rosette"),
                      preview: SharePreview(b.shownTitle, image: shareImage ?? Image(systemName: "rosette"))) {
                Label { Text("Share achievement") } icon: { Image(systemName: "square.and.arrow.up") }
                    .font(.w(17, .semibold)).foregroundStyle(.black)
                    .frame(maxWidth: .infinity).frame(height: 56)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(shareImage == nil)
            HStack(spacing: 10) {
                quiet("See details") { details = true }
                quiet(last ? "Done" : "Next") { if last { close() } else { next() } }
            }
        }
        .opacity(landed ? 1 : 0)
    }

    private func quiet(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(tr(label)).font(.w(16, .semibold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(.white.opacity(0.14), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func present() async {
        Achievements.shared.markCelebrated([badge])
        shareImage = AchievementShareCard.render(badge)
        withAnimation(.easeOut(duration: 0.3)) { shown = true }
        try? await Task.sleep(nanoseconds: 180_000_000)
        guard !Task.isCancelled else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .spring(response: 0.75, dampingFraction: 0.62)) { landed = true }
        guard !reduceMotion else { return }
        burst = .now
        if !turn { withAnimation(.linear(duration: 60).repeatForever(autoreverses: false)) { turn = true } }
        try? await Task.sleep(nanoseconds: 650_000_000)
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 0.9)) { shine = true }
    }

    private func next() {
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { landed = false; shine = false; index += 1 }
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.22)) { shown = false }
        Task {
            try? await Task.sleep(nanoseconds: 230_000_000)
            done()
        }
    }
}

/// Rays from the middle, every other wedge.
struct AchievementRays: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), reach = max(r.width, r.height) / 2
        for i in 0..<18 {
            let a: CGFloat = CGFloat(i) / 18 * 2 * .pi
            let b: CGFloat = a + .pi / 18
            p.move(to: c)
            p.addLine(to: CGPoint(x: c.x + cos(a) * reach, y: c.y + sin(a) * reach))
            p.addLine(to: CGPoint(x: c.x + cos(b) * reach, y: c.y + sin(b) * reach))
            p.closeSubpath()
        }
        return p
    }
}

/// Paper thrown from the medal, falling for four seconds from `start`.
private struct Confetti: View {
    let start: Date
    let colors: [Color]
    private static let life = 4.0

    private struct Piece { let vx, vy, spin, size, tilt: Double; let color: Int; let round: Bool }
    private static let pieces: [Piece] = {
        var g = SystemRandomNumberGenerator()
        return (0..<90).map { i in
            let a = Double.random(in: 0..<(2 * .pi), using: &g), v = Double.random(in: 90...420, using: &g)
            return Piece(vx: cos(a) * v, vy: sin(a) * v - 260, spin: .random(in: 2...9, using: &g), size: .random(in: 5...11, using: &g),
                         tilt: .random(in: 0...(2 * .pi), using: &g), color: i, round: i % 5 == 0)
        }
    }()

    var body: some View {
        Moving(paused: start == .distantPast) { now in
            let t = now.timeIntervalSince(start)
            Canvas { ctx, size in
                guard t > 0, t < Self.life else { return }
                let drag = (1 - exp(-1.4 * t)) / 1.4
                for p in Self.pieces {
                    let x = size.width / 2 + p.vx * drag
                    let y = size.height * 0.36 + p.vy * drag + 95 * t * t
                    var c = ctx
                    c.opacity = min(1, max(0, (Self.life - t) / 1.2))
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(p.tilt + p.spin * t * 0.6))
                    c.scaleBy(x: 1, y: max(0.15, abs(cos(p.spin * t + p.tilt))))
                    let box = CGRect(x: -p.size / 2, y: -p.size * 0.3, width: p.size, height: p.round ? p.size : p.size * 0.6)
                    c.fill(p.round ? Path(ellipseIn: box) : Path(roundedRect: box, cornerRadius: 1.2), with: .color(colors[p.color % colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Home shows new achievements when nothing else is open over it.
struct AchievementUnlocks: ViewModifier {
    /// Something else is open over Home (a sheet, a workout, a past day).
    let busy: Bool
    @ObservedObject private var insights = BandInsights.shared
    @ObservedObject private var ach = Achievements.shared
    @ObservedObject private var dock = DockState.shared
    @AppStorage(SettingsKey.onboarded) private var onboarded = false
    @Environment(\.tabVisible) private var tabVisible
    @Environment(\.scenePhase) private var scenePhase
    @State private var ready = false
    @State private var show = false
    @State private var badges: [AchievementBadge] = []

    private var free: Bool {
        ready && !busy && tabVisible && onboarded && scenePhase == .active && !dock.deep.contains(.today)
    }

    func body(content: Content) -> some View {
        content
            // New scores settle first; Healthspan is read before the first look, so its
            // achievements aren't taken for new ones.
            .task(id: insights.updated) {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled, UserDefaults.standard.string(forKey: "wateen.ui.screen") == nil else { return }
                await HealthspanModel.shared.refresh()
                guard !Task.isCancelled else { return }
                ach.refresh()
                ready = true
                look()
            }
            .onChange(of: free) { look() }
            .onChange(of: ach.badges) { look() }
            .fullScreenCover(isPresented: $show) {
                AchievementCelebrationView(badges: badges) { set(false) }
                    .presentationBackground(.clear)
            }
    }

    private func look() {
        guard free, !show else { return }
        let new = ach.toCelebrate()
        guard !new.isEmpty else { return }
        badges = new
        set(true)
    }

    /// The celebration brings its own way in and out, so the cover itself doesn't slide.
    private func set(_ on: Bool) {
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { show = on }
    }
}
