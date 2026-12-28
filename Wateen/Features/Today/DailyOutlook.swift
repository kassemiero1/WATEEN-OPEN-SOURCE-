import SwiftData
import SwiftUI
import WateenCore

/// From 8 in the evening to 5 in the morning Home looks back on the day instead of ahead:
/// "Day In Review" with a crescent on black, as WHOOP does.
enum NightHome {
    static func isNight(_ now: Date) -> Bool {
        #if DEBUG
        if UITestHook.arg("night") == "1" { return true }
        #endif
        let h = Fmt.calendar.component(.hour, from: now)
        return h >= 20 || h < 5
    }

    static let fill = LinearGradient(colors: [Color(light: 0x1C1430, dark: 0x1C1430), Color(light: 0x05070A, dark: 0x05070A), Color(light: 0x0A2529, dark: 0x0A2529)],
                                     startPoint: .leading, endPoint: .trailing)
    static let edge = Color.white.opacity(0.16)
}

/// WHOOP's Daily Outlook row under My Day: a plain card with a
/// sun, glowing warm only while today's outlook is new (not yet opened). Tapping opens the
/// Coach panel, which writes the outlook there with WHOOP's thinking lines. An earlier day
/// shows "Day In Review" with a moon.
struct OutlookRow: View {
    let review: Bool
    /// Tonight: today's review, on black.
    var night = false
    @AppStorage("outlook.seenDay") private var seenDay = 0.0
    @ObservedObject private var insights = BandInsights.shared

    /// Today's outlook has been opened.
    static func markSeen() {
        UserDefaults.standard.set(BandInsights.shared.dayLabel.timeIntervalSince1970, forKey: "outlook.seenDay")
    }

    var body: some View {
        let first = (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "").split(separator: " ").first.map(String.init)
        let title = review || night
            ? (first.map { tr("%@'s Day In Review", $0) } ?? tr("Day In Review"))
            : (first.map { tr("%@'s Daily Outlook", $0) } ?? tr("Daily Outlook"))
        let fresh = !review && !night && seenDay != insights.dayLabel.timeIntervalSince1970
        HStack(spacing: 10) {
            Image(systemName: night ? "moon.fill" : review ? "moon" : "sun.max").font(.w(17)).foregroundStyle(night ? Color.white : Palette.textPrimary)
                .accessibilityHidden(true)
            Text(verbatim: title).font(.w(15.5, .medium)).foregroundStyle(night ? Color.white : Palette.textPrimary).lineLimit(1)
            Spacer()
            Image(systemName: "chevron.forward").font(.w(15, .medium)).foregroundStyle(night ? Color.white.opacity(0.7) : Palette.textSecondary)
        }
        .padding(.horizontal, 16).frame(minHeight: 46)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(night ? AnyShapeStyle(NightHome.fill) : fresh
                ? AnyShapeStyle(LinearGradient(colors: [Color(light: 0xE9DCC6, dark: 0x6E604E), Color(light: 0xD5DCE3, dark: 0x3A434B)],
                                               startPoint: .leading, endPoint: .trailing))
                : AnyShapeStyle(WCardFill()))
                .overlay { if night { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(NightHome.edge) } }
        }
        .animation(.easeOut(duration: 0.3), value: fresh)
        .accessibilityElement(children: .combine)
    }
}

/// The row as a button that opens the outlook (or the day's review) in the Coach panel.
struct OutlookButton: View {
    /// An earlier day for "Day In Review"; nil for today's outlook.
    var past: PastDay? = nil
    var night = false
    @State private var open = false
    /// Which one was tapped: the hour may turn while it is open.
    @State private var lookBack = false

    var body: some View {
        Button { lookBack = night; open = true } label: { OutlookRow(review: past != nil, night: night) }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) {
                CoachSheet(page: .today, past: past, opening: past == nil && !lookBack ? .outlook : .review)
            }
    }
}
