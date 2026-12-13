import Foundation

/// Remote Camera shutter control codec for SAP Service 23 (`SapService.remoteCamera` / `0x17`).
public enum RemoteCameraCodec {
    public enum Event: Equatable, Sendable {
        case uiAccepted
        case launchRequested
        case shutter(subcommand: UInt8)
        case exitRequested
        case unknown([UInt8])
    }

    /// `MSG_ID_LAB_CC_CAMERA_CAPABILITY_INFO` (`0x00`).
    public static let capabilityInfoRequest: [UInt8] = [0x00]

    /// `MSG_ID_LAB_CC_VISIBILITY_INFO` (`0x05`, `PARAM_NAME_LAB_CC_VISIBILITY = 5`):
    /// Show (`0x01`) or hide (`0x00`) the Remote Camera UI on the band.
    public static func setCameraActive(_ active: Bool) -> [UInt8] {
        [0x05, 0x05, active ? 0x01 : 0x00]
    }

    /// Phone -> Band acks for Band -> Phone requests (`0x01` Launch, `0x02` TakeShot, `0x06` ExitCamera).
    public static let launchCameraAck: [UInt8] = [0x41, 0x03, 0x01]
    public static let takeShotAck: [UInt8] = [0x42, 0x01, 0x01]
    public static let exitCameraAck: [UInt8] = [0x46, 0x06, 0x01]

    /// Parses Band -> Phone messages on SAP Service 23 (`0x17`).
    public static func parse(_ message: [UInt8]) -> Event? {
        guard let first = message.first else { return nil }
        switch first {
        case 0x01:
            return .launchRequested
        case 0x02:
            let sub = message.count >= 2 ? message[1] : 0x01
            return .shutter(subcommand: sub)
        case 0x06:
            return .exitRequested
        case 0x40 where message.count >= 2 && message[1] == 0x07:
            return .uiAccepted
        case 0x44, 0x45:
            let sub = message.count >= 2 ? message[1] : 0x01
            if first == 0x45 && sub == 0x05 {
                return .uiAccepted
            }
            return .shutter(subcommand: sub)
        default:
            if message.count >= 4, message[2] == 0x40, message[3] == 0x07 {
                return .uiAccepted
            }
            if message.count >= 4, message[2] == 0x44 || message[2] == 0x45 {
                return .shutter(subcommand: message[3])
            }
            return .unknown(message)
        }
    }
}
