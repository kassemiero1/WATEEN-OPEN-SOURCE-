import SwiftUI
import WateenCore

// MARK: - The new design
//
// Settings > App settings > New design. On: Home has a big Recovery ring over a glow in its
// colour, one sentence about the day, My Day as a short timeline, and a dashboard of tiles.
// Off: the earlier Home. The data and the calculations are the same in both.

enum NewDesign {
    static let key = "ui.newDesign"
}

/// The soft light behind the rings, in Recovery's colour. It scrolls away with them.
struct HomeGlow: View {
    let color: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RadialGradient(colors: [color.opacity(scheme == .dark ? 0.32 : 0.16), color.opacity(0)], center: .center, startRadius: 0, endRadius: 255)
            .frame(height: 510)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// What to say about today under the rings.
struct DaySentence {
    let title: String
    let detail: String

    /// `ready`: Recovery knows you (3 nights). The target is the Strain ring's own.
    static func of(recovery: Int?, strain: Double?, target: ClosedRange<Double>?, ready: Bool) -> DaySentence {
        guard let r = recovery else {
            return ready ? .init(title: tr("No night yet"), detail: tr("Sleep with the band on to see your Recovery."))
                : .init(title: tr("Getting to know you"), detail: tr("Your scores appear after a few nights with the band."))
        }
        let title = tr(r >= 67 ? "You're recovered." : r >= 34 ? "You're partly recovered." : "Your body needs rest.")
        guard let t = target else {
            return .init(title: title, detail: tr(r >= 67 ? "A good day to push yourself." : r >= 34 ? "A normal day suits you." : "Take it easy today."))
        }
        let low = Fmt.decimal(t.lowerBound), high = Fmt.decimal(t.upperBound)
        if let s = strain, s >= t.lowerBound {
            return .init(title: title, detail: s <= t.upperBound ? tr("You reached today's Strain target, %@ to %@.", low, high)
                         : tr("You passed today's Strain target, %@ to %@.", low, high))
        }
        return .init(title: title, detail: tr("Aim for a Strain of %@ to %@ today.", low, high))
    }
}

/// The sentence, and Coach's look at the day under it: ahead with a sun, back with a crescent at night.
struct DaySentenceView: View {
    let sentence: DaySentence?
    let night: Bool
    @State private var open = false
    /// Which one was tapped: the hour may turn while it is open.
    @State private var lookBack = false

    var body: some View {
        VStack(spacing: 6) {
            if let s = sentence {
                Text(verbatim: s.title).font(.w(22, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
                Text(verbatim: s.detail).font(.w(15.5)).foregroundStyle(.wBody)
            }
            Button { lookBack = night; open = true } label: {
                HStack(spacing: 5) {
                    Image(systemName: night ? "moon.fill" : "sun.max").font(.w(13, .semibold)).accessibilityHidden(true)
                    Text(tr(night ? "Day In Review" : "Daily Outlook")).homeCaps(11, color: night ? Color.white : Palette.textPrimary)
                    Image(systemName: "chevron.forward").font(.w(9.5, .heavy))
                }
                .foregroundStyle(night ? Color.white : Palette.textPrimary)
                .padding(.horizontal, 14).frame(minHeight: 34)
                .background(night ? AnyShapeStyle(NightHome.fill) : AnyShapeStyle(Palette.textPrimary.opacity(0.08)), in: Capsule())
                .overlay { if night { Capsule().strokeBorder(NightHome.edge) } }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .sheet(isPresented: $open) { CoachSheet(page: .today, past: nil, opening: lookBack ? .review : .outlook) }
    }
}

/// One line of My Day: a dot on the day's line, what it was, when, and its number.
struct DayLine: View {
    let title: String
    let detail: String
    let value: String
    var tint: Color? = nil

    var body: some View {
        HStack(spacing: 13) {
            Circle().fill(tint ?? .clear).frame(width: 12, height: 12)
                .overlay { if tint == nil { Circle().strokeBorder(Palette.textSecondary, lineWidth: 2) } }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) { name; when }
                VStack(alignment: .leading, spacing: 1) { name; when }
            }
            Spacer(minLength: 6)
            Text(value.displayDigits).font(.wNum(19, .bold)).monospacedDigit().foregroundStyle(.wText)
        }
        .frame(minHeight: 46)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var name: some View { Text(verbatim: title).font(.w(16, .semibold)).foregroundStyle(.wText).lineLimit(1) }
    private var when: some View { Text(detail.displayDigits).font(.w(13)).foregroundStyle(.wText2).lineLimit(1).minimumScaleFactor(0.8) }
}

extension View {
    /// The line that joins My Day's dots, broken around each of them.
    func dayLineRow(first: Bool, last: Bool) -> some View {
        background(alignment: .leading) {
            VStack(spacing: 20) {
                Rectangle().fill(first ? .clear : Palette.textPrimary.opacity(0.13))
                Rectangle().fill(last ? .clear : Palette.textPrimary.opacity(0.13))
            }
            .frame(width: 2).padding(.leading, 5)
        }
    }

    /// A card of the new design.
    func newCard(_ padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// White capsule button inside a card: START.
struct CapsuleButtonLabel: View {
    let title: String
    var filled = true
    var body: some View {
        // Never cut off: the words beside it wrap instead.
        Text(tr(title)).homeCaps(11.5, color: filled ? Palette.onInk : Palette.textPrimary)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 19).frame(minHeight: 40)
            .background(filled ? AnyShapeStyle(Palette.ink) : AnyShapeStyle(Palette.textPrimary.opacity(0.1)), in: Capsule())
    }
}

// MARK: Dashboard tiles

extension DashMetric {
    var tileTitle: String {
        switch self {
        case .hrv: "HRV"
        case .restingHR: "Resting HR"
        case .zones13: "Zones 1-3 this week"
        case .zones45: "Zones 4-5 this week"
        case .zonesAll: "All zones this week"
        case .strengthTime: "Strength this week"
        default: title
        }
    }
    var tileUnit: String? { switch self { case .hrv: "ms"; case .restingHR, .avgHR: "bpm"; default: nil } }
    var tint: Color {
        switch self {
        case .hrv, .vo2max: Palette.hrv
        case .restingHR, .avgHR, .skinTemp: Palette.heartRate
        case .recovery: Palette.recoveryHigh
        case .sleepDebt, .hoursOfSleep, .restorativePct, .restorativeHours, .sleepConsistency, .sleepEfficiency, .sleepNeeded, .sleepPerformance, .timeInBed: Palette.sleep
        case .respiratoryRate, .water: Palette.water
        case .caffeine, .protein, .weight: Palette.nutrition
        default: Palette.activity
        }
    }

    /// Tiles in pairs, charts on their own, in the order chosen in Customize.
    static func rows(_ metrics: [DashMetric]) -> [[DashMetric]] {
        var out: [[DashMetric]] = []
        for m in metrics {
            if !m.isChart, let last = out.last, last.count == 1, !last[0].isChart { out[out.count - 1].append(m) } else { out.append([m]) }
        }
        return out
    }
}

/// Today's value, your usual, and the last seven days as a small line.
struct DashTile: View {
    let metric: DashMetric
    let value: DashValue
    /// Days ago (0 is today) and the value, oldest first.
    let week: [DashWeek.Point]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr(metric.tileTitle)).font(.w(14, .semibold)).foregroundStyle(.wText2).lineLimit(1).minimumScaleFactor(0.75)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text((value.today ?? "—").displayDigits).font(.wNum(31, .bold)).monospacedDigit()
                    .foregroundStyle(value.today == nil ? Palette.textTertiary : Palette.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if let u = metric.tileUnit, value.today != nil { Text(tr(u)).font(.w(13)).foregroundStyle(.wText2) }
                if value.dir != .flat { TrendArrow(dir: value.dir, good: value.good).padding(.leading, 3) }
            }
            .numberAndUnit(metric.tileUnit.map { tr($0) })
            .padding(.top, 3)
            // Weekly totals have no usual: the old row repeats the total there.
            if metric.trend != nil, let n = value.normal {
                Text(tr("Usually %@", n)).font(.w(12.5)).foregroundStyle(.wText2).lineLimit(1).padding(.top, 1)
            }
            Spacer(minLength: 0)
            if week.count >= 2 { DashSpark(points: week, color: metric.tint).frame(height: 30).padding(.top, 10) }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .newCard(15)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The small line, drawn once in a Canvas. Days with no value are left out, in their own place.
struct DashSpark: View {
    let points: [DashWeek.Point]
    let color: Color

    var body: some View {
        Canvas { c, size in
            let lo = points.map(\.value).min() ?? 0, hi = points.map(\.value).max() ?? 1
            let at = points.map { p in
                CGPoint(x: 5 + (size.width - 10) * CGFloat(6 - p.back) / 6,
                        y: hi > lo ? size.height - 5 - (size.height - 10) * CGFloat((p.value - lo) / (hi - lo)) : size.height / 2)
            }
            guard let end = at.last else { return }
            var line = Path()
            line.addLines(at)
            c.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            c.fill(Path(ellipseIn: CGRect(x: end.x - 4, y: end.y - 4, width: 8, height: 8)), with: .color(color))
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// The last seven days of the dashboard's metrics, as Trends shows them. Read away from the main thread.
enum DashWeek {
    struct Point: Equatable, Sendable {
        let back: Int
        let value: Double
    }

    static func load(_ metrics: [DashMetric]) async -> [DashMetric: [Point]] {
        await Task.detached(priority: .utility) {
            let cal = Fmt.calendar, today = cal.startOfDay(for: .now)
            var out: [DashMetric: [Point]] = [:]
            for m in metrics {
                guard let t = m.trend else { continue }
                out[m] = TrendData.series(t, days: 7).compactMap { p in
                    let back = cal.dateComponents([.day], from: p.day, to: today).day ?? -1
                    return (0...6).contains(back) ? Point(back: back, value: p.value) : nil
                }
            }
            return out
        }.value
    }
}

// MARK: This week

/// Recovery as a bar for each day with Strain marked across it. Shapes only: Swift Charts took up
/// to half a second to lay out the earlier card, Home's longest stutter while scrolling.
struct WeekBarsCard: View {
    @ObservedObject private var insights = BandInsights.shared

    private struct Day: Identifiable {
        let id: Date
        let recovery: Int?, strain: Double?, today: Bool
    }

    var body: some View {
        let cal = Fmt.calendar, today = cal.startOfDay(for: .now)
        let byDay = Dictionary(insights.week.map { (cal.startOfDay(for: $0.day), $0) }, uniquingKeysWith: { a, _ in a })
        // Today's strain is still growing, so only its recovery is drawn, as on the earlier card.
        let days = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }.map { d in
            Day(id: d, recovery: d == today ? insights.recovery?.score : byDay[d]?.recovery, strain: d == today ? nil : byDay[d]?.strain, today: d == today)
        }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("This week").homeCaps(12)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Capsule().fill(Palette.recoveryHigh).frame(width: 9, height: 9)
                    Text("Recovery").padding(.trailing, 6)
                    Capsule().fill(Palette.activity).frame(width: 14, height: 4)
                    Text("Strain")
                }
                .font(.w(12.5)).foregroundStyle(.wText2).lineLimit(1)
            }
            if days.allSatisfy({ $0.recovery == nil && $0.strain == nil }) {
                PendingNote(text: "Your week of strain and recovery fills in as you wear the band.")
            } else {
                HStack(spacing: 0) {
                    ForEach(days) { d in
                        column(d).frame(maxWidth: .infinity)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .newCard()
        .contentShape(Rectangle())
    }

    private func column(_ d: Day) -> some View {
        let height: CGFloat = 112
        return VStack(spacing: 5) {
            Text(d.recovery.map { "\($0)%".displayDigits } ?? "—").font(.wNum(12, .bold)).foregroundStyle(d.recovery == nil ? Palette.textTertiary : Palette.textPrimary)
            ZStack(alignment: .bottom) {
                Rectangle().fill(Palette.textPrimary.opacity(0.06))
                if let r = d.recovery {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Palette.recovery(score: r).opacity(d.today ? 1 : 0.8))
                        .frame(height: max(8, height * CGFloat(r) / 100))
                }
                if let s = d.strain {
                    Capsule().fill(Palette.activity).frame(width: 22, height: 4)
                        .padding(1.5).background(Palette.background, in: Capsule())
                        .padding(.bottom, max(0, min(height - 7, height * s / 21 - 3.5)))
                }
            }
            .frame(width: 30, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(d.strain.map { Fmt.decimal($0) } ?? " ").font(.wNum(12, .bold)).foregroundStyle(Palette.activity)
            Text(d.id.wFormatted(.dateTime.weekday(.abbreviated))).font(.w(11, d.today ? .bold : .regular))
                .foregroundStyle(d.today ? Palette.textPrimary : Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(d.id.wFormatted(.dateTime.weekday(.wide)))
        .accessibilityValue([d.recovery.map { tr("Recovery") + " \($0)%".displayDigits }, d.strain.map { tr("Strain") + " " + Fmt.decimal($0) }].compactMap { $0 }.joined(separator: ", "))
    }
}
