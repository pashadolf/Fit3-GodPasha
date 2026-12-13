import Foundation

/// Find My Phone & Find Band alert codec.
/// Both Find My Band (`FindMyBandCodec`) and Find My Phone share SAP Service 2 (`SapService.findMyDevice` / `0x02`).
public enum FindPhoneCodec {
    /// Legacy SAP Service 31 (`0x1F`) vibration commands.
    public static let startBandVibration: [UInt8] = [0x0D]
    public static let stopBandVibration: [UInt8] = [0x0F]
    public static let phoneFoundAck: [UInt8] = [0x41, 0x01]

    /// Phone -> Band on SAP Service 2 (`0x02`): `FIND_MY_PHONE_START_ALERT_RES` (`0x40 0x02 <result> 0x03 0x00`, id=0, type=1).
    public static func startAlertResponse(ok: Bool = true) -> [UInt8] {
        [0x40, 0x02, ok ? 0x00 : 0x01, 0x03, 0x00]
    }

    /// Phone -> Band on SAP Service 2 (`0x02`): `FIND_MY_PHONE_STOP_ALERT_RES` (`0x41 0x02 <result> 0x03 0x00`, id=1, type=1).
    public static func stopAlertResponse(ok: Bool = true) -> [UInt8] {
        [0x41, 0x02, ok ? 0x00 : 0x01, 0x03, 0x00]
    }

    /// Phone -> Band on SAP Service 2 (`0x02`): `FIND_MY_PHONE_FOUND_DEVICE_REQ` (`0x42`, typeResponse + id 2, silenced on phone).
    public static let phoneFoundRequest: [UInt8] = [0x42, 0x02, 0x00, 0x03, 0x00]

    public enum BandEvent: Equatable, Sendable {
        case startFindPhone
        case stopFindPhone
        case foundConfirmed
        case unknown([UInt8])
    }

    /// Parses Find My Phone events on SAP Service 2 (`SapService.findMyDevice` / `0x02`).
    /// Returns `nil` for Find My Band messages (`msgId == 3` or `4`, e.g. `0x43` / `0x04`) so `FindMyBandCodec` can handle them.
    public static func parseFindMyDeviceEvent(_ message: [UInt8]) -> BandEvent? {
        guard let h = SAMessage.parseHeader(message) else { return nil }
        switch (h.type, h.id) {
        case (SAMessage.typeRequest, 0):
            return .startFindPhone
        case (SAMessage.typeRequest, 1), (SAMessage.typeRequest, 2), (SAMessage.typeRequest, 15):
            return .stopFindPhone
        case (SAMessage.typeResponse, 0), (SAMessage.typeResponse, 2):
            return .foundConfirmed
        case (_, 3), (_, 4):
            return nil
        default:
            return .unknown(message)
        }
    }

    /// Parses Band -> Phone events on SAP Service 2 (`0x02`) or legacy Service 31 (`0x1F`).
    public static func parseBandEvent(_ message: [UInt8]) -> BandEvent? {
        guard let first = message.first else { return nil }
        switch first {
        case 0x00, 0x01, 0x0D:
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
