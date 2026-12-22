import SwiftUI
import WateenCore

/// The span picker on Profile's cards: 1M, 3M, ALL TIME (WHOOP opens on ALL TIME).
enum ProfileSpan: Int, CaseIterable, Identifiable {
    case month = 30, quarter = 91, all = 3650
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .month: tr("1M")
        case .quarter: tr("3M")
        case .all: tr("All time")
        }
    }
}

/// WHOOP's segmented control on Profile: a dark track, the chosen span on a lighter pill.
struct ProfileSpanPicker: View {
    @Binding var span: ProfileSpan

    var body: some View {
        HStack(spacing: 0) {
            ForEach(ProfileSpan.allCases) { s in
                Button { withAnimation(.easeOut(duration: 0.2)) { span = s } } label: {
                    Text(s.title).homeCaps(11.5, color: span == s ? Palette.textPrimary : Palette.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background {
                            if span == s {
                                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(light: 0xFFFFFF, dark: 0x30363B))
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(span == s ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color(light: 0xE6E9EB, dark: 0x161A1D), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

/// Bests, streaks and notable stats over a span, from the saved days and nights.
struct ProfileStats {
    var bestSleep: Double?
    var peakRecovery: Double?
    var maxStrain: Double?
    /// Longest runs of days in a row: sleep 70 %+, green recovery (67+), strain 10+.
    var sleepStreak = 0, greenStreak = 0, strainStreak = 0
    var lowestRHR: Double?, highestRHR: Double?
    var lowestHRV: Double?, highestHRV: Double?
    var maxHR: Double?
    var longestSleep: Double?
    var lowestRecovery: Double?

    init(days: Int) {
        let sleep = TrendData.series(.sleepScore, days: days)
        let rec = TrendData.series(.recovery, days: days)
        let strain = TrendData.series(.strain, days: days)
        let hours = TrendData.series(.sleepHours, days: days)
        let hrv = TrendData.series(.hrv, days: days)
        let rhr = TrendData.series(.restingHR, days: days)
        bestSleep = sleep.map(\.value).max()
        peakRecovery = rec.map(\.value).max()
        lowestRecovery = rec.map(\.value).min()
        maxStrain = strain.map(\.value).max()
        longestSleep = hours.map(\.value).max()
        highestHRV = hrv.map(\.value).max()
        lowestHRV = hrv.map(\.value).min()
        highestRHR = rhr.map(\.value).max()
        lowestRHR = rhr.map(\.value).min()
        sleepStreak = Self.longestRun(sleep) { $0 >= 70 }
        greenStreak = Self.longestRun(rec) { $0 >= 67 }
        strainStreak = Self.longestRun(strain) { $0 >= 10 }
        // The highest heart rate the band saw in an activity in the span.
        let from = Fmt.calendar.date(byAdding: .day, value: -(days - 1), to: Fmt.calendar.startOfDay(for: .now)) ?? .distantPast
        maxHR = (ActivityLog.all().filter { $0.start >= from }.map(\.maxHR)
                 + ActivityStore.manual.filter { $0.start >= from }.compactMap(\.maxHR)).max()
    }

    var isEmpty: Bool { bestSleep == nil && peakRecovery == nil && maxStrain == nil }

    /// The longest run of calendar days in a row whose value passes `ok`.
    static func longestRun(_ points: [TrendPoint], _ ok: (Double) -> Bool) -> Int {
        let cal = Fmt.calendar
        let days = Set(points.filter { ok($0.value) }.map { cal.startOfDay(for: $0.day) }).sorted()
        var best = 0, run = 0
        var last: Date?
        for d in days {
            if let l = last, cal.dateComponents([.day], from: l, to: d).day == 1 { run += 1 } else { run = 1 }
            best = max(best, run)
            last = d
        }
        return best
    }
}

/// WHOOP's Data Highlights card: the span picker, three rings (best sleep, peak recovery,
/// max strain), STREAKS and NOTABLE STATS.
struct DataHighlightsCard: View {
    @State private var span = ProfileSpan.all
    @State private var s: ProfileStats?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Data Highlights").font(.w(20.5, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ProfileSpanPicker(span: $span)
                if let s, !s.isEmpty {
                    HStack(alignment: .top, spacing: 0) {
                        ring(s.bestSleep.map { $0 / 100 }, Palette.sleep, s.bestSleep.map { Fmt.decimal($0, 0) + "%" }, "Best Sleep")
                        ring(s.peakRecovery.map { $0 / 100 }, s.peakRecovery.map { Palette.recovery(score: Int($0.rounded())) } ?? Palette.recoveryHigh,
                             s.peakRecovery.map { Fmt.decimal($0, 0) + "%" }, "Peak Recovery")
                        ring(s.maxStrain.map { $0 / 21 }, Palette.strain, s.maxStrain.map { Fmt.decimal($0) }, "Max Strain")
                    }
                    .padding(.top, 26)

                    header("Streaks").padding(.top, 30)
                    HStack(alignment: .top, spacing: 0) {
                        streak(s.sleepStreak, "70%+ Sleep", SealSymbol(main: "moon"), Palette.sleep)
                        streak(s.greenStreak, "Green Recovery", SealSymbol(main: "figure.mind.and.body"), Palette.recoveryHigh)
                        streak(s.strainStreak, "10+ Strain", SealSymbol(main: "figure.strengthtraining.traditional"), Palette.strain)
                    }
                    .padding(.top, 18)

                    header("Notable stats").padding(.top, 30)
                    VStack(spacing: 0) {
                        stat("Lowest RHR", SealSymbol(main: "heart", arrow: "arrow.down"), s.lowestRHR, unit: tr("bpm"))
                        stat("Highest RHR", SealSymbol(main: "heart", arrow: "arrow.up"), s.highestRHR, unit: tr("bpm"))
                        stat("Lowest HRV", SealSymbol(main: "waveform.path", arrow: "arrow.down"), s.lowestHRV, unit: tr("ms"))
                        stat("Highest HRV", SealSymbol(main: "waveform.path", arrow: "arrow.up"), s.highestHRV, unit: tr("ms"))
                        stat("Max Heart Rate", SealSymbol(main: "heart", arrow: "arrow.up"), s.maxHR, unit: tr("bpm"))
                        stat("Longest Sleep", SealSymbol(main: "moon"), s.longestSleep, unit: tr("hr"), hours: true)
                        stat("Lowest Recovery", SealSymbol(main: "figure.mind.and.body"), s.lowestRecovery, unit: "%", last: true)
                    }
                    .padding(.top, 6)
                } else {
                    Text("Your bests and lows appear after a few days with the band.")
                        .font(.w(15)).foregroundStyle(.wText2).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity).padding(.vertical, 30)
                }
            }
            .padding(16)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.top, 16)
        }
        .task(id: span) { s = ProfileStats(days: span.rawValue) }
    }

    private func ring(_ progress: Double?, _ color: Color, _ value: String?, _ label: String) -> some View {
        VStack(spacing: 10) {
            WDial(progress: progress, color: color, size: 70, lineWidth: 3.5) {
                Text(value ?? "–").font(.wNum(19, .bold)).foregroundStyle(.wText).monospacedDigit()
                    .minimumScaleFactor(0.7).lineLimit(1)
            }
            Text(tr(label)).font(.w(14.5)).foregroundStyle(.wText)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func header(_ title: String) -> some View {
        HStack(spacing: 12) {
            Text(tr(title)).homeCaps(11.5, color: Palette.textSecondary).fixedSize()
            Rectangle().fill(.wSeparator).frame(height: 1)
        }
        .accessibilityAddTraits(.isHeader)
    }

    private func streak(_ days: Int, _ label: String, _ symbol: SealSymbol, _ color: Color) -> some View {
        VStack(spacing: 4) {
            SealIcon(symbol: symbol, color: color, size: 34)
                .padding(.bottom, 4)
            Text(tr(days == 1 ? "%lld Day" : "%lld Days", days)).font(.w(17, .medium)).foregroundStyle(.wText)
            Text(tr(label)).font(.w(13)).foregroundStyle(.wText2)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func stat(_ label: String, _ symbol: SealSymbol, _ value: Double?, unit: String, hours: Bool = false, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                SealIcon(symbol: symbol, color: Self.gold, size: 30)
                Text(tr(label)).font(.w(15, .medium)).foregroundStyle(.wText)
                Spacer()
                if let value {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(hours ? Fmt.clock(minutes: value * 60) : Fmt.decimal(value, 0)).font(.wNum(22, .semibold)).foregroundStyle(.wText)
                        Text(unit).font(.w(13)).foregroundStyle(.wText2)
                    }
                } else {
                    Text("–").font(.wNum(22, .semibold)).foregroundStyle(.wText3)
                }
            }
            .frame(minHeight: 68)
            if !last { Rectangle().fill(.wSeparator).frame(height: 1) }
        }
        .accessibilityElement(children: .combine)
    }

    /// WHOOP's gold for the notable-stat icons.
    static let gold = Color(light: 0x9C7A2A, dark: 0xC9A859)
}

/// WHOOP's Activity Summary: how many activities in the span, then each kind with its
/// average strain, count and a bar against the most common one.
struct ActivitySummaryCard: View {
    @State private var span = ProfileSpan.all
    @State private var rows: [Row] = []

    struct Row: Identifiable {
        let name: String
        let symbol: String
        let count: Int
        let avgStrain: Double?
        var id: String { name }
    }

    var body: some View {
        let total = rows.reduce(0) { $0 + $1.count }
        let top = max(1, rows.map(\.count).max() ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            Text("Activity Summary").font(.w(20.5, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ProfileSpanPicker(span: $span)
                Text(Fmt.number(total) + "x").font(.wNum(30, .bold)).foregroundStyle(.wText).padding(.top, 26)
                Text("Total activities").homeCaps(11.5, color: Palette.textSecondary)
                if rows.isEmpty {
                    Text("Activities the band finds, and ones you log, are counted here.")
                        .font(.w(15)).foregroundStyle(.wText2).padding(.top, 18)
                } else {
                    HStack {
                        Text("Activity | Avg. strain").homeCaps(11.5, color: Palette.textSecondary)
                        Spacer()
                        Text("Total").homeCaps(11.5, color: Palette.textSecondary)
                    }
                    .padding(.top, 30)
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 10) {
                                Image(systemName: r.symbol).font(.w(17)).foregroundStyle(.wText2).frame(width: 22)
                                Text(tr(r.name)).homeCaps(12.5)
                                if let a = r.avgStrain { Text(Fmt.decimal(a)).font(.wNum(14)).foregroundStyle(.wText2) }
                                Spacer()
                                Text(Fmt.number(r.count) + "x").font(.wNum(20, .semibold)).foregroundStyle(Palette.strain)
                            }
                            bar(Double(r.count) / Double(top))
                        }
                        .padding(.vertical, 18)
                        .overlay(alignment: .bottom) { if i < rows.count - 1 { Rectangle().fill(.wSeparator).frame(height: 1) } }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(16)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.top, 16)
        }
        .task(id: span) { rows = Self.rows(days: span.rawValue) }
    }

    /// The share as a blue bar over WHOOP's dashed track.
    private func bar(_ share: Double) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().stroke(style: StrokeStyle(lineWidth: 6, dash: [2, 3]))
                    .foregroundStyle(Color(light: 0xD5D9DC, dark: 0x3A4045))
                    .frame(height: 0).offset(y: 0)
                Capsule().fill(Palette.strain).frame(width: max(12, g.size.width * share), height: 7)
            }
            .frame(height: 7)
        }
        .frame(height: 7)
    }

    /// Activities the band found (by the name given, else "Activity") and ones logged by
    /// hand (by type), most common first.
    static func rows(days: Int) -> [Row] {
        let cal = Fmt.calendar
        let from = cal.date(byAdding: .day, value: -(days - 1), to: cal.startOfDay(for: .now)) ?? .distantPast
        var groups: [String: (symbol: String, strains: [Double], count: Int)] = [:]
        func add(_ name: String, _ symbol: String, _ strain: Double?) {
            var g = groups[name] ?? (symbol, [], 0)
            g.count += 1
            if let strain { g.strains.append(strain) }
            groups[name] = g
        }
        for e in ActivityLog.all() where e.start >= from {
            let name = ActivityStore.name(startingAt: e.start) ?? "Activity"
            add(name, "figure.walk", e.strain)
        }
        for m in ActivityStore.manual where m.start >= from {
            let type = ActivityType.find(m.type)
            add(type?.name ?? m.name, type?.symbol ?? "figure.walk", m.strain)
        }
        return groups.map { k, v in
            Row(name: k, symbol: v.symbol, count: v.count, avgStrain: v.strains.isEmpty ? nil : v.strains.reduce(0, +) / Double(v.strains.count))
        }
        .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
    }
}

/// What sits inside a seal: a symbol, and for highs and lows a small arrow beside it.
struct SealSymbol {
    let main: String
    var arrow: String? = nil
}

/// WHOOP's stat icon: a wavy seal of twelve scallops in the
/// colour, with the symbol inside; highs and lows get an arrow at the symbol's right.
struct SealIcon: View {
    let symbol: SealSymbol
    let color: Color
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            SealShape().stroke(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.55)], startPoint: .top, endPoint: .bottom),
                               lineWidth: max(1, size * 0.045))
            if let arrow = symbol.arrow {
                ZStack {
                    Image(systemName: symbol.main).font(.w(size * 0.36, .regular)).offset(x: -size * 0.07, y: -size * 0.03)
                    Image(systemName: arrow).font(.w(size * 0.26, .semibold)).offset(x: size * 0.17, y: size * 0.06)
                }
            } else {
                Image(systemName: symbol.main).font(.w(size * 0.4, .regular))
            }
        }
        .foregroundStyle(color)
        .frame(width: size, height: size)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// A circle with twelve shallow scallops round its edge.
struct SealShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
        let amp = R * 0.05, base = R - amp
        for i in 0...240 {
            let a = Double(i) / 240 * 2 * .pi
            let rr = base + amp * CGFloat(cos(12 * a))
            let pt = CGPoint(x: c.x + rr * CGFloat(cos(a)), y: c.y + rr * CGFloat(sin(a)))
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        return p
    }
}
