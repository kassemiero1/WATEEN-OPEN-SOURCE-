import SwiftUI

/// Full-screen intro for a feature: Wateen's own artwork fills the screen edge to
/// edge, with the words and one large button over its dark lower part.
/// The artwork is drawn by Tools/intro-art (nothing in it comes from anyone else).
struct IntroView: View {
    let set: IntroSet
    /// Set when the intro lies over a screen instead of being presented.
    var done: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        let cards = set.cards
        let card = cards[index]
        let last = index == cards.count - 1
        let label = last ? set.lastLabel : index == 0 ? IntroSet.getStarted : IntroSet.next
        ZStack {
            Color.black
                .overlay(alignment: .top) {
                    Image(decorative: card.image).resizable().scaledToFill()
                        .id(card.image).transition(.opacity)
                }
                .overlay(LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: .black.opacity(0.75), location: 0.8), .init(color: .black, location: 1)],
                                        startPoint: .top, endPoint: .bottom))
                .clipped()
                .ignoresSafeArea()
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                progress(cards.count)
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.w(17, .semibold)).foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, -12).padding(.top, 6)
                .accessibilityLabel(tr("Close"))
                Spacer(minLength: 12)
                VStack(alignment: .leading, spacing: 12) {
                    if let tag = card.tag { Text(tr(tag)).trackedCaps(12, color: .white.opacity(0.7)) }
                    Text(tr(card.title)).font(.w(32, .bold)).foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if let body = card.body {
                        Text(tr(body)).font(.w(17)).foregroundStyle(.white.opacity(0.78)).lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .id(index)
                .transition(.opacity)
                HStack(spacing: 12) {
                    if index > 0 { backButton }
                    Button { if last { close() } else { go(1) } } label: {
                        Text(tr(label)).font(.w(17, .semibold)).foregroundStyle(.black)
                            .frame(maxWidth: .infinity).frame(height: 56)
                            .background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 28)
            }
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 12)
        }
        .environment(\.colorScheme, .dark)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            guard abs(v.translation.width) > abs(v.translation.height) else { return }
            let forward = AppLanguage.isArabic ? v.translation.width > 0 : v.translation.width < 0
            if forward, !last { go(1) } else if !forward, index > 0 { go(-1) }
        })
    }

    private func go(_ step: Int) { withAnimation(.easeInOut(duration: 0.3)) { index += step } }
    private func close() { if let done { done() } else { dismiss() } }

    /// One thin bar per card along the top, filled up to this one.
    private func progress(_ count: Int) -> some View {
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(.white.opacity(i <= index ? 0.95 : 0.25)).frame(height: 3)
            }
        }
        .accessibilityHidden(true)
    }

    private var backButton: some View {
        Button { go(-1) } label: {
            Image(systemName: "chevron.backward").font(.w(18, .bold)).foregroundStyle(.white)
                .flipsForRightToLeftLayoutDirection(true)
                .frame(width: 56, height: 56)
                .background(.white.opacity(0.16), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("Back"))
    }
}

/// False for the dock tabs that are kept alive but hidden. Their pages still
/// get onAppear at launch, so intros wait until the tab is really on screen.
private struct TabVisibleKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    var tabVisible: Bool {
        get { self[TabVisibleKey.self] }
        set { self[TabVisibleKey.self] = newValue }
    }
}

/// Shows a feature's intro the first time its screen opens.
struct FeatureIntro: ViewModifier {
    let set: IntroSet
    @AppStorage private var seen: Bool
    @State private var show = false
    @Environment(\.tabVisible) private var visible
    init(set: IntroSet) {
        self.set = set
        _seen = AppStorage(wrappedValue: false, set.seenKey)
    }
    func body(content: Content) -> some View {
        content
            .onAppear { showIfDue() }
            .onChange(of: visible) { showIfDue() }
            .fullScreenCover(isPresented: $show, onDismiss: { seen = true }) { IntroView(set: set) }
    }

    private func showIfDue() {
        if visible && !seen && UserDefaults.standard.string(forKey: "wateen.ui.screen") == nil { show = true }
    }
}

extension View {
    func featureIntro(_ set: IntroSet) -> some View { modifier(FeatureIntro(set: set)) }
}

/// The (i) that replays a feature's intro.
struct IntroReplayButton: View {
    let set: IntroSet
    @State private var show = false
    var body: some View {
        Button { show = true } label: { Image(systemName: "info.circle") }
            .accessibilityLabel(tr("About %@", tr(set.title)))
            .fullScreenCover(isPresented: $show) { IntroView(set: set) }
    }
}
