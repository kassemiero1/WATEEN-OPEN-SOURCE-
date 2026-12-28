import Charts
import SwiftData
import SwiftUI
import WateenCore

/// Nutrition tab: calories ring and macros, quick actions, caffeine, water and the day's log.
struct NutritionView: View {
    var body: some View { bodyCore.featureIntro(.nu) }

    @ViewBuilder private var bodyCore: some View {
        TimelineView(.everyMinute) { context in
            NutritionContent(clock: context.date)
        }
    }
}

/// Something to open over the page: a new entry at a time, or one being changed.
private struct FoodOpen: Identifiable {
    let id = UUID()
    /// When it was eaten; nil is now.
    var at: Date?
    var entry: IntakeEntry?
}

private struct NutritionContent: View {
    let clock: Date
    /// The timeline ticks once a minute; a drink logged since must still count.
    var now: Date { max(clock, Date.now) }
    @Environment(\.modelContext) private var context
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    @AppStorage(SettingsKey.kcalGoal) private var kcalGoal = 2300.0
    @AppStorage(SettingsKey.proteinGoal) private var proteinGoal = 140.0
    @AppStorage(SettingsKey.carbsGoal) private var carbsGoal = 260.0
    @AppStorage(SettingsKey.fatGoal) private var fatGoal = 75.0
    @AppStorage(SettingsKey.waterGoal) private var waterGoal = 2500.0
    @AppStorage(SettingsKey.featureCaffeine) private var caffeineOn = true
    /// The day shown, as days back from today.
    @State private var back = 0
    @State private var adding: FoodOpen?
    @State private var showCaffeine = false
    @State private var logged = 0

    /// When something logged on the day shown was eaten: now, or the same time that day.
    private func stamp(_ minute: Int? = nil) -> Date {
        let cal = Fmt.calendar, real = Date.now
        if back == 0 && minute == nil { return real }
        let day = cal.date(byAdding: .day, value: -back, to: cal.startOfDay(for: real))!
        return min(cal.date(byAdding: .minute, value: minute ?? real.minuteOfDay, to: day)!, real)
    }

    var body: some View {
        let cal = Fmt.calendar
        let dayStart = cal.date(byAdding: .day, value: -back, to: cal.startOfDay(for: now))!
        let today = entries.on(dayStart)
        let meals = today.filter { $0.kind == .meal }
        let kcal = meals.reduce(0) { $0 + $1.amount }
        let logger = IntakeLogger(context: context)
        let fasting = RamadanSchedule.isActive(now: back == 0 ? now : dayStart.addingTimeInterval(12 * 3600))
        let most = cal.dateComponents([.day], from: cal.startOfDay(for: entries.first?.date ?? now), to: cal.startOfDay(for: now)).day ?? 0

        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            FoodDayStrip(now: now, back: $back, entries: entries, goal: kcalGoal, most: most)

            let over = kcal.rounded() > kcalGoal.rounded()   // no red "+0" at 2,300.4 of 2,300
            WDial(progress: kcal > 0 ? min(1, kcal / max(kcalGoal, 1)) : nil, color: over ? Palette.recoveryLow : Palette.nutrition, size: 220, lineWidth: 14) {
                VStack(spacing: 2) {
                    // Over the goal shows the real overage ("+15 سعرة زائدة"), never 0.
                    DialNumber(value: (over ? "+" : "") + Fmt.number(abs(kcalGoal - kcal).rounded()), size: 54)
                    Text(tr(over ? "kcal over" : "kcal left")).homeCaps(12)
                    Text(tr("%@ of %@ kcal", Fmt.number(kcal), Fmt.number(kcalGoal)).displayDigits)
                        // The dial is laid out left to right; an Arabic sentence in it still reads from the right.
                        .environment(\.layoutDirection, AppLanguage.isArabic ? .rightToLeft : .leftToRight)
                        .font(.w(13)).foregroundStyle(.wText2).padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity).padding(.top, 26)
            .accessibilityElement(children: .combine)

            HStack(spacing: 12) {
                macro("Protein", meals.reduce(0) { $0 + ($1.protein ?? 0) }, proteinGoal)
                macro("Carbs", meals.reduce(0) { $0 + ($1.carbs ?? 0) }, carbsGoal)
                macro("Fat", meals.reduce(0) { $0 + ($1.fat ?? 0) }, fatGoal)
            }
            .padding(.top, 26)

            quickLog(logger).padding(.top, 24)
            eatAgain(logger)
            mealCards(today, fasting: fasting, logger)
            waterCard(today, logger)

            if caffeineOn && back == 0 {
                WSectionTitle(title: "Caffeine") { EmptyView() }.padding(.top, 30).padding(.bottom, 8)
                CaffeineCard(clock: now, entries: entries)
            }

            WSectionTitle(title: "Last 7 days") { EmptyView() }.padding(.top, 30).padding(.bottom, 8)
            FoodWeekCard(days: entries.week(endingOn: dayStart), goal: kcalGoal, protein: proteinGoal)
          }
          .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Nutrition").homeCaps(15) } }
        .pageCoach(.nutrition, bar: false)
        .sensoryFeedback(.success, trigger: logged)
        .sheet(item: $adding) { open in
            if let e = open.entry {
                EditFoodSheet(entry: e) { name, kcal, p, c, f, date in
                    logger.replace(e, name: name, kcal: kcal, protein: p, carbs: c, fat: f, at: date); logged += 1
                }
            } else {
                AddFoodSheet(at: open.at) { name, kcal, p, c, f, date in
                    logger.logMeal(name, kcal: kcal, protein: p, carbs: c, fat: f, at: date); logged += 1
                }
            }
        }
        .sheet(isPresented: $showCaffeine) {
            CustomCaffeineSheet { mg, date in
                logger.logCaffeine(mg, label: "Caffeine", at: date); logged += 1
            }
            .presentationDetents([.medium])
        }
    }

    private func quickLog(_ logger: IntakeLogger) -> some View {
        HStack(spacing: 10) {
            whitePill("Log a meal") { adding = FoodOpen(at: back == 0 ? nil : stamp()) }
            Button { logger.logWater(250, at: stamp()); logged += 1 } label: {
                Label(tr("250 ml"), systemImage: "drop.fill").homeCaps(13)
                    .padding(.horizontal, 18).frame(minHeight: 56)
                    .background(foodWell, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Log 250 millilitres of water"))
            if caffeineOn { Menu {
                ForEach(CaffeinePreset.all) { preset in
                    Button(tr("%@, %lld mg", tr(preset.name), Int(preset.milligrams))) {
                        logger.logCaffeine(preset.milligrams, label: preset.name, at: stamp()); logged += 1
                    }
                }
                Divider()
                Button("Custom amount or time…") { showCaffeine = true }
            } label: {
                Image(systemName: "cup.and.saucer.fill")
                    .font(.w(18, .semibold)).foregroundStyle(.wText)
                    .frame(width: 56, height: 56)
                    .background(foodWell, in: Circle())
            }
            .accessibilityLabel(tr("Log caffeine"))
            }
        }
    }

    /// The meals logged most, each one tap away.
    @ViewBuilder private func eatAgain(_ logger: IntakeLogger) -> some View {
        let again = entries.again(now: now)
        if !again.isEmpty {
            WSectionTitle(title: "Eat again") { EmptyView() }.padding(.top, 30).padding(.bottom, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(again) { a in
                        Button {
                            let at = stamp()
                            logger.logMeal(a.meal.label, kcal: a.meal.amount, protein: a.meal.protein, carbs: a.meal.carbs, fat: a.meal.fat, at: at)
                            if let mg = a.caffeine { logger.logCaffeine(mg, label: a.meal.label, at: at) }
                            logged += 1
                        } label: {
                            HStack(spacing: 14) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(a.meal.displayName).font(.w(15, .semibold)).foregroundStyle(.wText).lineLimit(1)
                                    Text(Fmt.kcal(a.meal.amount)).font(.w(12)).foregroundStyle(.wText2)
                                }
                                .frame(maxWidth: 170, alignment: .leading).fixedSize(horizontal: true, vertical: false)
                                Image(systemName: "plus").font(.w(13, .bold)).foregroundStyle(Palette.nutrition)
                                    .frame(width: 30, height: 30).background(Palette.nutrition.opacity(0.18), in: Circle())
                            }
                            .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 12)
                            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tr("Log %@ again", a.meal.displayName))
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
        }
    }

    @ViewBuilder private func mealCards(_ today: [IntakeEntry], fasting: Bool, _ logger: IntakeLogger) -> some View {
        let log = Dictionary(grouping: today.filter { $0.kind != .water }) { MealTime.of(minute: $0.date.minuteOfDay, fasting: fasting) }
        let shown = MealTime.allCases.filter { MealTime.usual(fasting: fasting).contains($0) || log[$0] != nil }
        WSectionTitle(title: "Meals") { EmptyView() }.padding(.top, 30).padding(.bottom, 8)
        VStack(spacing: 10) {
            ForEach(shown) { m in
                MealCard(meal: m, entries: log[m] ?? [],
                         add: { adding = FoodOpen(at: back == 0 && MealTime.of(minute: now.minuteOfDay, fasting: fasting) == m ? nil : stamp(m.minute)) },
                         edit: { adding = FoodOpen(entry: $0) },
                         delete: { logger.delete($0) })
            }
        }
    }

    @ViewBuilder private func waterCard(_ today: [IntakeEntry], _ logger: IntakeLogger) -> some View {
        let water = today.filter { $0.kind == .water }.reduce(0) { $0 + $1.amount }
        WSectionTitle(title: "Water") { EmptyView() }.padding(.top, 30).padding(.bottom, 8)
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    let parts = Fmt.water(water).split(separator: " ")
                    Text(String(parts.first ?? "0").displayDigits)
                        .font(.wNum(30, .bold)).monospacedDigit().foregroundStyle(.wText)
                    Text(tr("%@ of %@", String(parts.last ?? ""), Fmt.water(waterGoal)))
                        .font(.w(14)).foregroundStyle(.wText2)
                }
                Drops(filled: Int((water / max(waterGoal, 1) * 10).rounded(.down)))
            }
            Spacer()
            Button { logger.logWater(250, at: stamp()); logged += 1 } label: {
                Label(Fmt.ml(250), systemImage: "plus").homeCaps(12)
                    .padding(.horizontal, 14).frame(minHeight: 40)
                    .overlay(Capsule().stroke(Palette.textPrimary.opacity(0.4), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Log 250 millilitres of water"))
        }
        .padding(18)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contextMenu {
            if let last = today.last(where: { $0.kind == .water }) {
                Button(tr("Undo last %lld ml", Int(last.amount)), role: .destructive) { logger.delete(last) }
            }
        }
    }
}

private let foodWell = Color(light: 0xE4E6E9, dark: 0x2B2F34)

extension NutritionContent {
    /// One macro: caps name, grams of goal, a thin bar.
    func macro(_ name: String, _ value: Double, _ goal: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr(name)).homeCaps(11, color: Palette.textSecondary)
            Text(tr("%lld / %lld g", Int(value.rounded()), Int(goal.rounded())).displayDigits)
                .font(.wNum(15, .semibold)).monospacedDigit().foregroundStyle(.wText)
                .lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.track)
                    Capsule().fill(Palette.nutrition).frame(width: g.size.width * min(1, value / max(goal, 1)))
                }
            }
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Caffeine card

private struct CaffeineCard: View {
    let clock: Date
    var now: Date { max(clock, Date.now) }
    let entries: [IntakeEntry]
    @AppStorage(SettingsKey.caffeineHalfLife) private var halfLife = 5.0
    @AppStorage(SettingsKey.caffeineSleepThreshold) private var threshold = 50.0
    @Environment(\.colorScheme) private var scheme
    @State private var scrub: Date?

    var body: some View {
        let model = CaffeineModel(halfLifeHours: halfLife)
        let cal = Fmt.calendar
        // A moving window: 6 hours back, 18 ahead, so "now" and the
        // sleep-safe time are both on screen, even late in the evening.
        let start = now.addingTimeInterval(-6 * 3600)
        let end = now.addingTimeInterval(18 * 3600)
        let doses = entries.filter { $0.kind == .caffeine && $0.date > now.addingTimeInterval(-model.lookback) && $0.date <= now }.caffeineDoses
        let loggedToday = doses.filter { cal.isDate($0.time, inSameDayAs: now) }.reduce(0) { $0 + $1.milligrams }
        let level = model.amount(at: now, doses: doses)
        let curve = model.curve(from: start, to: end, step: 600, doses: doses)
        let past = curve.filter { $0.time <= now } + [CaffeinePoint(time: now, milligrams: level)]
        let future = [CaffeinePoint(time: now, milligrams: level)] + curve.filter { $0.time > now }
        let clearBy = model.timeBelow(threshold, after: now, doses: doses)
        let top = max(threshold * 2, level * 1.15, (curve.map(\.milligrams).max() ?? 0) * 1.1)
        let picked = nearest(past + future, to: scrub) { $0.time }

        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        CardTitle(title: "Caffeine in your body", symbol: "cup.and.saucer.fill", color: Palette.nutrition)
                        HStack(alignment: .lastTextBaseline, spacing: 4) {
                            Text(verbatim: String(Int(level.rounded())).displayDigits).metric(MetricSize.card).foregroundStyle(.wText)
                            Text(tr("mg now")).font(.w(.caption)).foregroundStyle(.wText2)
                        }
                        if loggedToday > 0 {
                            Text(tr("%lld mg logged today", Int(loggedToday.rounded())))
                                .font(.w(.caption)).foregroundStyle(.wText3)
                        }
                    }
                    Spacer()
                    ClaimChip(kind: .estimate)
                }
                Chart {
                    RuleMark(y: .value("Sleep-safe", threshold))
                        .foregroundStyle(Palette.textTertiary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 4]))
                        .annotation(position: .top, alignment: .trailing, spacing: 2) {
                            Text(tr("Sleep-safe %lld mg", Int(threshold))).font(.w(.caption2)).foregroundStyle(.wText3)
                        }
                    ForEach(past) { p in
                        AreaMark(x: .value("Time", p.time), y: .value("mg", p.milligrams))
                            .foregroundStyle(LinearGradient(colors: [CategoryGradient.nutrition[1].opacity(scheme == .dark ? 0.32 : 0.22),
                                                                     CategoryGradient.nutrition[1].opacity(0)],
                                                            startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Time", p.time), y: .value("mg", p.milligrams), series: .value("Part", "Past"))
                            .foregroundStyle(CategoryGradient.horizontal(CategoryGradient.nutrition))
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                    ForEach(future) { p in
                        LineMark(x: .value("Time", p.time), y: .value("mg", p.milligrams), series: .value("Part", "Projection"))
                            .foregroundStyle(Palette.textTertiary)
                            .lineStyle(StrokeStyle(lineWidth: 1.6, dash: [3, 3]))
                    }
                    RuleMark(x: .value("Now", now))
                        .foregroundStyle(Palette.textTertiary.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .annotation(position: .top, spacing: 2) {
                            Text(tr("Now")).font(.w(.caption2, .semibold)).foregroundStyle(.wText2)
                        }
                    PointMark(x: .value("Now", now), y: .value("mg", level))
                        .foregroundStyle(CategoryGradient.nutrition[2])
                        .symbolSize(70)
                    if let clearBy, clearBy > now, clearBy < end {
                        PointMark(x: .value("Sleep-safe", clearBy), y: .value("mg", threshold))
                            .foregroundStyle(Palette.textTertiary)
                            .symbolSize(36)
                    }
                    if let picked {
                        ScrubMark(x: picked.time, y: picked.milligrams, color: CategoryGradient.nutrition[2],
                                  value: tr("%lld mg", Int(picked.milligrams.rounded())), detail: picked.time.wTime)
                    }
                }
                .chartScrub($scrub)
                .chartYScale(domain: 0...top)
                .chartYAxis(.hidden)
                .chartXScale(domain: start...end)
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour, count: 6)) { value in
                        AxisGridLine().foregroundStyle(Palette.textTertiary.opacity(0.15))
                        AxisValueLabel {
                            // Skip a label that would sit on the edge and get cut off.
                            if let d = value.as(Date.self), d > start.addingTimeInterval(5400), d < end.addingTimeInterval(-7200) {
                                Text(verbatim: d.wFormatted(.dateTime.hour()))
                            }
                        }
                    }
                }
                .frame(height: 120)
                // The "Now" label sits above the plot, outside the chart's frame;
                // this keeps it clear of the "logged today" line above.
                .padding(.top, Spacing.m)
                .accessibilityElement()
                .accessibilityLabel(tr("Caffeine in your body"))
                .accessibilityValue(summary(level: level, clearBy: clearBy, hasDoses: !doses.isEmpty))

                Text(summary(level: level, clearBy: clearBy, hasDoses: !doses.isEmpty))
                    .font(.w(.footnote)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func summary(level: Double, clearBy: Date?, hasDoses: Bool) -> String {
        let t = Int(threshold)
        if !hasDoses { return tr("No caffeine logged in the last day. The dashed line is the %lld mg sleep-safe level.", t) }
        if clearBy == now { return tr("Below %lld mg, the dashed line. You're clear for sleep.", t) }
        guard let clearBy, clearBy.daysAfter(now) < 2 else { return tr("Stays above %lld mg for more than a day.", t) }
        if clearBy.daysAfter(now) == 0 {
            return tr("Halves about every %@. Drops below %lld mg, okay for sleep, around %@.", Fmt.duration(hours: halfLife), t, clearBy.wTime)
        }
        return tr("Halves about every %@. Drops below %lld mg, okay for sleep, around %@ tomorrow.", Fmt.duration(hours: halfLife), t, clearBy.wTime)
    }
}

// MARK: - Pieces

struct Drops: View {
    let filled: Int
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<10, id: \.self) { i in
                Capsule()
                    .fill(i < filled ? AnyShapeStyle(CategoryGradient.horizontal(CategoryGradient.water)) : AnyShapeStyle(Palette.track))
                    .frame(width: 14, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Seven days with a small ring each, ending on the week the shown day is in; the arrows go a day at a time.
private struct FoodDayStrip: View {
    let now: Date
    @Binding var back: Int
    let entries: [IntakeEntry]
    let goal: Double
    /// Days back to the first thing ever logged.
    let most: Int

    var body: some View {
        let cal = Fmt.calendar, page = back / 7, today = cal.startOfDay(for: now)
        let shown = cal.date(byAdding: .day, value: -back, to: today)!
        let days = entries.week(endingOn: cal.date(byAdding: .day, value: -page * 7, to: today)!)
        VStack(spacing: 14) {
            HStack {
                arrow("chevron.backward", "Previous day", back + 1, on: back < most)
                Spacer()
                VStack(spacing: 2) {
                    Text(back == 0 ? tr("Today") : back == 1 ? tr("Yesterday") : Fmt.format(shown, .dateTime.weekday(.wide))).font(.w(18, .semibold)).foregroundStyle(.wText)
                    Text(Fmt.format(shown, .dateTime.day().month(.wide))).font(.w(12)).foregroundStyle(.wText2)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                arrow("chevron.forward", "Next day", back - 1, on: back > 0)
            }
            HStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.element.day) { i, d in
                    let b = page * 7 + 6 - i, on = b == back, open = b <= most
                    let name = Fmt.format(d.day, .dateTime.weekday(.wide))
                    Button { back = b } label: {
                        VStack(spacing: 7) {
                            Text(verbatim: FoodDay.letter(name)).font(.w(12, .semibold)).foregroundStyle(on ? Palette.textPrimary : Palette.textSecondary)
                            WDial(progress: d.kcal > 0 ? min(1, d.kcal / max(goal, 1)) : nil, color: d.kcal.rounded() > goal.rounded() ? Palette.recoveryLow : Palette.nutrition, size: 34, lineWidth: 3.5) {
                                Text(verbatim: "\(cal.component(.day, from: d.day))".displayDigits).font(.wNum(12, .semibold)).foregroundStyle(open ? Palette.textPrimary : Palette.textTertiary)
                            }
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(on ? AnyShapeStyle(WCardFill()) : AnyShapeStyle(Color.clear), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(!open)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(name + ". " + Fmt.kcal(d.kcal))
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
    }

    private func arrow(_ symbol: String, _ label: String, _ to: Int, on: Bool) -> some View {
        Button { back = to } label: {
            Image(systemName: symbol).font(.w(15, .semibold)).foregroundStyle(on ? Palette.textPrimary : Palette.textTertiary).frame(width: 44, height: 44)
        }
        .buttonStyle(.plain).disabled(!on).accessibilityLabel(tr(label))
    }
}

/// One meal of the day: its calories, what was in it, and a plus.
private struct MealCard: View {
    let meal: MealTime
    let entries: [IntakeEntry]
    let add: () -> Void
    let edit: (IntakeEntry) -> Void
    let delete: (IntakeEntry) -> Void

    var body: some View {
        let kcal = entries.filter { $0.kind == .meal }.reduce(0) { $0 + $1.amount }
        let protein = entries.reduce(0) { $0 + ($1.protein ?? 0) }
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(tr(meal.title)).font(.w(17, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
                    if kcal > 0 {
                        Text([Fmt.kcal(kcal), protein >= 1 ? tr("%lld g protein", Int(protein.rounded())) : nil].compactMap { $0 }.joined(separator: " · "))
                            .font(.w(12)).foregroundStyle(.wText2)
                    }
                }
                Spacer()
                Button(action: add) {
                    Image(systemName: "plus").font(.w(14, .bold)).foregroundStyle(.wText)
                        .frame(width: 32, height: 32).background(foodWell, in: Circle())
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(tr("Add to %@", tr(meal.title)))
            }
            .frame(minHeight: 52)
            ForEach(entries) { e in
                Divider().overlay(.wSeparator).padding(.trailing, 6)
                Menu {
                    if e.kind == .meal { Button(tr("Edit"), systemImage: "square.and.pencil") { edit(e) } }
                    Button(tr("Delete"), systemImage: "trash", role: .destructive) { delete(e) }
                } label: { MealRow(entry: e) }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 6)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// A logged thing: touch for its menu.
private struct MealRow: View {
    let entry: IntakeEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName).font(.w(15, .medium)).foregroundStyle(.wText)
                Text(detail).font(.w(12)).foregroundStyle(.wText2)
            }
            .multilineTextAlignment(.leading)
            Spacer()
            if entry.kind == .meal {
                Text(Fmt.kcal(entry.amount)).font(.w(15, .semibold)).monospacedDigit().foregroundStyle(.wText)
            }
        }
        .padding(.vertical, 11).padding(.trailing, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let parts: [String] = entry.kind == .caffeine ? [tr("%lld mg caffeine", Int(entry.amount))]
            : [entry.protein.map { tr("%lld g protein", Int($0)) }, entry.carbs.map { tr("%lld g carbs", Int($0)) }, entry.fat.map { tr("%lld g fat", Int($0)) }].compactMap { $0 }
        return ([entry.date.wTime] + parts).joined(separator: " · ")
    }
}

/// Seven days of calories against the goal, with the averages of the days that have food logged.
private struct FoodWeekCard: View {
    let days: [FoodDay]
    let goal: Double
    let protein: Double

    var body: some View {
        let logged = days.filter { $0.kcal > 0 }
        Group {
            if logged.isEmpty {
                Text(tr("Log a few meals and your week shows up here.")).font(.w(15)).foregroundStyle(.wText2).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                let count = Double(logged.count), top = max(goal * 1.15, days.map(\.kcal).max() ?? 0)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        part(Fmt.number(logged.reduce(0) { $0 + $1.kcal } / count), tr("kcal"), "Average a day")
                        part(Fmt.number(logged.reduce(0) { $0 + $1.protein } / count), tr("g of %lld", Int(protein.rounded())), "Protein a day")
                    }
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(days, id: \.day) { d in
                            UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5, style: .continuous)
                                .fill(d.kcal <= 0 ? Palette.track : d.kcal.rounded() > goal.rounded() ? Palette.recoveryLow : Palette.nutrition)
                                .frame(width: 18, height: max(2, 110 * d.kcal / top))
                                .frame(maxWidth: .infinity)
                                .accessibilityElement()
                                .accessibilityLabel(Fmt.format(d.day, .dateTime.weekday(.wide)) + ". " + Fmt.kcal(d.kcal))
                        }
                    }
                    .frame(height: 110, alignment: .bottom)
                    .overlay(alignment: .top) {
                        Line().stroke(Palette.textSecondary, style: StrokeStyle(lineWidth: 1, dash: [3, 4])).frame(height: 1)
                            .offset(y: 110 * (1 - goal / top)).accessibilityHidden(true)
                    }
                    .padding(.top, 18)
                    HStack(spacing: 0) {
                        ForEach(days, id: \.day) { d in
                            Text(verbatim: FoodDay.letter(Fmt.format(d.day, .dateTime.weekday(.wide)))).font(.w(12)).foregroundStyle(.wText2).frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.top, 8).accessibilityHidden(true)
                    Text(tr("The dashed line is your goal, %@ kcal. Days with nothing logged aren't counted.", Fmt.number(goal)))
                        .font(.w(12)).foregroundStyle(.wText2).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                }
            }
        }
        .padding(18)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private struct Line: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } }
    }

    private func part(_ value: String, _ unit: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(tr(label)).homeCaps(11, color: Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.wNum(26, .bold)).monospacedDigit().foregroundStyle(.wText)
                Text(unit).font(.w(13)).foregroundStyle(.wText2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Changes a logged meal.
private struct EditFoodSheet: View {
    let entry: IntakeEntry
    let onLog: (String, Double, Double?, Double?, Double?, Date) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FoodReviewForm(draft: Draft(entry: entry), offersSave: false) { d, _ in
                // Untouched, a built-in food keeps the name it was logged with.
                onLog(d.name.isEmpty ? "Meal" : d.name == entry.displayName ? entry.label : d.name, d.kcal, d.protein, d.carbs, d.fat, d.date)
                dismiss()
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

/// Manual meal entry. Photo logging comes later.
struct MealSheet: View {
    let onSave: (String, Double, Double?, Double?, Double?, Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What did you eat?", text: $name)
                    numberField("Calories", value: $kcal, unit: "kcal")
                }
                Section {
                    numberField("Protein", value: $protein, unit: "g")
                    numberField("Carbs", value: $carbs, unit: "g")
                    numberField("Fat", value: $fat, unit: "g")
                } header: {
                    Text("Macros (optional)")
                } footer: {
                    if let k = kcal, !MealValues.valid(kcal: k, protein, carbs, fat) { Text(MealValues.hint) }
                }
                WDatePicker("Time", selection: $date, maximum: Date.now.addingTimeInterval(60), mode: .dateAndTime)
            }
            .navigationTitle("Log a meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log") {
                        onSave(name.trimmingCharacters(in: .whitespaces).isEmpty ? "Meal" : name, kcal ?? 0, protein, carbs, fat, date)
                        dismiss()
                    }
                    .bold()
                    .disabled((kcal ?? 0) <= 0 || !MealValues.valid(kcal: kcal ?? 0, protein, carbs, fat))
                }
            }
        }
    }

    private func numberField(_ title: String, value: Binding<Double?>, unit: String) -> some View {
        HStack {
            Text(tr(title))
            Spacer()
            TextField("0".displayDigits, value: value, format: MealValues.format)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 100)
            Text(tr(unit)).foregroundStyle(.secondary)
        }
    }
}
