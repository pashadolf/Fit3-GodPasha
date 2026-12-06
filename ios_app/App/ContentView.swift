import SwiftUI
import Fit3Kit

struct ContentView: View {
    @EnvironmentObject var band: BandManager
    @EnvironmentObject var bandHealth: BandHealthStore
    @EnvironmentObject var healthKit: HealthKitManager
    @EnvironmentObject var spotify: SpotifyController
    @EnvironmentObject var weather: WeatherService
    @EnvironmentObject var calendar: CalendarService
    @EnvironmentObject var findPhone: FindPhoneAlert

    @State private var showingScanner = false
    @FocusState private var spotifyFieldFocused: Bool
    @State private var callsEnabled = CallMonitor.shared.enabled
    @State private var missedCalls = CallMonitor.shared.notifyMissed
    @State private var keepAlive = KeepAlive.shared.enabled

    private let stepGoal = 10_000
    private let metricColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    if findPhone.isRinging {
                        findPhoneBanner
                    }
                    bandHeroCard
                    activityCard
                    metricsGrid
                    lastWorkoutCard
                    weatherCard
                    musicSpotifyCard
                    if band.hasSavedBand {
                        smartFeaturesCard
                    }
                    callsBackgroundCard
                    appleHealthCard
                    helpDebugCard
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
            .sheet(isPresented: $showingScanner) { ScannerView() }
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
                .buttonStyle(.borderedProminent)
                .tint(.red)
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
                                colors: band.isReady ? [.blue, .indigo] : [.gray.opacity(0.4), .gray.opacity(0.2)],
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
                    .buttonStyle(.borderedProminent)
                    .disabled(!band.isReady || bandHealth.isSyncing)

                    if band.isFindingBand {
                        Button {
                            band.stopFindMyBand()
                        } label: {
                            Label("Cancel Finding", systemImage: "stop.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    } else {
                        Button {
                            band.findMyBand()
                        } label: {
                            Label("Find Band", systemImage: "speaker.wave.2.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(!band.isReady)
                    }
                } else {
                    Button {
                        showingScanner = true
                    } label: {
                        Label("Find my Galaxy Fit3", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    // MARK: - Activity Card

    private var activityCard: some View {
        DashboardCard {
            CardHeader(
                title: "Daily Activity",
                icon: "flame.fill",
                color: .orange,
                trailing: bandHealth.lastSyncDate.map { $0.formatted(date: .omitted, time: .shortened) } ?? "Not synced"
            )

            HStack(spacing: 16) {
                ActivityRingView(
                    progress: Double(bandHealth.todaySteps) / Double(stepGoal),
                    steps: bandHealth.todaySteps
                )

                VStack(alignment: .leading, spacing: 8) {
                    activityStatRow(
                        icon: "figure.walk",
                        color: .green,
                        label: "Steps",
                        value: "\(bandHealth.todaySteps) / \(stepGoal)"
                    )
                    activityStatRow(
                        icon: "map.fill",
                        color: .blue,
                        label: "Distance",
                        value: String(format: "%.2f km", Double(bandHealth.todayDistanceMeters) / 1000.0)
                    )
                    activityStatRow(
                        icon: "flame.fill",
                        color: .orange,
                        label: "Calories",
                        value: "\(bandHealth.todayCalories) kcal"
                    )
                    activityStatRow(
                        icon: "stairs",
                        color: .teal,
                        label: "Floors",
                        value: "\(bandHealth.todayFloors)"
                    )
                }
            }

            HStack {
                Text(bandHealth.syncStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Full Sync") {
                    band.syncHealth(fullSync: true)
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(!band.isReady || bandHealth.isSyncing)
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
            MetricTileCard(
                title: "Heart Rate",
                icon: "heart.fill",
                color: .red,
                value: bandHealth.latestHeartRate.map { "\($0)" } ?? "—",
                unit: "BPM",
                subtitle: heartRateSubtitle
            )

            MetricTileCard(
                title: "Blood Oxygen",
                icon: "lungs.fill",
                color: .cyan,
                value: bandHealth.latestSpO2.map { "\($0)" } ?? "—",
                unit: "%",
                subtitle: bandHealth.latestSpO2 != nil ? "SpO2 saturation" : "No reading yet"
            )

            MetricTileCard(
                title: "Stress",
                icon: "brain.head.profile",
                color: .purple,
                value: bandHealth.latestStress.map { "\($0)" } ?? "—",
                unit: "/ 100",
                subtitle: stressSubtitle
            )

            MetricTileCard(
                title: "Sleep",
                icon: "bed.double.fill",
                color: .indigo,
                value: sleepValue,
                unit: "",
                subtitle: sleepSubtitle
            )
        }
    }

    private var heartRateSubtitle: String {
        if let min = bandHealth.heartRateMin, let max = bandHealth.heartRateMax {
            return "Range \(min)–\(max) BPM"
        }
        if let ts = bandHealth.heartRateTimestamp {
            return ts.formatted(date: .omitted, time: .shortened)
        }
        return "Tap Sync to fetch"
    }

    private var stressSubtitle: String {
        guard let s = bandHealth.latestStress else { return "No reading yet" }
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
        return bandHealth.lastSleepMinutes != nil ? "Last recorded sleep" : "No sleep data yet"
    }

    // MARK: - Last Workout Card

    private var lastWorkoutCard: some View {
        DashboardCard {
            CardHeader(
                title: "Last Workout",
                icon: "figure.run",
                color: .mint,
                trailing: bandHealth.latestWorkout.map { $0.end.formatted(date: .abbreviated, time: .shortened) }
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
                Text("No workouts synced yet. Complete a workout on your Fit3 and tap Sync.")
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
                Text(weather.lastWeatherSummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(weather.isFetching ? "Updating…" : "Sync") {
                    band.syncWeather()
                }
                .buttonStyle(.bordered)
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
                    .buttonStyle(.bordered)
                } else {
                    Button("Connect Spotify") {
                        spotify.connect()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
                Spacer()
                Text(spotify.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text("Redirect URI: fit3godpasha://spotify-callback · Bundle ID: com.fit3godpasha2.app")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Smart Features Card

    private var smartFeaturesCard: some View {
        DashboardCard {
            CardHeader(title: "Band Features", icon: "sparkles", color: .blue)

            VStack(spacing: 10) {
                HStack {
                    Label("Calendar sync", systemImage: "calendar")
                    Spacer()
                    if calendar.isAuthorized {
                        Button("Sync (\(calendar.todayEventCount))") {
                            band.syncCalendar()
                        }
                        .buttonStyle(.bordered)
                        .disabled(!band.isReady)
                    } else {
                        Button("Allow Access") {
                            Task {
                                if await calendar.requestAccess(), band.isReady {
                                    band.syncCalendar()
                                }
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Divider()

                Toggle(isOn: $band.workoutGpsSharingEnabled) {
                    Label("Share phone GPS for workouts", systemImage: "location.fill")
                }

                Divider()

                Toggle(isOn: Binding(
                    get: { band.remoteCameraActive },
                    set: { band.setRemoteCameraActive($0) }
                )) {
                    Label("Remote camera shutter", systemImage: "camera.fill")
                }
                .disabled(!band.isReady)

                Divider()

                NavigationLink {
                    WatchFacesView()
                } label: {
                    HStack {
                        Label("Watch faces", systemImage: "applewatch.watchface")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .disabled(!band.isReady)

                Divider()

                NavigationLink {
                    BandControlsView()
                } label: {
                    HStack {
                        Label("Display & band controls", systemImage: "slider.horizontal.3")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }

                Divider()

                NavigationLink {
                    MedicalInfoView()
                } label: {
                    HStack {
                        Label("Emergency medical info", systemImage: "cross.case.fill")
                            .foregroundStyle(.red)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }

                Divider()

                HStack(spacing: 10) {
                    Button("Test notification") { band.sendTestNotification() }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                        .disabled(!band.isReady)
                    Button("Test call (10 s)") { band.sendTestCall() }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                        .disabled(!band.isReady)
                }
            }
            .font(.subheadline)
        }
    }

    // MARK: - Calls & Background Card

    private var callsBackgroundCard: some View {
        DashboardCard {
            CardHeader(title: "Calls & Background", icon: "phone.fill", color: .purple)
            Toggle("Incoming call alerts", isOn: $callsEnabled)
                .onChange(of: callsEnabled) { _, v in CallMonitor.shared.enabled = v }
            Toggle("Missed call alerts", isOn: $missedCalls)
                .onChange(of: missedCalls) { _, v in CallMonitor.shared.notifyMissed = v }
                .disabled(!callsEnabled)
            Toggle("Keep running in background", isOn: $keepAlive)
                .onChange(of: keepAlive) { _, v in KeepAlive.shared.enabled = v }
            Text("Keep running in background plays inaudible audio so iOS delivers call and Find Phone alerts reliably.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Apple Health Card

    private var appleHealthCard: some View {
        DashboardCard {
            CardHeader(title: "Apple Health", icon: "heart.text.square.fill", color: .pink)
            HStack {
                Label(
                    healthKit.isAuthorized ? "Connected" : "Not connected",
                    systemImage: healthKit.isAuthorized ? "checkmark.circle.fill" : "heart"
                )
                .foregroundStyle(healthKit.isAuthorized ? .green : .secondary)
                Spacer()
                if let lastSync = healthKit.lastSyncDate {
                    Text(lastSync, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if !healthKit.isAuthorized {
                    Button("Connect") {
                        Task { await healthKit.requestAuthorization() }
                    }
                    .buttonStyle(.bordered)
                }
            }
            if let error = healthKit.authorizationError {
                Text(error.contains("com.apple.developer.healthkit")
                     ? "Apple Health sync requires a paid Apple Developer account (free SideStore signing strips HealthKit)."
                     : error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    // MARK: - Help & Debugging Card

    private var helpDebugCard: some View {
        DashboardCard {
            CardHeader(title: "Help & Debugging", icon: "wrench.and.screwdriver.fill", color: .gray)
            NavigationLink {
                ShortcutsHelpView()
            } label: {
                HStack {
                    Label("SMS forwarding (Shortcuts)", systemImage: "message.fill")
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
            }
            Divider()
            NavigationLink {
                LogView()
            } label: {
                HStack {
                    Label("Protocol log", systemImage: "doc.text.magnifyingglass")
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
            }
            if band.hasSavedBand {
                Divider()
                HStack(spacing: 10) {
                    Button("Choose band") { showingScanner = true }
                        .buttonStyle(.bordered)
                    Button("Reconnect") { band.reconnect() }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button("Forget", role: .destructive) { band.forgetBand() }
                        .buttonStyle(.bordered)
                }
            }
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
    private let swatchColors: [Color] = [
        .white, .blue, .mint, .green, .yellow,
        .orange, .red, .pink, .purple, .indigo
    ]

    var body: some View {
        List {
            if let current = band.faces.first(where: { $0.current && $0.selectable }) {
                Section("Accent Color / Style (\(current.label))") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(0..<10, id: \.self) { idx in
                                Button {
                                    band.selectWatchFace(current, colorIndex: idx)
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(swatchColors[idx])
                                            .frame(width: 32, height: 32)
                                            .overlay(
                                                Circle()
                                                    .stroke(Color.primary.opacity(0.2), lineWidth: 1)
                                            )
                                        if current.sampler == idx {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundStyle(idx == 0 ? .black : .white)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Style \(idx)")
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            Section {
                if band.facesLoading && band.faces.isEmpty {
                    HStack { ProgressView(); Text("Loading…").foregroundStyle(.secondary) }
                }
                ForEach(band.faces) { face in
                    Button {
                        band.selectWatchFace(face)
                    } label: {
                        HStack {
                            Image(systemName: face.current ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(face.current ? .green : .secondary)
                            Text(face.label)
                            Spacer()
                            Text("style \(face.sampler)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .disabled(!face.selectable)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if face.selectable && !face.current {
                            Button(role: .destructive) {
                                band.deleteWatchFace(face)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            } footer: {
                Text("Only faces already on the band can be selected. Tap a color swatch to customize the active face's style (0–9), or swipe a non-active slot to remove it.")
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
