import SwiftUI

@main
struct Fit3CompanionApp: App {
    init() {
        // Create the Bluetooth manager immediately so iOS state restoration works
        // even when the app is relaunched in the background.
        _ = BandManager.shared
        _ = HealthKitManager.shared
        CallMonitor.shared.start()
        KeepAlive.shared.startIfEnabled()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(BandManager.shared)
                .environmentObject(HealthKitManager.shared)
                .environmentObject(Logbook.shared)
        }
    }
}
