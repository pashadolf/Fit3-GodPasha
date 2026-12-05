import Foundation
import AVFoundation
import Combine

/// Plays `find-phone.wav` in a loop when the Galaxy Fit3 triggers Find My Phone (`SapService.find` / `0x1F`).
@MainActor
final class FindPhoneAlert: ObservableObject {
    static let shared = FindPhoneAlert()

    @Published private(set) var isRinging: Bool = false

    private var player: AVAudioPlayer?

    private init() {}

    func start() {
        guard !isRinging else { return }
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
        if isRinging {
            isRinging = false
            Logbook.shared.add("FindPhone: ringing stopped")
        }
    }
}
