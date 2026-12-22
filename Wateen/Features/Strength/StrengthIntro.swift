import SwiftUI

/// WHOOP's full-screen blue 3, 2, 1 before a workout starts.
struct StrengthCountdown: View {
    let finished: () -> Void
    @State private var n = 3

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x62A6E6), Color(hex: 0x0088E6), Color(hex: 0x12285C)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            Text(verbatim: "\(n)".displayDigits).font(.w(120, .bold)).foregroundStyle(.white)
                .contentTransition(.numericText(countsDown: true))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(tr("Starting in %lld", n))
        .task {
            for _ in 0..<3 {
                try? await Task.sleep(for: .seconds(1))
                if n > 1 { withAnimation { n -= 1 } } else { break }
            }
            finished()
        }
    }
}
