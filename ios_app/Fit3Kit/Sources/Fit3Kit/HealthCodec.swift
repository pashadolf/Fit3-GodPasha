import Foundation

/// Health & Workouts codec for SAP Service 10 (`HealthService`) and standard BLE HR (`0x2A37`).
public enum HealthCodec {
    /// Samsung Moden protocol epoch is 1990-01-01 00:00:00 UTC (631,152,000s after Unix epoch).
    public static let modenEpochOffset: TimeInterval = 631_152_000

    public enum ModenCommand {
        public static let checkStatus: UInt8 = 0x01
        public static let syncData: UInt8 = 0x82
        public static let syncDataAck: UInt8 = 0x42
        public static let requestData: UInt8 = 0x03
        public static let wearableMsg: UInt8 = 0x04
        public static let watchCapabilityReq: UInt8 = 0xA0
        public static let watchCapabilityResp: UInt8 = 0xE0
        public static let gmCapabilityReq: UInt8 = 0xA2
        public static let gmCapabilityResp: UInt8 = 0xE2
        public static let chunkHeader: UInt8 = 0x3F
        public static let chunkAck: UInt8 = 0x3E
    }

    public enum FeatureDataType: Int {
        case steps = 7
        case heartRate = 10
        case exerciseAuto = 12
        case sleep = 16
        case sleepStage = 17
        case stress = 19
        case exerciseManual = 27
        case spo2 = 112
        case activityDaySummary = 126
        case exerciseNew = 128
        case pedometerDaySummary = 147
    }

    public struct StepSummary: Equatable, Sendable {
        public let steps: Int
        public let distanceMeters: Int
        public let calories: Int
        public let timestamp: Date

        public init(steps: Int, distanceMeters: Int = 0, calories: Int = 0, timestamp: Date = Date()) {
            self.steps = steps
            self.distanceMeters = distanceMeters
            self.calories = calories
            self.timestamp = timestamp
        }
    }

    public struct HeartRateReading: Equatable, Sendable {
        public let bpm: Int
        public let timestamp: Date
        public let sensorContact: Bool

        public init(bpm: Int, timestamp: Date = Date(), sensorContact: Bool = true) {
            self.bpm = bpm
            self.timestamp = timestamp
            self.sensorContact = sensorContact
        }
    }

    public struct SleepSession: Equatable, Sendable {
        public let start: Date
        public let end: Date
        public let deepMinutes: Int
        public let lightMinutes: Int
        public let remMinutes: Int
        public let awakeMinutes: Int

        public init(start: Date, end: Date, deepMinutes: Int = 0, lightMinutes: Int = 0, remMinutes: Int = 0, awakeMinutes: Int = 0) {
            self.start = start
            self.end = end
            self.deepMinutes = deepMinutes
            self.lightMinutes = lightMinutes
            self.remMinutes = remMinutes
            self.awakeMinutes = awakeMinutes
        }
    }

    public struct SpO2Reading: Equatable, Sendable {
        public let percent: Int
        public let timestamp: Date

        public init(percent: Int, timestamp: Date = Date()) {
            self.percent = percent
            self.timestamp = timestamp
        }
    }

    public struct WorkoutRecord: Equatable, Sendable {
        public let activityType: Int
        public let start: Date
        public let end: Date
        public let calories: Int
        public let distanceMeters: Int

        public init(activityType: Int, start: Date, end: Date, calories: Int = 0, distanceMeters: Int = 0) {
            self.activityType = activityType
            self.start = start
            self.end = end
            self.calories = calories
            self.distanceMeters = distanceMeters
        }
    }

    public static func date(fromModenSeconds seconds: UInt32) -> Date {
        Date(timeIntervalSince1970: TimeInterval(seconds) + modenEpochOffset)
    }

    public static func modenSeconds(from date: Date) -> UInt32 {
        UInt32(max(0, Int64((date.timeIntervalSince1970 - modenEpochOffset).rounded(.down))))
    }

    /// Acknowledges a `0x3F` chunked health transfer (`0x3E 0x09 <chunkCount u32 LE>`).
    public static func chunkAck(chunkCount: UInt32) -> [UInt8] {
        [ModenCommand.chunkAck, 0x09] + SAMessage.le(chunkCount)
    }

    /// Parses a standard Bluetooth GATT Heart Rate Measurement characteristic (0x2A37) payload.
    public static func parseGattHeartRate(_ bytes: [UInt8], timestamp: Date = Date()) -> HeartRateReading? {
        guard bytes.count >= 2 else { return nil }
        let flags = bytes[0]
        let isUInt16 = (flags & 0x01) != 0
        let contactSupported = (flags & 0x04) != 0
        let contactDetected = (flags & 0x02) != 0
        let sensorContact = contactSupported ? contactDetected : true

        let bpm: Int
        if isUInt16 {
            guard bytes.count >= 3 else { return nil }
            bpm = Int(bytes[1]) | (Int(bytes[2]) << 8)
        } else {
            bpm = Int(bytes[1])
        }
        guard (25...250).contains(bpm) else { return nil }
        return HeartRateReading(bpm: bpm, timestamp: timestamp, sensorContact: sensorContact)
    }
}
