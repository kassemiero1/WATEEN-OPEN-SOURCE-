import SwiftUI

// MARK: - Surfaces

/// Opaque card. No border, no shadow: it separates from the page by surface step.
struct Card<Content: View>: View {
    var hero = false
    var padding: CGFloat = Spacing.m
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: hero ? Radius.hero : Radius.card, style: .continuous))
    }
}

/// Whoop-style card fill: a soft top-to-bottom charcoal gradient in dark mode, white in light.
struct WCardFill: ShapeStyle {
    /// Dark: WHOOP's cards are a 9.5% white layer over the page, so each card takes the
    /// page's tone where it sits.
    /// Light mode stays a plain white card.
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .dark ? Color.white.opacity(0.095) : Color(hex: 0xFFFFFF)
    }
}

/// The card under a big ring (Recovery, Strain, Sleep), as on WHOOP: lit from the
/// top centre, under the notch, fading to near black at the sides and bottom.
/// Light mode stays plain.
struct SpotlitCard: View {
    static let notch = Color(light: 0xFFFFFF, dark: 0x2F3337)
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if scheme == .dark {
            GeometryReader { g in
                // Falls off faster downwards than sideways, so the glow is a wide ellipse.
                RadialGradient(stops: [
                    .init(color: Color(hex: 0x2D3135), location: 0),
                    .init(color: Color(hex: 0x282C2F), location: 0.22),
                    .init(color: Color(hex: 0x23272B), location: 0.44),
                    .init(color: Color(hex: 0x1D2124), location: 0.65),
                    .init(color: Color(hex: 0x171B1E), location: 0.82),
                    .init(color: Color(hex: 0x14181B), location: 1),
                ], center: .top, startRadius: 0, endRadius: max(1, g.size.width * 0.72))
                .frame(width: g.size.width, height: g.size.height / 0.78)
                .scaleEffect(x: 1, y: 0.78, anchor: .top)
                .frame(width: g.size.width, height: g.size.height, alignment: .top)
            }
        } else {
            Rectangle().fill(WCardFill())
        }
    }
}

/// The page ground: Whoop's charcoal gradient, top to bottom.
struct PageBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if scheme == .dark {
            LinearGradient(stops: [
                .init(color: Color(hex: 0x2B3237), location: 0),
                .init(color: Color(hex: 0x262E33), location: 0.1),
                .init(color: Color(hex: 0x21282E), location: 0.2),
                .init(color: Color(hex: 0x1D2226), location: 0.32),
                .init(color: Color(hex: 0x161A1E), location: 0.47),
                .init(color: Color(hex: 0x131719), location: 0.61),
                .init(color: Color(hex: 0x101416), location: 0.82),
                .init(color: Color(hex: 0x0E1214), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
        } else {
            LinearGradient(colors: [Palette.pageTop, Palette.pageBottom], startPoint: .top, endPoint: .init(x: 0.5, y: 0.6))
                .ignoresSafeArea()
        }
    }
}

/// Labels a number as measured, estimated or calculated, so the user always
/// knows how much to trust it.
struct ClaimTag: View {
    enum Kind: String { case measured = "Measured", estimated = "Estimated", calculated = "Calculated" }
    let kind: Kind
    var body: some View {
        Text(tr(kind.rawValue))
            .font(.w(.caption2, .semibold))
            .foregroundStyle(.wText2)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.wRaised, in: Capsule())
            .accessibilityLabel(tr(kind.rawValue))
    }
}

/// Horizontal progress bar: the gradient fills only the done part.
struct Meter: View {
    let value: Double
    let stops: [Color]
    var height: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.wTrack)
                Capsule().fill(CategoryGradient.horizontal(stops))
                    .frame(width: max(height, geo.size.width * min(max(value, 0), 1)))
                    .animation(reduceMotion ? .none : .spring(response: 0.5, dampingFraction: 0.8), value: value)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - Buttons (never gradients)

/// WHOOP's solid pill: caps label, white in dark mode (ink in light). At most one per section.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.w(AppLanguage.isArabic ? 15.5 : 14, .bold))
            .tracking(AppLanguage.isArabic ? 0 : 1.4)
            .textCase(AppLanguage.isArabic ? nil : .uppercase)
            .foregroundStyle(.wOnInk)
            .padding(.vertical, 12)
            .padding(.horizontal, 22)
            .frame(minHeight: 52)
            .background(.wInk, in: Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .modifier(PressSquash(isPressed: configuration.isPressed))
    }
}

/// WHOOP's outlined pill: caps label inside a thin capsule line.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.w(AppLanguage.isArabic ? 14.5 : 13, .bold))
            .tracking(AppLanguage.isArabic ? 0 : 1.3)
            .textCase(AppLanguage.isArabic ? nil : .uppercase)
            .foregroundStyle(.wText)
            .padding(.vertical, 10)
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .overlay(Capsule().stroke(Palette.textPrimary.opacity(0.7), lineWidth: 1.5))
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .modifier(PressSquash(isPressed: configuration.isPressed))
    }
}

struct GlassCapsule: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            content
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(alignment: .top) {
                    Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1).mask(alignment: .top) {
                        Rectangle().frame(height: 2)
                    }
                }
        }
    }
}

/// Buttons squash to 96% on press with a spring; Reduce Motion turns it off.
struct PressSquash: ViewModifier {
    let isPressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle { static var wPrimary: PrimaryButtonStyle { .init() } }
extension ButtonStyle where Self == SecondaryButtonStyle { static var wSecondary: SecondaryButtonStyle { .init() } }

// MARK: - Screen scaffold

/// Standard scrolling screen: page background, gutters, large title.
/// Standard scrolling screen. `glow` puts that screen's one atmosphere behind the top summary.
struct Screen<Content: View>: View {
    let title: String
    var glow: GlowStyle? = nil
    /// What the page sits on; nil: the usual page background.
    var ground: AnyView? = nil
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) { content }
                .padding(.horizontal, Spacing.gutter)
                .padding(.top, Spacing.m)
                .padding(.bottom, Spacing.xxl)
        }
        .background { if let ground { ground } else { PageBackground() } }
        // WHOOP: a small caps title in the bar, never a large title.
        .navigationTitle(tr(title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text(tr(title)).trackedCaps(15).accessibilityAddTraits(.isHeader) } }
    }
}
