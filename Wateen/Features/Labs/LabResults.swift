import Charts
import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import WateenCore

// MARK: - Blood test results: read from a photo or PDF by your own AI, kept on this iPhone.

struct LabMarker: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var value: Double
    var unit: String
    var low: Double?
    var high: Double?

    enum Flag { case low, normal, high, unknown }
    var flag: Flag {
        if let low, value < low { return .low }
        if let high, value > high { return .high }
        return low == nil && high == nil ? .unknown : .normal
    }
    var rangeText: String {
        switch (low, high) {
        case let (l?, h?): return "\(Fmt.decimal(l, 2))–\(Fmt.decimal(h, 2))"
        case let (l?, nil): return "≥ " + Fmt.decimal(l, 2)
        case let (nil, h?): return "≤ " + Fmt.decimal(h, 2)
        default: return "—"
        }
    }
}

struct LabReport: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date
    var lab: String
    var markers: [LabMarker]
}

enum LabStore {
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("labs.json")
    }
    static var reports: [LabReport] {
        get { SafeFile.list(of: LabReport.self, at: url) }
        set {
            let options: Data.WritingOptions = [.atomic, .completeFileProtection]
            // Never over a file that can't be read now (see SafeFile).
            guard SafeFile.listToChange(of: LabReport.self, at: url, options: options) != nil else { return }
            SafeFile.save(newValue.sorted { $0.date > $1.date }, to: url, options: options)
        }
    }

    #if DEBUG
    static func showSample() {
        func m(_ n: String, _ v: Double, _ u: String, _ l: Double?, _ h: Double?) -> LabMarker { LabMarker(name: n, value: v, unit: u, low: l, high: h) }
        reports = [(0, 34.5, 118.0), (120, 24, 138)].map { back, d, ldl in
            LabReport(date: .now.addingTimeInterval(-Double(back) * 86400), lab: "Al Borg", markers: [
                m("Vitamin D (25-OH)", d, "ng/mL", 30, 100), m("LDL cholesterol", ldl, "mg/dL", nil, 116), m("Ferritin", 44, "ng/mL", 15, 150), m("TSH", 2.1, "mIU/L", nil, nil), m("HbA1c", 5.2, "%", 4, 5.6)])
        }
    }
    #endif

    static let instructions = """
    You read medical lab reports (blood tests). Extract every test result you can see.
    Reply with ONLY JSON, no prose, in this shape:
    {"date":"YYYY-MM-DD or null","lab":"lab name or null","results":[{"name":"Vitamin D (25-OH)","value":23.4,"unit":"ng/mL","low":30,"high":100}]}
    Rules: copy the reference range printed by the lab into low/high (null when missing). Use the test's common English name.
    Numbers use Western digits and a dot for decimals. Skip results without a number. Never invent values or ranges.
    """

    static func parse(_ reply: String) -> (date: Date?, lab: String?, markers: [LabMarker])? {
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"),
              let data = String(reply[start...end]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = obj["results"] as? [[String: Any]] else { return nil }
        func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap { Double($0.latinDigits) } }
        let markers = rows.compactMap { r -> LabMarker? in
            guard let name = r["name"] as? String, let value = num(r["value"]) else { return nil }
            return LabMarker(name: name, value: value, unit: r["unit"] as? String ?? "", low: num(r["low"]), high: num(r["high"]))
        }
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return ((obj["date"] as? String).flatMap { f.date(from: $0) }, obj["lab"] as? String, markers)
    }

    /// Every value of one marker across reports, oldest first.
    static func history(_ name: String) -> [(Date, Double)] {
        reports.flatMap { r in r.markers.filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }.map { (r.date, $0.value) } }
            .sorted { $0.0 < $1.0 }
    }
}

/// Lab results, laid out like WHOOP's Advanced Labs (WHOOP-086…088): a ring of ticks with
/// the mark and BIOMARKERS, the Add Lab Results card with a white UPLOAD RESULTS button, your
/// reports, then privacy. Wateen sells no tests, so there's no waitlist card.
struct LabResultsView: View {
    @AppStorage(NewDesign.key) private var newDesign = true
    @State private var reports = LabStore.reports
    @State private var showAdd = false

    var body: some View {
        Group { if newDesign { AnyView(newer) } else { AnyView(earlier) } }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Text("Lab results").homeCaps(newDesign ? 14 : 15) } }
            .sheet(isPresented: $showAdd, onDismiss: { reports = LabStore.reports }) { AddLabSheet() }
    }

    private var newer: some View {
        let states = LabsSummaryView.latest().map(\.state)
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                NewLabsHero(parts: MarkerState.allCases.map { s in (states.filter { $0 == s }.count, s.color) })
                NewLabsAdd { showAdd = true }
                ForEach(reports) { r in report(r) }
                NewLabsPrivacy()
            }
            .padding(.horizontal, 16).padding(.bottom, 40)
        }
        .background { CornerGround(color: CornerGround.labs) }
    }

    private var earlier: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                hero
                addCard
                ForEach(reports) { r in report(r) }
                privacyCard
            }
            .padding(.horizontal, 20).padding(.bottom, 40)
        }
        .background(alignment: .top) {
            LinearGradient(colors: [Color(hex: 0x2E6B52).opacity(0.75), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 420).ignoresSafeArea()
        }
        .whoopPage()
    }

    private var hero: some View {
        ZStack {
            // 72 ticks around the circle, like WHOOP's dial.
            ForEach(0..<72, id: \.self) { i in
                Capsule().fill(Palette.textPrimary.opacity(0.16)).frame(width: 7, height: 24)
                    .offset(y: -128)
                    .rotationEffect(.degrees(Double(i) * 5))
            }
            VStack(spacing: 14) {
                WateenMarkView(size: 54).foregroundStyle(.wText)
                Text("Lab results").homeCaps(17)
                NavigationLink { BiomarkersView() } label: {
                    HStack(spacing: 10) {
                        Text("Biomarkers").homeCaps(13)
                        Image(systemName: "chevron.forward").font(.w(14, .semibold)).foregroundStyle(.wText2)
                            .flipsForRightToLeftLayoutDirection(true)
                    }
                    .padding(.horizontal, 22).frame(minHeight: 48)
                    .background(Palette.textPrimary.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
            }
        }
        .frame(height: 300).frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var addCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Add lab results").font(.w(20, .semibold)).foregroundStyle(.wText)
                    Text("Upload a blood test as a photo or PDF to follow slow, meaningful change in your biomarkers over time. Your AI reads the values and the lab's own ranges.")
                        .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "list.clipboard").font(.w(54, .light)).foregroundStyle(Color(hex: 0x5DE0A0))
                    .padding(.top, 6).accessibilityHidden(true)
            }
            whitePill("Upload results") { showAdd = true }
        }
        .padding(22)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Palette.textPrimary.opacity(0.08), lineWidth: 1))
    }

    private func report(_ r: LabReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(r.date.wLongDate + (r.lab.isEmpty ? "" : " · " + r.lab)).homeCaps(12.5, color: Palette.textSecondary)
                Spacer()
                Menu {
                    Button(tr("Delete"), role: .destructive) {
                        reports.removeAll { $0.id == r.id }; LabStore.reports = reports
                    }
                } label: { Image(systemName: "ellipsis").font(.w(17, .semibold)).frame(width: 44, height: 32) }
                .tint(.wText)
                .accessibilityLabel(tr("More"))
            }
            VStack(spacing: 6) {
                let flagged = r.markers.filter { $0.flag == .low || $0.flag == .high }
                if !flagged.isEmpty {
                    Text(tr("%lld outside the lab's range", flagged.count)).font(.w(14, .semibold))
                        .foregroundStyle(Palette.caution).frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(r.markers.sorted { rank($0) < rank($1) }) { m in
                    NavigationLink { LabMarkerView(marker: m) } label: { MarkerRow(marker: m) }
                        .buttonStyle(.plain)
                }
            }
            .padding(18)
            .background(WCardFill(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your privacy comes first").font(.w(20, .semibold)).foregroundStyle(.wText)
            Text("Reports stay on this iPhone. Only the photo or PDF you add goes to your own AI to be read. Values are the lab's, read by AI, so check them against the report and talk to your doctor about anything flagged.")
                .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
        }
        .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(WCardFill(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func rank(_ m: LabMarker) -> Int { m.flag == .high || m.flag == .low ? 0 : 1 }
}

/// Every marker you've had tested, with its latest value; tap one for its history.
struct BiomarkersView: View {
    @AppStorage(NewDesign.key) private var newDesign = true
    private var latest: [LabMarker] {
        var seen: [String: LabMarker] = [:]
        for r in LabStore.reports.sorted(by: { $0.date > $1.date }) {
            for m in r.markers where seen[m.name.lowercased()] == nil { seen[m.name.lowercased()] = m }
        }
        return seen.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View { Group { if newDesign { AnyView(LabsSummaryView()) } else { AnyView(earlier) } } }

    private var earlier: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                let list = latest
                if list.isEmpty {
                    Text("Upload a lab report and its biomarkers show here.").font(.w(16)).foregroundStyle(.wText2)
                } else {
                    Text(tr(list.count == 1 ? "%lld biomarker" : "%lld biomarkers", list.count)).homeCaps(12.5, color: Palette.textSecondary)
                    VStack(spacing: 6) {
                        ForEach(list) { m in
                            NavigationLink { LabMarkerView(marker: m) } label: { MarkerRow(marker: m) }.buttonStyle(.plain)
                        }
                    }
                    .padding(18)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            .padding(20)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Biomarkers").homeCaps(15) } }
    }
}

struct MarkerRow: View {
    let marker: LabMarker
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(marker.name).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                Text(tr("Range %@", marker.rangeText.displayDigits)).font(.w(.caption)).foregroundStyle(.wText3)
            }
            Spacer()
            Text("\(Fmt.decimal(marker.value, 2)) \(marker.unit)".displayDigits).font(.w(.subheadline, .semibold)).monospacedDigit()
                .foregroundStyle(color)
            if marker.flag == .low || marker.flag == .high {
                Text(tr(marker.flag == .low ? "Low" : "High")).font(.w(.caption2, .bold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(color.opacity(0.15), in: Capsule()).foregroundStyle(color)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
    private var color: Color {
        switch marker.flag { case .low, .high: Palette.caution; case .normal: Palette.recovery; case .unknown: Palette.textPrimary }
    }
}

struct LabMarkerView: View {
    let marker: LabMarker
    @State private var scrub: Date?
    var body: some View {
        let points = LabStore.history(marker.name)
        let picked = nearest(points, to: scrub) { $0.0 }
        Screen(title: marker.name, glow: .coach) {
            Card {
                VStack(alignment: .leading, spacing: Spacing.s) {
                    MarkerRow(marker: marker)
                    if points.count >= 2 {
                        Chart {
                            if let l = marker.low, let h = marker.high {
                                RectangleMark(yStart: .value("low", l), yEnd: .value("high", h)).foregroundStyle(Palette.recovery.opacity(0.12))
                            }
                            ForEach(points, id: \.0) { p in
                                LineMark(x: .value("Date", p.0), y: .value("Value", p.1)).foregroundStyle(Palette.ai)
                                PointMark(x: .value("Date", p.0), y: .value("Value", p.1)).foregroundStyle(Palette.ai)
                            }
                            if let p = picked {
                                ScrubMark(x: p.0, y: p.1, color: Palette.ai, value: Fmt.decimal(p.1, 2) + " " + marker.unit,
                                          detail: Fmt.date(p.0))
                            }
                        }
                        .chartScrub($scrub)
                        .chartXAxis { dateAxis(points.first?.0, points.last?.0) }
                        .chartYAxis { numberAxis() }
                        .padding(.top, 34)
                        .frame(height: 214)
                        .environment(\.layoutDirection, .leftToRight)
                    } else {
                        PendingNote(text: "Add another report with this marker to see how it changes.")
                    }
                }
            }
            NavigationLink { CoachView(prefill: tr("Explain my %@ result: %@ %@ (lab range %@). What could affect it, and what should I ask my doctor?", marker.name, Fmt.decimal(marker.value, 2), marker.unit, marker.rangeText)) } label: {
                Label(tr("Ask Coach about this"), systemImage: "sparkles").frame(maxWidth: .infinity)
            }
            .buttonStyle(.wSecondary)
        }
    }
}

struct AddLabSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var pages: [UIImage] = []
    @State private var showCamera = false
    @State private var showFile = false
    @State private var working = false
    @State private var error: String?
    @State private var draft: LabReport?

    var body: some View {
        NavigationStack {
            Form {
                if let draft = Binding($draft) {
                    Section {
                        WDatePicker("Test date", selection: draft.date, maximum: .now)
                        TextField(tr("Lab"), text: draft.lab)
                    }
                    Section(tr("%lld results found", draft.wrappedValue.markers.count)) {
                        ForEach(draft.markers) { $m in
                            VStack(alignment: .leading) {
                                TextField(tr("Name"), text: $m.name).font(.w(.subheadline, .semibold))
                                HStack {
                                    TextField(tr("Value"), value: $m.value, format: .number).keyboardType(.decimalPad)
                                    TextField(tr("Unit"), text: $m.unit).foregroundStyle(.wText2)
                                    Text(tr("Range %@", m.rangeText.displayDigits)).font(.w(.caption)).foregroundStyle(.wText3)
                                }
                            }
                        }
                        .onDelete { draft.wrappedValue.markers.remove(atOffsets: $0) }
                    }
                } else {
                    Section {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showCamera = true } label: { Label(tr("Take a photo"), systemImage: "camera.fill") }
                        }
                        PhotosPicker(selection: $pick, matching: .images) { Label(tr("Choose a photo"), systemImage: "photo") }
                        Button { showFile = true } label: { Label(tr("Choose a PDF"), systemImage: "doc.richtext") }
                    } footer: {
                        Text(pages.isEmpty ? tr("Photos or the first 4 pages of a PDF go to your AI provider to read the values.")
                                           : tr("%lld pages ready.", pages.count))
                    }
                    if !pages.isEmpty {
                        Section {
                            Button { Task { await read() } } label: {
                                HStack { if working { WateenSpinner(size: 18) }; Text(tr(working ? "Reading…" : "Read results")) }
                            }
                            .disabled(working)
                        }
                    }
                    if let error { Text(tr(error)).foregroundStyle(Palette.alert).font(.w(.footnote)) }
                }
            }
            .navigationTitle(tr("Add lab report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tr("Cancel")) { dismiss() } }
                if let draft {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(tr("Save")) { LabStore.reports = LabStore.reports + [draft]; dismiss() }
                            .disabled(draft.markers.isEmpty)
                    }
                }
            }
            .onChange(of: pick) {
                Task { if let d = try? await pick?.loadTransferable(type: Data.self), let i = UIImage(data: d) { pages = [i] } }
            }
            .fullScreenCover(isPresented: $showCamera) { CameraPicker { pages = [$0] }.ignoresSafeArea() }
            .fileImporter(isPresented: $showFile, allowedContentTypes: [.pdf]) { result in
                guard case let .success(url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                guard let doc = PDFDocument(url: url) else { error = "That PDF couldn't be opened."; return }
                pages = (0..<min(4, doc.pageCount)).compactMap { i in
                    doc.page(at: i).map { p in
                        let box = p.bounds(for: .mediaBox)
                        let scale = 1600 / max(box.width, box.height)
                        return p.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .mediaBox)
                    }
                }
            }
        }
    }

    private func read() async {
        guard let client = AIStore.client else { error = aiErrorText(AIError.notConfigured); return }
        working = true; error = nil
        defer { working = false }
        var report = LabReport(date: .now, lab: "", markers: [])
        do {
            for (i, page) in pages.enumerated() {
                guard let jpeg = Self.jpeg(page) else { continue }
                let reply = try await client.complete(system: LabStore.instructions,
                                                      messages: [AIMessage(role: .user, text: "Page \(i + 1) of a lab report. Extract the results.", image: jpeg)],
                                                      maxTokens: 12000, effort: "low")
                guard let parsed = LabStore.parse(reply.latinDigits) else { continue }
                if let d = parsed.date, i == 0 || report.markers.isEmpty { report.date = d }
                if let l = parsed.lab, report.lab.isEmpty { report.lab = l }
                report.markers += parsed.markers.filter { m in !report.markers.contains { $0.name == m.name } }
            }
            if report.markers.isEmpty { error = "No results could be read. Try a sharper photo." } else { draft = report }
        } catch {
            self.error = aiErrorText(error)
        }
    }

    /// Lab reports have small print: longest side 1600 px.
    static func jpeg(_ image: UIImage) -> Data? {
        let scale = min(1, 1600 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            .jpegData(compressionQuality: 0.8)
    }
}
