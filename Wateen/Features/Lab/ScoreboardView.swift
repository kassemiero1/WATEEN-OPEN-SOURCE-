import Charts
import PhotosUI
import SwiftUI
import WateenCore

/// Lab > Scoreboard: every metric, every method version, against Whoop.
struct ScoreboardSection: View {
    /// One group's boards alone, without the keys around them (the new design's How close to WHOOP).
    var only: BakeoffMetric.Group? = nil
    @State private var boards: [MetricBoard] = []
    @State private var running = false
    @State private var importing = false
    @State private var group = BakeoffMetric.Group.recovery
    @State private var lastRun: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if only == nil { keys }
            let shown = boards.filter { $0.metric.group == only ?? group }
            ForEach(shown) { b in
                NavigationLink { MetricBoardView(board: b, onChange: run) } label: { BoardCard(board: b) }
                    .buttonStyle(.plain)
            }
            if only != nil && running && boards.isEmpty { PendingNote(text: "Scoring…") }
            if (only == nil ? boards : shown).isEmpty && !running {
                PendingNote(text: "Nothing to score yet. It fills in once the band has recorded nights and you've imported a Whoop export (Settings > Import from Whoop).")
            }
            if let lastRun {
                Text(tr("Scored %@. Whoop's numbers come from its data export, Apple Health and your screenshots.", lastRun.wTime))
                    .font(.w(.caption)).foregroundStyle(.wText3)
            }
        }
        .task { if boards.isEmpty { run() } }
        .sheet(isPresented: $importing, onDismiss: run) { ScreenshotImportView() }
    }

    /// What it is, the keys and the group picker.
    @ViewBuilder private var keys: some View {
        Text(tr("Each metric is worked out many ways (Wateen's own, published methods and their variations) on the same recorded nights, then checked against Whoop's numbers from your exports. After %lld nights with both, the closest one is used.", MetricBoard.autoPickNights))
            .font(.w(.footnote)).foregroundStyle(.wText2)
            .fixedSize(horizontal: false, vertical: true)

        HStack(spacing: Spacing.s) {
            Button { importing = true } label: {
                Label("Whoop sleep screenshot", systemImage: "photo.badge.plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.wSecondary)
            Button { run() } label: {
                HStack(spacing: 6) {
                    if running { ProgressView() }
                    Text(tr(running ? "Scoring…" : "Score again"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.wSecondary)
            .disabled(running)
        }

        if !boards.isEmpty {
            ShareLink(item: ScoresFile(csv: ScoresExport.csv(boards: boards, inUse: inUseIDs)),
                      preview: SharePreview("Wateen scores.csv")) {
                Label("Share results", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
            }
            .buttonStyle(.wSecondary)
        }

        if !boards.isEmpty { LockRow(onChange: run) }

        Picker("Group", selection: $group) {
            ForEach(BakeoffMetric.Group.allCases, id: \.self) { Text(tr($0.rawValue)).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private var inUseIDs: [BakeoffMetric: String] {
        var out: [BakeoffMetric: String] = [:]
        for b in boards { out[b.metric] = b.inUse(manual: BakeoffStore.manual(b.metric))?.id }
        return out
    }

    private func run() {
        guard !running else { return }
        running = true
        Task.detached(priority: .userInitiated) {
            let b = BakeoffStore.run()
            await MainActor.run { boards = b; running = false; lastRun = .now; BandInsights.shared.refresh() }
        }
    }
}

/// Each metric wears its category colour, as on the approved Lab screen.
extension BakeoffMetric {
    var tint: Color {
        switch self {
        case .recovery, .respiratoryRate, .spo2: Palette.recovery
        case .hrv: Palette.hrv
        case .restingHR, .skinTemp, .dayAvgHR, .dayMaxHR, .workoutAvgHR, .workoutMaxHR, .workoutZones: Palette.heartRate
        case .strain, .calories, .workoutFound, .workoutStrain, .workoutCalories: Palette.activity
        default: Palette.sleep
        }
    }

    var symbol: String {
        switch self {
        case .recovery: "bolt.heart.fill"
        case .hrv: "waveform.path.ecg"
        case .restingHR, .dayAvgHR, .dayMaxHR, .workoutAvgHR, .workoutMaxHR: "heart.fill"
        case .respiratoryRate: "lungs.fill"
        case .skinTemp: "thermometer.medium"
        case .spo2: "drop.fill"
        case .stages: "chart.bar.xaxis"
        case .sleepNeed, .sleepDebt, .sleepPerformance: "bed.double.fill"
        case .strain: "bolt.fill"
        case .calories, .workoutCalories: "flame.fill"
        case .workoutZones: "chart.bar.fill"
        case .workoutFound, .workoutStrain: "figure.run"
        default: "moon.fill"
        }
    }
}

enum BoardFormat {
    static func value(_ v: Double, _ m: BakeoffMetric) -> String {
        switch m {
        case .skinTemp, .respiratoryRate, .strain, .workoutStrain: Fmt.decimal(v, 1)
        default: Fmt.decimal(v, 0)
        }
    }

    static func miss(_ s: VersionScore, _ m: BakeoffMetric) -> String {
        guard let miss = s.miss else { return tr("no pairs yet") }
        if m == .stages {
            var t = tr("%@%% agree", String(format: "%.0f", 100 - miss))
            if let k = s.kappa { t += " · κ " + Fmt.decimal(k, 2) }
            return t
        }
        if m == .workoutZones { return tr("%@ min apart", String(format: "%.0f", miss)) }
        if m == .workoutFound { return tr("%@%% missed", String(format: "%.0f", miss)) }
        var t = plain(miss, m)
        if let b = s.bias, abs(b) >= 0.05 { t += " " + tr(b > 0 ? "(reads high)" : "(reads low)") }
        return t
    }

    /// A miss alone, no bias note.
    static func plain(_ miss: Double, _ m: BakeoffMetric) -> String {
        if m == .stages { return tr("%@%% agree", String(format: "%.0f", 100 - miss)) }
        if m == .workoutZones { return tr("%@ min apart", String(format: "%.0f", miss)) }
        if m == .workoutFound { return tr("%@%% missed", String(format: "%.0f", miss)) }
        let unit = m.unit.isEmpty ? "" : " " + tr(m.unit)
        // The mark keeps the sign before the number in Arabic.
        return (AppLanguage.isArabic ? "\u{200E}" : "") + "±" + value(miss, m) + unit
    }

    /// The honest check on nights that choosing never saw.
    static func test(_ s: VersionScore, _ m: BakeoffMetric) -> String? {
        guard let t = s.testMiss, s.testPairs > 0 else { return nil }
        return tr("Held-out %lld nights: %@", s.testPairs, plain(t, m))
    }
}

struct BoardCard: View {
    let board: MetricBoard

    var body: some View {
        let inUse = board.inUse(manual: BakeoffStore.manual(board.metric))
        Card {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack {
                    CardTitle(title: board.metric.title, symbol: board.metric.symbol, color: board.metric.tint)
                    Spacer()
                    Text(tr("%lld with Whoop", board.whoopNights)).font(.w(.caption)).foregroundStyle(.wText2)
                    Image(systemName: "chevron.forward").font(.w(.caption)).foregroundStyle(.wText3)
                }
                if board.versions.isEmpty {
                    Text("Wateen doesn't measure this yet; Whoop's numbers are kept for later.")
                        .font(.w(.caption)).foregroundStyle(.wText2)
                }
                ForEach(board.top(3, manual: BakeoffStore.manual(board.metric))) { v in
                    HStack(spacing: 6) {
                        Image(systemName: v.info.id == inUse?.id ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(v.info.id == inUse?.id ? board.metric.tint : Palette.textTertiary)
                            .font(.w(.caption))
                        Text(MethodNames.display(v.info.name)).font(.w(.caption, .semibold)).foregroundStyle(.wText)
                        Spacer()
                        Text(BoardFormat.miss(v, board.metric)).font(.w(.caption)).monospacedDigit().foregroundStyle(.wText2)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(versionA11y(v.info.name, inUse: v.info.id == inUse?.id, miss: BoardFormat.miss(v, board.metric), pairs: v.pairs))
                }
                if let v = board.versions.first(where: { $0.info.id == inUse?.id }), let t = BoardFormat.test(v, board.metric) {
                    Text(t).font(.w(.caption2)).foregroundStyle(.wText2)
                }
                if board.versions.count > 3 {
                    Text(tr("%lld versions tested", board.versions.count)).font(.w(.caption2)).foregroundStyle(.wText3)
                }
            }
        }
    }
}

struct MetricBoardView: View {
    let board: MetricBoard
    /// Re-runs the scoreboard so live analytics switch to the new pick at once.
    var onChange: () -> Void = {}
    @State private var manual: String?
    @State private var scrub: Date?

    init(board: MetricBoard, onChange: @escaping () -> Void = {}) {
        self.board = board
        self.onChange = onChange
        _manual = State(initialValue: BakeoffStore.manual(board.metric))
    }

    private var manualOnly: Bool { MetricBoard.manualOnly.contains(board.metric) }

    var body: some View {
        List {
            if !board.versions.isEmpty {
                Section {
                    Picker("Use", selection: Binding(get: { manual ?? "auto" }, set: { v in
                        manual = v == "auto" ? nil : v
                        BakeoffStore.setManual(manual, for: board.metric)
                        onChange()
                    })) {
                        Text(manualOnly ? tr("Automatic (Wateen's own)") : tr("Automatic (closest to Whoop)")).tag("auto")
                        ForEach(board.ranked) { Text(MethodNames.versioned($0.info.name, $0.info.version)).tag($0.info.id) }
                    }
                } footer: {
                    Text(manualOnly
                         ? tr("Automatic keeps Wateen's own, tuned to your Whoop numbers. Pick a version to use it instead.")
                         : (board.winner.map { tr("Closest after %lld nights: %@.", $0.allPairs, MethodNames.display($0.info.name)) }
                            ?? tr("Automatic keeps Wateen's own until one version has %lld nights to compare.", MetricBoard.autoPickNights))
                           + " " + tr("Every 4th night is held out to check the pick, and when versions are within noise the simplest one wins."))
                }
            }
            Section(tr("Versions, closest first (%lld)", board.versions.count)) {
                ForEach(board.ranked) { v in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(MethodNames.versioned(v.info.name, v.info.version)).font(.w(.subheadline, .semibold))
                            Spacer()
                            Text(BoardFormat.miss(v, board.metric)).font(.w(.caption)).monospacedDigit()
                        }
                        Text(tr(v.info.note)).font(.w(.caption)).foregroundStyle(.wText2)
                        Text(tr(v.pairs == 1 ? "%lld night compared" : "%lld nights compared", v.pairs)).font(.w(.caption2)).foregroundStyle(.wText3)
                        if let t = BoardFormat.test(v, board.metric) {
                            Text(t).font(.w(.caption2, .semibold)).foregroundStyle(.wText2)
                        }
                    }
                }
            }
            if board.nights.filter({ $0.reference != nil }).count >= 2 && board.metric != .workoutZones && board.metric != .workoutFound {
                Section("Against Whoop") {
                    chart.frame(height: 200)
                }
            }
            Section(tr(board.metric.group == .workouts ? "Workout by workout" : "Night by night")) {
                ForEach(board.nights) { n in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(n.label.map { "\($0), " } ?? "")
                                + Text(n.day.wFormatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            Spacer()
                            if board.metric != .workoutZones && board.metric != .workoutFound && board.metric != .stages {
                                Text("Whoop " + (n.reference.map { BoardFormat.value($0, board.metric) } ?? "—"))
                                    .foregroundStyle(.wText2)
                            }
                        }
                        .font(.w(.caption, .semibold))
                        ForEach(shown) { v in
                            if let x = n.values[v.info.id] {
                                HStack {
                                    Text(MethodNames.display(v.info.name)).foregroundStyle(.wText2)
                                    Spacer()
                                    Text(BoardFormat.value(x, board.metric)).monospacedDigit()
                                }
                                .font(.w(.caption))
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(tr(board.metric.title))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Night rows and the chart show only the closest few, so a big batch stays readable.
    private var shown: [VersionScore] { board.top(3, manual: manual) }

    private var chart: some View {
        let rows = board.nights.filter { $0.reference != nil }.sorted { $0.day < $1.day }
        let picked = nearest(rows, to: scrub) { $0.day }
        return Chart {
            ForEach(rows) { n in
                LineMark(x: .value("Day", n.day), y: .value("Value", n.reference!), series: .value("Who", "Whoop"))
                    .foregroundStyle(by: .value("Who", "Whoop"))
                    .lineStyle(StrokeStyle(lineWidth: 3))
            }
            ForEach(shown) { v in
                ForEach(rows.filter { $0.values[v.info.id] != nil }) { n in
                    LineMark(x: .value("Day", n.day), y: .value("Value", n.values[v.info.id]!), series: .value("Who", MethodNames.display(v.info.name)))
                        .foregroundStyle(by: .value("Who", MethodNames.display(v.info.name)))
                }
            }
            if let n = picked, let r = n.reference {
                ScrubMark(x: n.day, y: r, value: "Whoop " + BoardFormat.value(r, board.metric)
                              + (shown.first.flatMap { n.values[$0.info.id] }.map { " · " + BoardFormat.value($0, board.metric) } ?? ""),
                          detail: n.day.scrubDay)
            }
        }
        .chartScrub($scrub)
        .chartXAxis { dateAxis(rows.first?.day, rows.last?.day) }
        .chartYAxis { numberAxis() }
        .chartForegroundStyleScale(domain: ["Whoop"] + shown.map { MethodNames.display($0.info.name) },
                                   range: [Palette.textPrimary] + shown.indices.map { i in
                                       [board.metric.tint, Palette.ai, Palette.caution, Palette.textTertiary][i % 4]
                                   })
        .chartLegend(position: .bottom)
    }
}

/// Reads Whoop's sleep stage chart from a screenshot with the person's own AI,
/// then lets them check and correct every segment before saving.
struct ScreenshotImportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var wakeDay = Fmt.calendar.startOfDay(for: .now)
    @State private var segments: [StageSegment] = []
    @State private var working = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    WDatePicker("Night ending", selection: $wakeDay, maximum: Date.now)
                        .onChange(of: wakeDay) { old, new in
                            // Keep already-read segments on the night now chosen.
                            let cal = Fmt.calendar
                            let d = cal.dateComponents([.day], from: cal.startOfDay(for: old), to: cal.startOfDay(for: new)).day ?? 0
                            guard d != 0 else { return }
                            segments = segments.map { seg in
                                var s = seg
                                s.start = cal.date(byAdding: .day, value: d, to: s.start) ?? s.start
                                s.end = cal.date(byAdding: .day, value: d, to: s.end) ?? s.end
                                return s
                            }
                        }
                    PhotosPicker(selection: $pick, matching: .images) {
                        Label(tr(image == nil ? "Choose the screenshot" : "Choose another"), systemImage: "photo")
                    }
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220)
                            .accessibilityLabel("The chosen screenshot")
                    }
                    Button {
                        Task { await read() }
                    } label: {
                        HStack { if working { ProgressView() }; Text(tr(working ? "Reading the chart…" : "Read the stages with AI")) }
                    }
                    .disabled(image == nil || working || AIStore.client == nil)
                } footer: {
                    Text(AIStore.client == nil
                         ? "Connect your AI in Settings first. The image goes only to your own AI provider."
                         : "In the Whoop app, open last night's sleep and screenshot the stage chart with its time axis. The image goes only to your own AI provider.")
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.alert) }
                }
                if !segments.isEmpty {
                    Section {
                        ForEach($segments) { $s in
                            VStack(alignment: .leading) {
                                Picker("Stage", selection: $s.stage) {
                                    ForEach(SleepStage.allCases, id: \.self) { Text(tr($0.title)).tag($0) }
                                }
                                HStack {
                                    DatePicker("From", selection: $s.start, displayedComponents: .hourAndMinute).labelsHidden()
                                    Text("to")
                                    DatePicker("To", selection: $s.end, displayedComponents: .hourAndMinute).labelsHidden()
                                }
                            }
                        }
                        .onDelete { segments.remove(atOffsets: $0) }
                    } header: {
                        Text("Check against the screenshot")
                    } footer: {
                        Text(summary)
                    }
                }
            }
            .navigationTitle("Whoop sleep screenshot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        BakeoffStore.save(ReferenceStages(wakeDay: wakeDay, segments: fixed(), source: "screenshot", checked: true))
                        dismiss()
                    }
                    .disabled(segments.isEmpty)
                }
            }
            .onChange(of: pick) {
                Task {
                    if let data = try? await pick?.loadTransferable(type: Data.self) { image = UIImage(data: data); segments = [] }
                }
            }
        }
    }

    private var summary: String {
        let r = ReferenceStages(wakeDay: wakeDay, segments: fixed(), source: "screenshot")
        return tr("Asleep %@: light %@, deep %@, REM %@. Awake %@.",
                  Fmt.duration(minutes: r.asleepMinutes), Fmt.duration(minutes: r.minutes(.light)),
                  Fmt.duration(minutes: r.minutes(.deep)), Fmt.duration(minutes: r.minutes(.rem)), Fmt.duration(minutes: r.minutes(.awake)))
    }

    /// Time pickers edit only the clock time: keep each end after its start.
    private func fixed() -> [StageSegment] {
        segments.map { s in
            var x = s
            while x.end <= x.start { x.end = x.end.addingTimeInterval(86400) }
            while x.end.timeIntervalSince(x.start) > 86400 { x.end = x.end.addingTimeInterval(-86400) }
            return x
        }
    }

    private func read() async {
        guard let client = AIStore.client, let image, let jpeg = PhotoMealSheet.jpeg(image) else { return }
        working = true; error = nil
        defer { working = false }
        do {
            let reply = try await client.complete(system: ReferenceStages.instructions,
                                                  messages: [AIMessage(role: .user, text: "Read the sleep stages from this chart.", image: jpeg)],
                                                  maxTokens: 12000, effort: "medium")
            guard let r = ReferenceStages.parse(reply.latinDigits, wakeDay: wakeDay) else {
                error = tr("The AI couldn't read a stage chart from that image. Try a clearer screenshot with the time axis.")
                return
            }
            segments = r.segments
        } catch {
            self.error = aiErrorText(error)
        }
    }
}

/// The scoreboard as a CSV file for the share sheet.
struct ScoresFile: Transferable, Sendable {
    let csv: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { file in Data(file.csv.utf8) }
            .suggestedFileName("wateen-scores.csv")
    }
}

/// Lock-in: freezes the picks at the end of the Whoop month.
struct LockRow: View {
    var onChange: () -> Void
    @State private var lockedOn = BakeoffStore.lockedOn

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.s) {
                CardTitle(title: lockedOn == nil ? "Picks update automatically" : "Picks locked in",
                          symbol: lockedOn == nil ? "lock.open" : "lock.fill", color: Palette.ai)
                Text(lockedOn.map { tr("Locked on %@. With no new Whoop numbers to check against, the versions in use stay as they were. Your own picks still apply.", $0.wDate) }
                     ?? tr("They lock in by themselves 3 days after your Whoop membership ends, so they don't drift once there's nothing to check against."))
                    .font(.w(.caption)).foregroundStyle(.wText2)
                    .fixedSize(horizontal: false, vertical: true)
                Button(tr(lockedOn == nil ? "Lock in now" : "Unlock")) {
                    if lockedOn == nil { BakeoffStore.lock(BakeoffStore.choice) } else { BakeoffStore.unlock() }
                    lockedOn = BakeoffStore.lockedOn
                    onChange()
                }
                .buttonStyle(.wSecondary)
            }
        }
    }
}

/// VoiceOver label for one version row (split out to keep type-checking fast).
private func versionA11y(_ name: String, inUse: Bool, miss: String, pairs: Int) -> String {
    var parts = [MethodNames.display(name)]
    if inUse { parts.append(tr("in use")) }
    parts.append(miss)
    parts.append(tr("%lld nights", pairs))
    return parts.joined(separator: "، ")
}
