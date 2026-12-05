import Foundation

/// Samsung Galaxy Fit3 media/music control protocol (SAP Service 9: `music_provider` / `SAMusicProviderImpl`).
public enum MusicCodec {
    public static let reqMediaChanged: UInt8 = 1
    public static let reqMetadata: UInt8 = 2
    public static let reqPlaybackState: UInt8 = 3
    public static let reqRemoteControl: UInt8 = 4
    public static let reqCapability: UInt8 = 5
    public static let reqVolumeInfo: UInt8 = 6
    public static let reqVolumeControl: UInt8 = 7
    public static let reqAppInfo: UInt8 = 8
    public static let reqQueue: UInt8 = 9

    public static let rspMetadata: UInt8 = 17
    public static let rspPlaybackState: UInt8 = 18
    public static let rspCapability: UInt8 = 20
    public static let rspVolumeInfo: UInt8 = 21
    public static let rspAppInfo: UInt8 = 22
    public static let rspMediaChanged: UInt8 = 23
    public static let rspAppCount: UInt8 = 24

    public static let playbackStopped: UInt8 = 1
    public static let playbackPaused: UInt8 = 2
    public static let playbackPlaying: UInt8 = 3

    public static let keyReleased: UInt8 = 1
    public static let keyPressed: UInt8 = 2

    public enum RemoteAction: UInt8, Equatable {
        case stop = 1
        case playPause = 2
        case previous = 3
        case next = 4
    }

    public struct RemoteCommand: Equatable {
        public let action: RemoteAction
        public let keyState: UInt8
        public var isPressed: Bool { keyState == MusicCodec.keyPressed }
    }

    public enum VolumeAction: UInt8, Equatable {
        case set = 1
        case up = 2
        case down = 3
        case muteOn = 4
        case muteOff = 5
    }

    public struct VolumeCommand: Equatable {
        public let action: VolumeAction
        public let value: Int?
    }

    public struct MediaState: Equatable {
        public var playbackState: UInt8
        public var positionMs: Int64
        public var durationMs: Int64
        public var title: String
        public var artist: String
        public var appId: String
        public var activeItemId: Int64

        public init(
            playbackState: UInt8 = MusicCodec.playbackStopped,
            positionMs: Int64 = 0,
            durationMs: Int64 = 0,
            title: String = "",
            artist: String = "",
            appId: String = "com.apple.Music",
            activeItemId: Int64 = -1
        ) {
            self.playbackState = playbackState
            self.positionMs = positionMs
            self.durationMs = durationMs
            self.title = title
            self.artist = artist
            self.appId = appId
            self.activeItemId = activeItemId
        }
    }

    public static func requestId(_ message: [UInt8]) -> UInt8? {
        guard let h = SAMessage.parseHeader(message), h.type == SAMessage.typeRequest else { return nil }
        return UInt8(h.id)
    }

    public static func parseRemoteControl(_ message: [UInt8]) -> RemoteCommand? {
        guard let h = SAMessage.parseHeader(message),
              h.type == SAMessage.typeRequest,
              h.id == Int(reqRemoteControl) else { return nil }
        var action: RemoteAction?
        var keyState = keyPressed
        var i = 1
        while i + 1 < message.count {
            let paramId = message[i]
            let val = message[i + 1]
            if paramId == 1 { action = RemoteAction(rawValue: val) }
            else if paramId == 2 { keyState = val }
            i += 2
        }
        guard let act = action else { return nil }
        return RemoteCommand(action: act, keyState: keyState)
    }

    public static func parseVolumeControl(_ message: [UInt8]) -> VolumeCommand? {
        guard let h = SAMessage.parseHeader(message),
              h.type == SAMessage.typeRequest,
              h.id == Int(reqVolumeControl),
              message.count >= 3,
              message[1] == 1,
              let action = VolumeAction(rawValue: message[2]) else { return nil }
        var value: Int?
        var i = 3
        while i + 1 < message.count {
            if message[i] == 2 {
                if i + 4 < message.count {
                    let v = Int(message[i + 1]) | (Int(message[i + 2]) << 8) | (Int(message[i + 3]) << 16) | (Int(message[i + 4]) << 24)
                    value = v
                } else {
                    value = Int(message[i + 1])
                }
                break
            }
            i += 2
        }
        return VolumeCommand(action: action, value: value)
    }

    public static func mediaChangedRequestState(_ message: [UInt8]) -> UInt8? {
        guard requestId(message) == reqMediaChanged, message.count >= 3, message[1] == 1 else { return nil }
        let state = message[2]
        return state <= 2 ? state : nil
    }

    public static func requestAppId(_ message: [UInt8], id: UInt8) -> String? {
        guard let h = SAMessage.parseHeader(message), h.type == SAMessage.typeRequest, h.id == Int(id) else { return nil }
        let offset = (h.format == SAMessage.formatVariable) ? 2 : 1
        guard message.count >= offset + 2, message[offset] == 1 else { return nil }
        let size = Int(message[offset + 1])
        guard offset + 2 + size <= message.count else { return nil }
        return String(bytes: message[(offset + 2)..<(offset + 2 + size)], encoding: .utf8)
    }

    // MARK: - Responses

    public static func mediaChangedResponse(wantedState: UInt8 = 1) -> [UInt8] {
        fixedMediaResponse(rspMediaChanged, [SAMessage.byteParam(1, Int(min(wantedState, 2)))])
    }

    public static func appCountChangedResponse(appId: String) -> [UInt8] {
        variableResponse(rspAppCount, [
            SAMessage.byteParam(1, appId.isEmpty ? 0 : 1),
            safeStringParam(2, appId)
        ])
    }

    public static func appInfoResponse(appId: String, title: String, iconFileName: String = "") -> [UInt8] {
        variableResponse(rspAppInfo, [
            safeStringParam(1, appId),
            safeStringParam(2, title, maxBytes: 100),
            safeStringParam(3, iconFileName)
        ])
    }

    public static func capabilityResponse(maxVolume: Int = 15, warningVolume: Int = 10) -> [UInt8] {
        let maxV = max(1, maxVolume)
        let warnV = max(0, min(warningVolume, maxV))
        return fixedMediaResponse(rspCapability, [
            intParam(1, maxV),
            intParam(2, warnV)
        ])
    }

    public static func volumeInfoResponse(volume: Int, connected: Bool = true) -> [UInt8] {
        fixedMediaResponse(rspVolumeInfo, [
            intParam(1, max(0, volume)),
            SAMessage.byteParam(2, connected ? 2 : 1)
        ])
    }

    public static func metadataResponse(_ state: MediaState, artworkName: String = "") -> [UInt8] {
        variableResponse(rspMetadata, [
            longParam(1, max(0, state.durationMs)),
            safeStringParam(2, state.title, maxBytes: 100),
            safeStringParam(3, state.artist, maxBytes: 100),
            safeStringParam(4, artworkName),
            safeStringParam(5, state.appId)
        ])
    }

    public static func playbackStateResponse(_ state: MediaState) -> [UInt8] {
        let clampedState = min(max(state.playbackState, playbackStopped), playbackPlaying)
        return variableResponse(rspPlaybackState, [
            SAMessage.byteParam(1, Int(clampedState)),
            longParam(2, max(0, state.positionMs)),
            longParam(4, state.activeItemId),
            safeStringParam(3, state.appId)
        ])
    }

    // MARK: - Helpers

    private static func fixedMediaResponse(_ id: UInt8, _ params: [[UInt8]]) -> [UInt8] {
        var out: [UInt8] = [SAMessage.header(format: SAMessage.formatFixed, type: SAMessage.typeResponse, id: Int(id)), UInt8(params.count)]
        for p in params { out.append(contentsOf: p) }
        return out
    }

    private static func variableResponse(_ id: UInt8, _ params: [[UInt8]]) -> [UInt8] {
        var out: [UInt8] = [SAMessage.header(format: SAMessage.formatVariable, type: SAMessage.typeResponse, id: Int(id)), UInt8(params.count)]
        for p in params { out.append(contentsOf: p) }
        return out
    }

    private static func safeStringParam(_ id: UInt8, _ value: String, maxBytes: Int = 255) -> [UInt8] {
        var bytes: [UInt8] = []
        for scalar in value.unicodeScalars {
            let u = Array(String(scalar).utf8)
            if bytes.count + u.count <= maxBytes {
                bytes.append(contentsOf: u)
            } else {
                break
            }
        }
        return [id, UInt8(bytes.count)] + bytes
    }

    private static func intParam(_ id: UInt8, _ value: Int) -> [UInt8] {
        let v = UInt32(bitPattern: Int32(truncatingIfNeeded: value))
        return [
            id,
            UInt8(v & 0xFF),
            UInt8((v >> 8) & 0xFF),
            UInt8((v >> 16) & 0xFF),
            UInt8((v >> 24) & 0xFF)
        ]
    }

    private static func longParam(_ id: UInt8, _ value: Int64) -> [UInt8] {
        let v = UInt64(bitPattern: value)
        return [
            id,
            UInt8(v & 0xFF),
            UInt8((v >> 8) & 0xFF),
            UInt8((v >> 16) & 0xFF),
            UInt8((v >> 24) & 0xFF),
            UInt8((v >> 32) & 0xFF),
            UInt8((v >> 40) & 0xFF),
            UInt8((v >> 48) & 0xFF),
            UInt8((v >> 56) & 0xFF)
        ]
    }
}
