import SwiftUI
import UIKit

/// One step of a guided breathing session.
struct BreathStep {
    enum Phase { case inhale, topUp, exhale, hold }
    let phase: Phase
    let label: String
    let seconds: Double
    /// Circle size at the end of the step, 0.35 (empty) to 1 (full).
    let size: Double
    /// Wake up only: the breath number in its round (1-30) and the round (1-3).
    var rep = 0
    var round = 0
}

extension BreathKind {
    /// The whole session, step by step. Same timings as the session has always used.
    var plan: [BreathStep] {
        switch self {
        case .energise:
            var out: [BreathStep] = []
            for r in 1...3 {
                for n in 1...30 {
                    out.append(BreathStep(phase: .inhale, label: "Breathe in", seconds: 0.9, size: 1, rep: n, round: r))
                    out.append(BreathStep(phase: .exhale, label: "Breathe out", seconds: 0.9, size: 0.45, rep: n, round: r))
                }
                out.append(BreathStep(phase: .hold, label: "Breathe out and hold", seconds: 15, size: 0.35, round: r))
            }
            return out
        case .calm, .sigh:
            var out: [BreathStep] = []
            var t = 0.0
            let c = cycle
            while t < seconds {
                for (i, s) in c.enumerated() {
                    let phase: BreathStep.Phase = i == 0 ? .inhale : i == c.count - 1 ? .exhale : .topUp
                    out.append(BreathStep(phase: phase, label: s.0, seconds: s.1, size: s.2))
                    t += s.1
                }
            }
            return out
        }
    }
}

/// What a finished session hands back to its details page.
struct BreathResult {
    var startHR: Int?
    var endHR: Int?
    var seconds: Double
}

/// The full-screen session. Wake up shows its safety page first.
struct BreathCover: View {
    let kind: BreathKind
    /// nil when the session was discarded.
    let onEnd: (BreathResult?) -> Void
    @State private var live: Bool

    init(kind: BreathKind, onEnd: @escaping (BreathResult?) -> Void) {
        self.kind = kind
        self.onEnd = onEnd
        _live = State(initialValue: kind != .energise)
    }

    var body: some View {
        Group {
            if live {
                BreathLiveView(kind: kind, onEnd: onEnd)
                    .transition(.opacity)
            } else {
                BreathSafetyView(kind: kind, onStart: { withAnimation(.easeOut(duration: 0.25)) { live = true } },
                                 onClose: { onEnd(nil) })
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct BreathLiveView: View {
    let kind: BreathKind
    let onEnd: (BreathResult?) -> Void

    @ObservedObject private var band = BandHub.ble
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var plan: [BreathStep] = []
    @State private var starts: [Double] = []
    @State private var t = 0.0
    @State private var asking = false
    @State private var done = false
    @State private var shown = -1
    @State private var startHR: Int?
    @State private var ticker: Task<Void, Never>?

    // Measured in pt on a 402 pt wide screen.
    private static let outerR = 167.0, midR = 134.0, innerR = 63.0
    static let warm = [Color(hex: 0xFF4F6D), Color(hex: 0xFF8A3D)]
    static let cool = [Color(hex: 0x6ED0E8), Color(hex: 0x3E9FD6)]

    private var total: Double { (starts.last ?? 0) + (plan.last?.seconds ?? 0) }

    private var index: Int {
        guard !starts.isEmpty else { return 0 }
        var lo = 0, hi = starts.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if starts[mid] <= t { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    private var step: BreathStep? { plan.isEmpty ? nil : plan[index] }

    /// Circle size now, eased between the end of the last step and the end of this one.
    private var size: Double {
        guard let s = step else { return 0.35 }
        let i = index
        let from = i > 0 ? plan[i - 1].size : 0.35
        let p = min(1, max(0, (t - starts[i]) / s.seconds))
        let e = p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2
        return from + (s.size - from) * e
    }

    private func colours(_ phase: BreathStep.Phase) -> [Color] {
        phase == .inhale || phase == .topUp ? Self.warm : Self.cool
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { g in
                let u = min(g.size.width / 402, g.size.height / 778)
                ZStack {
                    header.position(x: g.size.width / 2, y: 30)
                    circle(u).position(x: g.size.width / 2, y: g.size.height * 0.409)
                    instructions.frame(width: g.size.width)
                        .position(x: g.size.width / 2, y: g.size.height * 0.767)
                }
            }
            if asking { finishCard.transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: asking)
        .onAppear(perform: begin)
        .onDisappear {
            ticker?.cancel()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    // MARK: Header

    private var header: some View {
        ZStack {
            VStack(spacing: 4) {
                Text(tr(kind.title)).homeCaps(11, color: .white)
                Text(verbatim: subtitle.displayDigits)
                    .font(.wNum(13, .semibold)).monospacedDigit()
                    .tracking(AppLanguage.isArabic ? 0 : 1.1)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .accessibilityElement(children: .combine)
            HStack {
                Button { asking = true } label: {
                    Image(systemName: "xmark").font(.w(17, .semibold)).foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("End session"))
                Spacer()
            }
            .padding(.leading, 8)
        }
    }

    private var subtitle: String {
        if kind == .energise {
            return tr("Round %@", "\(max(1, step?.round ?? 1))/3")
        }
        let s = Int(max(0, total - t).rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: Circle

    private func circle(_ u: Double) -> some View {
        let phase = step?.phase ?? .exhale
        let c = colours(phase)
        let s = reduceMotion ? 0.6 : size
        let r = (Self.innerR + (s - 0.35) / 0.65 * (Self.outerR - Self.innerR)) * u
        return ZStack {
            ForEach([Self.outerR, Self.midR, Self.innerR], id: \.self) { ring in
                Circle()
                    .stroke(Color.white.opacity(0.28), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 7]))
                    .frame(width: 2 * ring * u, height: 2 * ring * u)
            }
            Circle()
                .fill(RadialGradient(colors: [Color.black, c[1].opacity(0.18), c[0].opacity(0.38)],
                                     center: .center, startRadius: 0, endRadius: r))
                .overlay(Circle().stroke(LinearGradient(colors: c, startPoint: .top, endPoint: .bottom), lineWidth: 3))
                .shadow(color: c[0].opacity(0.45), radius: 16)
                .frame(width: 2 * r, height: 2 * r)
                .animation(.easeInOut(duration: 0.35), value: phase == .inhale || phase == .topUp)
            centre
        }
        .frame(width: 2 * Self.outerR * u + 8, height: 2 * Self.outerR * u + 8)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var centre: some View {
        if let s = step {
            if s.phase == .hold || (reduceMotion && kind != .energise) {
                Text(verbatim: "\(Int(max(0, starts[index] + s.seconds - t).rounded(.up)))".displayDigits)
                    .font(.wNum(36, .bold)).monospacedDigit().foregroundStyle(.white)
            } else if kind == .energise {
                Text(verbatim: "\(31 - s.rep)".displayDigits)
                    .font(.wNum(36, .bold)).monospacedDigit().foregroundStyle(.white)
            }
        }
    }

    // MARK: Instructions

    @ViewBuilder private var instructions: some View {
        if let s = step {
            VStack(alignment: .leading, spacing: 14) {
                if kind == .energise && s.phase != .hold {
                    line("Breathe in", Self.warm[1], active: s.phase == .inhale)
                    line("Breathe out", Self.cool[0], active: s.phase == .exhale)
                } else {
                    line(s.label, colours(s.phase)[s.phase == .exhale || s.phase == .hold ? 0 : 1], active: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(tr(s.label)))
        }
    }

    private func line(_ text: String, _ colour: Color, active: Bool) -> some View {
        HStack(spacing: 9.5) {
            Circle().stroke(colour, lineWidth: 2).frame(width: 11, height: 11)
            Text(tr(text)).font(.w(20)).foregroundStyle(.white)
        }
        .opacity(active ? 1 : 0.38)
        .padding(.leading, 26.5)
    }

    // MARK: Finish card

    private var finishCard: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
                .onTapGesture { asking = false }
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button { asking = false } label: {
                        Image(systemName: "xmark").font(.w(15, .semibold)).foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Text("Keep going"))
                }
                Text("Finish session").homeCaps(15, color: .white)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 26)
                Button { end(save: true) } label: {
                    Text("End & save").homeCaps(14, color: .black)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.white, in: Capsule())
                }
                .buttonStyle(.plain)
                Button { end(save: false) } label: {
                    Text("Discard session").homeCaps(14, color: .white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .overlay(Capsule().stroke(Color.white.opacity(0.85), lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
            }
            .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 22)
            .background(Color(hex: 0x1B2025), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 28)
        }
    }

    // MARK: Running

    private func begin() {
        guard plan.isEmpty else { return }
        let p = kind.plan
        var acc = 0.0
        starts = p.map { s in defer { acc += s.seconds }; return acc }
        plan = p
        startHR = band.liveBPM
        #if DEBUG
        // Screenshots: -wateen.ui.breathAt <seconds> freezes the session at that moment,
        // -wateen.ui.breathCard 1 shows the finish card.
        if let at = UITestHook.arg("breathAt").flatMap(Double.init) {
            t = at
            shown = index
            asking = UITestHook.arg("breathCard") == "1"
            return
        }
        #endif
        UIApplication.shared.isIdleTimerDisabled = true
        ticker = Task { @MainActor in
            let haptic = UIImpactFeedbackGenerator(style: .soft)
            var last = Date()
            while !Task.isCancelled && !done {
                try? await Task.sleep(nanoseconds: 33_000_000)
                let now = Date()
                if !asking { t += now.timeIntervalSince(last) }
                last = now
                if t >= total { end(save: true); break }
                let i = index
                if i != shown {
                    shown = i
                    haptic.impactOccurred()
                    if UIAccessibility.isVoiceOverRunning && plan[i].seconds >= 2 {
                        UIAccessibility.post(notification: .announcement, argument: tr(plan[i].label))
                    }
                }
            }
        }
    }

    private func end(save: Bool) {
        guard !done else { return }
        done = true
        ticker?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
        if save {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onEnd(BreathResult(startHR: startHR, endHR: band.liveBPM, seconds: min(t, total)))
        } else {
            onEnd(nil)
        }
    }
}

/// Wake up's safety page before the session: Wateen's own figure and words.
struct BreathSafetyView: View {
    let kind: BreathKind
    let onStart: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Image(systemName: "figure.mind.and.body")
                        .font(.system(size: 120, weight: .ultraLight))
                        .foregroundStyle(BreathLiveView.cool[0])
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                        .accessibilityHidden(true)
                    Text("Sit or lie down first")
                        .font(.w(24, .semibold)).foregroundStyle(.white)
                        .padding(.top, 36)
                        .accessibilityAddTraits(.isHeader)
                    Text("Fast breathing can make you light-headed or give you pins and needles. Find a safe place to sit or lie down, and stop and breathe normally if you feel unwell.")
                        .font(.w(15)).foregroundStyle(Color(hex: 0xD2D4D5))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                    Text("Disclaimer").homeCaps(13, color: .white)
                        .padding(.top, 34)
                        .accessibilityAddTraits(.isHeader)
                    Text("Never do this in or near water, while driving, or standing up. If you are pregnant or have epilepsy, a heart condition or high blood pressure, ask your doctor first. This is not medical advice.")
                        .font(.w(15)).foregroundStyle(Color(hex: 0xD2D4D5))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                }
                .padding(.horizontal, 24).padding(.top, 50).padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            ZStack {
                Text(tr(kind.title)).homeCaps(11, color: .white)
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark").font(.w(17, .semibold)).foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Text("Close"))
                    Spacer()
                }
                .padding(.leading, 8)
            }
            .frame(height: 50)
            .background(Color.black)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: onStart) {
                Text("Start session").homeCaps(15, color: .black)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color.white, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24).padding(.bottom, 8)
            .background(Color.black)
        }
    }
}
