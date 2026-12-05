import SwiftUI
#if os(iOS)
import BackgroundTasks
#endif

@main
struct Fit3CompanionApp: App {
    @Environment(\.scenePhase) private var scenePhase
    private static let bgRefreshId = "com.fit3godpasha2.app.refresh"

    init() {
        // Create the Bluetooth manager immediately so iOS state restoration works
        // even when the app is relaunched in the background.
        _ = BandManager.shared
        _ = BandHealthStore.shared
        _ = HealthKitManager.shared
        _ = SpotifyController.shared
        _ = FindPhoneAlert.shared
        _ = CalendarService.shared
        CallMonitor.shared.start()
        KeepAlive.shared.startIfEnabled()
        Self.registerBackgroundRefresh()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(BandManager.shared)
                .environmentObject(BandHealthStore.shared)
                .environmentObject(HealthKitManager.shared)
                .environmentObject(SpotifyController.shared)
                .environmentObject(WeatherService.shared)
                .environmentObject(CalendarService.shared)
                .environmentObject(FindPhoneAlert.shared)
                .environmentObject(Logbook.shared)
                .onOpenURL { url in
                    SpotifyController.shared.handleOpenURL(url)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        SpotifyController.shared.reconnectIfPossible()
                    } else if phase == .background {
                        Self.scheduleBackgroundRefresh()
                    }
                }
        }
    }

    private static func registerBackgroundRefresh() {
        #if os(iOS)
        BGTaskScheduler.shared.register(forTaskWithIdentifier: bgRefreshId, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            scheduleBackgroundRefresh()
            let band = BandManager.shared
            if band.isReady {
                band.syncWeather()
                band.syncHealth()
            }
            refreshTask.expirationHandler = {
                refreshTask.setTaskCompleted(success: false)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                refreshTask.setTaskCompleted(success: true)
            }
        }
        #endif
    }

    private static func scheduleBackgroundRefresh() {
        #if os(iOS)
        let req = BGAppRefreshTaskRequest(identifier: bgRefreshId)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 3600)
        try? BGTaskScheduler.shared.submit(req)
        #endif
    }
}
