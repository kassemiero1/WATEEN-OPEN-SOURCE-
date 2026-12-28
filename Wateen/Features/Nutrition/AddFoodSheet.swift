import PhotosUI
import SwiftData
import SwiftUI
import UIKit
import VisionKit
import WateenCore

// MARK: - Add food
//
// One sheet for every way of logging a meal: search (your saved foods plus a
// built-in library of a few hundred everyday foods and drinks, English or
// Arabic, browsable by category), scan a barcode
// (Open Food Facts), describe it in words or snap a photo (your own AI), or
// type the numbers by hand. Everything lands in the same review form.

struct AddFoodSheet: View {
    /// When it was eaten, for a meal added to another time or day; nil is now.
    var at: Date?
    let onLog: (_ name: String, _ kcal: Double, _ protein: Double?, _ carbs: Double?, _ fat: Double?, _ date: Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \SavedFood.lastUsed, order: .reverse) private var saved: [SavedFood]
    @AppStorage(SettingsKey.aiConnected) private var aiConnected = false

    @State private var query = ""
    @State private var route: Route?
    @State private var review: Draft?

    enum Route: String, Identifiable { case scan, describe, photo; var id: String { rawValue } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: Spacing.xs) {
                        tile("Scan", "barcode.viewfinder", Palette.activity) { route = .scan }
                        tile("Describe", "text.bubble.fill", Palette.ai) { route = .describe }
                        tile("Photo", "camera.fill", Palette.sleep) { route = .photo }
                        tile("Manual", "square.and.pencil", Palette.nutrition) { review = timed(Draft()) }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    if !aiConnected {
                        Text("Describe and Photo use your own AI. Connect one in Settings > AI.")
                    }
                }

                let mine = saved.filter { $0.item.matches(query) }
                if !mine.isEmpty {
                    Section("My foods") {
                        ForEach(mine) { food in
                            FoodRow(item: food.item) { review = timed(Draft(item: food.item, savedID: food.persistentModelID)) }
                        }
                        .onDelete { idx in for i in idx { context.delete(mine[i]) } }
                    }
                }
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    // Browse: one section per category.
                    ForEach(FoodLibrary.categories, id: \.self) { category in
                        Section {
                            ForEach(FoodLibrary.all.filter { $0.category == category }) { item in
                                FoodRow(item: item) { review = timed(Draft(item: item, estimate: true)) }
                            }
                        } header: {
                            Text(tr(category))
                        } footer: {
                            if category == FoodLibrary.categories.last {
                                Text("Typical portions. Recipes and brands vary, so treat these as estimates.")
                            }
                        }
                    }
                } else {
                    let library = FoodLibrary.search(query)
                    if !library.isEmpty {
                        Section {
                            ForEach(library) { item in
                                FoodRow(item: item) { review = timed(Draft(item: item, estimate: true)) }
                            }
                        } header: {
                            Text("Foods and drinks")
                        } footer: {
                            Text("Typical portions. Recipes and brands vary, so treat these as estimates.")
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search foods and drinks, e.g. eggs or بيض")
            .navigationTitle("Add food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .sheet(item: $route) { r in
                switch r {
                case .scan: BarcodeLookupSheet { item in route = nil; review = timed(Draft(item: item)) }
                case .describe: DescribeMealSheet { draft in route = nil; review = timed(draft) }
                case .photo: PhotoMealSheet { draft in route = nil; review = timed(draft) }
                }
            }
            .navigationDestination(item: $review) { draft in
                FoodReviewForm(draft: draft) { final, save in
                    onLog(final.name.isEmpty ? "Meal" : final.name, final.kcal, final.protein, final.carbs, final.fat, final.date)
                    // Coffees, teas, colas and energy drinks count toward caffeine too.
                    if let mg = final.caffeine, mg > 0 {
                        IntakeLogger(context: context).logCaffeine(mg, label: final.name, at: final.date)
                    }
                    if save { remember(final) }
                    if let id = draft.savedID, let food = context.model(for: id) as? SavedFood {
                        food.lastUsed = .now; food.uses += 1
                    }
                    dismiss()
                }
            }
        }
    }

    private func timed(_ d: Draft) -> Draft {
        var d = d
        if let at { d.date = at }
        return d
    }

    private func remember(_ d: Draft) {
        let shown = d.name.trimmingCharacters(in: .whitespaces)
        guard !shown.isEmpty else { return }
        // In Arabic the form shows the Arabic name; keep the English one as the
        // name so English mode and English search still work.
        let name = (shown == d.arabicName && !d.englishName.isEmpty) ? d.englishName : shown
        let perServing = FoodItem(name: name, arabicName: d.arabicName, serving: d.serving,
                                  kcal: d.kcal / max(d.servings, 0.25), protein: (d.protein ?? 0) / max(d.servings, 0.25),
                                  carbs: (d.carbs ?? 0) / max(d.servings, 0.25), fat: (d.fat ?? 0) / max(d.servings, 0.25),
                                  barcode: d.barcode, brand: d.brand)
        // Same product: same barcode. Without a barcode: same name, also without one
        // (so two brands' "Fresh Milk" don't replace each other).
        if let existing = saved.first(where: { d.barcode != nil ? $0.barcode == d.barcode : ($0.barcode == nil && $0.name == name) }) {
            context.delete(existing)
        }
        let food = SavedFood(perServing)
        food.uses = 1
        context.insert(food)
    }

    private func tile(_ title: String, _ symbol: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.w(.title3, .semibold)).foregroundStyle(color)
                Text(tr(title)).font(.w(.caption, .semibold)).foregroundStyle(.wText)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(.wSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// What gets reviewed before logging. Totals for the amount eaten.
struct Draft: Hashable, Identifiable {
    var id = UUID()
    var name = ""
    /// The library or saved English name, kept when the form shows Arabic.
    var englishName = ""
    var arabicName: String?
    var serving = "1 serving"
    var servings = 1.0
    var kcal = 0.0
    var protein: Double?
    var carbs: Double?
    var fat: Double?
    var barcode: String?
    var brand: String?
    var arabicServing: String?
    /// Caffeine in mg for the amount eaten (built-in drinks).
    var caffeine: Double?
    var note: String?
    var estimate = false
    var date = Date.now
    var savedID: PersistentIdentifier?
    /// Per-serving base, so changing servings rescales.
    var base: FoodItem?

    init() {}

    init(item: FoodItem, estimate: Bool = false, savedID: PersistentIdentifier? = nil) {
        name = AppLanguage.isArabic ? (item.arabicName ?? item.name) : item.name; englishName = item.name
        arabicName = item.arabicName; serving = item.serving
        kcal = item.kcal; protein = item.protein; carbs = item.carbs; fat = item.fat
        barcode = item.barcode; brand = item.brand
        arabicServing = item.arabicServing; caffeine = item.caffeine
        self.estimate = estimate; self.savedID = savedID; base = item
    }

    /// A logged meal, to change it.
    init(entry e: IntakeEntry) {
        name = e.displayName; englishName = e.label
        kcal = e.amount; protein = e.protein; carbs = e.carbs; fat = e.fat; date = e.date
    }

    init(estimate e: MealEstimate) {
        name = e.name; kcal = e.kcal; protein = e.protein; carbs = e.carbs; fat = e.fat
        note = e.note; estimate = true; serving = "as described"
    }

    /// Scales what's in the form, so numbers the user corrected stay corrected.
    mutating func rescale(to n: Double) {
        let old = servings
        servings = n
        guard let b = base, old > 0 else { return }
        let f = n / old
        kcal = (kcal * f).rounded()
        protein = protein.map { ($0 * f * 10).rounded() / 10 }
        carbs = carbs.map { ($0 * f * 10).rounded() / 10 }
        fat = fat.map { ($0 * f * 10).rounded() / 10 }
        caffeine = b.caffeine.map { ($0 * n).rounded() }
    }

    /// "100 g" or "100 ml" servings (Open Food Facts): pick the amount in grams or ml.
    var per100Unit: String? {
        let m = serving.wholeMatch(of: #/100 ?(g|ml)/#)
        return m.map { String($0.1) }
    }

    /// The serving in the app's language.
    var shownServing: String { FoodItem.shownServing(serving, arabic: arabicServing) }
}

extension FoodItem {
    /// The serving in the app's language: the library's own Arabic when there
    /// is one, otherwise the catalog or a unit swap.
    var shownServing: String { Self.shownServing(serving, arabic: arabicServing) }

    static func shownServing(_ serving: String, arabic: String?) -> String {
        if AppLanguage.isArabic, let arabic { return arabic.displayDigits }
        return Fmt.serving(serving).displayDigits
    }
}

struct FoodRow: View {
    let item: FoodItem
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.s) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        if AppLanguage.isArabic, let ar = item.arabicName {
                            Text(ar.displayDigits).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                        } else {
                            Text(item.name).font(.w(.subheadline, .semibold)).foregroundStyle(.wText)
                            if let ar = item.arabicName { Text(ar.displayDigits).font(.w(.subheadline)).foregroundStyle(.wText2) }
                        }
                    }
                    Text([item.brand, item.shownServing].compactMap { $0 }.joined(separator: " · "))
                        .font(.w(.caption)).foregroundStyle(.wText2)
                }
                Spacer()
                Text(Fmt.number(item.kcal)).font(.w(.subheadline, .bold)).monospacedDigit().foregroundStyle(.wText)
                Text("kcal").font(.w(.caption)).foregroundStyle(.wText3)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Review form

/// Checks typed meal numbers before they reach the log: no negatives and no
/// runaway values (a pasted "-500" would subtract from the day; 19 digits
/// would overflow on display).
enum MealValues {
    static let maxKcal = 20_000.0
    static let maxGrams = 2_000.0
    /// No grouping, so "1,5" isn't read as 15.
    static let format = FloatingPointFormatStyle<Double>.number.grouping(.never)

    static func valid(kcal: Double, _ macros: Double?...) -> Bool {
        guard kcal.isFinite, (0...maxKcal).contains(kcal) else { return false }
        return macros.allSatisfy { m in m.map { $0.isFinite && (0...maxGrams).contains($0) } ?? true }
    }

    static var hint: String { tr("Calories go up to 20,000 and each macro up to 2,000 g, with no negatives.") }
}

struct FoodReviewForm: View {
    @State var draft: Draft
    /// Off when changing a logged meal.
    var offersSave = true
    let onLog: (Draft, _ save: Bool) -> Void
    @State private var save = false

    var body: some View {
        Form {
            Section {
                TextField("What did you eat?", text: $draft.name)
                if draft.base != nil {
                    if let unit = draft.per100Unit {
                        // Per 100 g/ml: choose the amount, 10 at a time (a 330 ml can works).
                        Stepper(value: Binding(get: { (draft.servings * 100).rounded() }, set: { draft.rescale(to: $0 / 100) }), in: 10...2000, step: 10) {
                            LabeledContent(tr("Amount"), value: unit == "ml" ? Fmt.ml(draft.servings * 100) : Fmt.grams(draft.servings * 100))
                        }
                    } else {
                        Stepper(value: Binding(get: { draft.servings }, set: { draft.rescale(to: $0) }), in: 0.5...10, step: 0.5) {
                            LabeledContent("Servings", value: Fmt.decimal(draft.servings, draft.servings == draft.servings.rounded() ? 0 : 1) + " × " + draft.shownServing)
                        }
                    }
                }
                number("Calories", $draft.kcal, unit: "kcal")
                if let mg = draft.caffeine, mg > 0 {
                    LabeledContent(tr("Caffeine"), value: Fmt.mg(mg))
                }
            } footer: {
                if !MealValues.valid(kcal: draft.kcal, draft.protein, draft.carbs, draft.fat) && draft.kcal != 0 {
                    Text(MealValues.hint)
                } else if let note = draft.note { Text(tr(note)) }
                else if draft.estimate { Text("Estimate. Adjust the numbers if you know better.") }
            }
            Section("Macros") {
                optionalNumber("Protein", $draft.protein)
                optionalNumber("Carbs", $draft.carbs)
                optionalNumber("Fat", $draft.fat)
            }
            Section {
                WDatePicker("Time", selection: $draft.date, maximum: Date.now.addingTimeInterval(60), mode: .dateAndTime)
                if offersSave && draft.savedID == nil { Toggle("Save to My foods", isOn: $save) }
            }
        }
        .navigationTitle(tr(draft.estimate ? "Check the estimate" : "Log food"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Log") { onLog(draft, save) }.bold().disabled(draft.kcal <= 0 || !MealValues.valid(kcal: draft.kcal, draft.protein, draft.carbs, draft.fat))
            }
        }
        .onAppear { if draft.barcode != nil && draft.savedID == nil { save = true } }
    }

    private func number(_ title: String, _ value: Binding<Double>, unit: String) -> some View {
        HStack {
            Text(tr(title))
            Spacer()
            TextField("0".displayDigits, value: value, format: MealValues.format).keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing).frame(maxWidth: 100)
            Text(tr(unit)).foregroundStyle(.secondary)
        }
    }

    private func optionalNumber(_ title: String, _ value: Binding<Double?>) -> some View {
        HStack {
            Text(tr(title))
            Spacer()
            TextField("0".displayDigits, value: value, format: MealValues.format).keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing).frame(maxWidth: 100)
            Text(tr("g")).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Barcode

struct BarcodeLookupSheet: View {
    let onFound: (FoodItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var looking = false
    @State private var message: String?
    /// Set when the code isn't in Open Food Facts, to offer logging it by hand.
    @State private var notFound: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    BarcodeScanner { found in
                        guard !looking else { return }
                        code = found
                        Task { await lookup() }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .frame(maxHeight: 340)
                } else {
                    PendingNote(text: "The camera scanner isn't available here. Type the number under the barcode instead.")
                }
                HStack {
                    TextField("Barcode number", text: $code).keyboardType(.numberPad)
                        .padding(.horizontal, Spacing.s).frame(minHeight: 44)
                        .background(.wRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button("Look up") { Task { await lookup() } }
                        .buttonStyle(.wSecondary)
                        .disabled(code.count < 6 || looking)
                }
                if looking { ProgressView(tr("Looking up %@…", code)) }
                if let message { Text(tr(message)).font(.w(.footnote)).foregroundStyle(.wText2).multilineTextAlignment(.center) }
                if let missing = notFound {
                    Button("Enter it by hand") {
                        onFound(FoodItem(name: "", serving: "1 serving", kcal: 0, protein: 0, carbs: 0, fat: 0, barcode: missing))
                    }
                    .buttonStyle(.wSecondary)
                }
                Spacer()
            }
            .padding(Spacing.gutter)
            .background(.wBackground)
            .navigationTitle("Scan a barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func lookup() async {
        guard let url = OpenFoodFacts.productURL(barcode: code) else { message = "That doesn't look like a barcode."; return }
        looking = true; message = nil; notFound = nil
        defer { looking = false }
        var request = URLRequest(url: url)
        request.setValue("Wateen/0.1 (personal iOS app)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            if let item = OpenFoodFacts.parse(data, barcode: code) { onFound(item) }
            else {
                message = "Not in Open Food Facts yet. Enter it by hand and save it to My foods so the next scan finds it."
                notFound = code
            }
        } catch {
            message = "Couldn't reach Open Food Facts. Check the Wi-Fi."
        }
    }
}

/// VisionKit live barcode scanner.
struct BarcodeScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])],
                                           qualityLevel: .balanced, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }
    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var last: String?
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let b) = item, let value = b.payloadStringValue, value != last {
                    last = value
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    onCode(value)
                }
            }
        }
    }
}

// MARK: - AI: describe or photo

struct DescribeMealSheet: View {
    let onEstimate: (Draft) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var working = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. a plate of chicken kabsa and a laban, or نص دجاج مع رز", text: $text, axis: .vertical)
                        .lineLimit(3...6)
                } footer: {
                    Text(tr(error ?? "Your AI estimates calories and macros. English or Arabic both work."))
                        .foregroundStyle(error == nil ? Color.secondary : Palette.alert)
                }
            }
            .navigationTitle("Describe your meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if working { WateenSpinner(size: 18) }
                    else { Button("Estimate") { Task { await run() } }.bold().disabled(text.trimmingCharacters(in: .whitespaces).isEmpty) }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func run() async {
        guard let client = AIStore.client else { error = aiErrorText(AIError.notConfigured); return }
        working = true; error = nil
        defer { working = false }
        do {
            let reply = try await client.complete(system: MealEstimate.instructions + (AppLanguage.isArabic ? "\nWrite \"name\" and \"note\" in simple Modern Standard Arabic (e.g. \"كبسة دجاج ولبن\", \"افترضت طبقًا متوسطًا\"), not dialect." : ""),
                                                  messages: [AIMessage(role: .user, text: text)], maxTokens: 8000, effort: "low")
            guard let e = MealEstimate.parse(reply.latinDigits) else { error = "The AI's answer wasn't readable. Try again."; return }
            onEstimate(Draft(estimate: e))
        } catch {
            self.error = aiErrorText(error)
        }
    }
}

struct PhotoMealSheet: View {
    let onEstimate: (Draft) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pick: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var showCamera = false
    @State private var extra = ""
    @State private var working = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.m) {
                    ZStack {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(.wRaised)
                        if let image {
                            Image(uiImage: image).resizable().scaledToFill()
                                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                        } else {
                            Image(systemName: "fork.knife.circle").font(.w(54)).foregroundStyle(.wText3)
                        }
                    }
                    .frame(height: 260)
                    .clipped()

                    HStack(spacing: Spacing.s) {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button { showCamera = true } label: { Label("Camera", systemImage: "camera.fill").frame(maxWidth: .infinity) }
                                .buttonStyle(.wSecondary)
                        }
                        PhotosPicker(selection: $pick, matching: .images) {
                            Label("Library", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.wSecondary)
                    }
                    TextField("Anything to add? e.g. half portion, no rice", text: $extra)
                        .padding(.horizontal, Spacing.s).frame(minHeight: 44)
                        .background(.wRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button { Task { await run() } } label: {
                        HStack {
                            if working { WateenSpinner(size: 18) }
                            Text(tr(working ? "Estimating…" : "Estimate"))
                        }
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.wPrimary)
                    .disabled(image == nil || working)
                    if let error { Text(tr(error)).font(.w(.footnote)).foregroundStyle(Palette.alert) }
                    Text("The photo goes to your AI provider for this estimate and isn't stored by Wateen.")
                        .font(.w(.caption)).foregroundStyle(.wText3).multilineTextAlignment(.center)
                }
                .padding(Spacing.gutter)
            }
            .background(.wBackground)
            .navigationTitle("Photo of your meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onChange(of: pick) {
                Task {
                    if let data = try? await pick?.loadTransferable(type: Data.self) { image = UIImage(data: data) }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image = $0 }.ignoresSafeArea()
            }
        }
    }

    private func run() async {
        guard let client = AIStore.client else { error = aiErrorText(AIError.notConfigured); return }
        guard let jpeg = image.flatMap({ PhotoMealSheet.jpeg($0) }) else { return }
        working = true; error = nil
        defer { working = false }
        do {
            let prompt = "Estimate this meal." + (extra.isEmpty ? "" : " Note from me: \(extra)")
            let reply = try await client.complete(system: MealEstimate.instructions + (AppLanguage.isArabic ? "\nWrite \"name\" and \"note\" in simple Modern Standard Arabic (e.g. \"كبسة دجاج ولبن\", \"افترضت طبقًا متوسطًا\"), not dialect." : ""),
                                                  messages: [AIMessage(role: .user, text: prompt, image: jpeg)], maxTokens: 8000, effort: "low")
            guard let e = MealEstimate.parse(reply.latinDigits) else { error = "The AI's answer wasn't readable. Try again."; return }
            onEstimate(Draft(estimate: e))
        } catch {
            self.error = aiErrorText(error)
        }
    }

    /// Longest side 1024 px, JPEG 0.7: small enough to send fast on Wi-Fi.
    static func jpeg(_ image: UIImage) -> Data? {
        let maxSide: CGFloat = 1024
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.7)
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
