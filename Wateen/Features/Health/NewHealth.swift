import SwiftUI
import WateenCore

// MARK: - The new design's Health tab, after WHOOP's
//
// The age orb with its pace card, labs, the Health Monitor and the Stress Monitor. Wateen's own
// rows follow, as before. The numbers are the same ones the earlier layout shows.

/// The page's light: a colour from the top corner, dark on the other side. It stays put while the page scrolls.
struct CornerGround: View {
    let color: Color
    /// Darkens the other top corner, as on WHOOP's Health tab.
    var shade = false
    @Environment(\.colorScheme) private var scheme

    static let health = Color(light: 0xCFE6E6, dark: 0x15474F)
    static let labs = Color(light: 0xC6E9D8, dark: 0x1D7D5B)

    var body: some View {
        ZStack {
            PageBackground()
            if shade, scheme == .dark {
                RadialGradient(colors: [.black.opacity(0.75), .clear], center: .topLeading, startRadius: 0, endRadius: 420)
            }
            RadialGradient(colors: [color.opacity(0.95), color.opacity(0.45), .clear], center: .topTrailing, startRadius: 0, endRadius: 430)
        }
        .flipsForRightToLeftLayoutDirection(true)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// "slower vs. last week": a small coloured label with an arrow. `up` nil: no change.
struct ChangeChip: View {
    let text: String
    let up: Bool?
    let good: Bool

    var body: some View {
        let ink = up == nil ? Palette.textSecondary : good ? Color(light: 0x0E8A4F, dark: 0x19EC8A) : Color(light: 0xB56A10, dark: 0xF5A73B)
        HStack(spacing: 5) {
            if let up { Image(systemName: up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill").font(.w(7.5)).accessibilityHidden(true) }
            Text(verbatim: text).font(.w(12.5, .semibold)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 7).frame(minHeight: 22)
        .background(ink.opacity(0.17), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

// MARK: Stress

/// Today's stress since you fell asleep, its high minutes, and a usual same weekday's by this time.
struct HighStress: Sendable {
    let points: [StressPoint]
    let minutes: Double
    let typical: Double?

    /// The same weekday's readings in the four weeks before. They don't change, so they're read once a day.
    @MainActor private static var past: (key: String, days: [(day: Date, points: [StressPoint])])?

    @MainActor static func load() async -> HighStress? {
        let insights = BandInsights.shared
        guard let x = StressLoader.inputs() else { return nil }
        let now = Date.now, today = Fmt.calendar.startOfDay(for: now)
        let start = insights.day?.start ?? today
        let key = "\(today.timeIntervalSince1970) \(DemoMode.isOn) \(Int(x.restingHR)) \(Int(x.lnRMSSD * 100))"
        let kept = past?.key == key ? past?.days : nil
        let out = await Task.detached(priority: .utility) { () -> ([StressPoint], [(day: Date, points: [StressPoint])]) in
            let points = StressLoader.span(start, now, x).points
            let days = kept ?? [7, 14, 21, 28].compactMap { back in
                guard let day = Fmt.calendar.date(byAdding: .day, value: -back, to: today),
                      let next = Fmt.calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
                // That day, too, starts when you fell asleep.
                let from = x.nights.first { $0.outOfBed >= day && $0.outOfBed < next }?.fellAsleep ?? day
                return (day, StressLoader.span(from, next, x).points)
            }
            return (points, days)
        }.value
        past = (key, out.1)
        let clock = now.timeIntervalSince(today)
        return HighStress(points: out.0, minutes: StressDay(points: out.0).highMinutes,
                          typical: StressMonitor.typicalHigh(out.1.map { d in d.points.filter { $0.time < d.day.addingTimeInterval(clock) } }))
    }
}

/// The day's stress as one small line, blue when low to orange when high, ending now.
private struct StressSpark: View, Equatable {
    let points: [StressPoint]

    var body: some View {
        Canvas { c, size in
            guard let first = points.first?.time, let last = points.last(where: { $0.value != nil }) else { return }
            let span = max(60, last.time.timeIntervalSince(first)), w = size.width - 7, top: CGFloat = 6, h = size.height - 12
            func at(_ p: StressPoint, _ v: Double) -> CGPoint {
                CGPoint(x: w * CGFloat(p.time.timeIntervalSince(first) / span), y: top + h * CGFloat(1 - min(3, max(0, v)) / 3))
            }
            for i in 0..<4 {
                let y = top + h * CGFloat(i) / 3
                c.fill(Path(CGRect(x: 0, y: y - 0.4, width: w, height: 0.8)), with: .color(Palette.textPrimary.opacity(0.1)))
            }
            // One point for every few minutes: the card is too narrow for more.
            let step = max(1, points.count / 160)
            var line = Path(), on = false, before: Date?
            for i in stride(from: 0, to: points.count, by: step) {
                let block = points[i..<min(points.count, i + step)], values = block.compactMap(\.value)
                guard !values.isEmpty else { on = false; continue }
                if let b = before, points[i].time.timeIntervalSince(b) > Double(step) * 60 + 600 { on = false }
                let p = at(points[i], values.reduce(0, +) / Double(values.count))
                if on { line.addLine(to: p) } else { line.move(to: p); on = true }
                before = block.last?.time
            }
            c.stroke(line, with: .linearGradient(Gradient(stops: [.init(color: StressColors.high, location: 0), .init(color: StressColors.medium, location: 0.5), .init(color: StressColors.low, location: 0.9)]),
                                                 startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + h)),
                     style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            let end = at(last, last.value ?? 0)
            var now = Path(); now.move(to: CGPoint(x: end.x, y: 0)); now.addLine(to: CGPoint(x: end.x, y: size.height))
            c.stroke(now, with: .color(Palette.textSecondary), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            c.fill(Path(ellipseIn: CGRect(x: end.x - 7, y: end.y - 7, width: 14, height: 14)), with: .color(Palette.background.opacity(0.7)))
            c.fill(Path(ellipseIn: CGRect(x: end.x - 5, y: end.y - 5, width: 10, height: 10)), with: .color(Palette.textPrimary))
        }
        // The oldest readings fade in from the words beside them.
        .mask(LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .black, location: 0.16)], startPoint: .leading, endPoint: .trailing))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: The cards

struct NewHealthTop: View {
    let hideAge: Bool
    let revealed: Bool
    let vitals: [Vital]
    let oxygen: Double?
    @ObservedObject var age: HealthspanModel
    @ObservedObject var insights: BandInsights
    @State private var stress: HighStress?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !hideAge { ageHero }
            NavigationLink { LabResultsView() } label: { labs }.buttonStyle(.plain)
            NavigationLink(value: HealthRoute.vitals) { monitor }.buttonStyle(.plain)
            NavigationLink(value: HealthRoute.stress) { stressCard }.buttonStyle(.plain)
        }
        .task(id: insights.updated) { stress = await HighStress.load() }
    }

    private var ageHero: some View {
        let r = age.age
        let look: OrbLook = r.map { revealed ? OrbLook.of(gap: $0.gap) : .hidden } ?? .locked
        let before = age.weeks.count > 1 ? age.weeks[1].age.pace : nil
        return VStack(spacing: 0) {
            ZStack {
                AgeOrb(size: 236, look: look, pace: revealed ? r?.pace ?? 1 : 1, interactive: true)
                if let r, revealed { AgeWords(result: r, size: 40).allowsHitTesting(false) }
                else if r == nil { Image(systemName: "lock.fill").font(.w(26)).foregroundStyle(.white.opacity(0.85)).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .frame(maxWidth: .infinity)
            NavigationLink { WateenAgeDetailView() } label: {
                VStack(alignment: .leading, spacing: 14) {
                    if let r, revealed {
                        PaceGauge(pace: r.pace, days: r.days, before: before, compares: true)
                        bar("Go to Wateen Age", fill: Palette.textPrimary.opacity(0.1), ink: Palette.textPrimary)
                    } else if r != nil {
                        Text(tr("Ready to view your Wateen Age?")).font(.w(20, .semibold)).foregroundStyle(.wText)
                        Text(tr("See how your habits are shaping your long-term health.")).font(.w(15)).foregroundStyle(.wBody)
                        bar("Reveal Wateen Age", fill: Color(hex: 0x19EC8A), ink: .black)
                    } else {
                        Text(tr("Unlock Wateen Age")).homeCaps(15)
                        Text(tr("%lld more days to unlock your Wateen Age.", max(0, WateenAge.minDays - age.dataDays)))
                            .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                        GeometryReader { g in
                            Capsule().fill(Color.wRaised).overlay(alignment: .leading) {
                                Capsule().fill(Color(hex: 0xC85BE0)).frame(width: g.size.width * min(1, Double(age.dataDays) / Double(WateenAge.minDays)))
                            }
                        }
                        .frame(height: 6)
                    }
                }
                .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The card grows out of the page under the orb: no edge at the top, whole at the bottom.
                .background {
                    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                    shape.fill(WCardFill()).mask(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))
                    shape.strokeBorder(LinearGradient(colors: [.clear, Palette.textPrimary.opacity(0.14)], startPoint: .init(x: 0.5, y: 0.3), endPoint: .bottom), lineWidth: 1)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
        }
    }

    private func bar(_ title: String, fill: Color, ink: Color) -> some View {
        Text(tr(title)).homeCaps(13, color: ink).frame(maxWidth: .infinity, minHeight: 48)
            .background(fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var labs: some View {
        VStack(alignment: .leading, spacing: 0) {
            title("Lab results")
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tr("Get deeper health insights by adding your lab results from doctor visits to your band data."))
                        .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        Text(tr("Get started")).homeCaps(13, color: Color(light: 0x2F6FD0, dark: 0x6FA8FF))
                        Image(systemName: "arrow.forward").font(.w(15, .semibold)).foregroundStyle(Color(light: 0x2F6FD0, dark: 0x6FA8FF))
                    }
                }
                Spacer(minLength: 0)
                TubeRing().frame(width: 104, height: 112)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 18)
        .background {
            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            shape.fill(WCardFill())
            shape.fill(RadialGradient(colors: [CornerGround.labs.opacity(0.95), CornerGround.labs.opacity(0.25), .clear], center: .topTrailing, startRadius: 0, endRadius: 210))
                .flipsForRightToLeftLayoutDirection(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func title(_ t: String) -> some View {
        HStack {
            Text(tr(t)).homeCaps(14)
            Spacer()
            Image(systemName: "chevron.forward").font(.w(15, .medium)).foregroundStyle(.wText2).accessibilityHidden(true)
        }
    }

    private struct Mark: Identifiable {
        let id: String
        let glyph: VitalGlyph.Kind
        let tone: MonitorTile.Model.Tone
    }

    private var marks: [Mark] {
        func one(_ m: TrendMetric, _ name: String, _ g: VitalGlyph.Kind) -> Mark {
            Mark(id: name, glyph: g, tone: MonitorTile.Model(metric: name, symbol: g, vital: vitals.first { $0.metric == m }, number: nil, unit: "").tone)
        }
        return [one(.respiratoryRate, "Resp", .lungs),
                Mark(id: "SpO₂", glyph: .oxygen, tone: MonitorTile.Model(metric: "SpO₂", symbol: .oxygen, vital: nil, number: nil, unit: "%", spo2: oxygen).tone),
                one(.restingHR, "RHR", .restingHeart), one(.hrv, "HRV", .hrv), one(.skinTemp, "Temp", .thermometer)]
    }

    private var monitor: some View {
        let marks = marks
        let read = marks.filter { $0.tone.mark != nil }, fine = read.filter { $0.tone.mark == "checkmark" }.count
        return VStack(alignment: .leading, spacing: 18) {
            title("Health monitor")
            HStack(spacing: 0) {
                ForEach(Array(marks.enumerated()), id: \.element.id) { i, m in
                    if i > 0 { Rectangle().fill(.wSeparator).frame(width: 1, height: 84) }
                    VStack(spacing: 11) {
                        VitalGlyph(kind: m.glyph, size: 21).frame(width: 30, height: 28).foregroundStyle(.wText2)
                        Text(tr(m.id)).homeCaps(11.5).lineLimit(1).minimumScaleFactor(0.7)
                        ChipMark(tone: m.tone).scaleEffect(1.35)
                            .frame(width: 24, height: 24)
                            .background(m.tone.fill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(tr(m.id))
                    .accessibilityValue(tr(m.tone.mark == nil ? "No reading yet" : m.tone.mark == "checkmark" ? "Within range" : "Out of range"))
                }
            }
            if !read.isEmpty {
                HStack(spacing: 14) {
                    let all = fine == read.count
                    ZStack {
                        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(all ? Color(light: 0x13A866, dark: 0x19EC8A) : Palette.caution)
                        if all { ChipTick().stroke(Palette.onInk, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 10, height: 8).environment(\.layoutDirection, .leftToRight) }
                        else { Text(verbatim: "!").font(.wNum(14, .bold)).foregroundStyle(.black) }
                    }
                    .frame(width: 22, height: 22).accessibilityHidden(true)
                    Text(tr("%lld/%lld metrics within range", fine, read.count).displayDigits).font(.w(15)).foregroundStyle(.wText)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(wWellFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            if !insights.baseline.isReady {
                VStack(alignment: .leading, spacing: 14) {
                    Text(tr(insights.calibrationNightsLeft == 1 ? "Wear the band to sleep for 1 more night to unlock." : "Wear the band to sleep for %lld more nights to unlock.", insights.calibrationNightsLeft))
                        .font(.w(16)).foregroundStyle(.wText)
                    HStack(spacing: 6) {
                        let total = max(1, insights.calibrationNightsLeft + insights.baseline.nights)
                        ForEach(0..<min(total, 14), id: \.self) { i in
                            Capsule().fill(i < insights.baseline.nights ? Color(hex: 0xC85BE0) : Color.wRaised).frame(height: 5)
                        }
                    }
                }
                .padding(16)
                .background(wWellFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .healthCard()
    }

    private var stressCard: some View {
        // Live readings since the page was loaded.
        let live = insights.stress?.points ?? []
        let last = stress?.points.last?.time ?? .distantPast
        let more = live.filter { $0.time > last }
        let points = (stress?.points ?? []) + more
        let minutes = (stress?.minutes ?? 0) + StressDay(points: more).highMinutes
        let any = points.contains { $0.value != nil }
        return VStack(alignment: .leading, spacing: 20) {
            title("Stress monitor")
            if any {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(tr("Today's high stress")).homeCaps(11.5, color: Palette.textSecondary).fixedSize(horizontal: false, vertical: true)
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            Text(Fmt.clock(minutes: minutes)).font(.wNum(30, .bold)).monospacedDigit().foregroundStyle(.wText)
                            Text(tr("hr")).font(.w(16)).foregroundStyle(.wText2)
                        }
                        if let t = stress?.typical {
                            let up: Bool? = abs(minutes - t) < 1 ? nil : minutes > t
                            ChangeChip(text: tr("vs. typical %@", Date.now.wFormatted(.dateTime.weekday(AppLanguage.isArabic ? .wide : .abbreviated))), up: up, good: up != true)
                                .accessibilityLabel(tr(up == nil ? "About the same as a typical %@" : up == true ? "Higher than on a typical %@" : "Lower than on a typical %@", Date.now.wFormatted(.dateTime.weekday(.wide))))
                        }
                    }
                    .frame(width: 138, alignment: .leading)
                    StressSpark(points: points).equatable().frame(height: 96)
                }
            } else {
                PendingNote(text: "Stress shows here once the band has a few minutes of still heart rate today.")
            }
            if !insights.baseline.isReady {
                CalibrationBar(done: max(0, 3 - insights.calibrationNightsLeft), total: 3, text: tr("Wear the band to sleep tonight to calibrate"))
            }
        }
        .healthCard()
    }
}

extension View {
    /// The Health tab's plain card.
    func healthCard() -> some View {
        padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
    }
}
