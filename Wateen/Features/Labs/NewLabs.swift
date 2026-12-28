import SwiftUI
import WateenCore

// MARK: - The new design's lab pages, after WHOOP's Advanced Labs and Labs Summary. Wateen sells no tests, so there is no waiting list, and a value is
// only ever judged by the lab's own range: Wateen has no "optimal" of its own.

/// A square-cornered button in the page's strongest colour: white in dark mode, dark in light mode.
struct SolidBar: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(tr(title)).homeCaps(13, color: Palette.onInk).frame(maxWidth: .infinity, minHeight: 50)
                .background(Palette.ink, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// A marker's place against the lab's own range.
enum MarkerState: String, CaseIterable, Identifiable {
    case inside, unknown, outside
    var id: String { rawValue }

    init(_ m: LabMarker) {
        switch m.flag { case .low, .high: self = .outside; case .normal: self = .inside; case .unknown: self = .unknown }
    }
    /// Untranslated.
    var title: String { switch self { case .inside: "In range"; case .unknown: "No lab range"; case .outside: "Out of range" } }
    var color: Color {
        switch self {
        case .inside: Color(light: 0x0E8A4F, dark: 0x19EC8A)
        case .unknown: Color(light: 0x3F7583, dark: 0x7FB6C2)
        case .outside: Color(light: 0xB56A10, dark: 0xF09A2A)
        }
    }
}

struct MarkerChip: View {
    let state: MarkerState
    var word: String? = nil
    var body: some View {
        HStack(spacing: 5) {
            switch state {
            case .inside: ChipTick().stroke(state.color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).frame(width: 8, height: 6).environment(\.layoutDirection, .leftToRight)
            case .unknown: Circle().fill(state.color).frame(width: 6, height: 6)
            case .outside: Text(verbatim: "!").font(.wNum(12, .bold)).foregroundStyle(state.color)
            }
            Text(tr(word ?? state.title)).font(.w(12.5, .semibold)).foregroundStyle(state.color).lineLimit(1)
        }
        .padding(.horizontal, 7).frame(minHeight: 22)
        .background(state.color.opacity(0.17), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The lab page's head: the ring of ticks, the name, and the way to every biomarker.
struct NewLabsHero: View {
    let parts: [(count: Int, color: Color)]
    var body: some View {
        ZStack {
            TickDial(parts: parts).frame(width: 262, height: 262)
            VStack(spacing: 12) {
                WateenNameView(size: 24).foregroundStyle(.wText)
                Text(tr("Lab results")).homeCaps(14)
                NavigationLink { BiomarkersView() } label: {
                    HStack(spacing: 10) {
                        Text(tr("Biomarkers")).homeCaps(12.5)
                        Image(systemName: "chevron.forward").font(.w(13, .semibold)).foregroundStyle(.wText2)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(Palette.textPrimary.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain).padding(.top, 14)
            }
            .frame(maxWidth: 200)
        }
        .frame(maxWidth: .infinity).padding(.top, 14).padding(.bottom, 8)
    }
}

struct NewLabsAdd: View {
    let add: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(tr("Add lab results")).font(.w(18, .semibold)).foregroundStyle(.wText)
                    Text(tr("Upload lab test results from doctor visits to follow slow, meaningful change in your biomarkers over time."))
                        .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                ReportBoard().frame(width: 84, height: 100)
            }
            SolidBar(title: "Upload results", action: add)
        }
        .padding(18)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.textPrimary.opacity(0.09), lineWidth: 1))
    }
}

struct NewLabsPrivacy: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Your privacy comes first")).font(.w(18, .semibold)).foregroundStyle(.wText)
            Text(tr("Reports stay on your phone. Only the photo or PDF you add goes to your own AI to be read."))
                .font(.w(15)).foregroundStyle(.wBody)
            Text(tr("Important note")).font(.w(15.5, .semibold)).foregroundStyle(.wText).padding(.top, 10)
            Text(tr("Wateen isn't a laboratory or a healthcare provider. The values and ranges are your lab's, read by AI, and AI can make mistakes. Check them against the report, and talk to your doctor about anything flagged."))
                .font(.w(15)).foregroundStyle(.wBody)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Every biomarker: yours by how they sit in the lab's range, then the ones you haven't tested.
struct LabsSummaryView: View {
    struct Tested: Identifiable { let marker: LabMarker; let date: Date; let known: Biomarker?; var id: UUID { marker.id }; var state: MarkerState { MarkerState(marker) } }
    enum Filter: String, CaseIterable, Identifiable {
        case all, outside, inside, unknown, untested
        var id: String { rawValue }
        var title: String { switch self { case .all: "All"; case .outside: "Out of range"; case .inside: "In range"; case .unknown: "No lab range"; case .untested: "Not tested yet" } }
    }

    @State private var tested: [Tested] = []
    @State private var query = ""
    @State private var open = false
    @State private var filter = Filter.all
    @State private var group: BiomarkerGroup?
    @State private var newest = false
    @FocusState private var typing: Bool

    /// Each marker's latest value, by name.
    static func latest() -> [Tested] {
        var seen = Set<String>(), out: [Tested] = []
        for r in LabStore.reports.sorted(by: { $0.date > $1.date }) {
            for m in r.markers where seen.insert(m.name.lowercased()).inserted {
                out.append(Tested(marker: m, date: r.date, known: Biomarker.matching(m.name, unit: m.unit)))
            }
        }
        return out.sorted { $0.marker.name.localizedCaseInsensitiveCompare($1.marker.name) == .orderedAscending }
    }

    /// In the order of the names as read, whichever the language.
    private static var kept: (arabic: Bool, list: [Biomarker])?
    private static var ordered: [Biomarker] {
        if let k = kept, k.arabic == AppLanguage.isArabic { return k.list }
        let names = Biomarker.all.map { ($0, tr($0.name)) }
        let list = names.sorted { $0.1.compare($1.1, options: [.caseInsensitive, .numeric], locale: Locale(identifier: AppLanguage.isArabic ? "ar" : "en")) == .orderedAscending }.map(\.0)
        kept = (AppLanguage.isArabic, list)
        return list
    }

    private func finds(_ name: String, _ b: Biomarker?) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || name.localizedCaseInsensitiveContains(q) || b.map { tr($0.name).localizedCaseInsensitiveContains(q) || $0.matches(q) } == true
    }

    var body: some View {
        let mine = tested.filter { (group == nil || $0.known?.group == group) && finds($0.marker.name, $0.known) }
        let ordered = newest ? mine.sorted { $0.date > $1.date } : mine
        let had = Set(tested.compactMap(\.known))
        let rest = filter == .all || filter == .untested ? Self.ordered.filter { !had.contains($0) && (group == nil || $0.group == group) && finds($0.name, $0) } : []
        let shown: [(MarkerState, [Tested])] = [(.outside, Filter.outside), (.inside, .inside), (.unknown, .unknown)].compactMap { s, f in
            guard filter == .all || filter == f else { return nil }
            let list = ordered.filter { $0.state == s }
            return list.isEmpty ? nil : (s, list)
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                summary
                search.padding(.top, 10)
                filters.padding(.bottom, 14)
                ForEach(shown, id: \.0) { state, list in
                    head(state.title, list.count)
                    ForEach(list) { t in
                        NavigationLink { LabMarkerView(marker: t.marker) } label: { card(t) }.buttonStyle(.plain)
                    }
                }
                if !rest.isEmpty {
                    head("No data available", rest.count)
                    ForEach(rest) { b in
                        NavigationLink { UntestedMarkerView(marker: b) } label: { row(tr(b.name)) { Text(verbatim: "--").font(.wNum(22, .bold)).foregroundStyle(.wText).accessibilityLabel(tr("Not tested yet")) } }.buttonStyle(.plain)
                    }
                }
                if shown.isEmpty && rest.isEmpty {
                    Text(tr("No biomarkers match.")).font(.w(16)).foregroundStyle(.wText2).frame(maxWidth: .infinity).padding(.vertical, 30)
                }
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { CornerGround(color: CornerGround.labs) }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text(tr("Labs summary")).homeCaps(14).accessibilityAddTraits(.isHeader) } }
        .onAppear { tested = Self.latest() }
    }

    private var summary: some View {
        func count(_ s: MarkerState) -> Int { tested.filter { $0.state == s }.count }
        return HStack(spacing: 26) {
            ZStack {
                TickDial(parts: MarkerState.allCases.map { (count($0), $0.color) }, ticks: 60)
                VStack(spacing: 4) {
                    Text(verbatim: tested.isEmpty ? "--" : "\(tested.count)".displayDigits).font(.wNum(32, .bold)).monospacedDigit().foregroundStyle(.wText)
                    Text(tr("Biomarkers")).homeCaps(10.5, color: Palette.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 22)
            }
            .frame(width: 138, height: 138)
            .accessibilityElement(children: .combine)
            VStack(spacing: 16) {
                ForEach(MarkerState.allCases) { s in
                    HStack {
                        MarkerChip(state: s)
                        Spacer(minLength: 8)
                        Text(verbatim: tested.isEmpty ? "--" : "\(count(s))".displayDigits).font(.wNum(17, .semibold)).monospacedDigit().foregroundStyle(.wText)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.vertical, 6)
    }

    private var search: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.w(17)).foregroundStyle(.wText2).accessibilityHidden(true)
            TextField(tr("Search for vitamin D, cortisol…"), text: $query).font(.w(16)).foregroundStyle(.wText)
                .focused($typing).submitLabel(.search).autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").font(.w(16)).foregroundStyle(.wText3).frame(width: 44, height: 44) }
                    .buttonStyle(.plain).padding(.trailing, -12).accessibilityLabel(tr("Clear"))
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 50)
        .background(wWellFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Palette.textPrimary.opacity(0.1), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { typing = true }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } } label: {
                HStack {
                    Text(tr("Filter and sort")).homeCaps(12.5)
                    if filter != .all || group != nil || newest { Circle().fill(MarkerState.inside.color).frame(width: 7, height: 7).accessibilityHidden(true) }
                    Spacer()
                    Image(systemName: "chevron.down").font(.w(14, .semibold)).foregroundStyle(.wText).rotationEffect(.degrees(open ? 180 : 0)).accessibilityHidden(true)
                }
                .padding(.horizontal, 16).frame(minHeight: 50).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(tr(open ? "Expanded" : "Collapsed"))
            if open {
                VStack(alignment: .leading, spacing: 6) {
                    chips("Show") { ForEach(Filter.allCases) { f in PickChip(title: f.title, on: filter == f) { filter = f } } }
                    chips("Type of test") {
                        PickChip(title: "All types", on: group == nil) { group = nil }
                        ForEach(BiomarkerGroup.allCases) { g in PickChip(title: g.title, on: group == g) { group = g } }
                    }
                    chips("Sort by") {
                        PickChip(title: "A to Z", on: !newest) { newest = false }
                        PickChip(title: "Newest test", on: newest) { newest = true }
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func chips<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr(title)).font(.w(13, .semibold)).foregroundStyle(.wText2).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { content() }.padding(.horizontal, 16) }
        }
    }

    /// Up to two decimals, as a lab prints it: 138, 5.2, 34.55.
    private static func short(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX"))).displayDigits }

    private func head(_ title: String, _ n: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(tr(title)).font(.w(20, .semibold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
            Spacer()
            Text(tr(n == 1 ? "%lld biomarker" : "%lld biomarkers", n)).font(.w(13)).foregroundStyle(.wText2)
        }
        .padding(.top, 10)
    }

    private func card(_ t: Tested) -> some View {
        row(t.marker.name) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(verbatim: Self.short(t.marker.value)).font(.wNum(24, .bold)).monospacedDigit().foregroundStyle(.wText)
                Text(verbatim: t.marker.unit).font(.w(14)).foregroundStyle(.wText2)
                Spacer(minLength: 8)
                MarkerChip(state: t.state, word: t.marker.flag == .low ? "Low" : t.marker.flag == .high ? "High" : nil)
            }
        }
    }

    private func row<V: View>(_ name: String, @ViewBuilder _ value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(verbatim: name).font(.w(16, .semibold)).foregroundStyle(.wText).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.w(14, .medium)).foregroundStyle(.wText2).accessibilityHidden(true)
            }
            value()
        }
        .padding(.horizontal, 14).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A biomarker you have no result for.
struct UntestedMarkerView: View {
    let marker: Biomarker
    @State private var adding = false

    var body: some View {
        let name = tr(marker.name)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(tr(marker.group.title)).font(.w(14, .semibold)).foregroundStyle(.wText2)
                    Text(verbatim: name).font(.w(24, .bold)).foregroundStyle(.wText).accessibilityAddTraits(.isHeader)
                    Text(tr("No result yet")).font(.w(17, .semibold)).foregroundStyle(.wText).padding(.top, 10)
                    Text(tr("Upload a lab report that includes this test, and its value and history show here.")).font(.w(15)).foregroundStyle(.wBody)
                    SolidBar(title: "Upload results") { adding = true }.padding(.top, 8)
                }
                .fixedSize(horizontal: false, vertical: true)
                .healthCard()
                NavigationLink { CoachView(prefill: tr("What does %@ show in a blood test, and when is it worth asking my doctor about it?", name)) } label: {
                    Label(tr("Ask Coach about this"), systemImage: "sparkles").frame(maxWidth: .infinity)
                }
                .buttonStyle(.wSecondary)
            }
            .padding(16)
        }
        .background { CornerGround(color: CornerGround.labs) }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text(tr("Biomarkers")).homeCaps(14) } }
        .sheet(isPresented: $adding) { AddLabSheet() }
    }
}
