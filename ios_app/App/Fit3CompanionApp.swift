import SwiftUI

@main
struct Fit3CompanionApp: App {
    init() {
        // Create the Bluetooth manager immediately so iOS state restoration works
        // even when the app is relaunched in the background.
        _ = BandManager.shared
        _ = BandHealthStore.shared
        _ = HealthKitManager.shared
        _ = SpotifyController.shared
        CallMonitor.shared.start()
        KeepAlive.shared.startIfEnabled()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(BandManager.shared)
                .environmentObject(BandHealthStore.shared)
                .environmentObject(HealthKitManager.shared)
                .environmentObject(SpotifyController.shared)
                .environmentObject(WeatherService.shared)
                .environmentObject(Logbook.shared)
                .onOpenURL { url in
                    SpotifyController.shared.handleOpenURL(url)
                }
        }
    }
}
