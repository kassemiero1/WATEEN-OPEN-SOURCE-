import SwiftData
import SwiftUI
import WateenCore

// MARK: - Breathing check
//
// Proves you're awake: three slow breaths. Press and hold while you breathe in
// (4 s), let go and breathe out while the circle shrinks (4 s). Letting go too
// early restarts that breath. Then a short good-morning with today's plan.

struct BreathingCheckView: View {
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]

    private let rounds = 3
    private let inhale: Double = 4
    private let exhale: Double = 4

    enum Phase: Equatable { case ready, inhaling, exhaling, done }
    @State private var phase = Phase.ready
    @State private var completed = 0
    @State private var scale: CGFloat = 0.55
    @State private var holdStart: Date?
    @State private var hint = "Press and hold the circle, and breathe in"

    var body: some View {
        ZStack {
            Palette.background.ignoresSafeArea()
            AtmosphereGlow(style: phase == .done ? .today : .coach)
                .frame(height: 520).frame(maxHeight: .infinity, alignment: .top)
                .offset(y: -120).ignoresSafeArea()

            if phase == .done { morning.transition(.opacity) } else { breathing }
        }
        .animation(.easeInOut(duration: 0.5), value: phase)
        .interactiveDismissDisabled()
    }

    private var breathing: some View {
        VStack(spacing: Spacing.xl) {
            VStack(spacing: Spacing.xs) {
                Text("Wake-up check").font(.w(.largeTitle, .bold)).foregroundStyle(.wText)
                Text("Three slow breaths to stop the alarm").font(.w(.subheadline)).foregroundStyle(.wText2)
            }
            .padding(.top, Spacing.xxl)
            Spacer()
            ZStack {
                Circle().fill(CategoryGradient.diagonal(CategoryGradient.ai).opacity(0.18))
                    .frame(width: 280, height: 280)
                Circle().fill(CategoryGradient.diagonal(CategoryGradient.ai))
                    .frame(width: 280, height: 280)
                    .scaleEffect(scale)
                    .shadow(color: CategoryGradient.ai[1].opacity(0.45), radius: 30)
                Text(tr(label)).font(.w(.title3, .semibold)).foregroundStyle(.white)
            }
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if phase == .ready { beginInhale() } }
                .onEnded { _ in endInhale() })
            .accessibilityElement()
            .accessibilityLabel(tr("Breathing circle. %@", tr(hint)))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { accessibleBreath() }

            HStack(spacing: 10) {
                ForEach(0..<rounds, id: \.self) { i in
                    Circle().fill(i < completed ? AnyShapeStyle(CategoryGradient.horizontal(CategoryGradient.ai)) : AnyShapeStyle(Palette.track))
                        .frame(width: 12, height: 12)
                }
            }
            Text(tr(hint)).font(.w(.subheadline)).foregroundStyle(.wText2).multilineTextAlignment(.center)
                .contentTransition(.opacity)
            Spacer()
        }
        .padding(.horizontal, Spacing.l)
        .sensoryFeedback(.impact(weight: .light), trigger: phase)
    }

    private var label: String {
        switch phase {
        case .ready: "Hold"
        case .inhaling: "Breathe in"
        case .exhaling: "Breathe out"
        case .done: ""
        }
    }

    private func beginInhale() {
        phase = .inhaling
        holdStart = .now
        hint = "Keep holding while you breathe in"
        withAnimation(.easeInOut(duration: inhale)) { scale = 1 }
    }

    private func endInhale() {
        guard phase == .inhaling, let start = holdStart else { return }
        if Date.now.timeIntervalSince(start) < inhale - 0.3 {
            phase = .ready
            hint = "A little longer. Hold for the whole breath in"
            withAnimation(.easeOut(duration: 0.6)) { scale = 0.55 }
            return
        }
        phase = .exhaling
        hint = "Let go and breathe out slowly"
        withAnimation(.easeInOut(duration: exhale)) { scale = 0.55 }
        Task {
            try? await Task.sleep(nanoseconds: UInt64(exhale * 1_000_000_000))
            completed += 1
            if completed >= rounds {
                phase = .done
                await PhoneAlarm.breathCheckCompleted()
            } else {
                phase = .ready
                hint = "Again: hold and breathe in"
            }
        }
    }

    /// VoiceOver: one action runs a full guided breath.
    private func accessibleBreath() {
        guard phase == .ready else { return }
        beginInhale()
        Task {
            try? await Task.sleep(nanoseconds: UInt64(inhale * 1_000_000_000))
            endInhale()
        }
    }

    private var morning: some View {
        let plan = SleepPlanner.plan(entries: entries)
        let start = Fmt.calendar.startOfDay(for: .now)
        let yesterday = entries.filter { $0.date >= start.addingTimeInterval(-86_400) && $0.date < start }
        let lastCaffeine = yesterday.filter { $0.kind == .caffeine }.map(\.date).max()
        return VStack(alignment: .leading, spacing: Spacing.l) {
            Spacer()
            Image(systemName: "sun.max.fill").font(.w(48)).foregroundStyle(CategoryGradient.diagonal(CategoryGradient.heartRate))
                .accessibilityHidden(true)
            Text("Good morning").font(.w(.largeTitle, .bold)).foregroundStyle(.wText)
            VStack(alignment: .leading, spacing: Spacing.s) {
                if let lastCaffeine {
                    Text(tr("Your last caffeine yesterday was at %@.", lastCaffeine.wTime))
                }
                Text(tr("Tonight, aim to be in bed by %@.", plan.bedtime.wTime))
                Text("Once the band is on, this is where your recovery score shows up.")
                    .foregroundStyle(.wText3)
            }
            .font(.w(.headline)).foregroundStyle(.wText2)
            Spacer()
            Button { onDone() } label: { Text("Start the day").frame(maxWidth: .infinity) }
                .buttonStyle(.wPrimary)
        }
        .padding(Spacing.l)
        .sensoryFeedback(.success, trigger: phase == .done)
    }
}
