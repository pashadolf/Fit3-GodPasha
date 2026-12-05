import Foundation

/// Calendar sync codec for SAP Service 8 (`SapService.calendar` / `0x08`).
public enum CalendarCodec {
    public enum Request: Equatable, Sendable {
        case todayEvents
        case eventDetail(id: String)
        case unknown([UInt8])
    }

    public struct CalendarEvent: Equatable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let location: String?
        public let startDate: Date
        public let endDate: Date
        public let isAllDay: Bool

        public init(
            id: String,
            title: String,
            location: String? = nil,
            startDate: Date,
            endDate: Date,
            isAllDay: Bool = false
        ) {
            self.id = id
            self.title = title
            self.location = location
            self.startDate = startDate
            self.endDate = endDate
            self.isAllDay = isAllDay
        }
    }

    /// Parses Band -> Phone calendar requests on SAP Service 8.
    public static func parseRequest(_ message: [UInt8]) -> Request? {
        guard let h = SAMessage.parseHeader(message), h.type == SAMessage.typeRequest else { return nil }
        switch h.id {
        case 0, 1:
            return .todayEvents
        case 2:
            if message.count >= 3, message[1] == 1 {
                let len = Int(message[2])
                if 3 + len <= message.count,
                   let id = String(bytes: message[3..<(3 + len)], encoding: .utf8) {
                    return .eventDetail(id: id)
                }
            }
            return .unknown(message)
        default:
            return .unknown(message)
        }
    }

    /// Phone -> Band notification that the phone's calendar store changed (`EKEventStoreChanged`).
    public static let eventStoreChangedNotification: [UInt8] = [
        SAMessage.header(format: SAMessage.formatFixed, type: SAMessage.typeRequest, id: 3),
        0x01, 0x01
    ]

    /// Encodes a list of calendar events for today's sync response on SAP Service 8.
    public static func encodeEvents(_ events: [CalendarEvent]) -> [UInt8] {
        var out: [UInt8] = [
            SAMessage.header(format: SAMessage.formatVariable, type: SAMessage.typeResponse, id: 1),
            UInt8(min(events.count, 255))
        ]
        for event in events.prefix(255) {
            let idBytes = NotificationCodec.utf8Prefix(event.id, maxBytes: 40)
            let titleBytes = NotificationCodec.utf8Prefix(event.title, maxBytes: 60)
            let locBytes = NotificationCodec.utf8Prefix(event.location ?? "", maxBytes: 60)
            let startSec = UInt32(max(0, Int64(event.startDate.timeIntervalSince1970)))
            let endSec = UInt32(max(0, Int64(event.endDate.timeIntervalSince1970)))

            out += [0x01, UInt8(idBytes.count)] + idBytes
            out += [0x02, UInt8(titleBytes.count)] + titleBytes
            out += [0x03, UInt8(locBytes.count)] + locBytes
            out += [0x04] + SAMessage.le(startSec)
            out += [0x05] + SAMessage.le(endSec)
            out += [0x06, event.isAllDay ? 0x01 : 0x00]
        }
        return out
    }
}
