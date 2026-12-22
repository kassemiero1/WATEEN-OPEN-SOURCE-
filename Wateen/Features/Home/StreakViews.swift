import SwiftUI
import WateenCore

// MARK: - Day streak: flame in the top bar,
// a popup at each milestone, and a Day Streak page with Learn more.

/// Top-bar pill: flame and the current streak.
struct StreakPill: View {
    @ObservedObject private var ach = Achievements.shared
    /// Without its own capsule, for Home where it lies over the profile picture.
    var bare = false
    var body: some View {
        let streak = HomePin.current?.streak ?? ach.streak
        HStack(spacing: bare ? 12 : 4) {
            Flame(size: bare ? 19.5 : 15, lit: streak > 0)
            Text("\(streak)".displayDigits).font(.wNum(bare ? 13.5 : 15, .bold)).monospacedDigit().foregroundStyle(.wText)
        }
        .padding(.horizontal, bare ? 0 : 10).frame(height: 32)
        .background(bare ? Color.clear : Palette.textPrimary.opacity(0.08), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Day streak, %lld days", ach.streak))
    }
}

/// One milestone medal: a flame in a ring with the number under it.
struct StreakMedal: View {
    let number: Int
    var reached = true
    var size: CGFloat = 96
    var body: some View {
        ZStack(alignment: .bottom) {
            Circle().fill(RadialGradient(colors: [Color(hex: 0x2A2D31), .black], center: .center, startRadius: 2, endRadius: size / 2))
                .overlay(Circle().stroke(reached ? Palette.streak : Palette.textTertiary, lineWidth: 2.5))
                .overlay(Flame(size: size * 0.45, lit: reached).offset(y: -size * 0.04))
                .frame(width: size, height: size)
            Text("\(number)".displayDigits).font(.wNum(size * 0.38, .heavy)).monospacedDigit()
                .foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 4)
                .offset(y: size * 0.2)
        }
        .frame(height: size * 1.15, alignment: .top)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("%lld day milestone", number))
    }
}

enum StreakCopy {
    static func message(_ n: Int) -> (String, String) {
        switch StreakMilestones.previous(n) {
        case 365: return ("A full year", "365 days in a row. Your data now covers every season, Ramadan included.")
        case 200: return ("Unbreakable", "200 days. Your baselines are as personal as they get.")
        case 100: return ("Triple digits", "100 days straight. Patterns in Lab are now solid, not guesses.")
        case 50: return ("Locked in", "50 days. Wateen knows your normal well enough to spot small changes early.")
        case 25: return ("Habit formed", "25 days in a row. Your 30-day baselines are almost all your own now.")
        case 10: return ("On a roll", "Ten days straight. Consistent wear gives steadier recovery and sleep scores.")
        case 5: return ("Warming up", "A five-day streak complete! Consistent daily wear is linked to more movement, better sleep and a higher HRV.")
        default: return ("Getting started", "Wear the band every day and night. Each day with data keeps the flame lit.")
        }
    }
}

/// Day Streak page (Learn more).
struct StreakInfoView: View {
    @ObservedObject private var ach = Achievements.shared
    @Environment(\.openURL) private var openURL

    var body: some View {
        let cal = Fmt.calendar
        let today = cal.startOfDay(for: .now)
        let worn = Set(ach.wornDays.map { cal.startOfDay(for: $0) })
        let started = ach.streak > 0 ? cal.date(byAdding: .day, value: -(ach.streak - 1), to: today) : nil
        let weekStart = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let next = StreakMilestones.next(after: ach.streak)
        let prev = StreakMilestones.previous(ach.streak)
        let (title, body) = StreakCopy.message(ach.streak)
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 6) {
                    Text("Day Streak").font(.w(30, .semibold)).foregroundStyle(.wText)
                    Text("Wear your band daily").font(.w(17)).foregroundStyle(.wText2)
                }
                .padding(.top, 8)
                HStack(spacing: 0) {
                    stat(started.map { $0.wFormatted(.dateTime.day().month(.abbreviated).year()) } ?? "—", "Streak started")
                    Rectangle().fill(Palette.separator).frame(width: 1, height: 40)
                    stat("\(ach.bestStreak)".displayDigits, "Max streak")
                }
                .padding(.vertical, 8)

                WCard(padding: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("This week").trackedCaps(12)
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { i in
                                let d = cal.date(byAdding: .day, value: i, to: weekStart)!
                                VStack(spacing: 10) {
                                    Text(d.wFormatted(.dateTime.weekday(.abbreviated))).trackedCaps(11, color: cal.isDate(d, inSameDayAs: today) ? Palette.textPrimary : Palette.textSecondary)
                                    dayMark(d, today: today, worn: worn)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }

                WCard(padding: 18) {
                    HStack(spacing: 10) {
                        StreakMedal(number: max(prev, ach.streak > 0 ? prev : 0), reached: ach.streak >= max(prev, 1), size: 78)
                        VStack(spacing: 8) {
                            Text(next - ach.streak == 1 ? tr("1 more day") : tr("%lld more days", next - ach.streak))
                                .font(.w(15, .semibold)).foregroundStyle(.wText)
                            ProgressView(value: Double(ach.streak - prev), total: Double(max(1, next - prev)))
                                .tint(Palette.streak)
                            Text("to unlock your next milestone.").font(.w(14)).foregroundStyle(.wText2)
                                .multilineTextAlignment(.center)
                        }
                        StreakMedal(number: next, reached: false, size: 78)
                    }
                }

                WCard(padding: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(tr(title)).font(.w(18, .semibold)).foregroundStyle(.wText)
                        Text(tr(body)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                ShareLink(item: tr("I'm on a %lld day streak with Wateen.", ach.streak)) {
                    Label("Share day streak", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.wWell)

                WCard(padding: 18) {
                    HStack(alignment: .top, spacing: 16) {
                        Image(systemName: "calendar").font(.w(40, .light)).foregroundStyle(.wText3)
                            .frame(width: 64)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("How streaks work").font(.w(18, .semibold)).foregroundStyle(.wText)
                            Text("A day counts when the band records you that day or night. Miss a whole day and the streak starts again. Milestones: 5, 10, 25, 50, 100, 200 and 365 days.")
                                .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                            Button { openURL(ReadMore.sleepDiary.url) } label: {
                                HStack(spacing: 6) { Text("Learn more").trackedCaps(12, color: Palette.brand); Image(systemName: "arrow.forward").foregroundStyle(Palette.brand) }
                            }
                            .padding(.top, 4)
                            .accessibilityHint(tr("Opens in your browser, in English"))
                        }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 30)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Text("Day streak").homeCaps(15) }
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: tr("I'm on a %lld day streak with Wateen.", ach.streak)) {
                    Image(systemName: "square.and.arrow.up").font(.w(17, .medium)).foregroundStyle(.wText)
                }
                .accessibilityLabel(tr("Share day streak"))
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.w(17, .bold)).foregroundStyle(.wText)
            Text(tr(label)).font(.w(15)).foregroundStyle(.wText2)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func dayMark(_ d: Date, today: Date, worn: Set<Date>) -> some View {
        if worn.contains(d) {
            Flame(size: 24, lit: true).frame(width: 40, height: 40)
        } else if d > today || d == today {
            Circle().stroke(Palette.textTertiary, style: StrokeStyle(lineWidth: 1.5, dash: [3, 4])).frame(width: 40, height: 40)
        } else {
            Image(systemName: "xmark").font(.w(13, .bold)).foregroundStyle(.wText2)
                .frame(width: 40, height: 40).overlay(Circle().stroke(Palette.textTertiary, lineWidth: 1.5))
        }
    }
}

/// Popup when a new milestone is reached. Shown once per milestone.
struct StreakCelebration: View {
    let milestone: Int
    @Environment(\.dismiss) private var dismiss
    @State private var showInfo = false
    @State private var pop = false

    var body: some View {
        let (title, body) = StreakCopy.message(milestone)
        NavigationStack {
            VStack(spacing: 18) {
                Spacer()
                StreakMedal(number: milestone, size: 150)
                    .scaleEffect(pop ? 1 : 0.6).opacity(pop ? 1 : 0)
                Text(tr("%lld day streak", milestone)).font(.w(28, .semibold)).foregroundStyle(.wText)
                VStack(spacing: 6) {
                    Text(tr(title)).font(.w(18, .semibold)).foregroundStyle(.wText)
                    Text(tr(body)).font(.w(16)).foregroundStyle(.wText2).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                Spacer()
                Button { showInfo = true } label: { Text("Learn more") }.buttonStyle(.wWell)
                Button { dismiss() } label: { Text("Keep my streak") }.buttonStyle(.wSolid)
            }
            .padding(20)
            .whoopPage()
            .navigationDestination(isPresented: $showInfo) { StreakInfoView() }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("Close")) } }
            .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { pop = true } }
            .sensoryFeedback(.success, trigger: pop)
        }
    }

    /// The milestone to celebrate now, if one was reached and not yet shown.
    static func due(streak: Int) -> Int? {
        let reached = StreakMilestones.previous(streak)
        guard reached > 0 else { return nil }
        let shown = UserDefaults.standard.integer(forKey: StreakMilestones.celebratedKey)
        return reached > shown ? reached : nil
    }

    static func markShown(_ m: Int) { UserDefaults.standard.set(m, forKey: StreakMilestones.celebratedKey) }
}
