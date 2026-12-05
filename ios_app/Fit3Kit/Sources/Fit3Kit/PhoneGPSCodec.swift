import Foundation

/// Workout GPS sharing codec for SAP Service 4 (`SapService.location` / `PhoneGPS`).
public enum PhoneGPSCodec {
    public enum BandCommand: Equatable, Sendable {
        case sessionRequest(opcode: UInt8)
        case gpsEnabledQuery
        case locationSettingChange
        case autoPauseToggle(enabled: Bool)
        case autoPauseSettings
        case repeatGpsStatus
        case autoPauseState(UInt8)
        case pendingEnd
        case unknown(opcode: UInt8, payload: [UInt8])
    }

    /// GPS sample model matching Fit3Bridge `LbsSample` fields.
    public struct LbsSample: Equatable, Sendable {
        public let timestamp: Date
        public let latitude: Double
        public let longitude: Double
        public let altitude: Double
        public let speed: Double
        public let pace: Double
        public let distance: Double
        public let accuracy: Double
        public let durationSeconds: Int
        public let movingSeconds: Int
        public let autoPaused: Bool

        public init(
            timestamp: Date = Date(),
            latitude: Double,
            longitude: Double,
            altitude: Double = 0,
            speed: Double = 0,
            pace: Double = 0,
            distance: Double = 0,
            accuracy: Double = 5,
            durationSeconds: Int = 0,
            movingSeconds: Int = 0,
            autoPaused: Bool = false
        ) {
            self.timestamp = timestamp
            self.latitude = latitude
            self.longitude = longitude
            self.altitude = altitude
            self.speed = speed
            self.pace = pace
            self.distance = distance
            self.accuracy = accuracy
            self.durationSeconds = durationSeconds
            self.movingSeconds = movingSeconds
            self.autoPaused = autoPaused
        }
    }

    /// Status packet sent when GPS is disabled or workout does not use GPS (`C3 03 07`).
    public static let gpsOffResponse: [UInt8] = [0xC3, 0x03, 0x07]

    /// Rejection sent when band requests changing phone location settings (`C4 02`).
    public static let rejectLocationSettingResponse: [UInt8] = [0xC4, 0x02]

    /// Parses Band -> Phone messages on SAP Service 4.
    public static func parseBandCommand(_ message: [UInt8]) -> BandCommand? {
        guard let op = message.first else { return nil }
        switch op {
        case 0x82, 0x83, 0x84, 0x85:
            return .sessionRequest(opcode: op)
        case 0x86:
            return .gpsEnabledQuery
        case 0x87, 0x02:
            return .locationSettingChange
        case 0x08:
            let enabled = message.count > 1 ? message[1] != 0 : true
            return .autoPauseToggle(enabled: enabled)
        case 0x09:
            return .autoPauseSettings
        case 0x0A:
            return .repeatGpsStatus
        case 0x1D:
            return .autoPauseState(message.count > 1 ? message[1] : 0)
        case 0x20:
            return .pendingEnd
        default:
            return .unknown(opcode: op, payload: Array(message.dropFirst()))
        }
    }

    /// Encodes a `0xC3` GPS sample packet with coordinates, duration (`0x3D`),
    /// moving time (`0x3E`), and auto-pause flag (`0x3F`).
    public static func encodeSample(_ sample: LbsSample) -> [UInt8] {
        var out: [UInt8] = [0xC3, 0x00]
        let latBits = UInt64(bitPattern: Int64((sample.latitude * 1e7).rounded()))
        let lonBits = UInt64(bitPattern: Int64((sample.longitude * 1e7).rounded()))
        out += [0x01] + SAMessage.le(UInt32(max(0, Int64(sample.timestamp.timeIntervalSince1970))))
        out += [0x02] + SAMessage.le(latBits)
        out += [0x03] + SAMessage.le(lonBits)
        out += [0x04] + SAMessage.le(Float(sample.altitude).bitPattern)
        out += [0x05] + SAMessage.le(Float(sample.speed).bitPattern)
        out += [0x06] + SAMessage.le(Float(sample.distance).bitPattern)
        out += [0x07] + SAMessage.le(Float(sample.accuracy).bitPattern)
        out += [0x3D] + SAMessage.le(UInt32(max(0, sample.durationSeconds)))
        out += [0x3E] + SAMessage.le(UInt32(max(0, sample.movingSeconds)))
        out += [0x3F, sample.autoPaused ? 0x01 : 0x00]
        return out
    }
}
