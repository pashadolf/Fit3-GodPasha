import Foundation
import Fit3Kit
#if os(iOS)
import MediaPlayer
import AVFoundation
import UIKit

/// Bridges Samsung Galaxy Fit3 SAP Service 9 (`music_provider`) to Spotify (when connected via SpotifyController)
/// or iOS Apple Music (`MPMusicPlayerController.systemMusicPlayer`) and system output volume.
@MainActor
final class MusicController {
    static let shared = MusicController()

    private let player = MPMusicPlayerController.systemMusicPlayer
    private var started = false
    private var lastAppId = ""
    private let maxVolumeSteps = 15

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        player.beginGeneratingPlaybackNotifications()
        NotificationCenter.default.addObserver(
            forName: .MPMusicPlayerControllerNowPlayingItemDidChange,
            object: player,
            queue: .main
        ) { _ in
            Task { @MainActor in
                BandManager.shared.pushMusicUpdate()
            }
        }
        NotificationCenter.default.addObserver(
            forName: .MPMusicPlayerControllerPlaybackStateDidChange,
            object: player,
            queue: .main
        ) { _ in
            Task { @MainActor in
                BandManager.shared.pushMusicUpdate()
            }
        }
    }

    func currentState() -> MusicCodec.MediaState {
        if let spotifyState = SpotifyController.shared.currentMediaState() {
            return spotifyState
        }
        let item = player.nowPlayingItem
        let state: UInt8
        switch player.playbackState {
        case .playing, .seekingForward, .seekingBackward:
            state = MusicCodec.playbackPlaying
        case .paused, .interrupted:
            state = MusicCodec.playbackPaused
        default:
            state = MusicCodec.playbackStopped
        }
        let durationMs = Int64((item?.playbackDuration ?? 0) * 1000)
        let positionMs = Int64(max(0, player.currentPlaybackTime) * 1000)
        let title = item?.title ?? ""
        let artist = item?.artist ?? item?.albumArtist ?? ""
        return MusicCodec.MediaState(
            playbackState: state,
            positionMs: positionMs,
            durationMs: durationMs,
            title: title,
            artist: artist,
            appId: "com.apple.Music",
            activeItemId: item.map { Int64(bitPattern: $0.persistentID) } ?? -1
        )
    }

    func currentVolumeStep() -> Int {
        let vol = AVAudioSession.sharedInstance().outputVolume
        return Int(round(vol * Float(maxVolumeSteps)))
    }

    func handleIncoming(_ message: [UInt8], send: @escaping ([UInt8]) -> Void) {
        start()
        SpotifyController.shared.reconnectIfPossible()

        if let remote = MusicCodec.parseRemoteControl(message) {
            if remote.isPressed {
                executeRemote(remote.action)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    let s = self.currentState()
                    send(MusicCodec.playbackStateResponse(s))
                    if remote.action == .next || remote.action == .previous {
                        send(MusicCodec.metadataResponse(s))
                    }
                }
            }
            return
        }

        if let vol = MusicCodec.parseVolumeControl(message) {
            executeVolume(vol)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                send(MusicCodec.volumeInfoResponse(volume: self.currentVolumeStep()))
            }
            return
        }

        guard let reqId = MusicCodec.requestId(message) else { return }
        switch reqId {
        case MusicCodec.reqMediaChanged:
            let wanted = MusicCodec.mediaChangedRequestState(message) ?? 1
            send(MusicCodec.mediaChangedResponse(wantedState: wanted))
            let s = currentState()
            if s.appId != lastAppId {
                lastAppId = s.appId
                send(MusicCodec.appCountChangedResponse(appId: s.appId))
            }
            send(MusicCodec.appInfoResponse(appId: s.appId, title: "Apple Music"))
            send(MusicCodec.metadataResponse(s))
            send(MusicCodec.playbackStateResponse(s))
            send(MusicCodec.volumeInfoResponse(volume: currentVolumeStep()))

        case MusicCodec.reqMetadata:
            send(MusicCodec.metadataResponse(currentState()))

        case MusicCodec.reqPlaybackState:
            send(MusicCodec.playbackStateResponse(currentState()))

        case MusicCodec.reqCapability:
            send(MusicCodec.capabilityResponse(maxVolume: maxVolumeSteps, warningVolume: 10))

        case MusicCodec.reqVolumeInfo:
            send(MusicCodec.volumeInfoResponse(volume: currentVolumeStep()))

        case MusicCodec.reqAppInfo:
            let appId = MusicCodec.requestAppId(message, id: MusicCodec.reqAppInfo) ?? "com.apple.Music"
            send(MusicCodec.appInfoResponse(appId: appId, title: "Apple Music"))

        default:
            break
        }
    }

    private func executeRemote(_ action: MusicCodec.RemoteAction) {
        Logbook.shared.add("Music remote: \(action)")
        if SpotifyController.shared.executeRemote(action) {
            return
        }
        switch action {
        case .playPause:
            if player.playbackState == .playing {
                player.pause()
            } else {
                player.play()
            }
        case .next:
            player.skipToNextItem()
        case .previous:
            player.skipToPreviousItem()
        case .stop:
            player.stop()
        }
    }

    private func executeVolume(_ cmd: MusicCodec.VolumeCommand) {
        let current = AVAudioSession.sharedInstance().outputVolume
        let step: Float = 1.0 / Float(maxVolumeSteps)
        let target: Float
        switch cmd.action {
        case .up:
            target = min(1.0, current + step)
        case .down:
            target = max(0.0, current - step)
        case .set:
            let v = Float(cmd.value ?? currentVolumeStep()) / Float(maxVolumeSteps)
            target = max(0.0, min(1.0, v))
        case .muteOn:
            target = 0.0
        case .muteOff:
            target = 0.5
        }
        setSystemVolume(target)
    }

    private func setSystemVolume(_ value: Float) {
        let volumeView = MPVolumeView()
        if let slider = volumeView.subviews.first(where: { $0 is UISlider }) as? UISlider {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                slider.value = value
            }
        }
    }
}
#else
final class MusicController {
    static let shared = MusicController()
    func start() {}
    func handleIncoming(_ message: [UInt8], send: @escaping ([UInt8]) -> Void) {}
}
#endif
