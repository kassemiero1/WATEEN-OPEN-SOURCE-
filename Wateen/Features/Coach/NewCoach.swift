import SwiftUI
import WateenCore

// The new design's Coach: what its page and its window share. The same chats,
// memory and questions to the AI as before; only the layout differs. NewCoach.kt on Android.

private enum CoachInk {
    static let violet = Color(hex: 0x7B6CF6), pink = Color(hex: 0xE45BD0), blue = Color(hex: 0x4FA3F7)
}

/// Coach's ground: a violet light behind the mark.
struct CoachGround: View {
    var body: some View {
        LinearGradient(colors: [Color(light: 0xF1EFFA, dark: 0x171B24), Color(light: 0xF5F6F7, dark: 0x080A0C)], startPoint: .top, endPoint: .bottom)
            .overlay(alignment: .top) {
                let light = Color(light: 0xC9BDF7, dark: 0x4A37A2)
                RadialGradient(colors: [light.opacity(0.58), light.opacity(0)], center: .center, startRadius: 0, endRadius: 390)
                    .frame(width: 780, height: 780).offset(y: 170 - 390)
            }
            .clipped()
            .ignoresSafeArea()
    }
}

/// The vein: a heartbeat passing along a line. `speed`: beats a second; 0 stands still.
struct CoachVein: View {
    let amp: CGFloat
    let speed: Double
    /// Beside the mark the line starts at the mark, so it only fades at its far end.
    var fades = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        Group {
            if reduceMotion || speed == 0 { line(0.03) } else {
                Moving(fps: 30, paused: false) { date in
                    line(1 - (date.timeIntervalSinceReferenceDate * speed).truncatingRemainder(dividingBy: 1))
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func line(_ phase: Double) -> some View {
        let mirrored = !fades && direction == .rightToLeft
        return Canvas { ctx, size in
            var path = Path()
            let beats = size.width / 201, mid = size.height / 2
            var x: CGFloat = 0
            while x <= size.width {
                let at = (Double(x / size.width * beats) + phase).truncatingRemainder(dividingBy: 1)
                let p = CGPoint(x: x, y: mid - Self.beat(at) * amp)
                if x == 0 { path.move(to: p) } else { path.addLine(to: p) }
                x += 1.5
            }
            let ink = Gradient(stops: [.init(color: CoachInk.violet.opacity(fades ? 0 : 1), location: 0), .init(color: CoachInk.violet, location: 0.25),
                                       .init(color: CoachInk.pink, location: 0.5), .init(color: CoachInk.blue, location: 0.75),
                                       .init(color: CoachInk.blue.opacity(0), location: 1)])
            let shade = GraphicsContext.Shading.linearGradient(ink, startPoint: CGPoint(x: mirrored ? size.width : 0, y: 0),
                                                               endPoint: CGPoint(x: mirrored ? 0 : size.width, y: 0))
            for (width, alpha) in [(9.0, 0.10), (5.0, 0.18), (2.0, 1.0)] {
                ctx.opacity = alpha
                ctx.stroke(path, with: shade, style: StrokeStyle(lineWidth: width, lineJoin: .round))
            }
        }
    }

    /// One heartbeat, over 0…1.
    private static func beat(_ x: Double) -> Double {
        func g(_ m: Double, _ w: Double, _ h: Double) -> Double { h * exp(-((x - m) * (x - m)) / (2 * w * w)) }
        return g(0.36, 0.02, 0.12) + g(0.44, 0.0085, -0.16) + g(0.47, 0.0085, 1) + g(0.5, 0.009, -0.34) + g(0.6, 0.03, 0.2)
    }
}

/// The mark on its vein.
struct MarkOnVein: View {
    var fast = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let glow = CoachInk.violet.opacity(scheme == .dark ? 0.5 : 0.3)
        ZStack {
            CoachVein(amp: fast ? 72 : 46, speed: fast ? 0.75 : 0.28)
            RadialGradient(stops: [.init(color: glow, location: 0.4), .init(color: glow.opacity(0), location: 1)], center: .center, startRadius: 0, endRadius: 76)
                .frame(width: 152, height: 152)
            Circle().fill(Color(light: 0xFFFFFF, dark: 0x12131D).opacity(0.45)).frame(width: 90, height: 90)
            Circle().fill(RadialGradient(colors: [Color(light: 0xFFFFFF, dark: 0x241D4D), Color(light: 0xFFFFFF, dark: 0x12131D)], center: .center, startRadius: 0, endRadius: 38))
                .frame(width: 76, height: 76)
            WateenMarkView(size: 76).foregroundStyle(.wText)
        }
        .frame(maxWidth: .infinity).frame(height: fast ? 176 : 150)
        .accessibilityHidden(true)
    }
}

/// The small vein over an answer: it moves while the answer is on its way.
struct CoachLine: View {
    var moving = false
    var body: some View {
        HStack(spacing: 8) {
            WateenMarkView(size: 30).foregroundStyle(.wText)
            CoachVein(amp: 10, speed: moving ? 0.75 : 0, fades: false).frame(height: 28).opacity(0.85)
        }
    }
}

/// Today's three rings, lit one after the other while Coach thinks.
struct CoachReading: View {
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage(HiddenMetrics.recoveryKey) private var hidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = 0

    var body: some View {
        let sleep = SleepNumbers.percent(insights), recovery = insights.recovery?.score, strain = insights.strain?.strain
        if !hidden, sleep != nil || recovery != nil || strain != nil {
            HStack(spacing: 30) {
                ring(0, "Sleep", sleep.map { Double($0) / 100 }, Palette.sleep, sleep.map(String.init))
                ring(1, "Recovery", recovery.map { Double($0) / 100 }, recovery.map { Palette.recovery(score: $0) } ?? Palette.recoveryHigh, recovery.map(String.init))
                ring(2, "Strain", strain.map { $0 / 21 }, Palette.activity, strain.map { Fmt.decimal($0) })
            }
            .frame(maxWidth: .infinity)
            .task {
                if reduceMotion { lit = 3 }
                while lit < 3 {
                    guard (try? await Task.sleep(nanoseconds: 700_000_000)) != nil else { return }
                    withAnimation(.easeOut(duration: 0.4)) { lit += 1 }
                }
            }
        }
    }

    private func ring(_ i: Int, _ title: String, _ share: Double?, _ color: Color, _ text: String?) -> some View {
        VStack(spacing: 9) {
            WDial(progress: share, color: color, size: 64, lineWidth: 5.5) { DialNumber(value: text, size: 19) }
            Text(tr(title)).homeCaps(10.5).lineLimit(1)
        }
        .opacity(lit > i ? 1 : 0.35)
        .accessibilityElement(children: .combine)
    }
}

extension CoachNumber {
    var metric: TrendMetric {
        switch self {
        case .sleep: .sleepHours
        case .recovery: .recovery
        case .hrv: .hrv
        case .restingHR: .restingHR
        case .strain: .strain
        }
    }
    var page: CoachPage { self == .sleep ? .sleep : self == .strain ? .strain : .recovery }

    @MainActor func value(_ i: BandInsights) -> Double? {
        switch self {
        case .sleep: i.night.map { $0.asleepMinutes / 60 }
        case .recovery: i.recovery.map { Double($0.score) }
        case .hrv: i.night?.rmssd
        case .restingHR: i.night?.restingHR
        case .strain: i.strain?.strain
        }
    }
}

/// The numbers an answer spoke about, from the band, not from the AI. A tile opens its trend.
struct AnswerNumbers: View {
    let text: String
    @ObservedObject private var insights = BandInsights.shared
    @State private var weeks: [CoachNumber: Week] = [:]

    private struct Week { var days: [Double?] = []; var usual: Double? }

    private var shown: [CoachNumber] { Array(CoachAnswer.numbers(text).filter { $0.value(insights) != nil }.prefix(2)) }

    var body: some View {
        let shown = shown
        if let a = shown.first {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Your numbers today")).homeCaps(12.5).padding(.top, 4).accessibilityAddTraits(.isHeader)
                TilePair { tile(a) } b: {
                    if shown.count > 1 { tile(shown[1]) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
            .task(id: insights.updated) {
                let wanted = shown
                weeks = await Task.detached(priority: .userInitiated) { Self.load(wanted) }.value
            }
        }
    }

    private nonisolated static func load(_ numbers: [CoachNumber]) -> [CoachNumber: Week] {
        let cal = Fmt.calendar, today = cal.startOfDay(for: .now)
        let days = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
        var out: [CoachNumber: Week] = [:]
        for n in numbers {
            let points = TrendData.series(n.metric, days: 31, ownNeed: true)
            let byDay = Dictionary(points.map { ($0.day, $0.value) }, uniquingKeysWith: { _, b in b })
            let prior = points.filter { $0.day < today }.map(\.value)
            out[n] = Week(days: days.map { byDay[$0] }, usual: prior.isEmpty ? nil : prior.reduce(0, +) / Double(prior.count))
        }
        return out
    }

    @ViewBuilder private func tile(_ n: CoachNumber) -> some View {
        let v = n.value(insights), w = weeks[n] ?? Week()
        switch n {
        case .sleep:
            PageTile(title: "Hours of sleep", place: .trend(.sleepHours), tint: Palette.sleep, value: v, usual: w.usual, week: w.days, step: 0.05) { Fmt.clock(minutes: $0 * 60) }
        case .recovery:
            PageTile(title: "Recovery", place: .trend(.recovery), tint: v.map { Palette.recovery(score: Int($0)) } ?? Palette.recoveryHigh, value: v, usual: w.usual, week: w.days) { Fmt.percent($0) }
        case .hrv:
            PageTile(title: "HRV", place: .trend(.hrv), tint: Palette.hrv, value: v, usual: w.usual, week: w.days, unit: "ms") { Fmt.decimal($0, 0) }
        case .restingHR:
            PageTile(title: "Resting HR", place: .trend(.restingHR), tint: Palette.heartRate, value: v, usual: w.usual, week: w.days, unit: "bpm", higherIsBetter: false) { Fmt.decimal($0, 0) }
        case .strain:
            PageTile(title: "Strain", place: .trend(.strain), tint: Palette.activity, value: v, usual: w.usual, week: w.days, step: 0.05) { Fmt.decimal($0) }
        }
    }
}

extension CoachBlock {
    /// The answer as the new design lays it out: a short first sentence is its headline, and points are numbered.
    static func arranged(_ text: String) -> [CoachBlock] {
        var out = parse(text)
        if case .paragraph(let p)? = out.first, let (head, rest) = CoachAnswer.headline(p) {
            out[0] = .heading(head)
            out.insert(.paragraph(rest), at: 1)
        }
        var n = 0
        return out.map { b in
            guard case .bullet(let mark, let s) = b else { n = 0; return b }
            n = Int(mark.trimmingCharacters(in: CharacterSet(charactersIn: ".)"))) ?? n + 1
            return .bullet("\(n)", s)
        }
    }

    /// Where the numbers go: before the second heading, or after everything.
    static func numbersPlace(_ blocks: [CoachBlock]) -> Int {
        blocks.indices.dropFirst().first { if case .heading = blocks[$0] { true } else { false } } ?? blocks.count
    }
}

/// An answer laid out the new way: a headline, the words, your numbers, then what to do, numbered.
struct NewAnswer: View {
    let text: String
    var numbers = false
    var fade = 0

    var body: some View {
        let blocks = CoachBlock.arranged(text)
        let cut = numbers ? CoachBlock.numbersPlace(blocks) : blocks.count
        VStack(alignment: .leading, spacing: 14) {
            CoachBlocks(blocks: Array(blocks[..<cut]), fade: cut == blocks.count ? fade : 0, numbered: true)
            if numbers { AnswerNumbers(text: text) }
            if cut < blocks.count { CoachBlocks(blocks: Array(blocks[cut...]), fade: fade, numbered: true, first: false) }
        }
    }
}

/// Questions to go on with, scrolled sideways.
struct NextChips: View {
    let items: [String]
    let tap: (String) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items, id: \.self) { q in
                    Button { tap(q) } label: { OutlinedChip(text: q) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    /// Two about what the answer spoke of, not asked yet.
    static func after(_ answer: String, asked: [String]) -> [String] {
        var pages: [CoachPage] = []
        for n in CoachAnswer.numbers(answer) where !pages.contains(n.page) { pages.append(n.page) }
        if pages.isEmpty { pages = [.today] }
        var out: [String] = []
        for i in 0..<(pages.map(\.suggestions.count).max() ?? 0) {
            for p in pages where i < p.suggestions.count {
                let q = tr(p.suggestions[i])
                if !out.contains(q), !asked.contains(q) { out.append(q) }
            }
        }
        return Array(out.prefix(2))
    }
}

struct OutlinedChip: View {
    let text: String
    var body: some View {
        Text(verbatim: text.displayDigits).font(.w(14, .semibold)).foregroundStyle(.wText)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 40)
            .overlay(Capsule().strokeBorder(Palette.textPrimary.opacity(0.3), lineWidth: 1))
            .contentShape(Capsule())
    }
}

/// A question to tap, with a picture beside it and why it is offered.
struct AskRow<Picture: View>: View {
    let title: String
    var note: String? = nil
    let first: Bool
    let tap: () -> Void
    @ViewBuilder let picture: Picture

    var body: some View {
        VStack(spacing: 0) {
            if !first { Rectangle().fill(Palette.separator).frame(height: 1) }
            Button(action: tap) {
                HStack(spacing: 13) {
                    picture.accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tr(title)).font(.w(16, .semibold)).foregroundStyle(.wText)
                        if let note { Text(tr(note).displayDigits).font(.w(13)).foregroundStyle(.wText2) }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").font(.w(12, .semibold)).foregroundStyle(.wText2).accessibilityHidden(true)
                }
                .padding(.vertical, 10).frame(minHeight: 66)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

struct TopicPicture: View {
    let kind: CoachTopic.Picture
    var recovery: Int? = nil

    var body: some View {
        switch kind {
        case .recovery:
            WDial(progress: recovery.map { Double($0) / 100 }, color: recovery.map { Palette.recovery(score: $0) } ?? Palette.recoveryHigh, size: 40, lineWidth: 3.6) {
                DialNumber(value: recovery.map(String.init), size: 14)
            }
        case .sleep: icon("moon", Palette.sleep)
        case .stress: icon("waveform.path.ecg", Palette.heartRate)
        case .caffeine: icon("cup.and.saucer", Palette.heartRate)
        case .food: icon("fork.knife", Palette.mint)
        case .week: icon("calendar", Palette.hrv)
        }
    }

    private func icon(_ name: String, _ color: Color) -> some View {
        Image(systemName: name).font(.w(17, .medium)).foregroundStyle(color)
            .frame(width: 40, height: 40)
            .background(color.opacity(0.17), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

extension View {
    /// The card that holds Coach's questions.
    func askCard() -> some View {
        padding(.horizontal, 14).padding(.vertical, 2)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
