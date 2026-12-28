import SwiftUI

// WHOOP's Coach panel: while it thinks, three
// dots pulse, then short lines about what it is doing type themselves in with a light
// sweeping across them. The answer then arrives a few words at a time, the newest words
// fading up, laid out with bold headings, bold figures and bullets.

/// The thinking line: dots, then status lines typed in with a moving sheen.
struct ThinkingStatus: View {
    /// What Coach is doing, in order; the last one stays.
    var lines: [String] = ThinkingStatus.standard
    var centred = false
    @State private var start = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let standard = [
        "Reviewing your latest numbers…",
        "Sifting for relevant signals…",
        "Bringing in what I remember about you…",
        "Checking your sleep and recovery…",
        "Putting it together…",
    ]

    private static let dots = 1.3       // seconds of dots before the first line
    private static let perLine = 3.6    // seconds each line stays
    private static let typing = 42.0    // characters a second

    var body: some View {
        Group {
            if reduceMotion {
                Text(tr(lines.first ?? "Thinking…")).font(.w(15)).foregroundStyle(.wText2)
            } else {
                TimelineView(.animation) { ctx in
                    let t = ctx.date.timeIntervalSince(start)
                    if t < Self.dots {
                        PulsingDots(t: t)
                    } else {
                        let u = t - Self.dots
                        let i = min(lines.count - 1, Int(u / Self.perLine))
                        let line = tr(lines[i])
                        let local = i == lines.count - 1 ? u - Double(i) * Self.perLine : u.truncatingRemainder(dividingBy: Self.perLine)
                        let shown = String(line.prefix(max(1, Int(local * Self.typing))))
                        // The sheen: a bright band crossing the line every 1.8 s.
                        let s = (t / 1.8).truncatingRemainder(dividingBy: 1) * 1.6 - 0.3
                        Text(verbatim: shown)
                            .font(.w(15))
                            .foregroundStyle(LinearGradient(
                                stops: [.init(color: Palette.textSecondary, location: 0),
                                        .init(color: Palette.textPrimary, location: 0.5),
                                        .init(color: Palette.textSecondary, location: 1)],
                                startPoint: UnitPoint(x: s - 0.25, y: 0.5),
                                endPoint: UnitPoint(x: s + 0.25, y: 0.5)))
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 22, alignment: centred ? .center : .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Thinking…"))
    }
}

/// One line with WHOOP's thinking sheen: a light band crossing it again and again.
struct ShimmerText: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            Text(verbatim: text).font(.w(15)).foregroundStyle(.wText2).lineLimit(1)
        } else {
            TimelineView(.animation) { ctx in
                let s = (ctx.date.timeIntervalSinceReferenceDate / 1.8).truncatingRemainder(dividingBy: 1) * 1.6 - 0.3
                Text(verbatim: text)
                    .font(.w(15))
                    .foregroundStyle(LinearGradient(
                        stops: [.init(color: Palette.textSecondary, location: 0),
                                .init(color: Palette.textPrimary, location: 0.5),
                                .init(color: Palette.textSecondary, location: 1)],
                        startPoint: UnitPoint(x: s - 0.25, y: 0.5),
                        endPoint: UnitPoint(x: s + 0.25, y: 0.5)))
                    .lineLimit(1)
            }
        }
    }
}

private struct PulsingDots: View {
    let t: Double
    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                let phase = (t * 2.4 - Double(i) * 0.35)
                Circle().fill(Palette.textSecondary)
                    .frame(width: 6, height: 6)
                    .opacity(0.3 + 0.7 * max(0, sin(phase * .pi)))
            }
        }
    }
}

/// Text arriving from the model: shown at a steady pace a little behind what has come in,
/// so it flows like WHOOP's instead of jumping a chunk at a time; the newest words fade up.
struct StreamingReply: View {
    /// Everything received so far.
    let text: String
    /// True once the model has finished: the rest is shown at a quicker pace.
    var done = false
    @State private var pacer = Pacer()
    @AppStorage(NewDesign.key) private var newDesign = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            laid(text, 0)
        } else {
            TimelineView(.animation(paused: done && Int(pacer.shown) >= text.count)) { ctx in
                let n = pacer.step(now: ctx.date, total: text.count, done: done)
                laid(String(text.prefix(n)), n < text.count || !done ? 28 : 0)
            }
        }
    }

    @ViewBuilder private func laid(_ text: String, _ fade: Int) -> some View {
        if newDesign { NewAnswer(text: text, fade: fade) } else { CoachMarkdown(text: text, fade: fade) }
    }

    /// Holds how far the text has been shown. A plain object, so moving it on while
    /// drawing doesn't ask SwiftUI to draw again; the timeline does that.
    private final class Pacer {
        var shown = 0.0
        var last: Date?

        /// About 70 characters a second, quicker when far behind or once the answer is in.
        func step(now: Date, total: Int, done: Bool) -> Int {
            let dt = last.map { min(0.1, max(0, now.timeIntervalSince($0))) } ?? 0
            last = now
            let behind = Double(total) - shown
            shown = min(Double(total), shown + max(done ? 160 : 70, behind * 2.5) * dt)
            return Int(shown)
        }
    }
}

/// The model's answer laid out like WHOOP's: headings, paragraphs with bold spans, bullets.
struct CoachMarkdown: View {
    let text: String
    /// How many of the last characters fade (while text is arriving).
    var fade = 0

    var body: some View { CoachBlocks(blocks: CoachBlock.parse(text), fade: fade) }
}

struct CoachBlocks: View {
    let blocks: [CoachBlock]
    var fade = 0
    /// Points stand beside a number (the new design).
    var numbered = false
    /// The answer starts here, so its heading is the larger one.
    var first = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, block in
                let tail = i == blocks.count - 1 ? fade : 0
                switch block {
                case .heading(let s):
                    Text(CoachBlock.inline(s, fade: tail))
                        .font(.w(i == 0 && first ? (numbered ? 24 : 22) : 19, .semibold)).foregroundStyle(.wText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, i == 0 ? 0 : 6)
                case .paragraph(let s):
                    Text(CoachBlock.inline(s, fade: tail))
                        .font(.w(17)).lineSpacing(8).foregroundStyle(.wText)
                        .fixedSize(horizontal: false, vertical: true)
                case .bullet(let mark, let s) where numbered:
                    HStack(alignment: .top, spacing: 12) {
                        Text(verbatim: mark.displayDigits).font(.wNum(14, .bold)).foregroundStyle(.wText)
                            .frame(width: 26, height: 26)
                            .background(Palette.textPrimary.opacity(0.10), in: Circle())
                        Text(CoachBlock.inline(s, fade: tail))
                            .font(.w(17)).lineSpacing(6).foregroundStyle(.wText)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                case .bullet(let mark, let s):
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: mark).font(.w(17, .bold)).foregroundStyle(.wText)
                            .frame(minWidth: 14, alignment: .trailing)
                        Text(CoachBlock.inline(s, fade: tail))
                            .font(.w(17)).lineSpacing(8).foregroundStyle(.wText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, 18)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }
}

enum CoachBlock: Equatable {
    case heading(String)
    case paragraph(String)
    /// "•" or "1." and the item's text.
    case bullet(String, String)

    static func parse(_ text: String) -> [CoachBlock] {
        var out: [CoachBlock] = []
        var para: [String] = []
        func flush() {
            if !para.isEmpty { out.append(.paragraph(para.joined(separator: "\n"))); para = [] }
        }
        for raw in text.displayDigits.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { flush(); continue }
            if line.hasPrefix("#") {
                flush(); out.append(.heading(line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
            } else if let first = line.first, "-*•".contains(first), line.dropFirst().first == " " {
                flush(); out.append(.bullet("•", String(line.dropFirst(2))))
            } else if let r = line.range(of: #"^[0-9]{1,2}[.)] "#, options: .regularExpression) {
                flush(); out.append(.bullet(String(line[r]).trimmingCharacters(in: .whitespaces), String(line[r.upperBound...])))
            } else if line.hasPrefix("**"), line.hasSuffix("**"), line.count > 4,
                      !line.dropFirst(2).dropLast(2).contains("**"), para.isEmpty {
                // A line that is all bold, on its own: WHOOP shows it as a heading.
                flush(); out.append(.heading(String(line.dropFirst(2).dropLast(2))))
            } else {
                para.append(line)
            }
        }
        flush()
        return out
    }

    /// Inline bold and italics; an unclosed "**" (text still arriving) is closed first.
    static func inline(_ s: String, fade: Int = 0) -> AttributedString {
        var src = s
        if src.components(separatedBy: "**").count % 2 == 0 { src += "**" }
        var a = (try? AttributedString(markdown: src, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(s)
        let count = a.characters.count
        let k = min(fade, count)
        guard k > 0 else { return a }
        var idx = a.characters.index(a.startIndex, offsetBy: count - k)
        for j in 0..<k {
            let next = a.characters.index(after: idx)
            let opacity: Double = 1 - 0.85 * Double(j + 1) / Double(k)
            a[idx..<next].foregroundColor = Palette.textPrimary.opacity(opacity)
            idx = next
        }
        return a
    }
}
