import Foundation

/// Find Phone & Find Band alert codec for SAP Service 31 (`SapService.find` / `0x1F`).
public enum FindPhoneCodec {
    /// Phone -> Band: Start band vibration (`cmd 0D`).
    public static let startBandVibration: [UInt8] = [0x0D]

    /// Phone -> Band: Stop band vibration (`cmd 0F`).
    public static let stopBandVibration: [UInt8] = [0x0F]

    /// Phone -> Band: Acknowledge that the phone was found / alert stopped.
    public static let phoneFoundAck: [UInt8] = [0x41, 0x01]

    public enum BandEvent: Equatable, Sendable {
        case startFindPhone
        case stopFindPhone
        case foundConfirmed
        case unknown([UInt8])
    }

    /// Parses Band -> Phone events on SAP Service 31 (`0x1F`).
    public static func parseBandEvent(_ message: [UInt8]) -> BandEvent? {
        guard let first = message.first else { return nil }
        switch first {
        case 0x01, 0x0D:
            return .startFindPhone
        case 0x02, 0x0F:
            return .stopFindPhone
        case 0x41, 0x43:
            return .foundConfirmed
        default:
            return .unknown(message)
        }
    }
}
