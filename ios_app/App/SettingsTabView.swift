import SwiftUI
import Fit3Kit

struct SettingsTabView: View {
    @EnvironmentObject var band: BandManager
    @EnvironmentObject var healthKit: HealthKitManager
    @EnvironmentObject var calendar: CalendarService
    @Binding var showingScanner: Bool

    @State private var callsEnabled = CallMonitor.shared.enabled
    @State private var missedCalls = CallMonitor.shared.notifyMissed
    @State private var keepAlive = KeepAlive.shared.enabled

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    if band.hasSavedBand {
                        bandManagementCard
                        bandFeaturesCard
                    } else {
                        pairBandCard
                    }
                    callsBackgroundCard
                    appleHealthCard
                    helpDebugCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Settings")
        }
    }

    private var pairBandCard: some View {
        DashboardCard {
            CardHeader(title: "Galaxy Fit3", icon: "applewatch.side.right", color: .blue)
            Text("Pair your Galaxy Fit3 to unlock Watch Faces, Display & Language controls, Calendar sync, and Remote Camera.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                showingScanner = true
            } label: {
                Label("Find my Galaxy Fit3", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LiquidGlassButtonStyle(tone: .prominent(.blue)))
        }
    }

    private var bandManagementCard: some View {
        DashboardCard {
            CardHeader(
                title: band.bandName ?? "Galaxy Fit3",
                icon: "applewatch.side.right",
                color: .blue,
                trailing: band.phase.rawValue
            )

            NavigationLink {
                WatchFacesView()
            } label: {
                settingsRow(icon: "applewatch.watchface", color: .indigo, title: "Watch Faces")
            }
            .disabled(!band.isReady)

            Divider()

            NavigationLink {
                BandControlsView()
            } label: {
                settingsRow(icon: "slider.horizontal.3", color: .blue, title: "Display, Language & Controls")
            }

            Divider()

            HStack(spacing: 10) {
                Button {
                    showingScanner = true
                } label: {
                    Text("Bands")
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .buttonStyle(LiquidGlassButtonStyle())

                Button {
                    band.reconnect()
                } label: {
                    Text("Reconnect")
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .buttonStyle(LiquidGlassButtonStyle())

                Button(role: .destructive) {
                    band.forgetBand()
                } label: {
                    Text("Forget")
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .buttonStyle(LiquidGlassButtonStyle())
            }
        }
    }

    private var bandFeaturesCard: some View {
        DashboardCard {
            CardHeader(title: "Band Features", icon: "sparkles", color: .teal)

            HStack {
                Label("Calendar sync", systemImage: "calendar")
                Spacer()
                if calendar.isAuthorized {
                    Button("Sync (\(calendar.todayEventCount))") {
                        band.syncCalendar()
                    }
                    .buttonStyle(LiquidGlassButtonStyle())
                    .disabled(!band.isReady)
                } else {
                    Button("Allow Access") {
                        Task {
                            if await calendar.requestAccess(), band.isReady {
                                band.syncCalendar()
                            }
                        }
                    }
                    .buttonStyle(LiquidGlassButtonStyle())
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
                MedicalInfoView()
            } label: {
                settingsRow(icon: "cross.case.fill", color: .red, title: "Emergency Medical Info")
            }

            Divider()

            HStack(spacing: 10) {
                Button("Test Notification") { band.sendTestNotification() }
                    .buttonStyle(LiquidGlassButtonStyle())
                    .frame(maxWidth: .infinity)
                    .disabled(!band.isReady)
                Button("Test Call (10 s)") { band.sendTestCall() }
                    .buttonStyle(LiquidGlassButtonStyle())
                    .frame(maxWidth: .infinity)
                    .disabled(!band.isReady)
            }
        }
        .font(.subheadline)
    }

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
            Text("Plays inaudible audio in the background so iOS delivers call and Find Phone alerts reliably.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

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
                    .buttonStyle(LiquidGlassButtonStyle(tone: .prominent(.pink)))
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

    private var helpDebugCard: some View {
        DashboardCard {
            CardHeader(title: "Help & Debugging", icon: "wrench.and.screwdriver.fill", color: .gray)
            NavigationLink {
                ShortcutsHelpView()
            } label: {
                settingsRow(icon: "message.fill", color: .green, title: "SMS Forwarding (Shortcuts)")
            }
            Divider()
            NavigationLink {
                LogView()
            } label: {
                settingsRow(icon: "doc.text.magnifyingglass", color: .blue, title: "Protocol Log")
            }
        }
    }

    private func settingsRow(icon: String, color: Color, title: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
                .foregroundStyle(.primary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .tint(color)
    }
}
