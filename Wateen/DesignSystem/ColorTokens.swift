import SwiftUI
import UIKit

// MARK: - Whoop-style color system
// Charcoal gradient ground, cards a step lighter, recovery green/yellow/red,
// strain blue, sleep steel blue. Replaces the Atmosphere palette.
//
// A neutral foundation (warm off-white / deep charcoal) with one color family
// per health category. Color always means the same category on every screen,
// and gradients only appear where they carry data: rings, chart lines,
// progress fills, and one atmospheric glow behind the top summary.
// Buttons and ordinary text stay neutral. Views never use raw hex values.

extension Color {
    /// A color that resolves per appearance.
    init(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) {
        self.init(uiColor: UIColor { traits in
            let dark_ = traits.userInterfaceStyle == .dark
            let hex = dark_ ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: dark_ ? darkAlpha : lightAlpha)
        })
    }

    init(hex: UInt32) { self.init(light: hex, dark: hex) }
}

enum Palette {
    // Foundation
    static let background = Color(light: 0xF4F5F6, dark: 0x16191C)
    static let surface = Color(light: 0xFFFFFF, dark: 0x2A2E33)
    static let raised = Color(light: 0xECEEF0, dark: 0x1C1F22)
    static let separator = Color(light: 0x121315, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.07)
    static let track = Color(light: 0x121315, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.10)

    // Text
    static let textPrimary = Color(light: 0x121315, dark: 0xFFFFFF)
    static let textSecondary = Color(light: 0x5B6168, dark: 0xA4A9AE)
    static let textTertiary = Color(light: 0x8B9197, dark: 0x6C7278)
    /// Paragraph text in cards, as WHOOP sets it: lighter than labels.
    static let textBody = Color(light: 0x34393E, dark: 0xD2D4D5)

    /// Neutral primary action: ink fill with an inverted label.
    static let ink = textPrimary
    static let onInk = Color(light: 0xFFFFFF, dark: 0x0B0C0D)

    /// Brand tint (tab bar, links): the AI violet, readable in both modes.
    static let brand = Color(light: 0x0077CC, dark: 0x2E9BFF)

    // Category text colors: readable on the background (WCAG AA).
    static let recovery = Color(light: 0x11A904, dark: 0x16EC06)
    static let sleep = Color(light: 0x4F7A9A, dark: 0x83A0B8)
    static let hrv = Color(light: 0x6A5BD6, dark: 0xA99CFF)
    static let heartRate = Color(light: 0xC46A00, dark: 0xFF8A00)
    static let activity = Color(light: 0x0077CC, dark: 0x0093E7)
    static let nutrition = Color(light: 0x9A7A00, dark: 0xFFD84A)
    static let ai = Color(light: 0x7A3FC0, dark: 0xC04BE0)
    static let water = Color(light: 0x0A7AAF, dark: 0x5EC8F2)

    static let caution = Color(light: 0xC9A800, dark: 0xFFDE00)
    static let alert = Color(light: 0xE0001F, dark: 0xFF3346)

    /// Recovery bands: green 67-100, yellow 34-66, red 0-33.
    static let recoveryHigh = Color(light: 0x11A904, dark: 0x16EC06)
    static let recoveryMid = Color(light: 0xC9A800, dark: 0xFFDE00)
    static let recoveryLow = Color(light: 0xE0001F, dark: 0xFF0026)
    static func recovery(score: Int) -> Color { score >= 67 ? recoveryHigh : score >= 34 ? recoveryMid : recoveryLow }
    /// Page gradient, top and bottom (Whoop's charcoal).
    static let pageTop = Color(light: 0xEEF0F2, dark: 0x2B3237)
    static let pageBottom = Color(light: 0xF9FAFB, dark: 0x0E1214)
    /// Card fill gradient, top and bottom.
    static let cardTop = Color(light: 0xFFFFFF, dark: 0x2E3338)
    static let cardBottom = Color(light: 0xFFFFFF, dark: 0x222529)
    /// Calibration and coach banners.
    static let banner = Color(light: 0xF1E8F6, dark: 0x2A1E33)
    static let mint = Color(light: 0x0FA86A, dark: 0x5FE3A1)
    static let streak = Color(light: 0xE07000, dark: 0xFF8A00)

    // Aliases used by features.
    static let strain = activity
    static let caffeine = nutrition
    /// Sun and daylight share the warm heart-rate family.
    static let sun = heartRate
}

/// Three-stop category gradients, soft to deep. Same in light and dark.
enum CategoryGradient {
    static let recovery = [Color(hex: 0x16EC06), Color(hex: 0x16EC06), Color(hex: 0x12C905)]
    static let sleep = [Color(hex: 0x8FB2CC), Color(hex: 0x7097B5), Color(hex: 0x5A7F9C)]
    static let hrv = [Color(hex: 0xBDB3FF), Color(hex: 0xA99CFF), Color(hex: 0x8C7DF0)]
    static let heartRate = [Color(hex: 0xFFA640), Color(hex: 0xFF8A00), Color(hex: 0xFF6A00)]
    static let activity = [Color(hex: 0x33AAF0), Color(hex: 0x0093E7), Color(hex: 0x0080CC)]
    static let nutrition = [Color(hex: 0xFFE680), Color(hex: 0xFFD84A), Color(hex: 0xF2C200)]
    static let ai = [Color(hex: 0xFF5ED9), Color(hex: 0xC04BE0), Color(hex: 0x8A5CFF)]
    static let water = [Color(hex: 0x8ADAF7), Color(hex: 0x5EC8F2)]

    static let sun = heartRate
    static let caffeine = nutrition

    /// Horizontal, for progress fills and chart lines.
    static func horizontal(_ stops: [Color]) -> LinearGradient {
        LinearGradient(colors: stops, startPoint: .leading, endPoint: .trailing)
    }

    /// Diagonal, for rings and swatches.
    static func diagonal(_ stops: [Color]) -> LinearGradient {
        LinearGradient(colors: stops, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Each screen's single glow, placed only at the top. Lab has none.
/// Sleep stages, from the sleep gradient (approved Sleep screen).
enum StageColor {
    static let deep = Color(hex: 0xFF5ED9)
    static let rem = Color(hex: 0xA23BEA)
    static let light = Color(hex: 0xA99CFF)
    static let awake = Palette.textTertiary
}

/// Heart-rate zones 1-5: grey-blue, blue, green, orange, red-orange, as on WHOOP.
enum ZoneColor {
    static let all = [Color(hex: 0xA3B9C7), Color(hex: 0x3F8EBB), Color(hex: 0x4FB08C), Color(hex: 0xFCA152), Color(hex: 0xFF581F)]
}

enum GlowStyle {
    case today, sleep, strain, nutrition, coach

    var colors: [Color] {
        switch self {
        case .today: [Color(hex: 0x3CCFC4), Color(hex: 0x9278FF), Color(hex: 0xFF8C7A)]
        case .sleep: [Color(hex: 0xFF8C7A), Color(hex: 0x9278FF), Color(hex: 0xF06292)]
        case .strain: [Color(hex: 0x4AA8FF), Color(hex: 0x3CCFC4)]
        case .nutrition: [Color(hex: 0xFFCB57), Color(hex: 0xFF9A4D)]
        case .coach: [Color(hex: 0xA98BFF), Color(hex: 0x4A9BFF)]
        }
    }

    /// Coach sits lower so the conversation stays readable.
    var strength: Double { self == .coach ? 0.7 : 1 }
}

/// Radial glows blurred behind the top summary. Softer in light mode, where glows go muddy.
struct AtmosphereGlow: View {
    var style: GlowStyle = .today
    @Environment(\.colorScheme) private var scheme

    private static let spots: [(x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat)] = [
        (0.25, 0.45, 0.40, 0.45), (0.78, 0.35, 0.38, 0.40), (0.55, 0.75, 0.30, 0.30),
    ]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                ForEach(Array(style.colors.prefix(3).enumerated()), id: \.offset) { i, color in
                    let s = Self.spots[i]
                    Ellipse()
                        .fill(RadialGradient(colors: [color, color.opacity(0)], center: .center, startRadius: 0,
                                             endRadius: max(s.rx * w, s.ry * h) * 0.7))
                        .frame(width: s.rx * w * 2, height: s.ry * h * 2)
                        .position(x: s.x * w, y: s.y * h)
                }
            }
            .blur(radius: 30)
            .opacity((scheme == .dark ? 0.55 : 0.28) * style.strength)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension ShapeStyle where Self == Color {
    static var wBackground: Color { Palette.background }
    static var wSurface: Color { Palette.surface }
    static var wRaised: Color { Palette.raised }
    static var wSeparator: Color { Palette.separator }
    static var wTrack: Color { Palette.track }
    static var wText: Color { Palette.textPrimary }
    static var wText2: Color { Palette.textSecondary }
    static var wBody: Color { Palette.textBody }
    static var wText3: Color { Palette.textTertiary }
    static var wBrand: Color { Palette.brand }
    static var wInk: Color { Palette.ink }
    static var wOnInk: Color { Palette.onInk }
    static var wStrain: Color { Palette.strain }
    static var wSleep: Color { Palette.sleep }
    static var wWater: Color { Palette.water }
    static var wCaffeine: Color { Palette.caffeine }
    static var wSun: Color { Palette.sun }
    static var wAI: Color { Palette.ai }
}
