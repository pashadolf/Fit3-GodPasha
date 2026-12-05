import Foundation

/// Remote Camera shutter control codec for SAP Service 23 (`SapService.remoteCamera` / `0x17`).
public enum RemoteCameraCodec {
    public enum Event: Equatable, Sendable {
        case uiAccepted
        case shutter(subcommand: UInt8)
        case unknown([UInt8])
    }

    /// Phone -> Band command to open or close the remote camera UI on the band.
    public static func setCameraActive(_ active: Bool) -> [UInt8] {
        [0x00, active ? 0x01 : 0x00]
    }

    /// Parses Band -> Phone messages on SAP Service 23 (`0x17`).
    /// - Note: Supports both raw payloads (`[0x40, 0x07, ...]`, `[0x44, sub]`, `[0x45, sub]`)
    ///   and full SAP-header-prefixed slices if passed directly.
    public static func parse(_ message: [UInt8]) -> Event? {
        guard !message.isEmpty else { return nil }
        if message.count >= 2, message[0] == 0x40, message[1] == 0x07 {
            return .uiAccepted
        }
        if message.count >= 2, message[0] == 0x44 || message[0] == 0x45 {
            return .shutter(subcommand: message[1])
        }
        if message.count >= 4, message[2] == 0x40, message[3] == 0x07 {
            return .uiAccepted
        }
        if message.count >= 4, message[2] == 0x44 || message[2] == 0x45 {
            return .shutter(subcommand: message[3])
        }
        return .unknown(message)
    }
}
