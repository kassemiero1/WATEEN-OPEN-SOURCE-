import SwiftUI
import UIKit
import WateenCore

// MARK: - WHOOP's Achievements
//
// List: Total | Unique, category chips, then each category's badges three to a row.
// A badge is Wateen's own medal: a scene drawn for that achievement in a metal frame that
// gets richer with the milestone (bronze, silver, gold, diamond), dimmed with a small lock
// until earned. Drawn by Tools/badge-art; nothing in it comes from anyone else. The number
// sits on its bottom edge. Detail: the badge bigger under a glow in the category's colour,
// the name, what earns it, progress to the next milestone, Share, Milestones.

typealias AchievementBadge = Achievements.Badge

enum AchievementLook {
    /// How much bigger the detail page's badge is than the list's.
    static let detailScale: CGFloat = 3.4

    /// Rim, bar and art colour.
    static func accent(_ c: AchievementBadge.Category) -> Color {
        switch c {
        case .sleep: Palette.sleep
        case .recovery: Palette.recovery
        case .strain: Color(light: 0x0077CC, dark: 0x299CEE)
        case .healthspan: Color(light: 0x1E8C83, dark: 0x3FC1B5)
        case .activities: Color(light: 0x5F57D6, dark: 0x9A93F5)
        case .other: Color(light: 0xB8621F, dark: 0xF0A35A)
        }
    }

    /// The glow at the top of the detail page, measured at the screen's top edge.
    static func glow(_ c: AchievementBadge.Category, active: Bool) -> Color {
        guard active else { return Color(light: 0xCDD0D4, dark: 0x5B5C5E) }
        switch c {
        case .sleep: return Color(light: 0xBACDDC, dark: 0x3C5A72)
        case .recovery: return Color(light: 0xB5E8AE, dark: 0x16930D)
        case .strain: return Color(light: 0xB3D6F0, dark: 0x075B94)
        case .other: return Color(light: 0xF3D5B8, dark: 0x7A4415)
        case .healthspan: return Color(light: 0xB5E3DE, dark: 0x1F6C66)
        case .activities: return Color(light: 0xCFCCF2, dark: 0x3B3590)
        }
    }

    static let pageBottom = Color(light: 0xF4F5F7, dark: 0x101315)
    static let cardFill = Color(light: 0xFFFFFF, dark: 0x191C20)
    static let buttonFill = Color(light: 0xE6E8EB, dark: 0x222529)
    static let track = Color(light: 0xD5D9DC, dark: 0x404347)
    static let name = Color(light: 0x1B1E21, dark: 0xDEE1E5)
    static let soft = Color(light: 0x5B6168, dark: 0xC5C8CC)
}

extension AchievementBadge.Outline {
    /// Size on the list (pt).
    var listSize: CGSize {
        switch self {
        case .hexagon: CGSize(width: 62, height: 68)
        case .shield: CGSize(width: 60, height: 68)
        case .diamond: CGSize(width: 70, height: 70)
        case .pebble: CGSize(width: 68, height: 68)
        case .seal: CGSize(width: 66, height: 66)
        case .clover: CGSize(width: 68, height: 68)
        }
    }
}

// MARK: - Metals

/// The medal's frame, richer the further you get.
enum AchievementMetal: String {
    case steel, bronze, silver, gold, diamond

    /// 5 and 10 are bronze, 25 and 50 silver, 100 and 250 gold, 500 and up diamond. Rare feats
    /// (counted each time) and Healthspan are gold; ten of the same feat are diamond.
    static func of(_ b: AchievementBadge, at number: Int? = nil) -> AchievementMetal {
        let n = number ?? b.reached
        switch b.kind {
        case .state: return .gold
        case .times: return n >= 10 ? .diamond : .gold
        case .milestones: return n >= 500 ? .diamond : n >= 100 ? .gold : n >= 25 ? .silver : .bronze
        }
    }

    var medalName: String {
        switch self {
        case .steel: "Locked"
        case .bronze: "Bronze medal"
        case .silver: "Silver medal"
        case .gold: "Gold medal"
        case .diamond: "Diamond medal"
        }
    }
}

/// Which backdrop an activity's medal has; the activity's own symbol stands on it.
private enum ActivityScene {
    static func name(_ id: String) -> String {
        switch id {
        case "padel", "tennis", "squash", "badminton", "tabletennis", "basketball", "volleyball", "handball": "act-court"
        case "football", "golf", "cricket", "baseball", "americanfootball", "rugby", "hockey", "archery", "horse": "act-field"
        case "walk", "run", "cycle", "sprint", "tawaf", "skating": "act-road"
        case "hike", "trailrun", "climbing", "sandboard": "act-mountain"
        case "swim", "openwater", "surf", "kayak", "paddle", "diving", "sailing", "rowing": "act-water"
        case "boxing", "kickboxing", "martial", "wrestling", "fencing": "act-ring"
        case "skiing", "snowboard", "coldplunge": "act-snow"
        case "yoga", "stretch", "mobility", "pilates", "dance", "aerobics", "taichi", "meditation", "breathwork": "act-studio"
        case "sauna", "hotbath", "coldshower", "massage", "physio": "act-spa"
        case "housework", "gardening", "kids": "act-home"
        default: "act-gym"
        }
    }
}

// MARK: - The badge

/// The medal: its frame, the achievement's scene, and for activities the activity's symbol.
/// Locked, it is dimmed in a steel frame with a small lock on its shoulder. The art is drawn
/// on a square 100 units wide, so rays, laurels and flames reach past the frame.
struct AchievementArt: View {
    let badge: AchievementBadge
    var scale: CGFloat = 1
    /// Drawn locked whatever the count (the next milestone).
    var locked = false
    /// The milestone it stands for, when not the last one reached.
    var number: Int? = nil

    var body: some View {
        let size = badge.outline.listSize
        let u = scale
        let lit = badge.earned && !locked
        let metal: AchievementMetal = lit ? .of(badge, at: number) : .steel
        let activity = badge.category == .activities
        let scene = activity ? ActivityScene.name(String(badge.id.dropFirst("activity-".count))) : badge.id
        ZStack {
            Image(decorative: "medal-\(badge.outline.rawValue)-\(metal.rawValue)").resizable()
            ZStack {
                Image(decorative: "badge-" + scene).resizable()
                if activity {
                    Image(systemName: badge.symbol).font(.system(size: 29 * u, weight: .semibold))
                        .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xFFE7A8)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: .black.opacity(0.55), radius: 1.6 * u, y: 1.2 * u)
                        .offset(y: -2 * u)
                }
            }
            .saturation(lit ? 1 : 0.12)
            .opacity(lit ? 1 : 0.42)
            if !lit { lock(u).offset(x: size.width * u / 2 - 6 * u, y: -size.height * u / 2 + 9 * u) }
        }
        .frame(width: 100 * u, height: 100 * u)
        .frame(width: size.width * u, height: size.height * u)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func lock(_ u: CGFloat) -> some View {
        Image(systemName: "lock.fill").font(.system(size: 7.5 * u, weight: .bold)).foregroundStyle(Color(hex: 0xD5D9DD))
            .frame(width: 16 * u, height: 16 * u)
            .background(Color(hex: 0x23272B), in: Circle())
            .overlay(Circle().stroke(Color(hex: 0x6A7078), lineWidth: 0.9 * u))
    }
}

/// A list cell: badge in a 70 pt box (centred), number on its bottom edge, name, progress.
struct AchievementCell: View {
    let badge: AchievementBadge
    var showText = true
    /// Shown instead of the badge's own number (milestone rows, the next milestone).
    var number: Int? = nil
    var locked = false
    /// A line under the badge in place of the name (a milestone's date).
    var caption: String? = nil

    var body: some View {
        let lit = badge.earned && !locked
        let shown: Int? = number ?? (badge.kind == .state ? nil : badge.reached)
        VStack(spacing: 0) {
            AchievementArt(badge: badge, locked: locked, number: number)
                .frame(height: 70)
                .overlay(alignment: .top) {
                    if let shown {
                        Text(Fmt.number(shown))
                            .font(.wNum(34, .bold))
                            .foregroundStyle(lit || number != nil ? Palette.textPrimary : Color(light: 0x6E7277, dark: 0x8E9093))
                            .shadow(color: Color(light: 0xFFFFFF, dark: 0x000000).opacity(0.85), radius: 1.5)
                            .shadow(color: Color(light: 0xFFFFFF, dark: 0x000000).opacity(0.45), radius: 4)
                            .fixedSize()
                            .padding(.top, 51)
                    }
                }
            if let caption {
                Text(caption).font(.w(11.8)).foregroundStyle(Color(light: 0x5B6168, dark: 0xBEC1C3))
                    .fixedSize().padding(.top, 27)
            }
            if showText {
                Text(badge.shownTitle)
                    .font(.w(12.5, .semibold)).foregroundStyle(AchievementLook.name)
                    .multilineTextAlignment(.center).lineSpacing(2.8)
                    .frame(maxWidth: 102)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 24.9)
                if badge.kind == .milestones, badge.count > badge.reached {
                    (Text(Fmt.number(badge.count)).font(.w(11.5, .bold))
                     + Text(verbatim: " " + tr("of %lld", badge.next)).font(.w(11.5)))
                        .foregroundStyle(Palette.textPrimary)
                        .padding(.top, 3)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showText ? badge.shownTitle : (caption ?? ""))
        .accessibilityValue(shown.map { Fmt.number($0) } ?? (badge.earned ? tr("Earned") : tr("Locked")))
    }
}

// MARK: - List

struct AchievementsView: View {
    @ObservedObject private var a = Achievements.shared
    @State private var category: AchievementBadge.Category?

    static let background = LinearGradient(stops: [
        .init(color: Color(light: 0xEEF0F2, dark: 0x20292D), location: 0),
        .init(color: Color(light: 0xEFF1F3, dark: 0x1D262A), location: 0.16),
        .init(color: Color(light: 0xF2F4F5, dark: 0x1A1D23), location: 0.33),
        .init(color: Color(light: 0xF6F7F8, dark: 0x13161C), location: 0.55),
        .init(color: Color(light: 0xF8F9FA, dark: 0x101319), location: 0.78),
        .init(color: Color(light: 0xF9FAFB, dark: 0x0E1113), location: 1),
    ], startPoint: .top, endPoint: .bottom)

    private var categories: [AchievementBadge.Category] {
        AchievementBadge.Category.allCases.filter { c in a.badges.contains { $0.category == c } }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // WHOOP's spacing less the 9 pt that iOS 26's taller bar adds (CI screenshots).
                stats.padding(.top, 12.7)
                chips.padding(.top, 24.9).padding(.bottom, 8)
                ForEach(categories.filter { category == nil || $0 == category }, id: \.self) { c in
                    section(c)
                }
            }
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(Self.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color(light: 0xEEF0F2, dark: 0x1F282C), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .principal) { Text("Achievements").homeCaps(13) } }
        .tint(.wText)
        .onAppear { a.refresh() }
        .task { await HealthspanModel.shared.refresh(); a.refresh() }
    }

    private var stats: some View {
        HStack(spacing: 0) {
            stat(a.totalEarned, "Total")
            Rectangle().fill(Color(light: 0xD5D9DC, dark: 0x2F363B)).frame(width: 1, height: 50)
            stat(a.uniqueEarned, "Unique")
        }
        .padding(.horizontal, 16)
    }

    private func stat(_ n: Int, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 2.4) {
            Text(Fmt.number(n)).font(.wNum(27.5, .bold)).foregroundStyle(.wText)
            Text(label).font(.w(12)).foregroundStyle(Color(light: 0x5B6168, dark: 0xBDC4C9))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                chip(nil, "All")
                ForEach(categories, id: \.self) { chip($0, $0.rawValue) }
            }
            .padding(.horizontal, 16)
        }
    }

    private func chip(_ c: AchievementBadge.Category?, _ title: String) -> some View {
        let on = category == c
        return Button { withAnimation(.easeOut(duration: 0.2)) { category = c } } label: {
            Text(tr(title)).font(.w(14.5, .medium))
                .foregroundStyle(on ? Color.black : Palette.textPrimary)
                .padding(.horizontal, 12).frame(height: 33.5)
                .background(on ? Color.white : Color(light: 0xE4E7EA, dark: 0x2E3338), in: RoundedRectangle(cornerRadius: 9.5, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func section(_ c: AchievementBadge.Category) -> some View {
        let items = a.badges.filter { $0.category == c }
        let rows = stride(from: 0, to: items.count, by: 3).map { Array(items[$0..<min($0 + 3, items.count)]) }
        return VStack(spacing: 0) {
            HStack(spacing: 9) {
                Text(tr(c.rawValue)).homeCaps(10.5, color: Color(light: 0x6B7076, dark: 0x8C8F94)).accessibilityAddTraits(.isHeader)
                Rectangle().fill(Color(light: 0xDADDE0, dark: 0x262A2E)).frame(height: 1)
            }
            .padding(.horizontal, 16)
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(rows[i]) { b in
                            NavigationLink { AchievementDetailView(id: b.id) } label: { AchievementCell(badge: b) }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity)
                        }
                        ForEach(0..<(3 - rows[i].count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                    // WHOOP: rows 156 pt apart, whatever the names' length.
                    .frame(height: i < rows.count - 1 ? 156 : nil, alignment: .top)
                }
            }
            .padding(.horizontal, 15)
            .padding(.top, 30)
        }
        .padding(.top, 33)
    }
}

// MARK: - Detail

struct AchievementDetailView: View {
    let id: String
    /// Shown instead of the stored badge (UI tests).
    var preview: AchievementBadge? = nil
    @ObservedObject private var a = Achievements.shared
    @State private var cheer = 0
    @State private var fill = 0.0
    @State private var shareImage: Image?

    var body: some View {
        if let b = preview ?? a.badges.first(where: { $0.id == id }) {
            page(b)
        } else {
            AchievementLook.pageBottom.ignoresSafeArea()
        }
    }

    private func page(_ b: AchievementBadge) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                AchievementArt(badge: b, scale: AchievementLook.detailScale)
                    .phaseAnimator([1.0, 1.12, 1.0], trigger: cheer) { v, s in v.scaleEffect(s) } animation: { _ in .spring(response: 0.3, dampingFraction: 0.5) }
                    .frame(height: 245)
                    .overlay(alignment: .top) {
                        if b.kind != .state {
                            Text(Fmt.number(b.reached))
                                .font(.wNum(88, .bold)).foregroundStyle(Palette.textPrimary)
                                .shadow(color: Color(light: 0xFFFFFF, dark: 0x000000).opacity(0.6), radius: 6, y: 2)
                                .fixedSize()
                                .padding(.top, 173.4)
                        }
                    }
                    .padding(.top, 29.6)
                Text(b.shownTitle).font(.w(23.3, .semibold)).foregroundStyle(Palette.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 42.9)
                Text(b.shownDetail).font(.w(12.5)).foregroundStyle(AchievementLook.soft)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 5.5)
                if b.kind == .state, b.earned, let y = b.years {
                    Text(tr("Takes %@ years off your Wateen Age", Fmt.decimal(abs(y))))
                        .font(.w(12.5, .semibold)).foregroundStyle(AchievementLook.accent(b.category))
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                }
                if b.kind == .milestones { progress(b).padding(.top, 25.6) }
                if b.active {
                    ShareLink(item: shareImage ?? Image(systemName: "rosette"),
                              preview: SharePreview(b.shownTitle, image: shareImage ?? Image(systemName: "rosette"))) {
                        HStack(spacing: 9.5) {
                            Image(systemName: "square.and.arrow.up").font(.w(13))
                            Text("Share achievement").homeCaps(10.5)
                        }
                        .foregroundStyle(Palette.textPrimary)
                        .frame(maxWidth: .infinity).frame(height: 39.5)
                        .background(AchievementLook.buttonFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(shareImage == nil)
                    .padding(.top, 32)
                }
                if b.kind != .state, b.earned { milestones(b).padding(.top, 32.7) }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background {
            ZStack(alignment: .top) {
                AchievementLook.pageBottom
                AchievementGlow(color: AchievementLook.glow(b.category, active: b.active))
            }
            .ignoresSafeArea()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .principal) { Text("Achievement").homeCaps(13) } }
        .bareToolbarItem(.topBarTrailing) {
            if b.active {
                HStack(spacing: 20) {
                    if b.earned {
                        Button { cheer += 1 } label: { Image(systemName: "sparkles").font(.w(20)) }
                            .accessibilityLabel(tr("Celebrate"))
                    }
                    ShareLink(item: shareImage ?? Image(systemName: "rosette"),
                              preview: SharePreview(b.shownTitle, image: shareImage ?? Image(systemName: "rosette"))) {
                        Image(systemName: "square.and.arrow.up").font(.w(20))
                    }
                    .disabled(shareImage == nil)
                    .accessibilityLabel(tr("Share achievement"))
                }
            }
        }
        .tint(.wText)
        .task(id: b) {
            shareImage = AchievementShareCard.render(b)
            fill = 0
            withAnimation(.easeOut(duration: 0.9).delay(0.15)) { fill = 1 }
        }
    }

    /// WHOOP: "N more / bar / until your next milestone."; once one is earned, the last and
    /// next milestone badges either side.
    private func progress(_ b: AchievementBadge) -> some View {
        let span = Double(b.next - b.reached)
        let share = span > 0 ? Double(b.count - b.reached) / span : 0
        let middle = VStack(spacing: 0) {
            Text(tr("%lld more", b.next - b.count)).font(.w(11.5, .semibold)).foregroundStyle(Palette.textPrimary)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(AchievementLook.track)
                    Capsule().fill(AchievementLook.accent(b.category)).frame(width: g.size.width * share * fill)
                }
            }
            .frame(height: 4)
            .padding(.top, 9)
            Text("until your next milestone.").font(.w(11.7)).foregroundStyle(AchievementLook.soft).padding(.top, 8)
        }
        return Group {
            if b.reached > 0 {
                HStack(alignment: .top, spacing: 0) {
                    AchievementCell(badge: b, showText: false, number: b.reached).frame(width: 81).padding(.top, 22.4)
                    middle.padding(.horizontal, 7).padding(.top, 37.4)
                    AchievementCell(badge: b, showText: false, number: b.next, locked: true).frame(width: 81).padding(.top, 22.4)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 127.8, maxHeight: 127.8, alignment: .top)
            } else {
                middle.padding(.top, 15.6).padding(.bottom, 20.4).padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .background(AchievementLook.cardFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Each milestone (or each time) earned, with its day, three to a row.
    private func milestones(_ b: AchievementBadge) -> some View {
        let numbers = b.kind == .milestones ? b.stepsReached : Array(1...max(1, b.count))
        let marks = numbers.map { Mark(n: $0, date: b.date($0)) }
        let rows = stride(from: 0, to: marks.count, by: 3).map { Array(marks[$0..<min($0 + 3, marks.count)]) }
        return VStack(alignment: .leading, spacing: 0) {
            Text("Milestones").font(.w(23.3, .semibold)).foregroundStyle(Palette.textPrimary).accessibilityAddTraits(.isHeader)
            VStack(spacing: 22) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(rows[i]) { m in
                            AchievementCell(badge: b, showText: false, number: m.n, caption: m.date.map { Fmt.date($0) } ?? "")
                                .frame(maxWidth: .infinity)
                        }
                        ForEach(0..<(3 - rows[i].count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
            }
            .padding(.horizontal, -1)
            .padding(.top, 49.9)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Mark: Identifiable {
    let n: Int
    let date: Date?
    var id: Int { n }
}

/// WHOOP's glow: an ellipse from the top centre, 400 pt across and 320 pt down, fading linearly.
struct AchievementGlow: View {
    let color: Color

    var body: some View {
        GeometryReader { g in
            EllipticalGradient(colors: [color, color.opacity(0)], center: .top, startRadiusFraction: 0, endRadiusFraction: 0.5)
                .frame(width: max(800, g.size.width * 2), height: 640)
                .position(x: g.size.width / 2, y: 320)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The picture Share sends: the badge under its glow, the number, name and the Wateen mark.
struct AchievementShareCard: View {
    let badge: AchievementBadge

    var body: some View {
        ZStack(alignment: .top) {
            Color(hex: 0x101315)
            AchievementGlow(color: AchievementLook.glow(badge.category, active: true))
            AchievementRays().fill(.white.opacity(0.05)).frame(width: 640, height: 640).offset(y: -167)
            VStack(spacing: 0) {
                AchievementArt(badge: badge, scale: 3)
                    .frame(height: 210)
                    .overlay(alignment: .top) {
                        if badge.kind != .state {
                            Text(Fmt.number(badge.reached)).font(.wNum(74, .bold)).foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.6), radius: 6, y: 2).fixedSize().padding(.top, 146)
                        }
                    }
                    .padding(.top, 48)
                Text(badge.shownTitle).font(.w(24, .semibold)).foregroundStyle(.white).padding(.top, 40)
                    .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 20)
                Text(badge.shownDetail).font(.w(13)).foregroundStyle(Color(hex: 0xC7CACC))
                    .multilineTextAlignment(.center).padding(.horizontal, 28).padding(.top, 6)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    WateenMarkView(size: 18)
                    Text("وتين").font(.custom("ElMessiri-Bold", size: 18)).foregroundStyle(.white)
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.bottom, 28)
            }
        }
        .frame(width: 360, height: 480)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    @MainActor static func render(_ b: AchievementBadge) -> Image? {
        let r = ImageRenderer(content: AchievementShareCard(badge: b))
        r.scale = 3
        return r.uiImage.map { Image(uiImage: $0) }
    }
}
