import SwiftUI

/// Lab > Learn: every explainer in one searchable list, grouped by topic.
struct LearnSection: View {
    @State private var query = ""

    private let groups: [(title: String, items: [MetricID])] = [
        ("Recovery and heart", [.recovery, .hrv, .restingHR, .respiratoryRate, .skinTemp, .vitals, .stress, .breathing]),
        ("Sleep", [.sleep, .sleepStages, .sleepScore, .sleepNeed, .naps, .sleepGoal, .alarm]),
        ("Training", [.strain, .strainTarget, .zones, .activities, .calories, .steps, .vo2max, .longevity]),
        ("Habits and food", [.nutrition, .hydration, .caffeine, .journal, .patterns, .achievements, .ramadan]),
        ("Women's health", [.cycle]),
        ("Coach, labs and limits", [.coach, .labs, .limits]),
    ]

    @FocusState private var searching: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.wText3).accessibilityHidden(true)
                TextField(tr("Search topics"), text: $query)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .focused($searching)
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            Spacer()
                            Button(tr("Done")) { searching = false }
                        }
                    }
            }
            .padding(Spacing.s)
            .background(.wSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text("Short explanations of every number in Wateen, the science behind it with sources, and how sure that science is.")
                .font(.w(.footnote)).foregroundStyle(.wText2)

            if query.isEmpty || tr("Strain and recovery").lowercased().contains(query.lowercased()) || "strain and recovery".contains(query.lowercased()) {
                StrainRecoveryGuideLink()
            }

            ForEach(groups, id: \.title) { g in
                let items = g.items.filter(matches)
                if !items.isEmpty {
                    SectionHeader(g.title)
                    VStack(spacing: 0) {
                        ForEach(items) { id in LearnRow(id: id) }
                    }
                    .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { searching = false }
    }

    private func matches(_ id: MetricID) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return true }
        let i = MetricInfo.of(id)
        return [i.title, i.line, i.science].contains { tr($0).lowercased().contains(q) || $0.lowercased().contains(q) }
    }
}

struct LearnRow: View {
    let id: MetricID
    @State private var open = false

    var body: some View {
        let info = MetricInfo.of(id)
        Button { open = true } label: {
            HStack(spacing: Spacing.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr(info.title)).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                    Text(tr(info.line)).font(.w(.caption)).foregroundStyle(.wText2).lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.forward").font(.w(.footnote, .semibold)).foregroundStyle(.wText3)
            }
            .padding(Spacing.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $open) {
            MetricInfoSheet(id: id).presentationDragIndicator(.visible)
        }
    }
}
