import ActivityKit
import SwiftUI
import WidgetKit

// MARK: - Live Activities: fasting countdown and caffeine wearing off

struct WateenLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WateenActivityAttributes.self) { context in
            LockScreenActivity(kind: context.attributes.kind, state: context.state, stale: context.isStale)
                .padding(16)
                .environment(\.locale, WL.locale)
                .environment(\.layoutDirection, WL.arabic ? .rightToLeft : .leftToRight)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: symbol(context.attributes.kind))
                        .font(.title2)
                        .foregroundStyle(gradient(context.attributes.kind))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: true)
                        .font(.title3.weight(.semibold)).monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90)
                        .wLocale()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(context.state.title).font(.headline)
                        Text(context.state.detail).font(.caption).foregroundStyle(.secondary)
                        ProgressView(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: false) {
                            EmptyView()
                        } currentValueLabel: { EmptyView() }
                        .tint(colors(context.attributes.kind)[1])
                    }
                    .wLocale()
                }
            } compactLeading: {
                Image(systemName: symbol(context.attributes.kind)).foregroundStyle(gradient(context.attributes.kind))
            } compactTrailing: {
                Text(timerInterval: context.state.start...max(context.state.start, context.state.end), countsDown: true)
                    .monospacedDigit()
                    .frame(maxWidth: 56)
                    .wLocale()
            } minimal: {
                Image(systemName: symbol(context.attributes.kind)).foregroundStyle(gradient(context.attributes.kind))
            }
        }
    }
}

extension View {
    /// The app's language and digits in every Dynamic Island region.
    func wLocale() -> some View {
        environment(\.locale, WL.locale)
            .environment(\.layoutDirection, WL.arabic ? .rightToLeft : .leftToRight)
    }
}

private func symbol(_ kind: WateenActivityAttributes.Kind) -> String {
    kind == .fasting ? "moon.stars.fill" : "cup.and.saucer.fill"
}

private func colors(_ kind: WateenActivityAttributes.Kind) -> [Color] {
    kind == .fasting
        ? [Color(red: 0.66, green: 0.55, blue: 1), Color(red: 0.49, green: 0.49, blue: 1), Color(red: 0.29, green: 0.61, blue: 1)]
        : [Color(red: 1, green: 0.91, blue: 0.63), Color(red: 1, green: 0.80, blue: 0.34), Color(red: 0.91, green: 0.64, blue: 0.23)]
}

private func gradient(_ kind: WateenActivityAttributes.Kind) -> LinearGradient {
    LinearGradient(colors: colors(kind), startPoint: .topLeading, endPoint: .bottomTrailing)
}

private struct LockScreenActivity: View {
    let kind: WateenActivityAttributes.Kind
    let state: WateenActivityAttributes.ContentState
    var stale = false

    var body: some View {
        let range = state.start...max(state.start, state.end)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(state.title, systemImage: symbol(kind))
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Group {
                    // After the end, say so instead of sitting at 0:00.
                    if stale || state.end <= .now {
                        Text(verbatim: WL.t(kind == .fasting ? "Iftar time" : "Done"))
                    } else {
                        Text(timerInterval: range, countsDown: true)
                    }
                }
                    .font(.title2.weight(.bold)).monospacedDigit()
                    .foregroundStyle(gradient(kind))
                    .multilineTextAlignment(.trailing)
            }
            ProgressView(timerInterval: range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(colors(kind)[1])
            Text(state.detail).font(.caption).foregroundStyle(.white.opacity(0.75))
        }
    }
}
