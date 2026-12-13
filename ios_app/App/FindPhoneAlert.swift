import Foundation
import AVFoundation
import Combine
import UserNotifications

/// Plays `find-phone.wav` in a loop and posts a Time Sensitive Lock Screen notification
/// when the Galaxy Fit3 triggers Find My Phone (`SapService.findMyDevice` / `0x02`).
@MainActor
final class FindPhoneAlert: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = FindPhoneAlert()

    private static let notificationId = "find_phone_alert"
    private static let categoryId = "FIND_PHONE_CATEGORY"
    private static let foundActionId = "I_FOUND_IT_ACTION"

    @Published private(set) var isRinging: Bool = false

    private var player: AVAudioPlayer?

    private override init() {
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let action = UNNotificationAction(
            identifier: Self.foundActionId,
            title: "I Found It",
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryId,
            actions: [action],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func start() {
        guard !isRinging else { return }
        postLockScreenNotification()

        guard let url = Bundle.main.url(forResource: "find-phone", withExtension: "wav") else {
            Logbook.shared.add("FindPhone: find-phone.wav not found in bundle")
            isRinging = true
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)

            let audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer.numberOfLoops = -1
            audioPlayer.volume = 1.0
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            player = audioPlayer
            isRinging = true
            Logbook.shared.add("FindPhone: ringing started")
        } catch {
            Logbook.shared.add("FindPhone audio error: \(error.localizedDescription)")
            isRinging = true
        }
    }

    func stop() {
        player?.stop()
        player = nil
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [Self.notificationId])
        if isRinging {
            isRinging = false
            Logbook.shared.add("FindPhone: ringing stopped")
        }
    }

    private func postLockScreenNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Find My Phone"
        content.body = "Your Galaxy Fit3 is ringing this iPhone."
        content.categoryIdentifier = Self.categoryId
        content.interruptionLevel = .timeSensitive
        let request = UNNotificationRequest(
            identifier: Self.notificationId,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                Task { @MainActor in
                    Logbook.shared.add("FindPhone notification error: \(error.localizedDescription)")
                }
            }
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if response.actionIdentifier == Self.foundActionId ||
            response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            await MainActor.run {
                BandManager.shared.stopFindPhoneAlert()
                self.stop()
            }
        }
    }
}
