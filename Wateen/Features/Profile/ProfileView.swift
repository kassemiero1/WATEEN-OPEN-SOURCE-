import SwiftUI
import WateenCore

/// Profile, laid out like WHOOP's: a page pushed
/// from Home's picture, with a back arrow and a gear that opens Settings over everything.
/// Picture, name and Edit, "Member since", Level and Wateen Age cards, Day streak, My memory,
/// Achievements, Data Highlights and Activity Summary. WHOOP's Referrals have no Wateen
/// equivalent and are left out.
struct ProfileView: View {
    @ObservedObject private var a = Achievements.shared
    @ObservedObject private var age = HealthspanModel.shared
    @AppStorage(SettingsKey.name) private var name = ""
    @AppStorage(HiddenMetrics.ageKey) private var hideAge = false
    @AppStorage(AgeReveal.key) private var ageRevealed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ProfilePhotoButton(size: 100).padding(.top, 14)

                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(name.isEmpty ? tr("You") : name).font(.w(28, .semibold)).foregroundStyle(.wText)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(subtitle).font(.w(14.5)).foregroundStyle(.wText2)
                    }
                    Spacer()
                    NavigationLink { SettingsForm(page: .account) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "pencil").font(.w(15))
                            Text("Edit").homeCaps(12.5)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 38)
                        .background(Color(light: 0xE8EAED, dark: 0x2B3035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 20)

                if let f = a.firstNight {
                    HStack(spacing: 10) {
                        WateenMarkView(size: 16)
                        Text("Member since").font(.w(14)).foregroundStyle(.wText2)
                        Text(Fmt.format(f, .dateTime.month(.wide).year())).font(.w(14, .semibold)).foregroundStyle(.wText)
                        Spacer()
                        Text(tr(a.level.tier)).homeCaps(11.5, color: Palette.textSecondary)
                            .tracking(AppLanguage.isArabic ? 0 : 2)
                            .padding(.horizontal, 8).frame(minHeight: 22)
                            .background(Color(light: 0xE6E9EB, dark: 0x252A2E), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .padding(.leading, 12).padding(.trailing, 6).frame(minHeight: 36)
                    .background(Color(light: 0xF0F1F3, dark: 0x16191D), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityElement(children: .combine)
                    .padding(.top, 10)
                }

                HStack(spacing: 12) {
                    NavigationLink { LevelsView() } label: {
                        bigCard {
                            LevelPlate(number: a.level.number, size: 24)
                        } title: { tr("Level %lld", a.level.number) } detail: { tr(a.nightsWorn == 1 ? "%lld Recovery" : "%lld Recoveries", a.nightsWorn) }
                    }
                    if !hideAge {
                        NavigationLink { WateenAgeDetailView() } label: {
                            bigCard {
                                AgeOrb(size: 60, look: age.age.map { ageRevealed ? OrbLook.of(gap: $0.gap) : .hidden } ?? .locked)
                            } title: { tr("Wateen Age") } detail: {
                                if age.age != nil, !ageRevealed { return tr("Ready to view") }
                                if let r = age.age { return tr("%@ years", Fmt.decimal(r.age)) }
                                return tr("%lld more days to unlock your personal Wateen Age.", max(0, WateenAge.minDays - age.dataDays))
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 34)

                NavigationLink { StreakInfoView() } label: {
                    HStack(spacing: 8) {
                        Text("Day streak").homeCaps(13)
                        Spacer()
                        Flame(size: 16, lit: a.streak > 0)
                        Text(tr(a.streak == 1 ? "%lld Day" : "%lld Days", a.streak)).font(.w(16)).foregroundStyle(.wText)
                        Image(systemName: "chevron.forward").font(.w(14, .medium)).foregroundStyle(.wText2).padding(.leading, 6)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 50)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(.plain)
                .padding(.top, 13)

                NavigationLink { CoachMemoryView() } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "lightbulb").font(.w(19)).foregroundStyle(Color(hex: 0x7B86FF)).accessibilityHidden(true)
                        Text("My memory").homeCaps(13, color: .white)
                        Spacer()
                        Image(systemName: "chevron.forward").font(.w(14, .medium)).foregroundStyle(.white.opacity(0.7))
                    }
                    .padding(.horizontal, 16).frame(minHeight: 55)
                    .background(LinearGradient(colors: [Color(hex: 0x262746), Color(hex: 0x1E2D3D)], startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 13)

                HStack(alignment: .firstTextBaseline) {
                    (Text("Achievements").foregroundStyle(.wText)
                     + Text(verbatim: " (" + Fmt.number(a.uniqueEarned) + ")").foregroundStyle(.wText2))
                        .font(.w(24, .semibold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    NavigationLink { AchievementsView() } label: {
                        HStack(spacing: 8) {
                            Text("View all").homeCaps(12)
                            Image(systemName: "arrow.forward").font(.w(14, .semibold)).foregroundStyle(.wText)
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 34)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 0) {
                        // Earned first, then the closest to their next milestone.
                        ForEach(a.badges.sorted { ($0.times, $0.count) > ($1.times, $1.count) }.prefix(6)) { b in
                            NavigationLink { AchievementDetailView(id: b.id) } label: { AchievementCell(badge: b) }
                                .buttonStyle(.plain)
                                .frame(width: 112)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .padding(.horizontal, -16)
                .contentMargins(.horizontal, 10, for: .scrollContent)
                .padding(.top, 6)

                DataHighlightsCard().padding(.top, 34)
                ActivitySummaryCard().padding(.top, 40)
            }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        // WHOOP: a solid bar in the page's top colour; the page scrolls under it out of sight.
        .toolbarBackground(LinearGradient(colors: [Color(light: 0xEEF0F2, dark: 0x2B3237), Color(light: 0xEFF1F3, dark: 0x262E33)],
                                          startPoint: .top, endPoint: .bottom), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) { Text("Profile").homeCaps(13) }
        }
        // WHOOP: a bare gear, no bubble behind it.
        .bareToolbarItem(.topBarTrailing) {
            Button { SettingsPresenter.shared.isOpen = true } label: { Image(systemName: "gearshape").font(.w(22, .light)) }
                .accessibilityLabel(tr("Settings"))
        }
        .tint(.wText)
        .onAppear { a.refresh() }
        .task { await age.refresh() }
    }

    /// WHOOP: "@handle • 18 • SA". Wateen has no handle: age and the iPhone's region.
    private var subtitle: String {
        [Fmt.number(SettingsKey.age), region].compactMap { $0 }.joined(separator: " • ")
    }

    /// WHOOP shows the country code (SA); Arabic has no Latin letters, so it gets the name.
    private var region: String? {
        guard let id = Locale.current.region?.identifier else { return nil }
        return AppLanguage.isArabic ? Locale(identifier: "ar").localizedString(forRegionCode: id) : id
    }

    private func bigCard<Art: View>(@ViewBuilder art: () -> Art, title: () -> String, detail: () -> String) -> some View {
        VStack(spacing: 0) {
            HStack { Spacer(); Image(systemName: "chevron.forward").font(.w(14, .medium)).foregroundStyle(.wText2) }
            art().frame(height: 64).padding(.top, 2)
            Text(title()).homeCaps(13).padding(.top, 18)
            Text(detail()).font(.w(14.5)).foregroundStyle(.wText2).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 205)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}


