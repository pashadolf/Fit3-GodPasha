import SwiftUI

struct ContentView: View {
    @EnvironmentObject var band: BandManager
    @EnvironmentObject var bandHealth: BandHealthStore
    @EnvironmentObject var healthKit: HealthKitManager
    @EnvironmentObject var spotify: SpotifyController
    @EnvironmentObject var weather: WeatherService
    @State private var showingScanner = false
    @FocusState private var spotifyFieldFocused: Bool
    @State private var callsEnabled = CallMonitor.shared.enabled
    @State private var missedCalls = CallMonitor.shared.notifyMissed
    @State private var keepAlive = KeepAlive.shared.enabled

    var body: some View {
        NavigationStack {
            List {
                statusSection
                if band.hasSavedBand { actionsSection }
                bandHealthSection
                weatherSection
                spotifySection
                healthSection
                alertsSection
                Section("Help & debugging") {
                    NavigationLink("Set up SMS forwarding (Shortcuts)") { ShortcutsHelpView() }
                    NavigationLink("Protocol log") { LogView() }
                }
            }
            .navigationTitle("Fit3 GodPasha")
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { spotifyFieldFocused = false }
                }
            }
            .sheet(isPresented: $showingScanner) { ScannerView() }
        }
    }

    private var statusSection: some View {
        Section {
            HStack(spacing: 14) {
                Image(systemName: "applewatch.side.right")
                    .font(.system(size: 36))
                    .foregroundStyle(band.isReady ? .green : .secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(band.bandName ?? "No band").font(.headline)
                    Text(band.phase.rawValue).font(.subheadline).foregroundStyle(.secondary)
                    if let v = band.softwareVersion {
                        Text("Firmware \(v)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let b = band.battery {
                    Label("\(b.percent)%", systemImage: b.charging ? "battery.100.bolt" : batteryIcon(b.percent))
                        .font(.subheadline.monospacedDigit())
                }
            }
            .padding(.vertical, 4)
            if !band.lastResult.isEmpty {
                Text(band.lastResult).font(.footnote).foregroundStyle(.secondary)
            }
            Button(band.hasSavedBand ? "Choose a different band" : "Find my Galaxy Fit3") {
                showingScanner = true
            }
        }
    }

    private var actionsSection: some View {
        Section("Band") {
            Button("Send test notification") { band.sendTestNotification() }
                .disabled(!band.isReady)
            Button("Test call alert (rings 10 s)") { band.sendTestCall() }
                .disabled(!band.isReady)
            NavigationLink("Watch faces") { WatchFacesView() }
                .disabled(!band.isReady)
            Button("Sync time") { band.syncTime() }
                .disabled(!band.isReady)
            Button("Refresh battery") { band.requestBattery() }
                .disabled(!band.isReady)
            Button("Find my band") { band.findMyBand() }
                .disabled(!band.isReady)
            Button("Reconnect") { band.reconnect() }
            Button("Forget band", role: .destructive) { band.forgetBand() }
        }
    }

    private var bandHealthSection: some View {
        Section {
            HStack {
                Label("Steps today", systemImage: "figure.walk")
                Spacer()
                Text("\(bandHealth.todaySteps)")
                    .font(.headline.monospacedDigit())
            }
            HStack {
                Label("Distance", systemImage: "map")
                Spacer()
                Text(String(format: "%.2f km", Double(bandHealth.todayDistanceMeters) / 1000.0))
                    .monospacedDigit()
            }
            HStack {
                Label("Calories", systemImage: "flame.fill")
                    .foregroundStyle(.orange)
                Spacer()
                Text("\(bandHealth.todayCalories) kcal")
                    .monospacedDigit()
            }
            HStack {
                Label("Heart rate", systemImage: "heart.fill")
                    .foregroundStyle(.red)
                Spacer()
                Text(bandHealth.latestHeartRate.map { "\($0) BPM" } ?? "—")
                    .monospacedDigit()
            }
            HStack {
                Label("Blood oxygen (SpO2)", systemImage: "lungs.fill")
                    .foregroundStyle(.blue)
                Spacer()
                Text(bandHealth.latestSpO2.map { "\($0)%" } ?? "—")
                    .monospacedDigit()
            }
            HStack {
                Label("Stress", systemImage: "brain.head.profile")
                    .foregroundStyle(.purple)
                Spacer()
                Text(bandHealth.latestStress.map { "\($0) / 100" } ?? "—")
                    .monospacedDigit()
            }
            if let sleepMins = bandHealth.lastSleepMinutes {
                HStack {
                    Label("Sleep", systemImage: "bed.double.fill")
                        .foregroundStyle(.indigo)
                    Spacer()
                    Text("\(sleepMins / 60)h \(sleepMins % 60)m")
                        .monospacedDigit()
                }
            }
            Button(bandHealth.isSyncing ? "Syncing…" : "Sync health from band") {
                band.syncHealth()
            }
            .disabled(!band.isReady || bandHealth.isSyncing)
            Text(bandHealth.syncStatus)
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("Band Health (In-App)")
        } footer: {
            Text("Syncs directly from your Galaxy Fit3 without needing a paid Apple HealthKit certificate.")
        }
    }

    private var weatherSection: some View {
        Section {
            HStack {
                Label("Forecast", systemImage: "cloud.sun.fill")
                    .foregroundStyle(.cyan)
                Spacer()
                Text(weather.lastWeatherSummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Button(weather.isFetching ? "Updating weather…" : "Sync weather to band") {
                band.syncWeather()
            }
            .disabled(!band.isReady || weather.isFetching)
        } header: {
            Text("Weather")
        }
    }

    private var spotifySection: some View {
        Section {
            TextField("Spotify Dashboard Client ID (32 chars)", text: $spotify.clientID)
                .focused($spotifyFieldFocused)
                .submitLabel(.done)
                .onSubmit { spotifyFieldFocused = false }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.footnote.monospaced())
            if spotify.isConnected {
                if !spotify.trackTitle.isEmpty {
                    Text("\(spotify.trackTitle) — \(spotify.trackArtist)")
                        .font(.subheadline)
                }
                Button("Disconnect Spotify", role: .destructive) {
                    spotify.disconnect()
                }
            } else {
                Button("Connect Spotify") {
                    spotify.connect()
                }
            }
            Text(spotify.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("Spotify Control")
        } footer: {
            Text("Create an app at developer.spotify.com/dashboard with Redirect URI fit3godpasha://spotify-callback and Bundle ID com.fit3companion.app, then paste its 32-char Client ID above.")
        }
    }

    private var healthSection: some View {
        Section("Apple Health") {
            HStack {
                Label(healthKit.isAuthorized ? "Connected" : "Not connected",
                      systemImage: healthKit.isAuthorized ? "heart.fill" : "heart")
                    .foregroundStyle(healthKit.isAuthorized ? .red : .secondary)
                Spacer()
                if let lastSync = healthKit.lastSyncDate {
                    Text(lastSync, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if !healthKit.isAuthorized {
                Button("Connect Apple Health") {
                    Task { await healthKit.requestAuthorization() }
                }
            }
            if let error = healthKit.authorizationError {
                Text(error.contains("com.apple.developer.healthkit")
                     ? "Apple Health sync requires a paid Apple Developer account (free SideStore/Sideloadly signing strips HealthKit)."
                     : error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private var alertsSection: some View {
        Section {
            Toggle("Incoming call alerts", isOn: $callsEnabled)
                .onChange(of: callsEnabled) { _, v in CallMonitor.shared.enabled = v }
            Toggle("Missed call alerts", isOn: $missedCalls)
                .onChange(of: missedCalls) { _, v in CallMonitor.shared.notifyMissed = v }
                .disabled(!callsEnabled)
            Toggle("Keep running in background", isOn: $keepAlive)
                .onChange(of: keepAlive) { _, v in KeepAlive.shared.enabled = v }
        } header: {
            Text("Calls")
        } footer: {
            Text("iOS pauses apps in the background, so call alerts only work reliably with "
                 + "\"Keep running in background\" on. It plays inaudible silence and uses a little extra battery. "
                 + "iOS does not let apps see the caller's name.")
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
                }
            } footer: {
                Text("Only faces already on the band can be selected. Installing new faces needs a Bluetooth mode iOS apps can't use.")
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
