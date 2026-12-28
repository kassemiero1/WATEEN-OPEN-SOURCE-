import SwiftUI
import WateenCore
import WidgetKit

/// Today's food in the same dress as the other widgets: calories left, water, caffeine, protein,
/// and the fasting countdown in Ramadan. Wateen's own; WHOOP has no food widget.
struct FuelFaceView: View {
    var wide = false
    let snapshot: TodaySnapshot?
    var now: Date = .now

    var body: some View {
        let s = snapshot
        let today = s?.isToday(now) ?? false
        let kcal = today ? (s?.kcal ?? 0) : 0, goal = max(s?.kcalGoal ?? 2300, 1)
        let water = today ? (s?.waterML ?? 0) : 0, waterGoal = max(s?.waterGoalML ?? 2500, 1)
        let protein = today ? (s?.protein ?? 0) : 0, proteinGoal = max(s?.proteinGoal ?? 140, 1)
        let caffeine = WL.whole(s.map { CaffeineModel(halfLifeHours: $0.caffeineHalfLife).amount(at: now, doses: $0.caffeine) } ?? 0)
        // Over the goal shows the overage (+15), like the app, not 0.
        let over = kcal.rounded() > goal.rounded()
        let left = WL.d((over ? "+" : "") + "\(WL.whole(abs(goal - kcal)))"), name = WL.t(over ? "kcal over" : "kcal left")
        GeometryReader { g in
            let k = min(g.size.height, wide ? g.size.width / 2.12 : g.size.width) / 164
            Group {
                if wide {
                    HStack(spacing: 18 * k) {
                        WidgetRing(share: min(1, kcal / goal), color: WF.food, size: 112 * k, width: 6.7 * k) {
                            VStack(spacing: 1 * k) { WidgetNumber(value: left, size: 25 * k); label(name, 9 * k, WF.soft) }.frame(maxWidth: 86 * k)
                        }
                        VStack(alignment: .leading, spacing: 11 * k) {
                            if let s, s.ramadan {
                                let f = FastingDay(now: now, suhoorEndMinutes: s.suhoorEndMinutes, iftarMinutes: s.iftarMinutes)
                                HStack(spacing: 5 * k) {
                                    Image(systemName: "moon.stars.fill").foregroundStyle(WF.ink(0xA88CFF))
                                    Text(verbatim: WL.t(f.state == .fasting ? "Iftar" : "Suhoor ends") + " ") + Text(f.nextChange, style: .relative)
                                }
                                .font(WF.words(11 * k)).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            bar(WL.t("Water"), "\(WL.litres(water)) / \(WL.litres(waterGoal)) \(WL.t("L"))", water / waterGoal, WF.water, k)
                            bar(WL.t("Protein"), "\(WL.whole(protein)) / \(WL.whole(proteinGoal)) \(WL.t("g"))", protein / proteinGoal, WF.food, k)
                            HStack(spacing: 5 * k) {
                                Image(systemName: "cup.and.saucer.fill").foregroundStyle(WF.food)
                                Text(verbatim: WL.d(WL.arabic ? "\(caffeine) ملغ كافيين نشط" : "\(caffeine) mg caffeine active")).foregroundStyle(WF.soft)
                            }
                            .font(WF.words(10.5 * k)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .padding(.horizontal, 18 * k)
                } else {
                    ZStack {
                        WidgetRing(share: min(1, kcal / goal), color: WF.food, size: 108 * k, width: 6.7 * k) {
                            VStack(spacing: 1 * k) { WidgetNumber(value: left, size: 25 * k); label(name, 9 * k, WF.soft) }.frame(maxWidth: 84 * k)
                        }
                        .offset(y: -7 * k)
                        VStack {
                            Spacer()
                            HStack {
                                item("drop.fill", "\(WL.litres(water)) \(WL.t("L"))", WF.water, k)
                                Spacer()
                                item("cup.and.saucer.fill", "\(caffeine)", WF.food, k)
                            }
                            .padding(.horizontal, 15 * k).padding(.bottom, 13 * k)
                        }
                    }
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .foregroundStyle(.white)
        .environment(\.layoutDirection, WL.arabic ? .rightToLeft : .leftToRight)
        .environment(\.locale, WL.locale)
    }

    private func label(_ s: String, _ size: CGFloat, _ color: Color) -> some View {
        Text(verbatim: s).font(WF.words(size)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
    }
    private func item(_ icon: String, _ value: String, _ color: Color, _ k: CGFloat) -> some View {
        HStack(spacing: 4 * k) {
            Image(systemName: icon).font(.system(size: 10.5 * k))
            Text(verbatim: WL.d(value)).font(WF.number(12.5 * k)).lineLimit(1)
        }
        .foregroundStyle(color)
    }
    private func bar(_ title: String, _ value: String, _ share: Double, _ color: Color, _ k: CGFloat) -> some View {
        VStack(spacing: 4 * k) {
            HStack {
                label(title, 10.5 * k, WF.soft)
                Spacer()
                Text(verbatim: WL.d(value)).font(WF.number(11.5 * k)).lineLimit(1)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(WF.track)
                    Capsule().fill(color).frame(width: g.size.width * min(1, max(0, share))).widgetAccentable()
                }
            }
            .frame(height: 4.5 * k)
        }
    }
}

extension TodaySnapshot {
    static let preview = TodaySnapshot(day: .now, kcal: 1240, kcalGoal: 2300, protein: 72, proteinGoal: 140,
                                       waterML: 1250, waterGoalML: 2500,
                                       caffeine: [CaffeineDose(milligrams: 95, time: .now.addingTimeInterval(-7200))],
                                       caffeineHalfLife: 5, ramadan: false, suhoorEndMinutes: 290, iftarMinutes: 1065)
}
