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
    @State private var showMeal = false
    @State private var showCaffeine = false
    @State private var logged = 0

    var body: some View {
        let dayStart = Fmt.calendar.startOfDay(for: now)
        let today = entries.filter { $0.date >= dayStart && $0.date < dayStart.addingTimeInterval(86_400) }
        let meals = today.filter { $0.kind == .meal }
        let kcal = meals.reduce(0) { $0 + $1.amount }
        let protein = meals.reduce(0) { $0 + ($1.protein ?? 0) }
        let carbs = meals.reduce(0) { $0 + ($1.carbs ?? 0) }
        let fat = meals.reduce(0) { $0 + ($1.fat ?? 0) }
        let water = today.filter { $0.kind == .water }.reduce(0) { $0 + $1.amount }
        let logger = IntakeLogger(context: context)

        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            Text(now.wFormatted(.dateTime.weekday(.wide).day().month(.wide)))
                .homeCaps(12, color: Palette.textSecondary).frame(maxWidth: .infinity)

            let over = kcal.rounded() > kcalGoal.rounded()   // no red "+0" at 2,300.4 of 2,300
            WDial(progress: min(1, kcal / max(kcalGoal, 1)), color: over ? Palette.recoveryLow : Palette.nutrition, size: 220, lineWidth: 14) {
                VStack(spacing: 2) {
                    // Over the goal shows the real overage ("+15 سعرة زيادة"), never 0.
                    DialNumber(value: (over ? "+" : "") + Fmt.number(abs(kcalGoal - kcal).rounded()), size: 54)
                    Text(tr(over ? "kcal over" : "kcal left")).homeCaps(12)
                    Text(tr("%@ of %@ kcal", Fmt.number(kcal), Fmt.number(kcalGoal)).displayDigits)
                        .font(.w(13)).foregroundStyle(.wText2).padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity).padding(.top, 18)
            .accessibilityElement(children: .combine)

            HStack(spacing: 12) {
                macro("Protein", protein, proteinGoal)
                macro("Carbs", carbs, carbsGoal)
                macro("Fat", fat, fatGoal)
            }
            .padding(.top, 26)

            HStack(spacing: 10) {
                whitePill("Log a meal") { showMeal = true }
                Button { logger.logWater(250); logged += 1 } label: {
                    Label(tr("250 ml"), systemImage: "drop.fill").homeCaps(13)
                        .padding(.horizontal, 18).frame(minHeight: 56)
                        .background(Color(light: 0xE4E6E9, dark: 0x2B2F34), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Log 250 millilitres of water"))
                if caffeineOn { Menu {
                    ForEach(CaffeinePreset.all) { preset in
                        Button(tr("%@, %lld mg", tr(preset.name), Int(preset.milligrams))) {
                            logger.logCaffeine(preset.milligrams, label: preset.name); logged += 1
                        }
                    }
                    Divider()
                    Button("Custom amount or time…") { showCaffeine = true }
                } label: {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.w(18, .semibold)).foregroundStyle(.wText)
                        .frame(width: 56, height: 56)
                        .background(Color(light: 0xE4E6E9, dark: 0x2B2F34), in: Circle())
                }
                .accessibilityLabel(tr("Log caffeine"))
                }
            }
            .padding(.top, 24)

            if caffeineOn {
                WSectionTitle(title: "Caffeine") { EmptyView() }.padding(.top, 30).padding(.bottom, 8)
                CaffeineCard(clock: now, entries: entries)
            }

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
                Button { logger.logWater(250); logged += 1 } label: {
                    Label(Fmt.ml(250), systemImage: "plus").homeCaps(12)
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .overlay(Capsule().stroke(Palette.textPrimary.opacity(0.4), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(18)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contextMenu {
                if let last = today.last(where: { $0.kind == .water }) {
                    Button(tr("Undo last %lld ml", Int(last.amount)), role: .destructive) { logger.delete(last) }
                }
            }

            WSectionTitle(title: "Meals") { EmptyView() }.padding(.top, 30).padding(.bottom, 8)
            let log = today.filter { $0.kind != .water }
            if log.isEmpty {
                Text("Nothing logged today. Meals and caffeine you log show up here.")
                    .font(.w(15)).foregroundStyle(.wText2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                VStack(spacing: 0) {
                    ForEach(log) { entry in
                        MealRow(entry: entry)
                            .contextMenu {
                                Button("Delete", systemImage: "trash", role: .destructive) { logger.delete(entry) }
                            }
                        if entry.id != log.last?.id { Divider().overlay(.wSeparator) }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 4)
                .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                Text("Touch and hold an entry to delete it.").font(.w(.caption)).foregroundStyle(.wText3).padding(.top, 8)
            }
          }
          .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Nutrition").homeCaps(15) } }
        .pageCoach(.nutrition)
        .sensoryFeedback(.success, trigger: logged)
        .sheet(isPresented: $showMeal) {
            AddFoodSheet { name, kcal, p, c, f, date in
                logger.logMeal(name, kcal: kcal, protein: p, carbs: c, fat: f, at: date); logged += 1
            }
        }
        .sheet(isPresented: $showCaffeine) {
            CustomCaffeineSheet { mg, date in
                logger.logCaffeine(mg, label: "Caffeine", at: date); logged += 1
            }
            .presentationDetents([.medium])
        }
    }
}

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

private struct MealRow: View {
    let entry: IntakeEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Text(entry.date.wTime)
                .font(.w(.footnote)).monospacedDigit().foregroundStyle(.wText2)
                .frame(width: 64, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.displayName).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                Text(tr(detail)).font(.w(.caption)).foregroundStyle(.wText2)
            }
            Spacer()
            if entry.kind == .meal {
                Text(Fmt.kcal(entry.amount)).font(.w(.subheadline, .bold)).monospacedDigit().foregroundStyle(.wText)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        switch entry.kind {
        case .caffeine: return tr("%lld mg caffeine", Int(entry.amount))
        case .water: return tr("%lld ml water", Int(entry.amount))
        case .meal:
            let parts = [entry.protein.map { tr("%lld g protein", Int($0)) }, entry.carbs.map { tr("%lld g carbs", Int($0)) }, entry.fat.map { tr("%lld g fat", Int($0)) }]
                .compactMap { $0 }
            return parts.isEmpty ? tr("kcal") : parts.joined(separator: " · ")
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
