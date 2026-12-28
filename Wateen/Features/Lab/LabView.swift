import SwiftData
import SwiftUI
import WateenCore

/// Lab: the raw data room. Trends, patterns with their evidence, and the data
/// itself. No glow here on purpose.
struct LabView: View {
    enum Segment: String, CaseIterable, Identifiable { case trends = "Trends", patterns = "Patterns", learn = "Learn", scoreboard = "Scores", data = "Data"
        var id: Self { self }
    }

    @State private var segment: Segment = {
        #if DEBUG
        if let s = UITestHook.arg("segment").flatMap(Segment.init(rawValue:)) { return s }
        #endif
        return .trends
    }()
    @Query(sort: \IntakeEntry.date) private var entries: [IntakeEntry]
    @ObservedObject private var insights = BandInsights.shared
    @AppStorage(NewDesign.key) private var newDesign = true

    var body: some View {
        Group {
            if newDesign { NewLabView(entries: entries) } else { bodyCore }
        }
        .featureIntro(.lb)
    }

    @ViewBuilder private var bodyCore: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text("Your raw data, trends and patterns")
                    .font(.w(15)).foregroundStyle(.wText2)

                // WHOOP-style tabs: caps labels, a white underline under the open one.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 22) {
                        ForEach(Segment.allCases) { s in
                            Button { withAnimation(.snappy) { segment = s } } label: {
                                VStack(spacing: 8) {
                                    Text(tr(s.rawValue)).homeCaps(13, color: segment == s ? Palette.textPrimary : Palette.textSecondary)
                                    Capsule().fill(segment == s ? Palette.textPrimary : .clear).frame(height: 2.5)
                                }
                                .fixedSize()
                                .frame(minHeight: 40)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(segment == s ? .isSelected : [])
                        }
                    }
                }
                .padding(.bottom, 6)

                switch segment {
                case .trends: trends
                case .patterns: PatternsSection(entries: entries)
                case .learn: LearnSection()
                case .scoreboard: ScoreboardSection()
                case .data: LabDataSection(entries: entries)
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Lab").homeCaps(15) } }
        .onAppear { insights.refresh() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: CSVExport(entries: entries), preview: SharePreview("Wateen log.csv")) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(tr("Export your log as CSV"))
            }
        }
    }

    // MARK: Trends

    @ViewBuilder private var trends: some View {
        let nights = insights.monthNights
        let hrvs = nights.compactMap(\.rmssd)
        let rhrs = nights.compactMap(\.restingHR)
        let recs = insights.recoveryHistory.map(\.score)
        NavigationLink { TrendsView() } label: {
            HealthLinkRow(title: "All trends", detail: "Every metric by week, month or 6 months, with highlights",
                          symbol: "chart.xyaxis.line", color: Palette.ai, stops: CategoryGradient.ai, value: "")
        }
        .buttonStyle(.plain)
        Card {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                CardTitle(title: "HRV, 30 days", symbol: "waveform.path.ecg", color: Palette.hrv)
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(hrvs.last.map { "\(Int($0.rounded()))".displayDigits } ?? "—").metric(MetricSize.card)
                        .foregroundStyle(hrvs.isEmpty ? Palette.textTertiary : Palette.textPrimary)
                    Text(tr("ms")).font(.w(.caption)).foregroundStyle(.wText2)
                    if let b = insights.baseline.lnRMSSD {
                        Text(tr("usual %lld–%lld", Int(exp(b.mean - b.sd)), Int(exp(b.mean + b.sd)))).font(.w(.caption)).foregroundStyle(.wText2)
                    }
                }
                if hrvs.count >= 2 {
                    HRVMonthChart(nights: nights, baseline: insights.baseline).frame(height: 140)
                    if nights.contains(where: \.isImported) {
                        Text("Grey dots are nights imported from Whoop.").font(.w(.caption2)).foregroundStyle(.wText3)
                    }
                } else {
                    PendingNote(text: "Your HRV line, baseline and normal range appear after the first nights with the band.")
                }
            }
        }
        HStack(spacing: Spacing.s) {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    CardTitle(title: "Resting HR", symbol: "heart.fill", color: Palette.heartRate)
                    Text(rhrs.last.map { "\(Int($0.rounded()))".displayDigits } ?? "—").metric(MetricSize.card)
                        .foregroundStyle(rhrs.isEmpty ? Palette.textTertiary : Palette.textPrimary)
                    Text(rhrs.count >= 2 ? tr("bpm · 30-day avg %lld", Int((rhrs.reduce(0, +) / Double(rhrs.count)).rounded())) : tr("bpm"))
                        .font(.w(.caption)).foregroundStyle(.wText2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    CardTitle(title: "Recovery", symbol: "circle.dashed", color: Palette.recovery)
                    Text(recs.isEmpty ? "—" : Fmt.percent(Double(recs.reduce(0, +)) / Double(recs.count))).metric(MetricSize.card)
                        .foregroundStyle(recs.isEmpty ? Palette.textTertiary : Palette.textPrimary)
                    Text(recs.isEmpty ? tr("30-day average") : tr("30-day average, %lld days", recs.count)).font(.w(.caption)).foregroundStyle(.wText2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// The data itself: the Lab's Data tab, or the new design's Your data page.
struct LabDataSection: View {
    let entries: [IntakeEntry]
    @AppStorage(SettingsKey.caffeineHalfLife) private var halfLife = 5.0
    @ObservedObject private var band = BandHub.ble

    @ViewBuilder var body: some View {
        VStack(spacing: 0) {
            ShareLink(item: CSVExport(entries: entries), preview: SharePreview("Wateen log.csv")) {
                dataRow("Export as CSV", tr("%lld entries", entries.count), symbol: "doc.text")
            }
            Divider().overlay(.wSeparator)
            NavigationLink { BandView() } label: {
                dataRow("Raw band data", rawSize, symbol: "chevron.forward")
            }
            .buttonStyle(.plain)
            Divider().overlay(.wSeparator)
            NavigationLink { ComparisonView() } label: {
                dataRow("Wateen vs Whoop", BandStore.shared.savedImport() == nil ? "Needs a Whoop export" : "Compare", symbol: "chevron.forward")
            }
            .buttonStyle(.plain)
            Divider().overlay(.wSeparator)
            dataRow("Algorithms", tr("Caffeine model v1 · %@ h half-life", Fmt.decimal(halfLife)) + "\n" + tr("Sleep, recovery and strain v1 (open methods, estimates)"), symbol: nil)
            Divider().overlay(.wSeparator)
            dataRow("Band", bandText, symbol: nil)
        }
        .padding(.horizontal, Spacing.m)
        .background(.wSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        Text("Everything stays on this iPhone unless you export it.").font(.w(.caption)).foregroundStyle(.wText3)
    }

    private var rawSize: String {
        let bytes = BandStore.shared.totalBytes
        return bytes == 0 ? tr("None yet") : Fmt.bytes(Int64(bytes))
    }

    private var bandText: String {
        guard band.isPaired else { return tr("Whoop 5.0, not paired") }
        return "Whoop 5.0" + (band.firmware.map { tr(", firmware %@", $0) } ?? "") + (band.phase == .connected ? tr(", connected") : "")
    }

    private func dataRow(_ title: String, _ value: String, symbol: String?) -> some View {
        HStack {
            Text(tr(title)).font(.w(.subheadline)).foregroundStyle(.wText)
            Spacer()
            Text(tr(value)).font(.w(.footnote)).foregroundStyle(.wText2).multilineTextAlignment(.trailing)
            if let symbol { Image(systemName: symbol).foregroundStyle(.wText2).accessibilityHidden(true) }
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

/// Your logs as CSV, generated when shared.
struct CSVExport: Transferable, Sendable {
    let csv: String

    init(entries: [IntakeEntry]) { csv = Self.makeCSV(entries) }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { export in
            Data(export.csv.utf8)
        }
        .suggestedFileName("wateen-log.csv")
    }

    private static func makeCSV(_ entries: [IntakeEntry]) -> String {
        let iso = ISO8601DateFormatter()
        iso.timeZone = .current
        func esc(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        func num(_ d: Double?) -> String { d.map { String(format: "%g", $0) } ?? "" }
        var lines = ["time,kind,label,amount,unit,protein_g,carbs_g,fat_g"]
        for e in entries {
            let unit = e.kind == .caffeine ? "mg" : e.kind == .water ? "ml" : "kcal"
            lines.append([iso.string(from: e.date), e.kindRaw, esc(e.label), num(e.amount), unit,
                          num(e.protein), num(e.carbs), num(e.fat)].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }
}
