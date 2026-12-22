import Charts
import SwiftUI
import WateenCore

/// Detected activities seen by the app, kept so an activity can be set against
/// the last 30 days (WHOOP's KEY STATISTICS vs. 30 DAY AVERAGE). Only what the
/// band measured goes in; the list fills as days are seen.
enum ActivityLog {
    struct Entry: Codable, Sendable {
        let start: Date
        let minutes: Double
        let strain: Double
        let kcal: Double
        let avgHR: Double
        let maxHR: Double
        /// Share of time in zones 0-5 (0 = below zone 1).
        let zoneShare: [Double]?
    }

    private static let key = "activity.log"
    private static let lock = NSLock()

    static func all() -> [Entry] {
        SafeDefaults.list(of: Entry.self, forKey: DemoMode.isOn ? key + ".demo" : key)
    }

    /// Adds or replaces activities (matched by start within 10 minutes). With `covering`, the
    /// entries are everything found in that stretch: older ones starting inside it go, so a
    /// day re-checked with stricter rules drops what no longer counts.
    static func note(_ entries: [Entry], covering: ClosedRange<Date>? = nil) {
        guard !entries.isEmpty || covering != nil else { return }
        lock.lock(); defer { lock.unlock() }
        let current = all()
        let stale = covering.map { r in
            current.filter { old in r.contains(old.start) && !entries.contains { abs($0.start.timeIntervalSince(old.start)) < 600 } }
        } ?? []
        // Nothing new: skip the write (this runs on every refresh while you train).
        let known = entries.allSatisfy { e in current.contains { $0.start == e.start && $0.strain == e.strain && $0.minutes == e.minutes && $0.kcal == e.kcal } }
        if known && stale.isEmpty { return }
        var list = current.filter { old in
            !entries.contains { abs($0.start.timeIntervalSince(old.start)) < 600 } && !(covering?.contains(old.start) ?? false)
        }
        list += entries
        list.sort { $0.start < $1.start }
        if let d = try? JSONEncoder().encode(Array(list.suffix(400))) {
            UserDefaults.standard.set(d, forKey: DemoMode.isOn ? key + ".demo" : key)
        }
    }

    /// Activities in the 30 days before `date`, not counting the one starting at `date`.
    static func month(before date: Date) -> [Entry] {
        all().filter { $0.start < date.addingTimeInterval(-60) && $0.start > date.addingTimeInterval(-30 * 86400) }
    }

    /// Log entries for detected activities, from the epochs they cover.
    static func entries(_ workouts: [DetectedWorkout], epochs: [Epoch], zones: HeartZones, model: BurnModel) -> [Entry] {
        workouts.map { w in
            var secs = [Double](repeating: 0, count: 6)
            for e in epochs where e.start >= w.start && e.start < w.end {
                if let b = e.bpm { secs[(zones.zone(for: b) ?? -1) + 1] += Epoch.length }
            }
            let total = secs.reduce(0, +)
            return Entry(start: w.start, minutes: w.minutes, strain: w.strain, kcal: BurnProfile.kcal(w, epochs: epochs, model: model),
                         avgHR: w.avgHR, maxHR: w.maxHR, zoneShare: total > 0 ? secs.map { $0 / total } : nil)
        }
    }
}

/// What an activity page shows, worked out off the main thread from the band's records.
struct ActivityStats: Sendable {
    var hr: [HRPoint] = []
    /// Seconds in zones 0-5 (0 = below zone 1).
    var zoneSeconds: [Double] = Array(repeating: 0, count: 6)
    var kcal: Double?
    var month: [ActivityLog.Entry] = []
    var loaded = false

    var total: Double { zoneSeconds.reduce(0, +) }

    static func load(_ w: DetectedWorkout, zones: HeartZones) -> ActivityStats {
        var out = ActivityStats()
        let epochs = Epoch.build(from: BandStore.shared.records(from: w.start, to: w.end))
        for e in epochs {
            guard let b = e.bpm else { continue }
            out.hr.append(HRPoint(time: e.start, bpm: b))
            out.zoneSeconds[(zones.zone(for: b) ?? -1) + 1] += Epoch.length
        }
        out.kcal = BurnProfile.kcal(w, epochs: epochs, model: BurnProfile.model(restingHR: zones.restingHR, maxHR: zones.maxHR))
        let total = out.total
        let entry = ActivityLog.Entry(start: w.start, minutes: w.minutes, strain: w.strain, kcal: out.kcal ?? 0,
                                      avgHR: w.avgHR, maxHR: w.maxHR,
                                      zoneShare: total > 0 ? out.zoneSeconds.map { $0 / total } : nil)
        ActivityLog.note([entry])
        out.month = ActivityLog.month(before: w.start)
        out.loaded = true
        return out
    }
}

/// One detected activity, laid out as WHOOP's ACTIVITY page:
/// strain with your 30-day average, heart rate, time in zones 0-5 with their bpm
/// and your typical range, and key statistics against the last 30 days.
struct ActivityDetailView: View {
    let detected: DetectedWorkout
    let zones: HeartZones?
    @State private var stats = ActivityStats()
    @State private var scrub: Date?
    @State private var naming = false
    @State private var named = 0

    private var z: HeartZones { zones ?? ZoneSettings.zones(restingHR: BandInsights.shared.baseline.effortRestingHR ?? 60) }
    private static let blue = Palette.activity

    var body: some View {
        let w = detected
        let type = WorkoutTypeGuess.type(for: w)
        let _ = named
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !WorkoutTypeGuess.isConfirmed(w) {
                    Button { naming = true } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles").font(.w(11, .semibold))
                            Text("Auto-detected").font(.w(12.5, .medium))
                        }
                        .foregroundStyle(.wText2)
                        .padding(.horizontal, 10).frame(height: 24)
                        .overlay(Capsule().stroke(Palette.textTertiary, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(tr("Name this activity"))
                    .padding(.top, 4)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Fmt.decimal(w.strain).displayDigits).font(.wNum(44, .bold)).foregroundStyle(Self.blue)
                    if let avg = mean(stats.month.map(\.strain)) {
                        AverageChip(text: Fmt.decimal(avg), up: w.strain >= avg)
                    }
                }
                .padding(.top, 14)
                Text("Activity strain").homeCaps(12, color: Palette.textSecondary).padding(.top, 2)

                chart.frame(height: 210).padding(.top, 22)

                zonesSection.padding(.top, 26)

                NavigationLink { HeartZonesView() } label: {
                    (Text("Zones come from your resting and max heart rate.") + Text(verbatim: " ")
                        + Text("View HR settings").underline())
                        .font(.w(13)).foregroundStyle(.wText2).multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                .padding(.top, 12)

                keyStats.padding(.top, 30)

                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    ClaimChip(kind: .estimate)
                    Text("Strain and calories are estimated from heart rate (Banister TRIMP and heart-rate reserve).")
                        .font(.w(.caption)).foregroundStyle(.wText3)
                }
                .padding(.top, 24)
            }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 10) {
                    Image(systemName: type.symbol).font(.w(22, .semibold)).foregroundStyle(.wText)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(WorkoutTypeGuess.title(for: w)).homeCaps(13).lineLimit(1)
                        Text(when(w)).font(.w(12.5)).foregroundStyle(.wText2).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(tr("Change activity type"), systemImage: "pencil") { naming = true }
                } label: {
                    Image(systemName: "ellipsis").font(.w(17, .semibold)).foregroundStyle(.wText)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(tr("More"))
            }
        }
        .sheet(isPresented: $naming) { ConfirmWorkoutSheet(workout: w) { named += 1 } }
        .pageCoach(.strain, text: tr("Ask Coach about this activity"))
        .task(id: w.start) {
            let zz = z
            stats = await Task.detached(priority: .userInitiated) { ActivityStats.load(w, zones: zz) }.value
        }
    }

    /// "Today 5:00 PM to 5:30 PM", "Yesterday …", or the date.
    private func when(_ w: DetectedWorkout) -> String {
        let cal = Fmt.calendar
        let day = cal.isDateInToday(w.start) ? tr("Today") : cal.isDateInYesterday(w.start) ? tr("Yesterday")
            : w.start.wFormatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        return tr("%@ %@ to %@", day, w.start.wTime, w.end.wTime).displayDigits
    }

    private func mean(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }

    // MARK: Heart rate

    private var chart: some View {
        let pts = stats.hr
        let lo = (pts.map(\.bpm).min() ?? 90) - 10, hi = (pts.map(\.bpm).max() ?? 160) + 6
        let picked = nearest(pts, to: scrub) { $0.time }
        return VStack(spacing: 6) {
            Chart {
                ForEach(pts, id: \.time) { p in
                    LineMark(x: .value("t", p.time), y: .value("bpm", p.bpm))
                        .foregroundStyle(Self.blue).lineStyle(StrokeStyle(lineWidth: 1.6))
                }
                if let p = picked {
                    ScrubMark(x: p.time, y: p.bpm, color: Self.blue, value: Fmt.bpm(p.bpm), detail: p.time.wTime)
                }
            }
            .chartScrub($scrub)
            .chartYScale(domain: max(30, lo)...hi)
            .chartXScale(domain: detected.start...detected.end)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine().foregroundStyle(Palette.textTertiary.opacity(0.25))
                    AxisValueLabel { if let b = v.as(Double.self) { Text(Fmt.number(b)).font(.wNum(10.5)).foregroundStyle(.wText2) } }
                }
            }
            .overlay { if !stats.loaded { ProgressView() } }
            HStack {
                Text(detected.start.wTime); Spacer(); Text(detected.end.wTime)
            }
            .font(.wNum(12, .semibold)).foregroundStyle(.wText)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Heart rate"))
        .accessibilityValue(tr("Average %@, peak %@", Fmt.bpm(detected.avgHR), Fmt.bpm(detected.maxHR)))
    }

    // MARK: Zones

    private var zonesSection: some View {
        let total = stats.total
        let lower = z.lowerBounds, upper = z.upperBounds
        let month = stats.month.compactMap(\.zoneShare).filter { $0.count == 6 }
        return VStack(spacing: 10) {
            HStack {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2).stroke(Palette.textTertiary, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                        .frame(width: 12, height: 12)
                    Text("Typical range").homeCaps(11, color: Palette.textSecondary)
                }
                Spacer()
                Text("Duration").homeCaps(11, color: Palette.textSecondary)
                Text(Fmt.clockSeconds(detected.minutes * 60).displayDigits).font(.wNum(14, .bold)).foregroundStyle(.wText)
            }
            ForEach((0...5).reversed(), id: \.self) { i in
                let secs = stats.zoneSeconds[i]
                let share = total > 0 ? secs / total : 0
                let typical: ClosedRange<Double>? = month.count >= 3 ? {
                    let xs = month.map { $0[i] }.sorted()
                    return (Stats.percentile(xs, 25) ?? 0)...(Stats.percentile(xs, 75) ?? 0)
                }() : nil
                ZoneRow(index: i,
                        range: i == 0 ? "<\(Fmt.number(lower[0]))" : i == 5 ? "\(Fmt.number(lower[4]))+" : "\(Fmt.number(lower[i - 1]))-\(Fmt.number(upper[i - 1]))",
                        share: share, seconds: secs, typical: typical, dim: secs == 0)
            }
        }
    }

    // MARK: Key statistics

    private var keyStats: some View {
        let m = stats.month
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Key statistics").homeCaps(12)
                Spacer()
                Text("Vs. 30 day average").homeCaps(11, color: Palette.textSecondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    StatCard(symbol: "flame", title: "Calories", value: stats.kcal.map { Fmt.number($0) }, unit: tr("cals"),
                             avg: mean(m.map(\.kcal)).map { Fmt.number($0) + " " + tr("cals") },
                             up: stats.kcal.flatMap { k in mean(m.map(\.kcal)).map { k >= $0 } })
                    StatCard(symbol: "heart", title: "Avg HR", value: Fmt.number(detected.avgHR), unit: tr("bpm"),
                             avg: mean(m.map(\.avgHR)).map { Fmt.number($0) + " " + tr("bpm") },
                             up: mean(m.map(\.avgHR)).map { detected.avgHR >= $0 })
                    StatCard(symbol: "heart.fill", title: "Max HR", value: Fmt.number(detected.maxHR), unit: tr("bpm"),
                             avg: mean(m.map(\.maxHR)).map { Fmt.number($0) + " " + tr("bpm") },
                             up: mean(m.map(\.maxHR)).map { detected.maxHR >= $0 })
                }
            }
            .scrollClipDisabled()
        }
    }
}

/// WHOOP's small average chip: an arrow (above or below average) and the average.
private struct AverageChip: View {
    let text: String
    let up: Bool
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill").font(.w(7))
            Text(text.displayDigits).font(.wNum(11, .semibold))
        }
        .foregroundStyle(.wText)
        .padding(.horizontal, 6).frame(height: 18)
        .background(Color(light: 0xE2E5E8, dark: 0x3A3F43), in: RoundedRectangle(cornerRadius: 4))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr(up ? "Above your 30-day average of %@" : "Below your 30-day average of %@", text))
    }
}

/// One zone: name, bpm range and share, time, and a bar with your typical range dashed.
private struct ZoneRow: View {
    let index: Int
    let range: String
    let share: Double
    let seconds: Double
    let typical: ClosedRange<Double>?
    let dim: Bool

    private var color: Color { index == 0 ? Color(light: 0x9AA0A5, dark: 0x6B7075) : ZoneColor.all[index - 1] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(tr("Zone %lld", index)).homeCaps(11)
                Text(verbatim: range.displayDigits + " " + tr("bpm").uppercased()).font(.wNum(11, .semibold)).foregroundStyle(.wText2)
                Text(Fmt.percent(share * 100)).font(.wNum(11, .semibold)).foregroundStyle(index == 0 ? Palette.textPrimary : color)
                Spacer()
                let s = Int(seconds.rounded())
                (Text(verbatim: Fmt.clock(minutes: Double(s / 60)).displayDigits).font(.wNum(15, .bold))
                    + Text(verbatim: String(format: ":%02d", s % 60).displayDigits).font(.wNum(11, .semibold)))
                    .foregroundStyle(.wText)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.clear)
                        .overlay(HatchFill().stroke(Palette.textTertiary.opacity(0.35), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    if let t = typical {
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(Palette.textSecondary, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                            .frame(width: max(4, g.size.width * (t.upperBound - t.lowerBound)))
                            .offset(x: g.size.width * t.lowerBound)
                    }
                    RoundedRectangle(cornerRadius: 3).fill(color)
                        .frame(width: max(share > 0 ? 4 : 0, g.size.width * share))
                }
            }
            .frame(height: 14)
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(12)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .opacity(dim ? 0.55 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Zone %lld", index))
        .accessibilityValue(Fmt.percent(share * 100))
    }
}

/// Diagonal hatching for an empty zone bar.
private struct HatchFill: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += 5
        }
        return p
    }
}

/// A key-statistic card: value with unit, and your 30-day average under it.
private struct StatCard: View {
    let symbol: String
    let title: String
    let value: String?
    let unit: String
    let avg: String?
    let up: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.w(13)).foregroundStyle(.wText2)
                Text(tr(title)).homeCaps(10.5, color: Palette.textSecondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text((value ?? "—").displayDigits).font(.wNum(30, .bold)).foregroundStyle(.wText)
                Text(unit).font(.w(14)).foregroundStyle(.wText2)
            }
            if let avg, let up { AverageChip(text: avg, up: up) } else {
                Text("No average yet").font(.w(11)).foregroundStyle(.wText3)
            }
        }
        .padding(14)
        .frame(width: 150, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
