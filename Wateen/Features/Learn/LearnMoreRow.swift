import SwiftUI

// MARK: - "Learn more" row
//
// LEARN MORE with VIEW ALL (every article, by topic), then a row of cards. The
// articles belong to their publishers and open on their sites in the browser. The
// pictures are Wateen's own artwork, so nothing is fetched until a card is tapped.

struct LearnMoreRow: View {
    let items: [ReadMore.Item]
    @Environment(\.openURL) private var openURL
    @State private var all = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Learn more").homeCaps(12, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { all = true } label: {
                    HStack(spacing: 6) {
                        Text("View all").homeCaps(12)
                        Image(systemName: "arrow.forward").font(.w(13, .semibold)).foregroundStyle(.wText)
                    }
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(items, id: \.self) { item in
                        Button { openURL(item.url) } label: { card(item) }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityHint(tr("Opens in your browser, in English"))
                    }
                }
            }
        }
        .sheet(isPresented: $all) { AllArticlesView() }
    }

    private func card(_ item: ReadMore.Item) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ReadMoreArt(name: item.art, width: 168, height: 112)
            VStack(alignment: .leading, spacing: 6) {
                Text(tr(item.publisher)).font(.w(12)).foregroundStyle(.wText2).lineLimit(1)
                Text(tr(item.title)).font(.w(14.5, .semibold)).foregroundStyle(.wText)
                    .lineLimit(3).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
            .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 14)
        }
        .frame(width: 168)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// The middle of a full-height intro picture, cropped to a small tile.
struct ReadMoreArt: View {
    let name: String
    let width: CGFloat
    let height: CGFloat
    var body: some View {
        // The drawing's centre sits 800 down on a 1000 × 2164 picture.
        Image(decorative: name).resizable().frame(width: width, height: width * 2.164)
            .offset(y: height / 2 - width * 0.8)
            .frame(width: width, height: height, alignment: .top)
            .clipped()
    }
}

/// Every article, by topic.
struct AllArticlesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(ReadMore.topics, id: \.title) { topic in
                        Text(tr(topic.title)).trackedCaps(12, color: Palette.textSecondary).padding(.top, 14)
                            .accessibilityAddTraits(.isHeader)
                        ReadMoreList(items: topic.items)
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 30)
            }
            .whoopPage()
            .navigationTitle(tr("Articles"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(tr("Close"))
                }
            }
        }
    }
}

/// Articles as rows: title, publisher and the arrow that says it leaves the app.
struct ReadMoreList: View {
    let items: [ReadMore.Item]
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                Button { openURL(items[i].url) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(tr(items[i].title)).font(.w(15, .medium)).foregroundStyle(.wText)
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            Text(tr(items[i].publisher)).font(.w(12.5)).foregroundStyle(.wText2)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.forward.square").foregroundStyle(.wText2).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(tr("Opens in your browser, in English"))
                if i < items.count - 1 { Divider().overlay(Palette.separator) }
            }
        }
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
