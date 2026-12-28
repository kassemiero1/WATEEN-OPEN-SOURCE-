import SwiftUI
import WateenCore

// MARK: - Settings, laid out like WHOOP's (WHOOP-130/131)
//
// SETTINGS with X: ACCOUNT & SETTINGS (My account, Device settings, App settings,
// Privacy settings), SUPPORT (Tutorials, About), then the app version. App settings
// lists WHOOP's rows first, then Wateen's own. There's no Logout: Wateen has no account.

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SettingsHeader(title: "Account & settings")
                VStack(spacing: 10) {
                    SettingsRow(title: "My account", symbol: "person.crop.circle") { SettingsForm(page: .account) }
                    SettingsRow(title: "Device settings", symbol: "applewatch", icon: AnyView(DeviceSettingsIcon(size: 28))) { BandView() }
                    SettingsRow(title: "App settings", symbol: "list.clipboard") { AppSettingsView() }
                    SettingsRow(title: "Privacy settings", symbol: "eye") { PrivacySettingsView() }
                }
                SettingsHeader(title: "Support").padding(.top, 36)
                VStack(spacing: 10) {
                    SettingsRow(title: "Tutorials", symbol: "graduationcap") { TutorialsView() }
                    SettingsRow(title: "About", symbol: "info.circle", icon: AnyView(WateenMarkView(size: 19, ring: false))) { SettingsForm(page: .about) }
                }
                Text(tr("App version: %@ (build %@)", Self.version, Self.build))
                    .homeCaps(12).frame(maxWidth: .infinity).padding(.top, 44)
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Text("Settings").homeCaps(13) }
        }
        // WHOOP: a bare X, no bubble behind it.
        .bareToolbarItem(.cancellationAction) {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.w(19, .regular)) }
                .accessibilityLabel(tr("Close"))
        }
        .tint(.wText)
    }

    static var version: String { (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—") }
    static var build: String { (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—") }
}

struct AppSettingsView: View {
    @AppStorage(SettingsKey.aiConnected) private var aiConnected = false
    @AppStorage(NewDesign.key) private var newDesign = true

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                WToggleRow(title: "New design", isOn: $newDesign, note: "Most of the main pages have it now. Turn it off to go back to the earlier look. Your data stays the same.")
                    .tint(Palette.recoveryHigh).padding(.bottom, 14)
                SettingsRow(title: "Activity settings", detail: "Heart rate zones", symbol: "figure.run") { HeartZonesView() }
                SettingsRow(title: "AI settings", detail: aiConnected ? AIStore.provider.title : "Not connected", symbol: "sparkles") { AISettingsView() }
                SettingsRow(title: "Data export", symbol: "square.and.arrow.up") { DataExportView() }
                SettingsRow(title: "Integrations", detail: "WHOOP, Apple Health, Claude", symbol: "arrow.triangle.2.circlepath") { SettingsForm(page: .integrations) }
                SettingsRow(title: "Journal", symbol: "book.closed") { JournalSettingsView() }
                SettingsRow(title: "Notifications", symbol: "bell") { NotificationsView() }
                SettingsRow(title: "Language preferences", symbol: "globe") { SettingsForm(page: .language) }
                SettingsRow(title: "Hormonal insights", symbol: "calendar") { SettingsForm(page: .hormonal) }
                SettingsRow(title: "Hide metrics", symbol: "eye.slash") { HideMetricsView() }
                SettingsRow(title: "Band alerts", symbol: "waveform") { BandAlertsView() }

                SettingsHeader(title: "More from Wateen").padding(.top, 24)
                SettingsRow(title: "Appearance and Today", symbol: "paintbrush") { SettingsForm(page: .personalise) }
                SettingsRow(title: "Sleep goal and wake times", symbol: "bed.double") { SleepGoalView() }
                SettingsRow(title: "Nutrition goals", symbol: "fork.knife") { SettingsForm(page: .nutrition) }
                SettingsRow(title: "Ramadan and Hijri", symbol: "moon.stars") { SettingsForm(page: .ramadan) }
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("App settings").homeCaps(15) } }
    }
}

/// WHOOP-136: Journal on or off, then Customize journal.
struct JournalSettingsView: View {
    @AppStorage(TodaySection.journalKey) private var hidden = false
    @AppStorage(JournalStore.morningKey) private var morning = true
    @State private var editing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Toggle(isOn: Binding(get: { !hidden }, set: { hidden = !$0 })) { Text("Journal").homeCaps(14) }
                    .tint(Palette.recoveryHigh)
                Text("Track how your habits and choices affect your sleep, recovery and stress. Off hides My Journal from Today; your answers stay.")
                    .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                if !hidden {
                    WToggleRow(title: "Open in the morning", isOn: $morning, note: "Asks about yesterday the first time you open Wateen after you wake up.").padding(.top, 8)
                }
                darkPill("Customize journal") { editing = true }.padding(.top, 12)
            }
            .padding(20)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Journal").homeCaps(15) } }
        .sheet(isPresented: $editing) { HabitPicker() }
    }
}

struct PrivacySettingsView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Your data stays on this iPhone")
                    .font(.w(22, .semibold)).foregroundStyle(.wText)
                Text("Wateen has no account and no server. Your band's data, scores, journal and workouts are worked out and stored on this iPhone. Backups and exports go only where you send them.")
                    .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                Text("When you use Coach, smart log or Generate with AI, the question goes to the AI you connected with your own key, and nothing else.")
                    .font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
                SettingsRow(title: "What Coach remembers", symbol: "brain") { CoachMemoryView() }.padding(.top, 8)
                SettingsRow(title: "AI settings", symbol: "sparkles") { AISettingsView() }
                SettingsRow(title: "Data export", symbol: "square.and.arrow.up") { DataExportView() }
            }
            .padding(20)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Privacy settings").homeCaps(15) } }
    }
}

/// Support > Tutorials: replay the introductions and read the guides.
struct TutorialsView: View {
    @State private var introsReset = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Button { IntroSet.showAgain(); introsReset = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "lightbulb").font(.w(20)).foregroundStyle(.wText2).frame(width: 28).accessibilityHidden(true)
                        Text(tr(introsReset ? "Introductions will show again" : "Show introductions again")).homeCaps(13.5)
                        Spacer()
                    }
                    .padding(.horizontal, 18).frame(minHeight: 56)
                    .background(WCardFill(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(introsReset)
                LearnSection()
            }
            .padding(20)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Tutorials").homeCaps(15) } }
    }
}

struct SettingsHeader: View {
    let title: String
    var body: some View {
        Text(tr(title)).homeCaps(11.5, color: Palette.textSecondary).padding(.bottom, 14).padding(.leading, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// WHOOP's settings row: a filled rounded bar, a line icon and a caps label.
struct SettingsRow<Destination: View>: View {
    let title: String
    var detail: String? = nil
    let symbol: String
    /// Drawn in place of the symbol (Device settings: WHOOP's band with a gear).
    var icon: AnyView? = nil
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink { destination() } label: {
            // WHOOP: rows 56 pt tall, 10 pt apart; the icon 16 pt in, the
            // title at 63 pt, in 12.5 pt capitals.
            HStack(spacing: 19) {
                Group {
                    if let icon { icon.accessibilityHidden(true) } else { Image(systemName: symbol).font(.w(21, .light))
                        // Decorative: without an empty label, test tools still list the symbol's
                        // English name (graduationcap is "Itunes U").
                        .accessibilityLabel(Text(verbatim: "")).accessibilityHidden(true) }
                }
                .foregroundStyle(.wText2)
                .frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr(title)).homeCaps(12.5)
                    if let detail { Text(tr(detail)).font(.w(13)).foregroundStyle(.wText2) }
                }
                Spacer()
            }
            .padding(.horizontal, 16).frame(minHeight: 56)
            .background(Color(light: 0xF0F1F3, dark: 0x2E3237), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// WHOOP's Device settings icon: the band seen from the side, at an angle (the wide front
/// of the strap with the clasp, the back of the loop curving away) and a solid gear at the
/// bottom right. Traced from WHOOP's settings list on a 24 x 24 grid.
struct DeviceSettingsIcon: View {
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            BandSideGlyph().stroke(style: StrokeStyle(lineWidth: size * 0.052, lineCap: .round, lineJoin: .round))
            GearGlyph().fill(style: FillStyle(eoFill: true))
        }
        .frame(width: size, height: size)
    }
}

/// The band from the side, for DeviceSettingsIcon (24 x 24 grid).
struct BandSideGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24, sy = rect.height / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy) }
        var path = Path()
        // The front of the strap: outer edge, top edge running into the back of the loop.
        path.move(to: p(5.3, 19.4))
        path.addCurve(to: p(5.3, 4.2), control1: p(3.6, 13.5), control2: p(3.9, 6.5))
        path.addCurve(to: p(11.8, 4.3), control1: p(7, 4.1), control2: p(10, 4.1))
        path.addCurve(to: p(13.9, 12.4), control1: p(13.4, 4.6), control2: p(14.2, 8))
        // Inner edge of the front, and its bottom.
        path.move(to: p(10.6, 4.6))
        path.addCurve(to: p(10.4, 19.4), control1: p(9.2, 7.5), control2: p(8.6, 13))
        path.addLine(to: p(5.3, 19.4))
        // The clasp: two edges and the slot between them.
        path.move(to: p(4.3, 13.6)); path.addLine(to: p(9.0, 13.6))
        path.move(to: p(4.5, 16.0)); path.addLine(to: p(9.4, 16.0))
        path.move(to: p(5.6, 14.8)); path.addLine(to: p(8.0, 14.8))
        return path
    }
}

/// A six-tooth gear with a round hole (fill even-odd), at the bottom right of a 24 x 24 grid.
struct GearGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24, sy = rect.height / 24
        let cx = 16.3, cy = 17.4, outer = 4.3, root = 3.1, hole = 1.25
        func p(_ r: Double, _ a: Double) -> CGPoint {
            CGPoint(x: rect.minX + (cx + r * cos(a)) * sx, y: rect.minY + (cy + r * sin(a)) * sy)
        }
        var path = Path()
        var first = true
        for i in 0..<6 {
            let a = Double(i) * .pi / 3 - .pi / 2
            for (d, r) in [(-22.0, root), (-12.0, outer), (12.0, outer), (22.0, root)] {
                let pt = p(r, a + d * .pi / 180)
                if first { path.move(to: pt); first = false } else { path.addLine(to: pt) }
            }
        }
        path.closeSubpath()
        path.addEllipse(in: CGRect(x: rect.minX + (cx - hole) * sx, y: rect.minY + (cy - hole) * sy,
                                   width: 2 * hole * sx, height: 2 * hole * sy))
        return path
    }
}
