import SwiftUI

// MARK: - WHOOP's type
//
// WHOOP sets labels and text in Proxima Nova and numbers in DIN. Both are paid
// fonts, so Wateen ships the closest free ones (SIL Open Font License, files in
// Resources/Fonts): Figtree for labels and text, Barlow for numbers and times.
// Arabic keeps the system Arabic font: neither has Arabic letters.

extension Font {
    /// Labels and text (WHOOP's Proxima Nova). Same size as `.system(size:)`: no Dynamic Type scaling.
    static func w(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        if AppLanguage.isArabic { return .system(size: size, weight: weight) }
        let face: String
        switch weight {
        case .heavy, .black: face = "Figtree-ExtraBold"
        case .bold: face = "Figtree-Bold"
        case .semibold: face = "Figtree-SemiBold"
        case .medium: face = "Figtree-Medium"
        default: face = "Figtree-Regular"
        }
        return .custom(face, fixedSize: size)
    }

    /// A Dynamic Type text style (.footnote, .headline…) in WHOOP's text face; scales like the system style.
    static func w(_ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        let size: CGFloat
        var base: Font.Weight = .regular
        switch style {
        case .largeTitle: size = 34
        case .title: size = 28
        case .title2: size = 22
        case .title3: size = 20
        case .headline: size = 17; base = .semibold
        case .callout: size = 16
        case .subheadline: size = 15
        case .footnote: size = 13
        case .caption: size = 12
        case .caption2: size = 11
        default: size = 17
        }
        let wt = weight ?? base
        if AppLanguage.isArabic { return .system(style, weight: wt) }
        let face: String
        switch wt {
        case .heavy, .black: face = "Figtree-ExtraBold"
        case .bold: face = "Figtree-Bold"
        case .semibold: face = "Figtree-SemiBold"
        case .medium: face = "Figtree-Medium"
        default: face = "Figtree-Regular"
        }
        return .custom(face, size: size, relativeTo: style)
    }

    /// Numbers and times (WHOOP's DIN): scores, values, clock times.
    static func wNum(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        if AppLanguage.isArabic { return .system(size: size, weight: weight) }
        let face: String
        switch weight {
        case .bold, .heavy, .black: face = "Barlow-Bold"
        case .semibold: face = "Barlow-SemiBold"
        case .medium: face = "Barlow-Medium"
        default: face = "Barlow-Regular"
        }
        return .custom(face, fixedSize: size)
    }
}

// MARK: - Type scale
//
// Tabular numbers on every value.
// Hero metric: Display 46 bold, -3% tracking. Card metric: 28 bold.
// Section: 20 bold. Label: 13 semibold. Color comes from the data, not the type.

enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 10
    static let m: CGFloat = 16
    static let l: CGFloat = 22
    static let xl: CGFloat = 28
    static let xxl: CGFloat = 48
    /// Side margin of every screen.
    static let gutter: CGFloat = 16
}

enum Radius {
    static let hero: CGFloat = 12
    static let card: CGFloat = 12
    static let control: CGFloat = 10
}

enum MetricSize {
    static let hero: CGFloat = 46
    static let card: CGFloat = 28
}

/// Big numbers: "2:14", "142", "1.25 L".
struct MetricText: ViewModifier {
    @ScaledMetric private var size: CGFloat
    init(size: CGFloat) { _size = ScaledMetric(wrappedValue: size, relativeTo: .largeTitle) }
    func body(content: Content) -> some View {
        content
            .font(.wNum(size, .bold))
            .tracking(-0.01 * size)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// Small labels above values: "Daylight left", "In body".
struct CapsLabel: ViewModifier {
    var color: Color = Palette.textSecondary
    func body(content: Content) -> some View {
        content
            .font(.w(12, .bold))
            .tracking(AppLanguage.isArabic ? 0 : 1.1)   // spacing pulls joined Arabic letters apart
            // Arabic has no capitals; leave brand names inside it (Apple Health) as written.
            .textCase(AppLanguage.isArabic ? nil : .uppercase)
            .foregroundStyle(color)
    }
}

/// Section headings.
struct SectionTitle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.w(22, .semibold))
            .foregroundStyle(.wText)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    func metric(_ size: CGFloat) -> some View { modifier(MetricText(size: size)) }
    func capsLabel(_ color: Color = Palette.textSecondary) -> some View { modifier(CapsLabel(color: color)) }
    func sectionTitle() -> some View { modifier(SectionTitle()) }
}

/// Whoop-style tracked capital label ("SLEEP", "STRESS MONITOR"). Arabic has no
/// capitals, so it only gets the weight.
struct TrackedCaps: ViewModifier {
    var size: CGFloat = 12
    var color: Color = Palette.textPrimary
    func body(content: Content) -> some View {
        content
            .font(.w(AppLanguage.isArabic ? size + 1.5 : size, .bold))
            .tracking(AppLanguage.isArabic ? 0 : size * 0.12)
            // Arabic has no capitals; leave brand names inside it (Apple Health) as written.
            .textCase(AppLanguage.isArabic ? nil : .uppercase)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

extension View {
    func trackedCaps(_ size: CGFloat = 12, color: Color = Palette.textPrimary) -> some View {
        modifier(TrackedCaps(size: size, color: color))
    }
}
