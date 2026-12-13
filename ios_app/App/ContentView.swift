import SwiftUI
import Fit3Kit
#if canImport(UIKit)
import UIKit
#endif

struct ContentView: View {
    @EnvironmentObject var band: BandManager
    @EnvironmentObject var bandHealth: BandHealthStore
    @EnvironmentObject var spotify: SpotifyController
    @EnvironmentObject var weather: WeatherService
    @EnvironmentObject var findPhone: FindPhoneAlert

    @State private var showingScanner = false
    @State private var selectedMetric: HealthMetricKind?
    @FocusState private var spotifyFieldFocused: Bool

    private let stepGoal = 7_000
    private let metricColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        TabView {
            homeTab
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }

            SettingsTabView(showingScanner: $showingScanner)
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
        }
        .sheet(isPresented: $showingScanner) { ScannerView() }
        .sheet(item: $selectedMetric) { kind in
            HealthMetricDetailSheet(kind: kind)
        }
    }

    // MARK: - Home Tab

    private var homeTab: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    if findPhone.isRinging {
                        findPhoneBanner
                    }
                    bandHeroCard

                    Button {
                        selectedMetric = .activity
                    } label: {
                        activityCard
                    }
                    .buttonStyle(.plain)

                    metricsGrid

                    Button {
                        selectedMetric = .workouts
                    } label: {
                        lastWorkoutCard
                    }
                    .buttonStyle(.plain)

                    weatherCard
                    musicSpotifyCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Fit3 GodPasha 2")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingScanner = true
                    } label: {
                        Image(systemName: "dot.radiowaves.left.and.right")
                    }
                    .accessibilityLabel("Scan for Galaxy Fit3")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { spotifyFieldFocused = false }
                }
            }
        }
    }

    // MARK: - Find Phone Banner

    private var findPhoneBanner: some View {
        DashboardCard {
            HStack(spacing: 12) {
                Image(systemName: "bell.and.waves.left.and.right.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Color.red)
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Find My Phone Active")
                        .font(.headline)
                    Text("Your Galaxy Fit3 is ringing this iPhone")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("I Found It") {
                    band.stopFindPhoneAlert()
                }
                .buttonStyle(LiquidGlassButtonStyle(tone: .prominent(.red)))
            }
        }
    }

    // MARK: - Band Hero Card

    private var bandHeroCard: some View {
        DashboardCard {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: band.isReady ? [.blue, .indigo] : [.gray.opacity(0.45), .gray.opacity(0.25)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 56, height: 56)
                    Image(systemName: "applewatch.side.right")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(band.bandName ?? "No Galaxy Fit3")
                        .font(.title3.bold())
                    HStack(spacing: 6) {
                        Circle()
                            .fill(band.isReady ? Color.green : Color.orange)
                            .frame(width: 8, height: 8)
                        Text(band.phase.rawValue)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let v = band.softwareVersion {
                        Text("Firmware \(v)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 8) {
                    if let b = band.battery {
                        VStack(alignment: .trailing, spacing: 2) {
                            Label("\(b.percent)%", systemImage: b.charging ? "battery.100.bolt" : batteryIcon(b.percent))
                                .font(.subheadline.bold().monospacedDigit())
                                .foregroundStyle(b.percent <= 15 && !b.charging ? .red : .primary)
                            Text(b.charging ? "Charging" : "Battery")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    spotifyCircleButton
                }
            }

            if !band.lastResult.isEmpty {
                Text(band.lastResult)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                if band.hasSavedBand {
                    Button {
                        band.syncHealth()
                    } label: {
                        Label(bandHealth.isSyncing ? "Syncing…" : "Sync", systemImage: "arrow.triangle.2.circlepath")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tone: .prominent(.blue)))
                    .disabled(!band.isReady || bandHealth.isSyncing)

                    if band.isFindingBand {
                        Button {
                            band.stopFindMyBand()
                        } label: {
                            Label("Cancel Finding", systemImage: "stop.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LiquidGlassButtonStyle(tone: .prominent(.red)))
                    } else {
                        Button {
                            band.findMyBand()
                        } label: {
                            Label("Find Band", systemImage: "speaker.wave.2.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LiquidGlassButtonStyle())
                        .disabled(!band.isReady)
                    }
                } else {
                    Button {
                        showingScanner = true
                    } label: {
                        Label("Find my Galaxy Fit3", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tone: .prominent(.blue)))
                }
            }
        }
    }

    @ViewBuilder
    private var spotifyCircleButton: some View {
        let baseButton = Button {
            if spotify.isConnected {
                spotify.disconnect()
            } else {
                spotify.connect()
            }
        } label: {
            Image("SpotifyLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 28, height: 28)
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(spotify.isConnected ? "Disconnect Spotify" : "Connect Spotify")

        Group {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                baseButton
                    .buttonStyle(.glassProminent)
                    .tint(.green)
                    .buttonBorderShape(.circle)
            } else {
                baseButton
                    .background(
                        Circle().fill(
                            LinearGradient(colors: [.green, .green.opacity(0.84)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                    )
                    .clipShape(Circle())
                    .shadow(color: Color.green.opacity(0.28), radius: 6, x: 0, y: 3)
            }
            #else
            baseButton
                .background(
                    Circle().fill(
                        LinearGradient(colors: [.green, .green.opacity(0.84)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                )
                .clipShape(Circle())
                .shadow(color: Color.green.opacity(0.28), radius: 6, x: 0, y: 3)
            #endif
        }
        .overlay(alignment: .topTrailing) {
            if spotify.isConnected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.white, .green)
                    .offset(x: 2, y: -2)
            }
        }
    }

    // MARK: - Activity Card

    private var activityCard: some View {
        DashboardCard {
            HStack(spacing: 8) {
                Image(systemName: "flame.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                    .frame(width: 28, height: 28)
                    .background(Color.orange.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("Daily Activity")
                    .font(.headline)
                Spacer()
                Button {
                    band.syncHealth(fullSync: true)
                } label: {
                    Text("Full Sync")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(.systemGray5))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!band.isReady || bandHealth.isSyncing)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }

            HStack(spacing: 16) {
                VStack(spacing: 6) {
                    ActivityRingView(
                        progress: Double(bandHealth.todaySteps) / Double(stepGoal),
                        steps: bandHealth.todaySteps
                    )
                    Text(bandHealth.lastSyncDate.map { $0.formatted(date: .omitted, time: .shortened) } ?? "Not synced")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 10) {
                    activityStatRow(
                        icon: "figure.walk",
                        color: .green,
                        label: "Steps",
                        value: "\(bandHealth.todaySteps) / \(stepGoal)"
                    )
                    Divider().opacity(0.5)
                    activityStatRow(
                        icon: "map.fill",
                        color: .blue,
                        label: "Distance",
                        value: String(format: "%.2f km", Double(bandHealth.todayDistanceMeters) / 1000.0)
                    )
                    Divider().opacity(0.5)
                    activityStatRow(
                        icon: "flame.fill",
                        color: .orange,
                        label: "Calories",
                        value: "\(bandHealth.todayCalories) kcal"
                    )
                    Divider().opacity(0.5)
                    activityStatRow(
                        icon: "stairs",
                        color: .teal,
                        label: "Floors",
                        value: "\(bandHealth.todayFloors)"
                    )
                }
            }

            if !bandHealth.syncStatus.isEmpty {
                Text(bandHealth.syncStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func activityStatRow(icon: String, color: Color, label: String, value: String) -> some View {
        HStack {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(color)
                .frame(width: 16)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.bold().monospacedDigit())
        }
    }

    // MARK: - Health Metrics Grid

    private var metricsGrid: some View {
        LazyVGrid(columns: metricColumns, spacing: 12) {
            Button {
                selectedMetric = .heartRate
            } label: {
                MetricTileCard(
                    title: "Heart Rate",
                    icon: "heart.fill",
                    color: .red,
                    value: bandHealth.latestHeartRate.map { "\($0)" } ?? "—",
                    unit: "BPM",
                    subtitle: heartRateSubtitle
                )
            }
            .buttonStyle(.plain)

            Button {
                selectedMetric = .spo2
            } label: {
                MetricTileCard(
                    title: "Blood Oxygen",
                    icon: "lungs.fill",
                    color: .cyan,
                    value: bandHealth.latestSpO2.map { "\($0)" } ?? "—",
                    unit: "%",
                    subtitle: bandHealth.latestSpO2 != nil ? "SpO2 saturation" : "No reading yet"
                )
            }
            .buttonStyle(.plain)

            Button {
                selectedMetric = .stress
            } label: {
                MetricTileCard(
                    title: "Stress",
                    icon: "brain.head.profile",
                    color: .purple,
                    value: bandHealth.latestStress.map { "\($0)" } ?? "—",
                    unit: "/ 100",
                    subtitle: stressSubtitle
                )
            }
            .buttonStyle(.plain)

            Button {
                selectedMetric = .sleep
            } label: {
                MetricTileCard(
                    title: "Sleep",
                    icon: "bed.double.fill",
                    color: .indigo,
                    value: sleepValue,
                    unit: "",
                    subtitle: sleepSubtitle
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var heartRateSubtitle: String {
        if let min = bandHealth.heartRateMin, let max = bandHealth.heartRateMax {
            return "Range \(min)–\(max) BPM"
        }
        if let ts = bandHealth.heartRateTimestamp {
            return ts.formatted(date: .omitted, time: .shortened)
        }
        return "Tap for trends"
    }

    private var stressSubtitle: String {
        guard let s = bandHealth.latestStress else { return "Tap for trends" }
        switch s {
        case ..<30: return "Relaxed"
        case ..<60: return "Moderate"
        case ..<80: return "Elevated"
        default: return "High"
        }
    }

    private var sleepValue: String {
        guard let mins = bandHealth.lastSleepMinutes else { return "—" }
        return "\(mins / 60)h \(mins % 60)m"
    }

    private var sleepSubtitle: String {
        if let deep = bandHealth.lastSleepDeepMinutes, let rem = bandHealth.lastSleepRemMinutes, (deep + rem) > 0 {
            return "Deep \(deep)m · REM \(rem)m"
        }
        return bandHealth.lastSleepMinutes != nil ? "Tap for sleep stages" : "Tap for trends"
    }

    // MARK: - Last Workout Card

    private var lastWorkoutCard: some View {
        DashboardCard {
            CardHeader(
                title: "Workout",
                icon: "figure.run",
                color: .mint,
                trailing: bandHealth.latestWorkout.map { $0.end.formatted(date: .abbreviated, time: .shortened) },
                showChevron: true
            )

            if let workout = bandHealth.latestWorkout {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(workout.name)
                            .font(.title3.bold())
                        Text("ID #\(workout.activityType) · \(workout.durationMinutes) min")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(workout.calories) kcal")
                            .font(.subheadline.bold().monospacedDigit())
                            .foregroundStyle(.orange)
                        if workout.distanceMeters > 0 {
                            Text(String(format: "%.2f km", Double(workout.distanceMeters) / 1000.0))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Text("No workouts synced yet. Tap to view your 30-day workout history.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Weather Card

    private var weatherCard: some View {
        DashboardCard {
            CardHeader(title: "Weather", icon: "cloud.sun.fill", color: .cyan)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(weather.lastWeatherSummary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(weather.lastUpdated.map { "Last updated: \($0.formatted(date: .omitted, time: .shortened))" } ?? "Not updated yet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(weather.isFetching ? "Updating…" : "Sync") {
                    band.syncWeather()
                }
                .buttonStyle(LiquidGlassButtonStyle())
                .disabled(!band.isReady || weather.isFetching)
            }
        }
    }

    // MARK: - Music & Spotify Card

    private var musicSpotifyCard: some View {
        DashboardCard {
            CardHeader(
                title: "Music & Spotify",
                icon: "music.note",
                color: .green,
                trailing: spotify.isConnected ? "Connected" : "Apple Music / Spotify"
            )

            if spotify.isConnected && !spotify.trackTitle.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "waveform")
                        .foregroundStyle(.green)
                    Text("\(spotify.trackTitle) — \(spotify.trackArtist)")
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                }
            }

            TextField("Spotify Dashboard Client ID (32 chars)", text: $spotify.clientID)
                .focused($spotifyFieldFocused)
                .submitLabel(.done)
                .onSubmit { spotifyFieldFocused = false }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .font(.footnote.monospaced())

            HStack {
                if spotify.isConnected {
                    Button("Disconnect Spotify", role: .destructive) {
                        spotify.disconnect()
                    }
                    .buttonStyle(LiquidGlassButtonStyle())
                } else {
                    Button("Connect Spotify") {
                        spotify.connect()
                    }
                    .buttonStyle(LiquidGlassButtonStyle(tone: .prominent(.green)))
                }
                Spacer()
                Text(spotify.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text("Redirect URI: fit3godpasha://spotify-callback · Bundle ID: com.fit3godpasha.v2.app")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func batteryIcon(_ p: Int) -> String {
        switch p {
        case ..<13: return "battery.0"
        case ..<38: return "battery.25"
        case ..<63: return "battery.50"
        case ..<88: return "battery.75"
        default: return "battery.100"
        }
    }
}

struct ScannerView: View {
    @EnvironmentObject var band: BandManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if band.discovered.isEmpty {
                        HStack {
                            ProgressView()
                            Text("Looking for your band…").foregroundStyle(.secondary)
                        }
                    }
                    ForEach(band.discovered) { device in
                        Button {
                            band.choose(device)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(device.name)
                                    Text(device.alreadyConnected ? "Connected to iPhone" : "Signal \(device.rssi) dBm")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                        }
                    }
                } footer: {
                    Text("Before connecting: in iPhone Settings → Bluetooth, tap ⓘ next to the band and "
                         + "choose \"Forget This Device\". Then reset the band (on the band: Settings → General → Reset) "
                         + "so it shows the pairing screen. If iOS asks to pair, accept.")
                }
                Section {
                    Toggle("Show all Bluetooth devices", isOn: $band.showAllDevices)
                        .onChange(of: band.showAllDevices) { _, _ in band.startScan() }
                }
            }
            .navigationTitle("Find band")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Rescan") { band.startScan() } }
            }
            .onAppear { band.startScan() }
            .onDisappear { band.stopScan() }
        }
    }
}

struct WatchFacesView: View {
    @EnvironmentObject var band: BandManager

    var body: some View {
        List {
            Section {
                if band.facesLoading && band.faces.isEmpty {
                    HStack { ProgressView(); Text("Loading…").foregroundStyle(.secondary) }
                }
                ForEach(band.faces, id: \.listId) { face in
                    Button {
                        band.selectWatchFace(face)
                    } label: {
                        HStack(spacing: 12) {
                            WatchFaceThumbnailView(faceId: face.id, wireId: face.wireId, sampler: face.sampler)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(face.label)
                                    .font(.body.weight(face.current ? .semibold : .regular))
                                Text("Color \(face.sampler)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: face.current ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(face.current ? .green : .secondary)
                        }
                    }
                    .disabled(!face.selectable)
                }
            } footer: {
                if let maxFaces = band.maxFaces {
                    Text("Your band supports up to \(maxFaces) watch faces. Only faces already on the band can be selected; installing new faces needs a Bluetooth mode iOS apps can't use.")
                } else {
                    Text("Only faces already on the band can be selected. Installing new faces needs a Bluetooth mode iOS apps can't use.")
                }
            }
            if !band.lastResult.isEmpty {
                Text(band.lastResult).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Watch faces")
        .refreshable { band.loadWatchFaces() }
        .onAppear { band.loadWatchFaces() }
    }
}

private struct WatchFaceThumbnailView: View {
    let faceId: Int
    let wireId: Int
    let sampler: Int

    private var accentColor: Color {
        let palette: [Color] = [.white, .blue, .mint, .green, .yellow, .orange, .red, .pink, .purple, .indigo]
        return palette[max(0, sampler) % palette.count]
    }

    var body: some View {
        Group {
            if let img = loadThumbnail() {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.11, green: 0.13, blue: 0.18), Color(red: 0.05, green: 0.06, blue: 0.09)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    VStack(spacing: 2) {
                        Text("10")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("09")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(accentColor)
                        Capsule()
                            .fill(accentColor.opacity(0.85))
                            .frame(width: 16, height: 3)
                            .padding(.top, 2)
                    }
                }
            }
        }
        .frame(width: 40, height: 62)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.primary.opacity(0.14), lineWidth: 1)
        )
    }

    private func loadThumbnail() -> UIImage? {
        #if canImport(UIKit)
        let candidates = [
            String(format: "wf_%05d_%d", faceId, sampler),
            String(format: "wf_%05d_%d", wireId, sampler),
            String(format: "wf_%05d_0", faceId),
            String(format: "wf_%05d_0", wireId),
        ]
        for name in candidates {
            if let url = Bundle.main.url(forResource: name, withExtension: "png")
                ?? Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "WatchFaces")
                ?? Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Resources/WatchFaces"),
               let data = try? Data(contentsOf: url) {
                return UIImage(data: data)
            }
        }
        #endif
        return nil
    }
}

struct LogView: View {
    @EnvironmentObject var log: Logbook

    var body: some View {
        List(log.lines.reversed()) { line in
            VStack(alignment: .leading, spacing: 2) {
                Text(log.format(line)).font(.caption2).foregroundStyle(.secondary)
                Text(line.text).font(.caption.monospaced()).textSelection(.enabled)
            }
        }
        .listStyle(.plain)
        .navigationTitle("Protocol log")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ShareLink(item: log.fileURL) { Image(systemName: "square.and.arrow.up") }
                Button("Clear") { log.clear() }
            }
        }
    }
}

struct ShortcutsHelpView: View {
    var body: some View {
        List {
            Section("SMS / iMessage → band") {
                step(1, "Open the Shortcuts app → Automation → + → Message.")
                step(2, "Leave Sender and Message Contains empty (= every message). Choose \"Run Immediately\" and turn off \"Notify When Run\". Tap Next.")
                step(3, "New Blank Automation → Add Action → search \"Send to Galaxy Fit3\".")
                step(4, "Title: tap it → Select Variable → Shortcut Input → change it to Sender.")
                step(5, "Message: Shortcut Input → Content. App: Messages. Tap Done.")
            }
            Section("Gmail → band") {
                Text("iOS only runs email automations for Apple's Mail app, not Gmail. "
                     + "We'll set this up in the next step (forward Gmail to an iCloud address that Apple Mail pushes instantly).")
                    .font(.callout)
            }
            Section("Test it") {
                Text("Ask someone to text you, or send yourself an iMessage from another device. "
                     + "Check the Protocol log if nothing shows up.")
                    .font(.callout)
            }
        }
        .navigationTitle("Shortcuts setup")
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.headline).frame(width: 22)
            Text(text).font(.callout)
        }
    }
}
