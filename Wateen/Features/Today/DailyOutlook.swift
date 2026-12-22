import SwiftData
import SwiftUI
import WateenCore

/// WHOOP's Daily Outlook row under My Day: a plain card with a
/// sun, glowing warm only while today's outlook is new (not yet opened). Tapping opens the
/// Coach panel, which writes the outlook there with WHOOP's thinking lines. An earlier day
/// shows "Day In Review" with a moon.
struct OutlookRow: View {
    let review: Bool
    @AppStorage("outlook.seenDay") private var seenDay = 0.0
    @ObservedObject private var insights = BandInsights.shared

    /// Today's outlook has been opened.
    static func markSeen() {
        UserDefaults.standard.set(BandInsights.shared.dayLabel.timeIntervalSince1970, forKey: "outlook.seenDay")
    }

    var body: some View {
        let first = (UserDefaults.standard.string(forKey: SettingsKey.name) ?? "").split(separator: " ").first.map(String.init)
        let title = review
            ? (first.map { tr("%@'s Day In Review", $0) } ?? tr("Day In Review"))
            : (first.map { tr("%@'s Daily Outlook", $0) } ?? tr("Daily Outlook"))
        let fresh = !review && seenDay != insights.dayLabel.timeIntervalSince1970
        HStack(spacing: 10) {
            Image(systemName: review ? "moon" : "sun.max").font(.w(17)).foregroundStyle(.wText)
            Text(verbatim: title).font(.w(15.5, .medium)).foregroundStyle(.wText).lineLimit(1)
            Spacer()
            Image(systemName: "chevron.forward").font(.w(15, .medium)).foregroundStyle(.wText2)
        }
        .padding(.horizontal, 16).frame(minHeight: 46)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fresh
                ? AnyShapeStyle(LinearGradient(colors: [Color(light: 0xE9DCC6, dark: 0x6E604E), Color(light: 0xD5DCE3, dark: 0x3A434B)],
                                               startPoint: .leading, endPoint: .trailing))
                : AnyShapeStyle(WCardFill()))
        }
        .animation(.easeOut(duration: 0.3), value: fresh)
        .accessibilityElement(children: .combine)
    }
}

/// The row as a button that opens the outlook (or the day's review) in the Coach panel.
struct OutlookButton: View {
    /// An earlier day for "Day In Review"; nil for today's outlook.
    var past: PastDay? = nil
    @State private var open = false

    var body: some View {
        Button { open = true } label: { OutlookRow(review: past != nil) }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) {
                CoachSheet(page: .today, past: past, opening: past == nil ? .outlook : .review)
            }
    }
}
