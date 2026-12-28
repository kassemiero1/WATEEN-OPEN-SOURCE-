import SwiftUI
import UIKit

/// Guided breathing: calm (slow, long exhales), cyclic sighing, and wake-up (fast breaths with holds).
enum BreathKind: String, CaseIterable, Identifiable {
    case calm, sigh, energise
    var id: Self { self }

    var title: String {
        switch self {
        case .calm: "Slow down"
        case .sigh: "Sighing breath"
        case .energise: "Wake up"
        }
    }

    var subtitle: String {
        switch self {
        case .calm: "Relax · 6 breaths a minute · 3 min"
        case .sigh: "Relax · two inhales, long exhale · 5 min"
        case .energise: "Alert · 3 rounds of 30 fast breaths"
        }
    }

    var about: String {
        switch self {
        case .calm: "Breathe in through the nose for 4 seconds, out slowly for 6. Slow breathing with longer exhales raises HRV and calms the nervous system."
        case .sigh: "Two inhales through the nose (a full one, then a short top-up), then a long, slow exhale through the mouth. Studied as 'cyclic sighing' for daily stress."
        case .energise: "Take 30 quick, full breaths, then breathe out and hold for 15 seconds. Repeat 3 times. Sit down: it can make you dizzy. Never do it in water, while driving or standing."
        }
    }

    var symbol: String {
        switch self {
        case .calm: "wind"
        case .sigh: "lungs.fill"
        case .energise: "bolt.heart.fill"
        }
    }

    /// The steps of one cycle: (label, seconds, target circle size 0-1).
    var cycle: [(String, Double, Double)] {
        switch self {
        case .calm: [("Breathe in", 4, 1), ("Breathe out", 6, 0.35)]
        case .sigh: [("Breathe in", 2, 0.8), ("In a little more", 1, 1), ("Long breath out", 6, 0.35)]
        case .energise: [("In", 0.9, 1), ("Out", 0.9, 0.45)]
        }
    }

    /// The settings rows on its details page: (label, value, symbol).
    var rows: [(String, String, String)] {
        switch self {
        case .calm: [("Breathing rate", tr("4s | 6s"), "lungs"), ("Duration", tr("%lld min", 3), "stopwatch")]
        case .sigh: [("Breathing rate", tr("2s+1s | 6s"), "lungs"), ("Duration", tr("%lld min", 5), "stopwatch")]
        case .energise: [("Breathing reps", "30", "lungs"), ("Rounds", "3", "arrow.triangle.2.circlepath")]
        }
    }

    var steps: [String] {
        switch self {
        case .calm: ["Sit or lie comfortably and relax your shoulders.", "Breathe in through your nose as the circle grows, for 4 seconds.", "Breathe out slowly as it shrinks, for 6 seconds."]
        case .sigh: ["Breathe in fully through your nose.", "Top up with a short second breath in.", "Let it all out slowly through your mouth."]
        case .energise: ["Take 30 quick, full breaths with the circle.", "Breathe out and hold for 15 seconds.", "Repeat for 3 rounds, then breathe normally."]
        }
    }

    var benefits: String {
        switch self {
        case .calm: "Slow breathing with longer exhales lowers your heart rate and raises HRV, which helps your body switch from stress to rest."
        case .sigh: "A few minutes of cyclic sighing a day has been shown to improve mood and lower breathing rate at rest more than meditation alone."
        case .energise: "Fast breathing with holds raises your heart rate and adrenaline for a short time, which can make you feel more alert and focused."
        }
    }

    /// Total seconds for the session.
    var seconds: Double {
        switch self {
        case .calm: 180
        case .sigh: 300
        case .energise: 3 * (30 * 1.8 + 15)
        }
    }
}

struct BreathRow: View {
    let kind: BreathKind
    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: kind.symbol)
                .font(.w(.body, .semibold)).foregroundStyle(Palette.ai)
                .frame(width: 40, height: 40)
                .background(.wRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(kind.title)).font(.w(.body, .semibold)).foregroundStyle(.wText)
                Text(tr(kind.subtitle)).font(.w(.caption)).foregroundStyle(.wText2)
            }
            Spacer()
            Image(systemName: "chevron.forward").font(.w(.footnote, .semibold)).foregroundStyle(.wText3)
        }
        .padding(Spacing.m)
        .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// WHOOP-036…040: SESSION DETAILS. A hero in the session's colour, the big caps title,
/// what it does, its breathing and length rows, how to do it, benefits, and a sticky
/// outlined START EXERCISE. Starting opens the full-screen session (BreathLive.swift);
/// the last result, with heart rate before and after, shows here when it ends.
struct BreathSessionView: View {
    let kind: BreathKind
    @Environment(\.colorScheme) private var scheme
    @State private var live = false
    @State private var result: BreathResult?

    private static let blue = Color(hex: 0x5AA9E6)

    var body: some View {
        ZStack(alignment: .top) {
            hero.ignoresSafeArea()
            ScrollView { details }
                .scrollIndicators(.hidden)
        }
        .background(Color(light: 0xF2F3F5, dark: 0x101418).ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            Button { live = true } label: {
                Text(tr(result != nil ? "Start again" : "Start exercise"))
                    .homeCaps(15, color: Self.blue)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(Color(light: 0xF2F3F5, dark: 0x101418), in: Capsule())
                    .overlay(Capsule().stroke(Self.blue, lineWidth: 2.5))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 40).padding(.bottom, 8)
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Session details").homeCaps(15) } }
        .fullScreenCover(isPresented: $live) {
            BreathCover(kind: kind) { r in
                if let r {
                    result = r
                    UserDefaults.standard.set(UserDefaults.standard.integer(forKey: Achievements.breathKey) + 1, forKey: Achievements.breathKey)
                    Achievements.shared.refresh()
                }
                live = false
            }
        }
    }

    /// The header's own dark color in light mode, where the header has already faded to white behind the rows.
    private var rowFill: Color { scheme == .dark ? .white.opacity(0.08) : tint[1].opacity(0.88) }

    private var tint: [Color] {
        switch kind {
        case .calm: [Color(hex: 0x4E6A82), Color(hex: 0x2C3E4E)]
        case .sigh: [Color(hex: 0x5D6F7E), Color(hex: 0x33424F)]
        case .energise: [Color(hex: 0xB8323A), Color(hex: 0x5A1A22)]
        }
    }

    private var hero: some View {
        LinearGradient(colors: tint + [Color(light: 0xF2F3F5, dark: 0x101418)], startPoint: .top, endPoint: .bottom)
            .frame(height: result == nil ? 520 : 640)
            .opacity(0.9)
            .accessibilityHidden(true)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr(kind.title)).font(.w(30, .bold)).tracking(AppLanguage.isArabic ? 0 : 2.4).textCase(.uppercase)
                .foregroundStyle(.white).padding(.top, 70)
                .accessibilityAddTraits(.isHeader)
            Text(tr(kind.about)).font(.w(15)).foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true).padding(.top, 22)
            if let r = result { lastSession(r).padding(.top, 26) }
            VStack(spacing: 12) {
                ForEach(kind.rows, id: \.0) { r in
                    HStack(spacing: 18) {
                        Image(systemName: r.2).font(.w(22, .light)).foregroundStyle(.white.opacity(0.7))
                            .frame(width: 34).accessibilityHidden(true)
                        Text(tr(r.0)).homeCaps(14, color: .white)
                        Spacer()
                        // Two lines in Arabic: in for 4 seconds, out for 6, each in words.
                        Text(r.1.displayDigits).font(.wNum(r.1.contains("\n") ? 18 : 22, .bold)).monospacedDigit().foregroundStyle(.white)
                            .multilineTextAlignment(.trailing).fixedSize()
                    }
                    .padding(.horizontal, 22).padding(.vertical, 8).frame(minHeight: 70)
                    .background(rowFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 34)
            Text("How to do it").font(.w(21, .medium)).foregroundStyle(.wText).padding(.top, 40)
            ForEach(Array(kind.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: "\(i + 1)".displayDigits).font(.w(15, .bold)).foregroundStyle(.wText2).frame(width: 18)
                    Text(tr(step)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 12)
            }
            Text("Benefits").font(.w(21, .medium)).foregroundStyle(.wText).padding(.top, 34)
            Text(tr(kind.benefits)).font(.w(15)).foregroundStyle(.wBody)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            if kind == .energise {
                Label { Text("Sit or lie down. Never do it in water, while driving or standing.") } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.caution) }
                    .font(.w(15)).foregroundStyle(.wText).padding(.top, 20)
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 30)
    }

    /// The session just finished: how long, and heart rate before and after.
    private func lastSession(_ r: BreathResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Last session").homeCaps(12, color: .white.opacity(0.8))
            HStack(spacing: 10) {
                tile(mmss(r.seconds), "Duration")
                tile(r.startHR.map { Fmt.bpm($0) } ?? "—", "Heart rate before")
                tile(r.endHR.map { Fmt.bpm($0) } ?? "—", "Heart rate after")
            }
            if r.startHR == nil {
                Text("Wear your band to see your heart rate before and after.")
                    .font(.w(13)).foregroundStyle(.white.opacity(0.7))
            }
        }
    }

    private func mmss(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 6) {
            Text(verbatim: value.displayDigits).font(.wNum(22, .bold)).monospacedDigit().foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(tr(label)).homeCaps(9.5, color: .white.opacity(0.7))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 78).padding(.horizontal, 6)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
