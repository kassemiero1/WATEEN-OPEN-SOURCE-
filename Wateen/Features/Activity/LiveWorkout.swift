import Charts
import CoreLocation
import MapKit
import SwiftUI
import WateenCore

/// Records a workout from the band's live heart rate, with an optional GPS route.
@MainActor
final class WorkoutRecorder: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var started: Date?
    @Published private(set) var paused = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var bpm: Int?
    @Published private(set) var hr: [Double] = []
    @Published private(set) var trimp = 0.0
    @Published private(set) var zoneMinutes = [Double](repeating: 0, count: 5)
    @Published private(set) var kcal = 0.0
    @Published private(set) var route: [CLLocationCoordinate2D] = []
    @Published private(set) var distanceKm = 0.0
    @Published var gpsOn = false { didSet { gpsOn ? startGPS() : location.stopUpdatingLocation() } }

    let zones: HeartZones
    private let resting: Double
    private let female: Bool
    private let age: Int
    private let burn: BurnModel
    private var timer: Timer?
    private var tick = 0
    private var last: CLLocation?
    private let location = CLLocationManager()

    override init() {
        let d = UserDefaults.standard
        resting = BandInsights.shared.baseline.effortRestingHR ?? 60
        zones = ZoneSettings.zones(restingHR: resting)
        female = (d.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue
        age = SettingsKey.age
        burn = BurnProfile.model(restingHR: resting, maxHR: zones.maxHR)
        super.init()
        location.delegate = self
        location.activityType = .fitness
        location.desiredAccuracy = kCLLocationAccuracyBest
    }

    var strain: Double { StrainPlanner.strain(trimp: trimp) }
    var zone: Int? { bpm.flatMap { zones.zone(for: Double($0)) } }
    var avgHR: Double? { hr.isEmpty ? nil : hr.reduce(0, +) / Double(hr.count) }

    func start() {
        started = .now
        UIApplication.shared.isIdleTimerDisabled = true
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.step() }
        }
    }

    func togglePause() { paused.toggle(); if paused { location.stopUpdatingLocation() } else if gpsOn { startGPS() } }

    private func step() {
        guard !paused else { return }
        elapsed += 1
        bpm = BandHub.ble.liveBPM
        guard let b = bpm.map(Double.init) else { return }
        let share = max(0, min(1, (b - resting) / max(1, zones.maxHR - resting)))
        trimp += StrainScore.trimpPerMinute(share: share, female: female) / 60
        if let z = zones.zone(for: b) { zoneMinutes[z] += 1 / 60 }
        kcal += (burn.bmrPerMin + burn.activePerMin(hr: b)) / 60
        tick += 1
        if tick % 10 == 0 { hr.append(b) }
        ZoneSettings.noteHighest(b)
    }

    /// Stops and saves. Returns the saved activity.
    @discardableResult
    func finish(type: String?, wear: WearLocation) -> ActivityStore.Manual? {
        timer?.invalidate(); timer = nil
        location.stopUpdatingLocation()
        UIApplication.shared.isIdleTimerDisabled = false
        guard let started, elapsed >= 60 else { return nil }
        var m = ActivityStore.Manual(name: ActivityType.find(type).map { tr($0.name) } ?? tr("Workout"), start: started, minutes: elapsed / 60)
        m.type = type; m.wear = wear
        m.avgHR = avgHR; m.maxHR = hr.max()
        m.strain = hr.isEmpty ? nil : strain
        m.kcal = hr.isEmpty ? nil : kcal.rounded()
        m.zoneMinutes = zoneMinutes; m.hr = hr
        if route.count > 1 { m.route = route.map { [$0.latitude, $0.longitude] }; m.distanceKm = distanceKm }
        ActivityStore.manual.append(m)
        Achievements.shared.refresh()
        return m
    }

    func discard() {
        timer?.invalidate(); timer = nil
        location.stopUpdatingLocation()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func startGPS() {
        if location.authorizationStatus == .notDetermined { location.requestWhenInUseAuthorization() }
        location.startUpdatingLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            for l in locations where l.horizontalAccuracy >= 0 && l.horizontalAccuracy < 30 && !self.paused {
                if let last = self.last { self.distanceKm += l.distance(from: last) / 1000 }
                self.last = l
                self.route.append(l.coordinate)
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            if manager.authorizationStatus == .denied { self.gpsOn = false }
        }
    }

    /// Strain for a past time window from saved band data (manual add).
    static func strainFromBand(start: Date, minutes: Double) -> Double? {
        let records = BandStore.shared.records(from: start, to: start.addingTimeInterval(minutes * 60))
        let epochs = Epoch.build(from: records)
        guard epochs.compactMap(\.bpm).count >= 5 else { return nil }
        let resting = BandInsights.shared.baseline.effortRestingHR ?? 60
        let female = (UserDefaults.standard.string(forKey: SettingsKey.sex) ?? "") == Sex.woman.rawValue
        return StrainScore(epochs: epochs, restingHR: resting, age: SettingsKey.age, female: female,
                           zones: ZoneSettings.zones(restingHR: resting)).strain
    }
}

struct LiveWorkoutView: View {
    @StateObject private var rec = WorkoutRecorder()
    @ObservedObject private var band = BandHub.ble
    /// Live heart rate lives apart from the band; this page shows it beat by beat.
    @ObservedObject private var pulse = BandHub.ble.pulse
    @Environment(\.dismiss) private var dismiss
    @State private var type: String? = "walk"
    @State private var wear = WearLocation.wrist
    @State private var confirmEnd = false
    @State private var saved: ActivityStore.Manual?

    var body: some View {
        NavigationStack {
            Group {
                if let saved {
                    WorkoutDetailView(manual: saved)
                } else if rec.started == nil {
                    setup
                } else {
                    live
                }
            }
            .background(Palette.background)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if saved != nil || rec.started == nil {
                        Button(saved == nil ? tr("Cancel") : tr("Done")) { rec.discard(); dismiss() }
                    }
                }
            }
        }
    }

    private var setup: some View {
        Form {
            Section {
                NavigationLink { ActivityTypePicker(selection: $type) } label: {
                    Label(ActivityType.find(type).map { tr($0.name) } ?? tr("Choose"),
                          systemImage: ActivityType.find(type)?.symbol ?? "figure.mixed.cardio")
                }
                Picker("Band worn on", selection: $wear) {
                    ForEach(WearLocation.allCases) { Text(tr($0.title)).tag($0) }
                }
                if ActivityType.find(type)?.outdoorDistance == true {
                    Toggle("Record route with GPS", isOn: $rec.gpsOn).tint(Palette.activity)
                }
            } footer: {
                Text(tr(band.liveBPM == nil
                     ? "The band isn't sending heart rate right now. You can still start; strain fills in once it connects."
                     : "Keep Wateen open during the workout. Heart rate comes live from the band."))
            }
            Section {
                Button { rec.start() } label: {
                    Text("Start").frame(maxWidth: .infinity)
                }
                .buttonStyle(.wPrimary)
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle(tr("New workout"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var live: some View {
        ScrollView {
            VStack(spacing: Spacing.m) {
                Text(Duration.seconds(rec.elapsed).formatted(.time(pattern: .hourMinuteSecond)).displayDigits)
                    .font(.wNum(56, .bold)).monospacedDigit()
                    .foregroundStyle(.wText)
                    .contentTransition(.numericText())
                HStack(spacing: Spacing.xs) {
                    StatTile(value: rec.bpm.map { Fmt.bpm(Double($0)) }, label: "Heart rate")
                    StatTile(value: Fmt.decimal(rec.strain), label: "Strain")
                    StatTile(value: Fmt.kcal(rec.kcal), label: "Calories")
                }
                if let z = rec.zone {
                    HStack {
                        Circle().fill(ZoneColor.all[z]).frame(width: 10, height: 10)
                        Text(tr("Zone %lld", z + 1)).font(.w(.headline))
                        Spacer()
                        Text(tr("%lld–%lld bpm", Int(rec.zones.lowerBounds[z]), Int(rec.zones.upperBounds[z])))
                            .font(.w(.subheadline)).foregroundStyle(.wText2).monospacedDigit()
                    }
                    .padding(Spacing.m)
                    .background(ZoneColor.all[z].opacity(0.15), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                    .animation(.snappy, value: z)
                }
                if rec.gpsOn {
                    Card {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            LabeledContent(tr("Distance"), value: tr("%@ km", Fmt.decimal(rec.distanceKm, 2)))
                            RouteMap(route: rec.route).frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                HStack(spacing: Spacing.s) {
                    Button { rec.togglePause() } label: {
                        Label(rec.paused ? tr("Resume") : tr("Pause"), systemImage: rec.paused ? "play.fill" : "pause.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.wSecondary)
                    Button { confirmEnd = true } label: {
                        Label(tr("End"), systemImage: "stop.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.wPrimary)
                }
            }
            .padding(Spacing.l)
        }
        .navigationTitle(ActivityType.find(type).map { tr($0.name) } ?? tr("Workout"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(tr("End workout?"), isPresented: $confirmEnd, titleVisibility: .visible) {
            Button(tr("Save workout")) {
                if let m = rec.finish(type: type, wear: wear) { saved = m } else { dismiss() }
            }
            Button(tr("Discard"), role: .destructive) { rec.discard(); dismiss() }
            Button(tr("Keep going"), role: .cancel) {}
        } message: {
            Text(rec.elapsed < 60 ? tr("Workouts under a minute aren't saved.") : "")
        }
    }
}

struct RouteMap: View {
    let route: [CLLocationCoordinate2D]
    var body: some View {
        Map(interactionModes: [.zoom, .pan]) {
            if route.count > 1 { MapPolyline(coordinates: route).stroke(Palette.activity, lineWidth: 4) }
            if let last = route.last { Annotation("", coordinate: last) { Circle().fill(Palette.activity).frame(width: 12, height: 12) } }
        }
        .mapStyle(.standard(elevation: .flat))
    }
}

/// One workout: strain, heart-rate chart, zones, calories and route.
struct WorkoutDetailView: View {
    var manual: ActivityStore.Manual?
    var detected: DetectedWorkout?
    @State private var scrubMinute: Double?

    var body: some View {
        let title = manual?.name ?? detected.map { WorkoutTypeGuess.title(for: $0) } ?? ""
        let start = manual?.start ?? detected?.start ?? .now
        let minutes = manual?.minutes ?? detected?.minutes ?? 0
        let strain = manual?.strain ?? detected?.strain
        let avg = manual?.avgHR ?? detected?.avgHR
        let peak = manual?.maxHR ?? detected?.maxHR
        let series = manual?.hr ?? detectedSeries
        let zones = manual?.zoneMinutes ?? detectedZones
        Screen(title: title, glow: .strain) {
            Text(tr("%@ · %@", start.formatted(date: .abbreviated, time: .shortened), Fmt.duration(minutes: minutes)).displayDigits)
                .font(.w(.footnote, .semibold)).foregroundStyle(.wText2).padding(.top, -Spacing.xs)
            HStack(spacing: Spacing.xs) {
                StatTile(value: strain.map { Fmt.decimal($0) }, label: "Strain")
                StatTile(value: avg.map { Fmt.bpm($0) }, label: "Avg HR")
                StatTile(value: peak.map { Fmt.bpm($0) }, label: "Max HR")
            }
            HStack(spacing: Spacing.xs) {
                StatTile(value: manual?.kcal.map { Fmt.kcal($0) } ?? avg.map { Fmt.kcal(kcal(avg: $0, minutes: minutes)) }, label: "Calories")
                StatTile(value: manual?.distanceKm.map { tr("%@ km", Fmt.decimal($0, 2)) }, label: "Distance")
                StatTile(value: manual?.wear.map { tr($0.title) }, label: "Worn on")
            }
            if !series.isEmpty {
                SectionHeader("Heart rate")
                Card {
                    // A reading every 10 seconds.
                    let pickedIndex = scrubMinute.map { min(series.count - 1, max(0, Int(($0 * 60 / 10).rounded()))) }
                    Chart {
                        ForEach(Array(series.enumerated()), id: \.offset) { i, v in
                            LineMark(x: .value("t", Double(i) * 10 / 60), y: .value("bpm", v))
                                .foregroundStyle(Palette.heartRate).interpolationMethod(.catmullRom)
                        }
                        if let i = pickedIndex {
                            ScrubMark(x: Double(i) * 10 / 60, y: series[i], color: Palette.heartRate, value: Fmt.bpm(series[i]),
                                      detail: start.addingTimeInterval(Double(i) * 10).wTime)
                        }
                    }
                    .chartScrub($scrubMinute)
                    .chartXAxisLabel(tr("minutes"))
                    .frame(height: 160)
                    .environment(\.layoutDirection, .leftToRight)
                }
            }
            if let zones, zones.contains(where: { $0 > 0 }) {
                SectionHeader("Time in zones")
                Card {
                    VStack(spacing: Spacing.xs) {
                        ForEach(0..<5) { i in
                            HStack {
                                Circle().fill(ZoneColor.all[i]).frame(width: 8, height: 8)
                                Text(tr("Zone %lld", i + 1)).font(.w(.subheadline))
                                Spacer()
                                Text(Fmt.minutes(zones[i])).font(.w(.subheadline, .semibold)).monospacedDigit()
                            }
                        }
                    }
                }
            }
            if let r = manual?.route, r.count > 1 {
                SectionHeader("Route")
                RouteMap(route: r.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) })
                    .frame(height: 240).clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                ClaimChip(kind: .estimate)
                Text("Strain and calories are estimated from heart rate (Banister TRIMP and heart-rate reserve).")
                    .font(.w(.caption)).foregroundStyle(.wText3)
            }
        }
    }

    private var detectedEpochs: [Epoch] {
        guard let d = detected else { return [] }
        return Epoch.build(from: BandStore.shared.records(from: d.start, to: d.end))
    }
    private var detectedSeries: [Double] { detectedEpochs.compactMap(\.bpm) }
    private var detectedZones: [Double]? {
        guard detected != nil else { return nil }
        let resting = BandInsights.shared.baseline.effortRestingHR ?? 60
        let z = ZoneSettings.zones(restingHR: resting)
        var m = [Double](repeating: 0, count: 5)
        for e in detectedEpochs { if let b = e.bpm, let i = z.zone(for: b) { m[i] += Epoch.length / 60 } }
        return m
    }
    private func kcal(avg: Double, minutes: Double) -> Double {
        let z = ZoneSettings.zones(restingHR: BandInsights.shared.baseline.effortRestingHR ?? 60)
        let model = BurnProfile.model(restingHR: z.restingHR, maxHR: z.maxHR)
        let epochs = detectedEpochs
        guard let d = detected, epochs.contains(where: { $0.bpm != nil }) else { return model.kcal(avgHR: avg, minutes: minutes) }
        return BurnProfile.kcal(d, epochs: epochs, model: model)
    }
}
