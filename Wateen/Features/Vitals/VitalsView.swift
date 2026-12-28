import SwiftUI
import WateenCore

/// One vital with its personal ranges from the last 30 good nights (7+ needed).
struct Vital: Identifiable {
    let metric: TrendMetric
    let latest: Double?
    /// WHOOP's range: the middle half of your nights (25th to 75th percentile, last
    /// night included).
    let low: Double?
    let high: Double?
    /// Your average ± 2 SD: a night outside it is unusual, not just a little off.
    var wideLow: Double? = nil
    var wideHigh: Double? = nil
    let measured: Bool
    /// Your average ± 1 SD: outside the range but inside this, WHOOP says "near" with a green tick.
    var nearLow: Double? = nil
    var nearHigh: Double? = nil
    var id: String { metric.rawValue }

    enum Status { case inRange, near, above, below, calibrating, none }
    /// Compared as shown (whole numbers; tenths for breathing and skin temperature),
    /// so a reading never shows as the range's own edge and is still called outside it.
    var status: Status {
        guard let latest else { return .none }
        guard let low, let high else { return .calibrating }
        let v = shown(latest)
        if v > shown(high) { return nearHigh.map { v <= shown($0) } == true ? .near : .above }
        if v < shown(low) { return nearLow.map { v >= shown($0) } == true ? .near : .below }
        return .inRange
    }

    /// The end of the range last night is closest to.
    var nearestEdge: Double? {
        guard let latest, let low, let high else { return nil }
        return latest > high ? high : low
    }

    private func shown(_ x: Double) -> Double {
        metric == .respiratoryRate || metric == .skinTemp ? (x * 10).rounded() / 10 : x.rounded()
    }

    /// Higher is the worse side for resting heart rate, breathing and skin temperature; lower for HRV.
    var worseIsHigh: Bool { metric != .hrv }

    /// Outside the range on the worse side. WHOOP shows the other side with a green tick.
    var concern: Bool { status == (worseIsHigh ? .above : .below) }

    /// Outside your average ± 2 SD on the worse side (compared as shown, like `status`).
    var unusual: Bool {
        guard let latest, let wideLow, let wideHigh else { return false }
        return worseIsHigh ? shown(latest) > shown(wideHigh) : shown(latest) < shown(wideLow)
    }

    /// WHOOP's red "very elevated": outside the range and outside your average ± 2 SD,
    /// both on the worse side.
    var severe: Bool { concern && unusual }

    /// The state as WHOOP's Home tile says it ("Very elevated", "High", "Low"), untranslated;
    /// nil unless the night is outside the range on the worse side.
    var flagWord: String? {
        guard concern else { return nil }
        return status == .above ? (severe ? "Very elevated" : "High") : (severe ? "Very low" : "Low")
    }

    /// The vital's full name as WHOOP's Home tile writes it, untranslated.
    var homeName: String {
        switch metric {
        case .respiratoryRate: "Respiratory Rate"
        case .restingHR: "Resting Heart Rate"
        case .hrv: "Heart Rate Variability"
        case .skinTemp: "Skin Temperature"
        default: metric.rawValue
        }
    }

    static func make(_ m: TrendMetric, measured: Bool = true) -> Vital {
        let s = TrendData.series(m, days: 30).filter { !$0.imported }
        let values = s.map(\.value)
        let latest = s.last.flatMap { Fmt.calendar.isDate($0.day, inSameDayAs: .now) || Fmt.calendar.isDateInYesterday($0.day) ? $0.value : nil }
        guard values.count >= 7, let mean = Stats.mean(values), let sd = Stats.sd(values),
              let lo = Stats.percentile(values, 25), let hi = Stats.percentile(values, 75) else {
            return Vital(metric: m, latest: latest, low: nil, high: nil, measured: measured)
        }
        let spread = max(2 * sd, m == .skinTemp ? 0.3 : m == .respiratoryRate ? 0.8 : 0)
        return Vital(metric: m, latest: latest, low: lo, high: hi, wideLow: mean - spread, wideHigh: mean + spread,
                     measured: measured, nearLow: mean - sd, nearHigh: mean + sd)
    }
}

/// Health Monitor, laid out like WHOOP's: live heart rate
/// over a grid with its zone, a calibration banner while ranges are still being
/// learned, then a two-column grid of vitals with a range chip. Wateen's own cards
/// (Worth a look, health report) follow below.
struct VitalsView: View {
    @AppStorage(NewDesign.key) private var newDesign = true
    @State private var vitals: [Vital] = []
    @State private var spo2: Double?
    @State private var spo2Day: Date?
    @State private var reportURL: URL?
    @State private var nights = 0
    @State private var open: MonitorTile.Model?
    @State private var trend: TrendMetric?

    var body: some View {
        ScrollView {
            Group { if newDesign { AnyView(newer) } else { AnyView(earlier) } }
        }
        .overlay {
            if let t = open {
                VitalInfoCard(tile: t, close: { withAnimation(.easeOut(duration: 0.2)) { open = nil } }, openTrend: { m in
                    open = nil
                    trend = m
                })
                .transition(.opacity)
            }
        }
        .navigationDestination(item: $trend) { m in TrendsView(metric: m) }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Health monitor").homeCaps(14).accessibilityAddTraits(.isHeader)
            }
        }
        .pageCoach(.vitals)
        .featureIntro(.vi)
        .task {
            vitals = [.respiratoryRate, .restingHR, .hrv, .skinTemp].map { Vital.make($0, measured: $0 != .respiratoryRate) }
            let last = BandStore.shared.savedImport()?.days.sorted { $0.cycleStart < $1.cycleStart }.last { $0.spo2 != nil }
            spo2 = last?.spo2
            // The morning the reading belongs to, as WHOOP dates it.
            spo2Day = last.map { $0.wakeOnset ?? $0.cycleStart.addingTimeInterval(86400) }
            nights = min(7, TrendData.series(.restingHR, days: 30).filter { !$0.imported }.count)
        }
    }

    private var earlier: some View {
        VStack(alignment: .leading, spacing: 0) {
            LiveHeart(card: false)
            if vitals.contains(where: { $0.low == nil }) && nights < 7 {
                calibration.padding(.horizontal, 16).padding(.top, 24)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                // WHOOP: a tile opens a card that explains it, with Open trend view.
                ForEach(tiles, id: \.metric) { t in
                    Button { withAnimation(.easeOut(duration: 0.2)) { open = t } } label: { MonitorTile(tile: t) }
                        .buttonStyle(.plain)
                        .accessibilityHint(tr("Explains this vital"))
                }
            }
            .padding(.horizontal, 16).padding(.top, 10)

            // WHOOP: "Share your health report" row, with a line under it.
            VStack(alignment: .leading, spacing: 14) {
                shareReport { reportRow }
                Text("Printable one-page report of your last 30 days, for your doctor, coach or anyone you choose.")
                    .font(.w(15)).foregroundStyle(.wText2)
            }
            .padding(.horizontal, 16).padding(.top, 39)

            // Wateen's own cards, below WHOOP's.
            VStack(alignment: .leading, spacing: 12) {
                let flagged = vitals.filter(\.unusual)
                if flagged.count >= 2 {
                    worthALook(flagged.count)
                }
                disclaimer
            }
            .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 40)
        }
    }

    /// The new design: what stands out first, then every reading on its own range.
    private var newer: some View {
        let all = tiles
        let out = all.filter { $0.tone.mark == "exclamationmark" }.map { tr($0.title) }
        let off = vitals.filter(\.unusual).count
        return VStack(alignment: .leading, spacing: 0) {
            // Nothing is said before the readings are in.
            if !vitals.isEmpty {
                PageSays(sentence: .vitals(out: out, any: all.contains { $0.number != nil }, learning: vitals.allSatisfy { $0.low == nil }))
            }
            VStack(alignment: .leading, spacing: 12) {
                LiveHeart(card: true)
                if vitals.contains(where: { $0.low == nil }) && nights < 7 { calibration }
                VStack(spacing: 0) {
                    ForEach(Array(all.enumerated()), id: \.offset) { i, t in
                        if i > 0 { Divider().overlay(.wSeparator) }
                        Button { withAnimation(.easeOut(duration: 0.2)) { open = t } } label: { RangeRow(tile: t) }
                            .buttonStyle(.plain)
                            .accessibilityHint(tr("Explains this vital"))
                    }
                }
                .padding(.vertical, -12)
                .newCard()
                if off >= 2 { worthALook(off) }
                shareReport {
                    HStack(spacing: 14) {
                        Image(systemName: "square.and.arrow.up").font(.w(18)).foregroundStyle(.wText2)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Share your health report").font(.w(16, .semibold)).foregroundStyle(.wText)
                            Text("Printable one-page report of your last 30 days, for your doctor, coach or anyone you choose.")
                                .font(.w(13)).foregroundStyle(.wText2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.w(13, .semibold)).foregroundStyle(.wText3)
                    }
                    .newCard()
                    .contentShape(Rectangle())
                }
                disclaimer.padding(.horizontal, 4)
            }
            .padding(.top, 22)
        }
        .padding(.horizontal, 16).padding(.bottom, 40)
    }

    private func worthALook(_ n: Int) -> some View {
        AICard(title: "Worth a look") {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                ClaimChip(kind: .pattern)
                Text(tr("%lld of your vitals are outside your usual range. When several move together it can mean your body is fighting something: rest and drink more today.", n))
            }
        }
    }

    private var disclaimer: some View {
        Text("Wateen is not a medical device. Blood oxygen shows only when it came from a Whoop export, because the band doesn't share it with Wateen.")
            .font(.w(.caption)).foregroundStyle(.wText3)
    }

    private func shareReport<V: View>(@ViewBuilder _ label: () -> V) -> some View {
        let row = label()
        return Group {
            if let reportURL {
                ShareLink(item: reportURL) { row }
            } else {
                Button { reportURL = HealthReport.make(vitals: vitals) } label: { row }
            }
        }
        .buttonStyle(.plain)
    }

    private var calibration: some View {
        let left = max(0, 7 - nights)
        return VStack(alignment: .leading, spacing: 16) {
            Text(tr("Wear your band to sleep %lld more nights to calibrate.", left))
                .font(.w(15)).foregroundStyle(.wText)
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    Capsule().fill(i < nights ? Color(hex: 0xC456D8) : Palette.textPrimary.opacity(0.18)).frame(height: 4)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(light: 0xF1E6F4, dark: 0x352A3B), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var reportRow: some View {
        HStack(spacing: 14) {
            Image(systemName: "square.and.arrow.up").font(.w(18)).foregroundStyle(.wText3)
            Text("Share your health report").homeCaps(12.8)
            Spacer()
        }
        .padding(.horizontal, 16).frame(height: 54)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }

    // MARK: Tiles

    private var tiles: [MonitorTile.Model] {
        func v(_ m: TrendMetric) -> Vital? { vitals.first { $0.metric == m } }
        return [
            .init(metric: "Respiratory rate", symbol: .lungs, vital: v(.respiratoryRate), number: v(.respiratoryRate)?.latest.map { Fmt.decimal($0) }, unit: tr("rpm")),
            .init(metric: "Blood oxygen (SpO₂)", symbol: .oxygen, vital: nil, number: spo2.map { "\(Int($0.rounded()))".displayDigits }, unit: "%",
                  spo2: spo2, spo2Day: spo2Day),
            .init(metric: "RHR", symbol: .restingHeart, vital: v(.restingHR), number: v(.restingHR)?.latest.map { "\(Int($0.rounded()))".displayDigits }, unit: tr("bpm")),
            .init(metric: "HRV", symbol: .hrv, vital: v(.hrv), number: v(.hrv)?.latest.map { "\(Int($0.rounded()))".displayDigits }, unit: tr("ms")),
            .init(metric: "Skin temp (from baseline)", symbol: .thermometer, vital: v(.skinTemp), number: v(.skinTemp)?.latest.map { Fmt.signed($0) }, unit: "°C"),
        ]
    }
}

/// Your heart rate now and its line since the page opened. A small view of its own, so a beat redraws only this.
private struct LiveHeart: View {
    /// The new design's card; else WHOOP's line across the page.
    let card: Bool
    @ObservedObject private var band = BandHub.ble
    /// Live heart rate lives apart from the band; this shows it beat by beat.
    @ObservedObject private var pulse = BandHub.ble.pulse
    @ObservedObject private var insights = BandInsights.shared
    @State private var beats: [Double] = []

    var body: some View {
        Group { if card { inCard } else { heartRate } }
            .onAppear { if beats.isEmpty, let b = band.liveBPM { beats = [Double(b)] } }
            .onChange(of: band.liveBPM) { _, b in
                guard let b else { return }
                beats.append(Double(b))
                if beats.count > 90 { beats.removeFirst(beats.count - 90) }
            }
    }

    private var inCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Image(systemName: "heart.fill").font(.w(14)).foregroundStyle(Palette.heartRate)
                            .symbolEffect(.pulse, isActive: band.liveBPM != nil).accessibilityHidden(true)
                        Text("Heart rate").font(.w(14, .semibold)).foregroundStyle(.wText2)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text((band.liveBPM.map { "\($0)" } ?? "—").displayDigits).font(.wNum(46, .bold)).monospacedDigit()
                            .foregroundStyle(band.liveBPM == nil ? Palette.textTertiary : Palette.textPrimary)
                        Text(tr("bpm")).font(.w(15)).foregroundStyle(.wText2)
                    }
                    .numberAndUnit(tr("bpm"))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 9) {
                    Text(tr("Zone %lld", zone.map { $0 + 1 } ?? 0)).font(.w(15, .semibold)).foregroundStyle(.wText)
                    HStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { i in
                            Capsule().fill(zone.map { i <= $0 } == true ? ZoneColor.all[i] : Palette.track).frame(width: 20, height: 5)
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                }
            }
            .accessibilityElement(children: .combine)
            if beats.count > 1 {
                LiveLine(values: beats).frame(height: 90).padding(.top, 12).accessibilityHidden(true)
            } else {
                Text(tr("Your heart rate shows here while the band is on.")).font(.w(14)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
        }
        .newCard()
    }

    private var zone: Int? { band.liveBPM.flatMap { b in insights.zones?.zone(for: Double(b)) } }

    /// WHOOP: the live line runs the width of the page behind the reading,
    /// starting just after the number and fading in from that side.
    private var heartRate: some View {
        ZStack(alignment: .topLeading) {
            LiveLine(values: beats)
                .frame(maxWidth: .infinity, minHeight: 120, maxHeight: 120)
                .mask {
                    // The line itself fades in, so it never starts at a hard edge beside the number.
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.22), .init(color: .black, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                        .environment(\.layoutDirection, .leftToRight)
                        .padding(.top, -60)
                }
                .padding(.leading, 64).padding(.top, 8)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Heart rate").homeCaps(12.5)
                Image(systemName: "heart.fill").font(.w(19)).foregroundStyle(Color(hex: 0x3D8FE0))
                    .symbolEffect(.pulse, isActive: band.liveBPM != nil)
                    .padding(.top, 8).accessibilityHidden(true)
                Text((band.liveBPM.map { "\($0)" } ?? "—").displayDigits)
                    .font(.wNum(34, .bold)).monospacedDigit()
                    .foregroundStyle(band.liveBPM == nil ? Palette.textTertiary : Palette.textPrimary)
                    .padding(.top, 2)
                Text("bpm").homeCaps(10.5, color: Palette.textSecondary)
                Text(tr("Zone %lld", zone.map { $0 + 1 } ?? 0)).font(.w(15)).foregroundStyle(.wText2)
                    .padding(.top, 8)
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { i in
                        Capsule().fill(zone.map { i <= $0 } == true ? ZoneColor.all[i] : Palette.track)
                            .frame(width: 20, height: 2)
                    }
                }
                .padding(.top, 7)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 16)
        .background { GridBackdrop() }
    }
}

/// A reading, and where it sits on your own range.
private struct RangeRow: View {
    let tile: MonitorTile.Model

    var body: some View {
        let tone = tile.tone
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                VitalGlyph(kind: tile.symbol, size: 17).frame(width: 24, height: 24).foregroundStyle(.wText2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr(tile.title)).font(.w(16, .semibold)).foregroundStyle(.wText).lineLimit(1).minimumScaleFactor(0.7)
                    HStack(spacing: 6) {
                        ChipMark(tone: tone)
                        Text(tile.chip).font(.w(13)).lineLimit(1).minimumScaleFactor(0.8)
                            .foregroundStyle(tone.mark == nil ? Palette.textSecondary : tone.mark == "checkmark" ? tone.ink : Palette.textPrimary)
                    }
                }
                Spacer(minLength: 4)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(tile.number ?? "—").font(.wNum(27, .bold)).monospacedDigit()
                        .foregroundStyle(tile.number == nil ? Palette.textTertiary : Palette.textPrimary)
                    if tile.number != nil { Text(tile.unit).font(.w(13)).foregroundStyle(.wText2) }
                }
                .fixedSize()
                .numberAndUnit(tile.number == nil ? nil : tile.unit)
                Image(systemName: "chevron.forward").font(.w(12, .semibold)).foregroundStyle(.wText3).accessibilityHidden(true)
            }
            if let b = bar { RangeBar(value: b.value, low: b.low, high: b.high, most: tile.vital == nil ? 100 : nil, ink: tone.ink) }
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var bar: (value: Double, low: Double, high: Double)? {
        guard let v = tile.vital else { return tile.spo2.map { (value: $0, low: 95, high: 100) } }
        guard let x = v.latest, let lo = v.low, let hi = v.high else { return nil }
        return (value: x, low: lo, high: hi)
    }
}

/// The usual range as the bright part of a line, with last night's reading as a dot.
private struct RangeBar: View {
    let value: Double
    let low: Double
    let high: Double
    /// The top of the scale where a reading can't go past it.
    let most: Double?
    let ink: Color

    var body: some View {
        let wide = max(high - low, 0.1)
        let from = min(low - wide * 0.8, value - wide * 0.15), to = most ?? max(high + wide * 0.8, value + wide * 0.15)
        GeometryReader { g in
            let x = { (v: Double) -> CGFloat in 7 + (g.size.width - 14) * CGFloat((v - from) / (to - from)) }
            let span = max(6, x(high) - x(low))
            ZStack {
                Capsule().fill(Palette.track).frame(height: 6)
                Capsule().fill(Palette.textPrimary.opacity(0.26)).frame(width: span, height: 6).position(x: x(low) + span / 2, y: 7)
                Circle().fill(ink).overlay(Circle().stroke(Palette.cardBottom, lineWidth: 2)).frame(width: 12, height: 12).position(x: x(value), y: 7)
            }
        }
        .frame(height: 14)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// One Health Monitor tile, as WHOOP's: icon and caps
/// title, big value with a small unit, and a tinted chip that says where last night
/// sat against your range: "✓ within 63 - 67", "✓ low < 17.6", "! high > 67".
struct MonitorTile: View {
    struct Model: Identifiable {
        var id: String { metric }
        let metric: String
        let symbol: VitalGlyph.Kind
        let vital: Vital?
        let number: String?
        let unit: String
        var spo2: Double? = nil
        var spo2Day: Date? = nil
        /// The full name, where there is room for it.
        var title: String { vital.map { $0.metric.title } ?? metric }
    }
    let tile: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 6) {
                VitalGlyph(kind: tile.symbol).frame(width: 21, height: 20).foregroundStyle(.wText2)
                // "(from baseline)" stays together on its line.
                Text(tr(tile.metric).replacingOccurrences(of: "(from ", with: "(from\u{A0}")).homeCaps(9.7, color: Palette.textSecondary)
                    .minimumScaleFactor(0.9).fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 20).padding(.trailing, -6)
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(tile.number ?? "--").font(.wNum(34, .bold)).monospacedDigit()
                    .foregroundStyle(.wText)
                if tile.number != nil { Text(tile.unit).font(tile.unit == "%" ? .wNum(20, .semibold) : .w(15)).foregroundStyle(.wText) }
                if let d = tile.spo2Day, tile.number != nil {
                    Text(d.wFormatted(.dateTime.day().month(.abbreviated)))
                        .font(.w(11)).foregroundStyle(.wText3).padding(.leading, 4)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .numberAndUnit(tile.number == nil ? nil : tile.unit)
            Spacer(minLength: 8)
            RangeChip(tile: tile)
        }
        .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 10)
        .frame(maxWidth: .infinity, minHeight: 125, alignment: .topLeading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Barlow here)
/// at 10.75 pt. In range: mint words (#77EBAC) on dark green (#2D4B42). Yellow with "!" on the
/// worse side of your range, red ("very elevated") past your average ± 2 SD there too, grey
/// while the range is still being learned.
struct RangeChip: View {
    let tile: MonitorTile.Model

    var body: some View {
        let tone = tile.tone
        HStack(spacing: 5.5) {
            ChipMark(tone: tone)
            Text(tile.chip).font(.wNum(10.75, .semibold)).foregroundStyle(tone.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 5).frame(height: 18)
        .background(tone.fill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

/// The chip's mark: WHOOP's thin tick, "!" or a grey dot.
struct ChipMark: View {
    let tone: MonitorTile.Model.Tone

    var body: some View {
        switch tone.mark {
        case "checkmark"?:
            ChipTick().stroke(tone.ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .frame(width: 7, height: 5.5).accessibilityHidden(true)
                // A tick is the same way round in Arabic.
                .environment(\.layoutDirection, .leftToRight)
        case .some:
            Text(verbatim: "!").font(.wNum(10.75, .bold)).foregroundStyle(tone.ink).accessibilityHidden(true)
        case nil:
            Circle().fill(tone.ink).frame(width: 5, height: 5)
        }
    }
}

struct ChipTick: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.55))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}

extension MonitorTile.Model {
    struct Tone {
        let color: Color; let mark: String?
        /// The chip's words and its fill (WHOOP's mint on dark green when in range).
        var ink: Color {
            switch mark {
            case "checkmark"?: return Color(light: 0x13864E, dark: 0x77EBAC)
            case .some: return color
            case nil: return Palette.textPrimary
            }
        }
        var fill: Color {
            switch mark {
            case "checkmark"?: return Color(light: 0xDDF3E7, dark: 0x2D4B42)
            case .some: return color.opacity(0.16)
            case nil: return Palette.textPrimary.opacity(0.08)
            }
        }
    }

    var tone: Tone {
        if let v = vital {
            switch v.status {
            case .calibrating, .none: return Tone(color: Palette.textPrimary, mark: nil)
            default:
                if v.severe { return Tone(color: Palette.alert, mark: "exclamationmark") }
                return v.concern ? Tone(color: Palette.caution, mark: "exclamationmark") : Tone(color: Palette.recoveryHigh, mark: "checkmark")
            }
        }
        guard let spo2 else { return Tone(color: Palette.textPrimary, mark: nil) }
        return spo2 < 90 ? Tone(color: Palette.caution, mark: "exclamationmark") : Tone(color: Palette.recoveryHigh, mark: "checkmark")
    }

    /// The chip's words, already translated. Ranges sit in a left-to-right run so
    /// "63 - 67" keeps its order in Arabic.
    var chip: String {
        if let v = vital {
            switch v.status {
            case .inRange: return tr("within %@", range)
            // Skin temperature names the whole range, as WHOOP does.
            case .near: return tr("near %@", v.metric == .skinTemp ? range : ltr(num(v.nearestEdge)))
            case .above: return v.severe ? tr("very elevated > %@", ltr(num(v.wideHigh))) : tr("high > %@", ltr(num(v.high)))
            case .below: return v.severe ? tr("very low < %@", ltr(num(v.wideLow))) : tr("low < %@", ltr(num(v.low)))
            case .calibrating, .none: return tr("Calibrating range")
            }
        }
        guard let spo2 else { return tr("Not from the band") }
        let normal = ltr("95% - 100%".displayDigits)
        return spo2 >= 95 ? tr("within %@", normal) : spo2 >= 90 ? tr("near %@", normal) : tr("low < %@", ltr("90%".displayDigits))
    }

    var dot: Color { tone.mark == nil ? Palette.textPrimary : tone.color }

    /// "63 - 67" in the vital's own precision.
    var range: String {
        guard let v = vital, v.low != nil, v.high != nil else { return "" }
        // "to", because a dash between signed numbers reads as a minus.
        return ltr(num(v.low) + (v.metric == .skinTemp && !AppLanguage.isArabic ? " to " : " - ") + num(v.high))
    }

    private func num(_ x: Double?) -> String {
        guard let x, let m = vital?.metric else { return "" }
        switch m {
        case .respiratoryRate: return Fmt.decimal(x)
        case .skinTemp: return Fmt.signed(x)
        default: return "\(Int(x.rounded()))".displayDigits
        }
    }

    private func ltr(_ s: String) -> String { "\u{2066}" + s + "\u{2069}" }
}

/// WHOOP's line icons for the Health Monitor: lungs, a drop with bubbles, a heart with
/// a down arrow, a heart-rate wave, a thermometer.
struct VitalGlyph: View {
    enum Kind { case lungs, oxygen, restingHeart, hrv, thermometer }
    let kind: Kind
    var size: CGFloat = 15
    private var k: CGFloat { size / 15 }

    var body: some View {
        Group {
            switch kind {
            case .lungs: Image(systemName: "lungs").font(.w(size))
            case .oxygen:
                // A drop with two small bubbles above its right shoulder.
                HStack(alignment: .bottom, spacing: 0) {
                    Image(systemName: "drop").font(.w(size))
                    VStack(alignment: .leading, spacing: 1 * k) {
                        Circle().stroke(lineWidth: 1.1 * k).frame(width: 4.5 * k, height: 4.5 * k).offset(x: 1 * k)
                        Circle().stroke(lineWidth: 1.1 * k).frame(width: 3 * k, height: 3 * k).offset(x: -1.5 * k)
                    }
                    .padding(.bottom, 9 * k)
                }
            case .restingHeart: Image(systemName: "arrow.down.heart").font(.w(size))
            case .hrv: Image(systemName: "waveform.path.ecg").font(.w(size))
            case .thermometer: Image(systemName: "thermometer.medium").font(.w(size))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// The card a Health Monitor tile opens:
/// icon, status square with name and range state, what the vital is, how its range is
/// learned or where last night sat, a not-a-medical-device line, and Open trend view.
private struct VitalInfoCard: View {
    let tile: MonitorTile.Model
    let close: () -> Void
    let openTrend: (TrendMetric) -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VitalGlyph(kind: tile.symbol, size: 26).frame(width: 40, height: 34).foregroundStyle(.wText2)
                        .padding(.top, 24)
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark").font(.w(16, .semibold)).foregroundStyle(.wText)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("Close"))
                    .padding(.trailing, -12)
                }
                HStack(alignment: .top, spacing: 10) {
                    ChipMark(tone: tile.tone)
                        .frame(width: 22, height: 22)
                        .background(tile.tone.fill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 8) {
                            Text(tr(tile.metric)).homeCaps(12)
                            // Breathing is worked out, not measured: the tag lives here, off the tile (WHOOP has none there).
                            if tile.vital?.measured == false { ClaimChip(kind: .estimate) }
                        }
                        Text(tile.chip).homeCaps(12, color: Palette.textSecondary)
                    }
                }
                .padding(.top, 14)
                .accessibilityElement(children: .combine)
                VStack(alignment: .leading, spacing: 16) {
                    Text(tr(about)).font(.w(15.5)).foregroundStyle(.wText)
                    Text(status).font(.w(15.5)).foregroundStyle(.wText)
                }
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                Text("This is not a medical device. Talk to a doctor before making medical decisions.")
                    .font(.w(12)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
                if let m = tile.vital?.metric {
                    Button { openTrend(m) } label: {
                        Text("Open trend view").homeCaps(12)
                            .frame(maxWidth: .infinity, minHeight: 42)
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Palette.textPrimary.opacity(0.35), lineWidth: 1.5))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 20)
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
            .frame(maxWidth: 340)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 26)
            .accessibilityAddTraits(.isModal)
        }
    }

    private var about: String {
        switch tile.metric {
        case "Respiratory rate": "Breaths per minute while you sleep, worked out from the rhythm in your heartbeats. It stays very steady from night to night, so even a small rise is worth noticing."
        case "Blood oxygen (SpO₂)": "How much of your blood is carrying oxygen. Your band doesn't send this to Wateen, so it shows only from a Whoop data export."
        case "RHR": "Your lowest steady heart rate while you sleep. A few beats above your normal can follow a hard day, a late meal, alcohol, stress or the start of an illness."
        case "HRV": "The tiny changes in time between heartbeats during sleep. Above your normal usually means your body has recovered well; below it means it's still under load."
        default: "Your wrist skin temperature during sleep, shown as the change from your own normal. A warm room, illness or your cycle can move it."
        }
    }

    private var status: String {
        guard let v = tile.vital else {
            guard let d = tile.spo2Day else { return "" }
            return tr("From your Whoop export, %@. Most people sit at 95%% to 100%%.", Fmt.longDate(d))
        }
        switch v.status {
        case .calibrating, .none: return tr("Your range is learned after 7 nights with the band in the last 30 days. Then each morning shows whether last night was below, within or above it.")
        case .inRange: return tr("Last night was within your usual range (%@).", tile.range)
        case .near: return tr("Last night was just outside your usual range (%@).", tile.range)
        case .above: return tr("Last night was above your usual range (%@).", tile.range)
        case .below: return tr("Last night was below your usual range (%@).", tile.range)
        }
    }
}

/// Faint square grid behind the live heart rate.
private struct GridBackdrop: View {
    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            let step: CGFloat = 14.6
            stride(from: 0, through: size.width, by: step).forEach { x in p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height)) }
            stride(from: 0, through: size.height, by: step).forEach { y in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)) }
            ctx.stroke(p, with: .color(Palette.textPrimary.opacity(0.05)), lineWidth: 1)
        }
        .mask(LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .top, endPoint: .bottom))
    }
}

/// The live heart-rate line: beats received while this page is open, newest at the right
/// with a white dot on a dashed "now" line.
private struct LiveLine: View {
    let values: [Double]
    private let blue = Color(hex: 0x3D8FE0)

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 10, h = g.size.height
            // At least 60 bpm tall, centred on the beats: a beat or two of change stays a near-flat line.
            let mid = ((values.min() ?? 60) + (values.max() ?? 100)) / 2
            let half = max(30, ((values.max() ?? 100) - (values.min() ?? 60)) / 2 + 10)
            let lo = mid - half, hi = mid + half
            let pts: [CGPoint] = values.isEmpty ? [] : values.enumerated().map { i, v in
                let x = values.count == 1 ? 0 : w * CGFloat(i) / CGFloat(values.count - 1)
                return CGPoint(x: values.count == 1 ? w : x, y: h * (1 - CGFloat((v - lo) / max(1, hi - lo))))
            }
            ZStack(alignment: .topLeading) {
                Path { p in p.move(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: w, y: h)) }
                    .stroke(Palette.textSecondary, style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                if pts.count > 1 {
                    Path { p in
                        p.move(to: CGPoint(x: pts[0].x, y: h))
                        pts.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: pts.last!.x, y: h)); p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [blue.opacity(0.35), blue.opacity(0)], startPoint: .top, endPoint: .bottom))
                    Path { p in p.addLines(pts) }.stroke(blue, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                }
                if let last = pts.last {
                    Circle().fill(Color.black.opacity(0.35)).frame(width: 15, height: 15).position(last)
                    Circle().fill(.white).frame(width: 8, height: 8).position(last)
                }
                ScrubLayer(count: pts.count, point: { pts[$0] }, readout: { (Fmt.bpm(values[$0]), nil) },
                           color: { _ in blue }, bottom: h, width: g.size.width, ticks: false)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// A one-page PDF summary of the last 30 days.
enum HealthReport {
    @MainActor
    static func make(vitals: [Vital]) -> URL? {
        let page = ReportPage(vitals: vitals)
            .environment(\.layoutDirection, AppLanguage.isArabic ? .rightToLeft : .leftToRight)
        let renderer = ImageRenderer(content: page.frame(width: 595, height: 842))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(tr("Wateen health report") + ".pdf")
        var ok = false
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil); draw(ctx); ctx.endPDFPage(); ctx.closePDF()
            ok = true
        }
        return ok ? url : nil
    }
}

private struct ReportPage: View {
    let vitals: [Vital]

    var body: some View {
        let sleep = TrendData.series(.sleepHours, days: 30).map(\.value)
        let rec = TrendData.series(.recovery, days: 30).map(\.value)
        let strain = TrendData.series(.strain, days: 30).map(\.value)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Wateen health report").font(.w(.title2, .bold))
                Spacer()
                Text(Fmt.longDate(.now)).font(.w(.footnote))
            }
            Text("Last 30 days, measured on the wrist with a Whoop 5.0 band and worked out by Wateen's open methods. Not a medical device.")
                .font(.w(.caption)).foregroundColor(.gray)
            Divider()
            Text("Night-time vitals").font(.w(.headline))
            ForEach(vitals) { v in
                HStack {
                    Text(tr(v.metric.title)).frame(width: 180, alignment: .leading)
                    Text(v.latest.map(v.metric.format) ?? "—").frame(width: 110, alignment: .leading)
                    Text(v.low.flatMap { lo in v.high.map { v.metric.format(lo) + " – " + v.metric.format($0) } } ?? tr("Learning your range"))
                }
                .font(.w(.footnote))
            }
            Divider()
            Text("Averages").font(.w(.headline))
            line("Hours asleep", Stats.mean(sleep).map { Fmt.duration(hours: $0) }, sleep.count)
            line("Recovery", Stats.mean(rec).map { Fmt.percent($0) }, rec.count)
            line("Strain", Stats.mean(strain).map { Fmt.decimal($0) }, strain.count)
            Spacer()
            Text("Ranges are the middle half of this person's last 30 nights, as Whoop shows them, not clinical reference ranges.")
                .font(.w(.caption2)).foregroundColor(.gray)
        }
        .padding(40)
        .foregroundColor(.black)
        .background(Color.white)
    }

    private func line(_ label: String, _ value: String?, _ n: Int) -> some View {
        HStack {
            Text(tr(label)).frame(width: 180, alignment: .leading)
            Text(value ?? "—").frame(width: 110, alignment: .leading)
            Text(tr("%lld days", n))
        }
        .font(.w(.footnote))
    }
}
