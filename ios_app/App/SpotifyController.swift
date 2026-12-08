import Foundation
import Fit3Kit
#if os(iOS) && canImport(SpotifyiOS)
import SpotifyiOS

/// Connects to the installed Spotify iOS app via SPTAppRemote so the Galaxy Fit3
/// music widget can view track metadata and control Spotify playback.
@MainActor
final class SpotifyController: NSObject, ObservableObject {
    static let shared = SpotifyController()

    static let redirectURI = URL(string: "fit3godpasha://spotify-callback")!

    @Published var clientID: String {
        didSet { UserDefaults.standard.set(clientID.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "spotify.clientId") }
    }
    @Published private(set) var isConnected: Bool = false
    @Published private(set) var isConnecting: Bool = false
    @Published private(set) var statusText: String = "Not connected"
    @Published private(set) var trackTitle: String = ""
    @Published private(set) var trackArtist: String = ""
    @Published private(set) var isPaused: Bool = true
    @Published private(set) var durationMs: Int64 = 0
    @Published private(set) var positionMs: Int64 = 0

    private var appRemote: SPTAppRemote?
    private var accessToken: String? {
        get { UserDefaults.standard.string(forKey: "spotify.accessToken") }
        set { UserDefaults.standard.set(newValue, forKey: "spotify.accessToken") }
    }
    private var userDisconnected = false
    private var lastReconnectAttempt: Date = .distantPast
    private var reconnectTimeoutWorkItem: DispatchWorkItem?
    private var pendingAction: (action: MusicCodec.RemoteAction, createdAt: Date)?

    private override init() {
        self.clientID = UserDefaults.standard.string(forKey: "spotify.clientId") ?? ""
        super.init()
    }

    var hasClientID: Bool {
        let trimmed = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count >= 24 && !trimmed.hasPrefix("spak_")
    }

    func connect() {
        let cid = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cid.isEmpty else {
            statusText = "Enter your 32-char Spotify Dashboard Client ID first"
            return
        }
        if cid.hasPrefix("spak_") {
            statusText = "spak_ is a Soloist key; paste the 32-char Client ID from developer.spotify.com/dashboard"
            return
        }

        let config = SPTConfiguration(clientID: cid, redirectURL: Self.redirectURI)
        let remote = SPTAppRemote(configuration: config, logLevel: .none)
        remote.delegate = self
        if let token = accessToken {
            remote.connectionParameters.accessToken = token
        }
        self.appRemote = remote
        self.userDisconnected = false
        reconnectTimeoutWorkItem?.cancel()
        reconnectTimeoutWorkItem = nil

        if remote.isConnected {
            isConnected = true
            isConnecting = false
            statusText = "Connected to Spotify"
            return
        }

        isConnecting = true
        statusText = "Opening Spotify to authorize…"
        remote.authorizeAndPlayURI("")
    }

    func reconnectIfPossible() {
        guard !userDisconnected, !isConnected, !isConnecting, hasClientID, let token = accessToken else { return }
        guard Date().timeIntervalSince(lastReconnectAttempt) >= 2.0 else { return }
        lastReconnectAttempt = Date()

        if appRemote == nil {
            let config = SPTConfiguration(clientID: clientID.trimmingCharacters(in: .whitespacesAndNewlines), redirectURL: Self.redirectURI)
            let remote = SPTAppRemote(configuration: config, logLevel: .none)
            remote.delegate = self
            self.appRemote = remote
        }
        guard let remote = appRemote, !remote.isConnected else { return }
        remote.connectionParameters.accessToken = token
        isConnecting = true
        statusText = "Reconnecting to Spotify…"

        reconnectTimeoutWorkItem?.cancel()
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.isConnecting, !self.isConnected else { return }
            self.isConnecting = false
            self.statusText = "Not connected"
        }
        reconnectTimeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: timeout)
        remote.connect()
    }

    func disconnect() {
        userDisconnected = true
        reconnectTimeoutWorkItem?.cancel()
        reconnectTimeoutWorkItem = nil
        pendingAction = nil
        appRemote?.disconnect()
        isConnected = false
        isConnecting = false
        statusText = "Disconnected"
    }

    func handleOpenURL(_ url: URL) {
        guard let remote = appRemote,
              let params = remote.authorizationParameters(from: url) else { return }
        if let token = params[SPTAppRemoteAccessTokenKey] {
            accessToken = token
            remote.connectionParameters.accessToken = token
            remote.connect()
        } else if let err = params[SPTAppRemoteErrorDescriptionKey] {
            statusText = "Spotify auth error: \(err)"
        }
    }

    func currentMediaState() -> MusicCodec.MediaState? {
        guard isConnected else { return nil }
        return MusicCodec.MediaState(
            playbackState: isPaused ? MusicCodec.playbackPaused : MusicCodec.playbackPlaying,
            positionMs: positionMs,
            durationMs: durationMs,
            title: trackTitle,
            artist: trackArtist,
            appId: "com.spotify.client",
            activeItemId: -1
        )
    }

    func executeRemote(_ action: MusicCodec.RemoteAction) -> Bool {
        if let playerAPI = appRemote?.playerAPI, isConnected {
            performPlayerAction(action, on: playerAPI)
            return true
        }
        // SPTAppRemote drops the local IPC socket after ~30s of pause/backgrounding.
        // Silently reconnect using the cached accessToken and replay the command once connected.
        if !userDisconnected, hasClientID, accessToken != nil {
            pendingAction = (action, Date())
            reconnectIfPossible()
            return true
        }
        return false
    }

    private func performPlayerAction(_ action: MusicCodec.RemoteAction, on playerAPI: SPTAppRemotePlayerAPI) {
        switch action {
        case .playPause:
            if isPaused { playerAPI.resume(nil) } else { playerAPI.pause(nil) }
        case .next:
            playerAPI.skip(toNext: nil)
        case .previous:
            playerAPI.skip(toPrevious: nil)
        case .stop:
            playerAPI.pause(nil)
        }
    }

}

extension SpotifyController: SPTAppRemoteDelegate, SPTAppRemotePlayerStateDelegate {
    nonisolated func appRemoteDidEstablishConnection(_ appRemote: SPTAppRemote) {
        Task { @MainActor in
            self.reconnectTimeoutWorkItem?.cancel()
            self.reconnectTimeoutWorkItem = nil
            self.isConnected = true
            self.isConnecting = false
            self.statusText = "Connected to Spotify"
            appRemote.playerAPI?.delegate = self
            appRemote.playerAPI?.subscribe(toPlayerState: nil)
            if let pending = self.pendingAction,
               Date().timeIntervalSince(pending.createdAt) <= 8.0,
               let playerAPI = appRemote.playerAPI {
                self.pendingAction = nil
                self.performPlayerAction(pending.action, on: playerAPI)
            } else {
                self.pendingAction = nil
            }
            BandManager.shared.pushMusicUpdate()
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        Task { @MainActor in
            self.reconnectTimeoutWorkItem?.cancel()
            self.reconnectTimeoutWorkItem = nil
            self.isConnected = false
            self.isConnecting = false
            self.pendingAction = nil
            let msg = error?.localizedDescription ?? "Connection attempt failed"
            self.statusText = "\(msg) — tap Connect Spotify"
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        Task { @MainActor in
            self.reconnectTimeoutWorkItem?.cancel()
            self.reconnectTimeoutWorkItem = nil
            self.isConnected = false
            self.isConnecting = false
            self.statusText = "Disconnected from Spotify"
        }
    }

    nonisolated func playerStateDidChange(_ playerState: SPTAppRemotePlayerState) {
        Task { @MainActor in
            self.trackTitle = playerState.track.name
            self.trackArtist = playerState.track.artist.name
            self.isPaused = playerState.isPaused
            self.durationMs = Int64(playerState.track.duration)
            self.positionMs = Int64(playerState.playbackPosition)
            BandManager.shared.pushMusicUpdate()
        }
    }
}
#else
@MainActor
final class SpotifyController: ObservableObject {
    static let shared = SpotifyController()
    @Published var clientID: String = ""
    @Published private(set) var isConnected: Bool = false
    @Published private(set) var statusText: String = "Spotify SDK unavailable"
    func connect() {}
    func disconnect() {}
    func handleOpenURL(_ url: URL) {}
    func currentMediaState() -> MusicCodec.MediaState? { nil }
    func executeRemote(_ action: MusicCodec.RemoteAction) -> Bool { false }
}
#endif
