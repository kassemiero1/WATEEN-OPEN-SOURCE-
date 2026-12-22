import SwiftUI

// MARK: - Levels, drawn like WHOOP's
//
// Thirty levels: Carbon, Iron, Steel, Gunmetal and Titanium (one level each), then five
// each of Bronze, Silver, Gold, Platinum and Diamond. Each is a band-shaped plate with
// its number; from Bronze up it sits in rings with stars (Bronze one ring and one star,
// Silver one ring and two, Gold two rings and three, Platinum four, Diamond a gem and
// five). Levels not reached are dim and carry a padlock.

/// A level's colours, reached or not.
struct LevelMetal {
    let faceTop: Color, faceBottom: Color, lug: Color, claspLight: Color, claspDark: Color, strap: Color
    /// Rings and stars (Bronze and up).
    let ring: Color

    static func of(_ n: Int, locked: Bool) -> LevelMetal {
        if locked {
            switch Achievements.Level.tierIndex(n) {
            case 0...4: return .flat(0x32373C, 0x2A2E33, ring: 0x2A2E33)
            case 5: return .flat(0x342C28, 0x2E241F, ring: 0x2D2928)
            case 6: return .flat(0x25282E, 0x2C2F33, ring: 0x2A2D31)
            case 7: return .flat(0x2E291D, 0x2A2518, ring: 0x322D1D)
            case 8: return .flat(0x353436, 0x313032, ring: 0x35383C)
            default: return .flat(0x27383F, 0x27383F, ring: 0x27393F)
            }
        }
        switch n {
        case 1: return .init(0x2D2D2D, 0x222222, 0x3A3A39, 0x252525, 0x060606, 0x2B2B2B, ring: 0x3A3A39)
        case 2: return .init(0x353436, 0x303538, 0x8B8E92, 0x7A7B7D, 0x5D5D5D, 0x37383C, ring: 0x8B8E92)
        case 3: return .init(0x393738, 0x494546, 0x8D8E90, 0x7F7B7C, 0x5A5C5C, 0x51484D, ring: 0x8D8E90)
        case 4: return .init(0x444243, 0x575354, 0x908D8F, 0x878688, 0x5F5B5C, 0x554E4E, ring: 0x908D8F)
        case 5: return .init(0x5E6670, 0x48505A, 0xA9B0B8, 0x9AA1A9, 0x6C737B, 0x4A5058, ring: 0xA9B0B8)
        default:
            switch Achievements.Level.tierIndex(n) {
            case 5: return .init(0x7A5540, 0x5A3B2A, 0xB08870, 0xA07A62, 0x6E4E3C, 0x5A4032, ring: 0x8C6450)
            case 6: return .init(0x8E949B, 0x6A7078, 0xC8CDD2, 0xB9BEC4, 0x878C92, 0x5E636A, ring: 0xA9AFB6)
            case 7: return .init(0x9C7F3E, 0x735C28, 0xD8BF7A, 0xCCB06A, 0x977C3C, 0x6A5528, ring: 0xC9A859)
            case 8: return .init(0x9A9CA2, 0x76787E, 0xDADDE2, 0xC9CCD2, 0x9A9DA3, 0x6E7076, ring: 0xD5D8DD)
            default: return .init(0x5FB8CC, 0x2E7F93, 0x8FD6E4, 0x8FD6E4, 0x2E7F93, 0x2E7F93, ring: 0x6FC6D8)
            }
        }
    }

    private init(_ ft: UInt32, _ fb: UInt32, _ lug: UInt32, _ cl: UInt32, _ cd: UInt32, _ strap: UInt32, ring: UInt32) {
        faceTop = Color(hex: ft); faceBottom = Color(hex: fb); self.lug = Color(hex: lug)
        claspLight = Color(hex: cl); claspDark = Color(hex: cd); self.strap = Color(hex: strap); self.ring = Color(hex: ring)
    }

    private static func flat(_ top: UInt32, _ bottom: UInt32, ring: UInt32) -> LevelMetal {
        .init(top, bottom, top, top, bottom, bottom, ring: ring)
    }
}

/// The level plate: WHOOP's band seen from the front (face, metal side edges, the clasp
/// strip near the bottom and the strap under it) with the level number. `size` is its
/// width; it is 1.6 times as tall.
struct LevelPlate: View {
    let number: Int
    var size: CGFloat = 28
    var locked = false

    var body: some View {
        let w = size, h = size * 1.6
        let m = LevelMetal.of(number, locked: locked)
        ZStack(alignment: .top) {
            // Metal side edges, a little wider than the face.
            RoundedRectangle(cornerRadius: w * 0.07, style: .continuous)
                .fill(LinearGradient(colors: [m.lug, m.lug.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                .frame(width: w, height: h * 0.68).offset(y: h * 0.06)
            // The strap under the clasp.
            UnevenRoundedRectangle(bottomLeadingRadius: w * 0.12, bottomTrailingRadius: w * 0.12, style: .continuous)
                .fill(m.strap)
                .frame(width: w * 0.9, height: h * 0.16).offset(y: h * 0.84)
            // The face.
            UnevenRoundedRectangle(topLeadingRadius: w * 0.09, topTrailingRadius: w * 0.09, style: .continuous)
                .fill(LinearGradient(colors: [m.faceTop, m.faceBottom], startPoint: .top, endPoint: .bottom))
                .frame(width: w * 0.88, height: h * 0.76)
            // The clasp strip, brushed metal.
            Rectangle()
                .fill(LinearGradient(stops: [.init(color: m.claspLight, location: 0), .init(color: m.claspDark, location: 0.45),
                                             .init(color: m.claspLight, location: 0.55), .init(color: m.claspDark, location: 1)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    if !locked && w >= 22 {
                        Text(verbatim: "WATEEN").font(.w(w * 0.17, .semibold)).tracking(w * 0.01)
                            .foregroundStyle(.black.opacity(0.28)).lineLimit(1).minimumScaleFactor(0.5)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                }
                .frame(width: w * 0.96, height: h * 0.15).offset(y: h * 0.7)
            Group {
                if locked {
                    LockGlyph().stroke(.white, style: StrokeStyle(lineWidth: max(1, w * 0.045), lineCap: .round))
                        .frame(width: w * 0.62, height: w * 0.8)
                        .offset(y: h * 0.42 - w * 0.4)
                } else {
                    Text(verbatim: "\(number)").font(.w(w * 0.68, .bold)).foregroundStyle(.white)
                        .frame(height: w * 0.8).offset(y: h * 0.37 - w * 0.4)
                }
            }
        }
        .frame(width: w, height: h, alignment: .top)
        .shadow(color: .black.opacity(locked ? 0 : 0.35), radius: w * 0.08, y: w * 0.05)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// WHOOP's padlock: a round body with a keyhole line and the shackle above it.
struct LockGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let d = r.width, cy = r.maxY - d / 2
        p.addEllipse(in: CGRect(x: r.minX, y: cy - d / 2, width: d, height: d))
        let sw = d * 0.62, top = r.minY
        let shoulder = cy - d * 0.42
        p.move(to: CGPoint(x: r.midX - sw / 2, y: shoulder))
        p.addLine(to: CGPoint(x: r.midX - sw / 2, y: top + sw / 2))
        p.addArc(center: CGPoint(x: r.midX, y: top + sw / 2), radius: sw / 2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.midX + sw / 2, y: shoulder))
        p.move(to: CGPoint(x: r.midX, y: cy - d * 0.12))
        p.addLine(to: CGPoint(x: r.midX, y: cy + d * 0.1))
        return p
    }
}

/// A five-pointed star.
struct StarShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY + r.height * 0.05), R = min(r.width, r.height) / 2, ri = R * 0.42
        for i in 0..<10 {
            let a = Double(i) * .pi / 5 - .pi / 2
            let rr = i.isMultiple(of: 2) ? R : ri
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * rr, y: c.y + CGFloat(sin(a)) * rr)
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        p.closeSubpath()
        return p
    }
}

/// The Diamond tier's gem: flat top, shoulders a third of the way down, point at the bottom.
struct GemShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.15, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - r.width * 0.15, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.34))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.34))
        p.closeSubpath()
        return p
    }
}

/// A level as the Levels grid shows it: the plate (or Diamond's gem) in its rings and stars.
/// Sizes are WHOOP's at `scale` 1: plate 28 pt wide, one ring 67 pt across, two rings 81
/// and 59, stars on a 34 pt arc.
struct LevelBadge: View {
    let number: Int
    var locked: Bool
    var scale: CGFloat = 1

    var body: some View {
        let tier = Achievements.Level.tierIndex(number)
        let m = LevelMetal.of(number, locked: locked)
        let s = scale
        ZStack {
            if tier >= 5 {
                let stars = tier - 4
                let line = 1.2 * s
                if tier <= 6 {
                    // Bronze and Silver: one ring, open at the bottom where the stars sit.
                    let gap = Double(stars) * 0.075 + 0.05
                    Circle().trim(from: gap / 2, to: 1 - gap / 2)
                        .stroke(m.ring, lineWidth: line)
                        .rotationEffect(.degrees(90))   // the trim's ends meet at the bottom
                        .frame(width: 67 * s, height: 67 * s)
                } else {
                    Circle().stroke(m.ring, lineWidth: line).frame(width: 81 * s, height: 81 * s)
                    if tier == 9 {
                        Circle().stroke(m.ring.opacity(0.7), lineWidth: line * 0.8).frame(width: 85 * s, height: 85 * s)
                    }
                    Circle().stroke(m.ring, lineWidth: line).frame(width: 59 * s, height: 59 * s)
                }
                ForEach(0..<stars, id: \.self) { i in
                    let mid = Double(stars - 1) / 2
                    let off = Double(i) - mid
                    let big = abs(off) < 1 && stars > 2
                    let size = (stars <= 2 ? 7.5 : (big ? 9.5 : 7)) * s
                    let angle = .pi / 2 - off * 0.27
                    StarShape().fill(m.ring)
                        .background(StarShape().stroke(Color(light: 0xFFFFFF, dark: 0x111214), lineWidth: 2.5 * s))
                        .frame(width: size, height: size)
                        .offset(x: CGFloat(cos(angle)) * 34 * s, y: CGFloat(sin(angle)) * 34 * s)
                }
            }
            if tier == 9 {
                GemShape().fill(locked ? m.faceTop : m.ring)
                    .frame(width: 50 * s, height: 42 * s)
                    .overlay {
                        if locked {
                            LockGlyph().stroke(.white, style: StrokeStyle(lineWidth: 1.3 * s, lineCap: .round))
                                .frame(width: 17.5 * s, height: 22.5 * s).offset(y: 2 * s)
                        } else {
                            Text(verbatim: "\(number)").font(.w(20 * s, .bold)).foregroundStyle(.white).offset(y: -4 * s)
                        }
                    }
            } else {
                LevelPlate(number: number, size: 28 * s, locked: locked)
            }
        }
        .frame(width: 86 * s, height: 86 * s)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

struct LevelsView: View {
    @ObservedObject private var a = Achievements.shared
    @State private var info = false

    private static let header = Color(light: 0xF3F4F6, dark: 0x181D22)
    private static let grid = Color(light: 0xFFFFFF, dark: 0x111214)

    var body: some View {
        let lv = a.level
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    LevelPlate(number: lv.number, size: 57).padding(.top, 59)
                    Text(tr(lv.tier)).homeCaps(12, color: Color(hex: 0x595C60)).padding(.top, 49)
                    Text(tr("Level %lld", lv.number)).homeCaps(17).padding(.top, 6)
                    if let next = lv.nextNeeded {
                        HStack(spacing: 14) {
                            LevelPlate(number: lv.number, size: 13)
                            GeometryReader { g in
                                Capsule().fill(Color(light: 0xD9DCE0, dark: 0x14171B))
                                    .overlay(Capsule().stroke(Color(light: 0xC4C8CD, dark: 0x000000), lineWidth: 1))
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(Color.wText)
                                            .frame(width: g.size.width * min(1, Double(a.nightsWorn - lv.needed) / Double(max(1, next - lv.needed))))
                                    }
                            }
                            .frame(height: 8)
                            LevelPlate(number: lv.number + 1, size: 13)
                        }
                        .padding(.horizontal, 49).padding(.top, 4)
                        Text(tr(next - a.nightsWorn == 1 ? "%lld more Recovery to Level %lld" : "%lld more Recoveries to Level %lld",
                                next - a.nightsWorn, lv.number + 1))
                            .font(.w(13)).foregroundStyle(Color(hex: 0x888B8F)).padding(.top, 3)
                    }
                }
                .frame(maxWidth: .infinity).padding(.bottom, 14)
                // The header's colour carries on above it, behind the bar and any pull-down.
                .background(alignment: .bottom) { Self.header.frame(height: 2000) }

                LazyVGrid(columns: Array(repeating: GridItem(.fixed(123.5), spacing: 0), count: 3), spacing: 18) {
                    ForEach(1...30, id: \.self) { n in
                        let l = Achievements.Level(number: n)
                        let done = n <= lv.number
                        VStack(spacing: 0) {
                            LevelBadge(number: n, locked: !done).frame(height: 84)
                            Text(tr(l.tier)).homeCaps(10, color: Color(hex: 0x595C60)).padding(.top, 9)
                            Text(tr("Level %lld", n)).homeCaps(12.5, color: done ? Palette.textPrimary : Color(hex: 0x595C60)).padding(.top, 5)
                            Text(n == 1 ? tr("From day one") : tr("%lld Recoveries", l.needed))
                                .font(.w(12.5)).foregroundStyle(done ? Color(hex: 0x888B8F) : Color(hex: 0x595C60)).padding(.top, 5)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 11).padding(.bottom, 60)
            }
        }
        .background(Self.grid.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Self.header, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 10) {
                    Text("Levels").homeCaps(13)
                    Button { info = true } label: { Image(systemName: "questionmark.circle").font(.w(16)).foregroundStyle(Color(hex: 0x888B8F)) }
                        .accessibilityLabel(tr("About levels"))
                }
            }
        }
        .alert(tr("Levels"), isPresented: $info) { Button(tr("OK")) {} } message: {
            Text("Every night you sleep with the band is a Recovery, and Recoveries raise your level. Levels reward wearing the band, not hard training.")
        }
    }
}
