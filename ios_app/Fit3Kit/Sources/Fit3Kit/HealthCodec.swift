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
        case dayCalories = 124
        case activityDaySummary = 126
        case exerciseNew = 128
        case pedometerDaySummary = 147
    }

    public struct StepSummary: Equatable, Codable, Sendable {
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

    public struct HeartRateReading: Equatable, Codable, Sendable {
        public let bpm: Int
        public let timestamp: Date
        public let sensorContact: Bool

        public init(bpm: Int, timestamp: Date = Date(), sensorContact: Bool = true) {
            self.bpm = bpm
            self.timestamp = timestamp
            self.sensorContact = sensorContact
        }
    }

    public struct SleepSession: Equatable, Codable, Sendable {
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

        public var totalMinutes: Int {
            max(0, Int(end.timeIntervalSince(start) / 60))
        }
    }

    public enum SleepStage: UInt8, Equatable, Codable, Sendable {
        case awake = 0
        case light = 1
        case deep = 2
        case rem = 3
    }

    public struct SleepStageRecord: Equatable, Codable, Sendable {
        public let stage: SleepStage
        public let start: Date
        public let end: Date

        public var durationMinutes: Int {
            max(0, Int(end.timeIntervalSince(start) / 60))
        }

        public init(stage: SleepStage, start: Date, end: Date) {
            self.stage = stage
            self.start = start
            self.end = end
        }
    }

    public struct SpO2Reading: Equatable, Codable, Sendable {
        public let percent: Int
        public let timestamp: Date

        public init(percent: Int, timestamp: Date = Date()) {
            self.percent = percent
            self.timestamp = timestamp
        }
    }

    public struct StressReading: Equatable, Codable, Sendable {
        public let level: Int
        public let min: Int?
        public let max: Int?
        public let timestamp: Date

        public init(level: Int, min: Int? = nil, max: Int? = nil, timestamp: Date = Date()) {
            self.level = level
            self.min = min
            self.max = max
            self.timestamp = timestamp
        }
    }

    public struct WorkoutRecord: Equatable, Codable, Sendable {
        public let activityType: Int
        public let start: Date
        public let end: Date
        public let calories: Int
        public let distanceMeters: Int

        public var name: String {
            WorkoutCatalog.name(for: activityType)
        }

        public init(activityType: Int, start: Date, end: Date, calories: Int = 0, distanceMeters: Int = 0) {
            self.activityType = activityType
            self.start = start
            self.end = end
            self.calories = calories
            self.distanceMeters = distanceMeters
        }
    }

    public struct DaySummary: Equatable, Codable, Sendable {
        public let steps: Int
        public let calories: Int
        public let distanceMeters: Int
        public let floors: Int
        public let timestamp: Date

        public init(steps: Int = 0, calories: Int = 0, distanceMeters: Int = 0, floors: Int = 0, timestamp: Date = Date()) {
            self.steps = steps
            self.calories = calories
            self.distanceMeters = distanceMeters
            self.floors = floors
            self.timestamp = timestamp
        }
    }

    public struct HeartRateSummary: Equatable, Sendable {
        public let min: Int
        public let max: Int
        public let mean: Int
        public let latest: HeartRateReading
    }

    public static func summarizeHeartRates(_ readings: [HeartRateReading]) -> HeartRateSummary? {
        guard let first = readings.first else { return nil }
        var minBpm = first.bpm
        var maxBpm = first.bpm
        var sum = 0
        var latest = first
        for r in readings {
            if r.bpm < minBpm { minBpm = r.bpm }
            if r.bpm > maxBpm { maxBpm = r.bpm }
            if r.timestamp >= latest.timestamp { latest = r }
            sum += r.bpm
        }
        return HeartRateSummary(min: minBpm, max: maxBpm, mean: sum / readings.count, latest: latest)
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

    // MARK: - SAP Service 10 (HealthService) Sync Protocol

    public static func capabilityResponse(versionCode: UInt32 = 7_013_005) -> [UInt8] {
        let head: [UInt8] = [0xe0, 0x0b, 0xa1, 0x04, 0x33, 0xc0, 0x02, 0xc1, 0x00, 0xc2, 0x02, 0xa2]
        let tail: [UInt8] = [
            0xb1, 0x01, 0xae, 0x01, 0x04, 0x03, 0x00, 0xac, 0x03, 0xad, 0x02, 0x01, 0xc3, 0x01, 0x01, 0x03,
            0x01, 0x02, 0x05, 0x03, 0x04, 0x10, 0x27, 0xb3, 0x15, 0x03, 0x0d, 0x01, 0x70, 0x17, 0x02, 0x0a,
            0x00, 0x03, 0x08, 0x00, 0x0c, 0xe9, 0x03, 0x0a, 0xfc, 0x03, 0x01, 0x01, 0x01, 0x00
        ]
        return head + SAMessage.le(versionCode) + tail
    }

    public static func gmCapabilityResponse(versionCode: UInt32 = 1) -> [UInt8] {
        [ModenCommand.gmCapabilityResp, 0xd0, 0x02, 0xd2] + SAMessage.le(versionCode)
    }

    private static func seqTag(_ seq: UInt16) -> [UInt8] {
        [0xe0, UInt8(seq & 0xff), UInt8((seq >> 8) & 0xff)]
    }

    private static func messageInfo(_ result: UInt8 = 0x01) -> [UInt8] {
        [0x04, 0x02, 0x01, result]
    }

    private static func deviceInfoBlock(lastSync: UInt32, endTime: UInt32 = modenSeconds(from: Date())) -> [UInt8] {
        let body: [UInt8] = [0x01, 0x00, 0x02, 0x00, 0x00, 0x03, 0x04, 0x33, 0x04]
            + SAMessage.le(lastSync)
            + [0x05, 0, 0, 0, 0, 0x06]
            + SAMessage.le(endTime)
            + [0x07, 0x01]
        return [0x05, UInt8(body.count)] + body
    }

    public static func buildRequestData(seq: UInt16, lastSync: UInt32 = 0, endTime: UInt32 = modenSeconds(from: Date())) -> [UInt8] {
        [ModenCommand.requestData] + seqTag(seq) + deviceInfoBlock(lastSync: lastSync, endTime: endTime)
    }

    public static func buildMobileSyncData(seq: UInt16, lastSync: UInt32 = 0, endTime: UInt32 = modenSeconds(from: Date())) -> [UInt8] {
        [ModenCommand.syncData, 0x02] + seqTag(seq) + deviceInfoBlock(lastSync: lastSync, endTime: endTime)
    }

    public static func buildRequestDataResponse(seq: UInt16, lastSync: UInt32 = 0, endTime: UInt32 = modenSeconds(from: Date())) -> [UInt8] {
        [0x43] + seqTag(seq) + messageInfo() + deviceInfoBlock(lastSync: lastSync, endTime: endTime)
    }

    public static func buildSyncAck(seq: UInt16, lastSync: UInt32 = 0, result: UInt8 = 0x01) -> [UInt8] {
        [ModenCommand.syncDataAck, 0x02] + seqTag(seq) + messageInfo(result)
    }

    public struct SyncResult: Equatable, Sendable {
        public let op: UInt8
        public var seq: UInt16?
        public var result: UInt8?
        public var steps: [StepSummary] = []
        public var heartRates: [HeartRateReading] = []
        public var sleeps: [SleepSession] = []
        public var sleepStages: [SleepStageRecord] = []
        public var stresses: [StressReading] = []
        public var spo2s: [SpO2Reading] = []
        public var workouts: [WorkoutRecord] = []
        public var daySummaries: [DaySummary] = []

        /// Latest Moden timestamp (seconds since 1990-01-01) across all parsed records, or `nil` if empty.
        public var maxModenTimestamp: UInt32? {
            var dates: [Date] = []
            dates.append(contentsOf: steps.map(\.timestamp))
            dates.append(contentsOf: heartRates.map(\.timestamp))
            dates.append(contentsOf: sleeps.map(\.end))
            dates.append(contentsOf: sleepStages.map(\.end))
            dates.append(contentsOf: stresses.map(\.timestamp))
            dates.append(contentsOf: spo2s.map(\.timestamp))
            dates.append(contentsOf: workouts.map(\.end))
            dates.append(contentsOf: daySummaries.map(\.timestamp))
            guard let latest = dates.max() else { return nil }
            return HealthCodec.modenSeconds(from: latest)
        }
    }

    public final class LargeDataReceiver {
        private var chunks: [[UInt8]] = []

        public init() {}

        public func reset() { chunks.removeAll() }

        public func feed(_ bytes: [UInt8]) -> (whole: [UInt8], ack: [UInt8])? {
            guard bytes.count >= 6, bytes[0] == ModenCommand.chunkHeader else { return nil }
            let position = bytes[1] & 0x03
            let number = readU32(bytes, 2)
            let body = Array(bytes[6...])
            if position == 0 {
                chunks = [body]
                return nil
            }
            guard Int(number) == chunks.count else { return nil }
            chunks.append(body)
            guard position == 2 else { return nil }
            let whole = chunks.flatMap { $0 }
            let ack = chunkAck(chunkCount: UInt32(chunks.count))
            chunks.removeAll()
            return (whole, ack)
        }
    }

    public static func parseSyncMessage(_ bytes: [UInt8]) -> SyncResult? {
        guard !bytes.isEmpty else { return nil }
        var out = SyncResult(op: bytes[0])
        var i = ((bytes[0] & 0x3f) == 3) ? 1 : 2
        while i < bytes.count {
            let tag = bytes[i]
            i += 1
            if tag == 0xe0 {
                guard i + 2 <= bytes.count else { break }
                out.seq = UInt16(bytes[i]) | (UInt16(bytes[i + 1]) << 8)
                i += 2
            } else if tag == 0x04 {
                guard i < bytes.count else { break }
                let n = Int(bytes[i])
                guard i + 1 + n <= bytes.count else { break }
                if n >= 2 && bytes[i + 1] == 0x01 { out.result = bytes[i + 2] }
                i += 1 + n
            } else if tag == 0x05 {
                guard i < bytes.count else { break }
                let n = Int(bytes[i])
                guard i + 1 + n <= bytes.count else { break }
                i += 1 + n
            } else if tag == 0x07 {
                while i < bytes.count {
                    let hasNext = bytes[i]
                    i += 1
                    guard let (rec, nextIdx) = parseStepRecord(bytes, from: i) else { return out }
                    out.steps.append(rec)
                    i = nextIdx
                    if hasNext == 0 { break }
                }
            } else if tag == 0x0a {
                while i + 5 <= bytes.count {
                    let hasNext = bytes[i]
                    let n = Int(readU32(bytes, i + 1))
                    i += 5
                    guard i + n <= bytes.count else { return out }
                    if let hr = parseHeartRateRecord(Array(bytes[i..<(i + n)])) {
                        out.heartRates.append(hr)
                    }
                    i += n
                    if hasNext == 0 { break }
                }
            } else if tag == 17 {
                while i < bytes.count {
                    let hasNext = bytes[i]
                    i += 1
                    guard let (stage, nextIdx) = parseSleepStageInline(bytes, from: i) else { return out }
                    if let stage { out.sleepStages.append(stage) }
                    i = nextIdx
                    if hasNext == 0 { break }
                }
            } else if tag == 16 || tag == 19 || tag == 112 || tag == 12 || tag == 27 || tag == 128 || tag == 124 || tag == 126 || tag == 147 {
                while i + 5 <= bytes.count {
                    let hasNext = bytes[i]
                    let n = Int(readU32(bytes, i + 1))
                    i += 5
                    guard i + n <= bytes.count else { return out }
                    let block = Array(bytes[i..<(i + n)])
                    if tag == 16, let sleep = parseSleepRecord(block) { out.sleeps.append(sleep) }
                    else if tag == 19, let stress = parseStressRecord(block) { out.stresses.append(stress) }
                    else if tag == 112, let spo2 = parseSpO2Record(block) { out.spo2s.append(spo2) }
                    else if tag == 12 || tag == 27 || tag == 128, let workout = parseWorkoutRecord(block) { out.workouts.append(workout) }
                    else if tag == 124 || tag == 126 || tag == 147, let summary = parseDaySummaryRecord(block) { out.daySummaries.append(summary) }
                    i += n
                    if hasNext == 0 { break }
                }
            } else {
                break
            }
        }
        if !out.sleepStages.isEmpty {
            let deep = out.sleepStages.filter { $0.stage == .deep }.reduce(0) { $0 + $1.durationMinutes }
            let light = out.sleepStages.filter { $0.stage == .light }.reduce(0) { $0 + $1.durationMinutes }
            let rem = out.sleepStages.filter { $0.stage == .rem }.reduce(0) { $0 + $1.durationMinutes }
            let awake = out.sleepStages.filter { $0.stage == .awake }.reduce(0) { $0 + $1.durationMinutes }
            if out.sleeps.isEmpty,
               let minStart = out.sleepStages.map(\.start).min(),
               let maxEnd = out.sleepStages.map(\.end).max(),
               maxEnd >= minStart {
                out.sleeps.append(SleepSession(start: minStart, end: maxEnd, deepMinutes: deep, lightMinutes: light, remMinutes: rem, awakeMinutes: awake))
            } else if let lastIdx = out.sleeps.indices.last {
                let s = out.sleeps[lastIdx]
                out.sleeps[lastIdx] = SleepSession(start: s.start, end: s.end, deepMinutes: deep, lightMinutes: light, remMinutes: rem, awakeMinutes: awake)
            }
        }
        return out
    }

    private static func parseStepRecord(_ b: [UInt8], from start: Int) -> (StepSummary, Int)? {
        var i = start
        var count = 0
        var distance = 0
        var calories = 0
        var ts = Date()
        for _ in 0..<12 {
            guard i < b.count else { return nil }
            let tag = b[i]
            i += 1
            if tag == 23 {
                guard i < b.count else { return nil }
                i += 1
                continue
            }
            guard i + 4 <= b.count else { return nil }
            switch tag {
            case 1, 2, 5:
                if tag == 2 { ts = date(fromModenSeconds: readU32(b, i)) }
            case 16:
                count = Int(readU32(b, i))
            case 17:
                distance = Int(readF32(b, i).rounded())
            case 19:
                calories = Int(readF32(b, i).rounded())
            case 3, 18, 20, 21, 22:
                break
            default:
                return nil
            }
            i += 4
        }
        return (StepSummary(steps: count, distanceMeters: distance, calories: calories, timestamp: ts), i)
    }

    private static func parseHeartRateRecord(_ b: [UInt8]) -> HeartRateReading? {
        var i = 0
        var bpm: Int?
        var ts = Date()
        while i < b.count {
            let tag = b[i]
            i += 1
            switch tag {
            case 1, 2, 5, 3, 151, 153:
                guard i + 4 <= b.count else { return nil }
                if tag == 2 || tag == 1 { ts = date(fromModenSeconds: readU32(b, i)) }
                i += 4
            case 32, 33, 34, 35:
                guard i < b.count else { return nil }
                if tag == 32 { bpm = Int(b[i]) }
                i += 1
            case 36:
                guard i + 4 <= b.count else { return nil }
                let len = Int(readU32(b, i))
                i += 4 + len
            case 37:
                guard i + 2 <= b.count else { return nil }
                i += 2
            default:
                return nil
            }
        }
        guard let v = bpm, (25...250).contains(v) else { return nil }
        return HeartRateReading(bpm: v, timestamp: ts, sensorContact: true)
    }

    private static func parseSleepRecord(_ b: [UInt8]) -> SleepSession? {
        var i = 0
        var startTs: Date?
        var endTs: Date?
        while i < b.count {
            let tag = b[i]; i += 1
            switch tag {
            case 1, 2, 5, 3, 151, 153:
                guard i + 4 <= b.count else { return nil }
                if tag == 1 { startTs = date(fromModenSeconds: readU32(b, i)) }
                else if tag == 2 { endTs = date(fromModenSeconds: readU32(b, i)) }
                i += 4
            case 83:
                guard i < b.count else { return nil }
                i += 1
            case 117:
                guard i + 16 <= b.count else { return nil }
                i += 16
            default:
                i = b.count
            }
        }
        guard let s = startTs, let e = endTs, e >= s else { return nil }
        return SleepSession(start: s, end: e)
    }

    /// Parses one non-length-prefixed `tag 17` (`DATA_SLEEP_STAGE`) entry: 8 inline TLV fields.
    private static func parseSleepStageInline(_ b: [UInt8], from start: Int) -> (SleepStageRecord?, Int)? {
        var i = start
        var startTs: Date?
        var endTs: Date?
        var stage: SleepStage?
        for _ in 0..<8 {
            guard i < b.count else { return nil }
            let tag = b[i]; i += 1
            switch tag {
            case 1, 2, 3, 5, 151, 153:
                guard i + 4 <= b.count else { return nil }
                if tag == 1 { startTs = date(fromModenSeconds: readU32(b, i)) }
                else if tag == 2 { endTs = date(fromModenSeconds: readU32(b, i)) }
                i += 4
            case 82:
                guard i + 4 <= b.count else { return nil }
                let raw = readU32(b, i)
                switch raw {
                case 40001: stage = .awake
                case 40002: stage = .light
                case 40003: stage = .deep
                case 40004: stage = .rem
                default:
                    if raw <= 3, let s = SleepStage(rawValue: UInt8(raw)) { stage = s }
                }
                i += 4
            case 85:
                guard i + 16 <= b.count else { return nil }
                i += 16
            default:
                return nil
            }
        }
        if let s = startTs, let e = endTs, e >= s {
            return (SleepStageRecord(stage: stage ?? .light, start: s, end: e), i)
        }
        return (nil, i)
    }

    private static func parseStressRecord(_ b: [UInt8]) -> StressReading? {
        var i = 0
        var val: Int?
        var minV: Int?
        var maxV: Int?
        var ts = Date()
        while i < b.count {
            let tag = b[i]; i += 1
            switch tag {
            case 1, 2, 5, 3, 97, 151, 153:
                guard i + 4 <= b.count else { return nil }
                if tag == 1 || tag == 2 { ts = date(fromModenSeconds: readU32(b, i)) }
                i += 4
            case 96, 102, 103:
                guard i < b.count else { return nil }
                if tag == 96 { val = Int(b[i]) }
                else if tag == 102 { minV = Int(b[i]) }
                else if tag == 103 { maxV = Int(b[i]) }
                i += 1
            case 98:
                guard i + 4 <= b.count else { return nil }
                let len = Int(readU32(b, i))
                i += 4 + len
            default:
                return nil
            }
        }
        guard let v = val, (0...100).contains(v) else { return nil }
        return StressReading(level: v, min: minV, max: maxV, timestamp: ts)
    }

    private static func parseSpO2Record(_ b: [UInt8]) -> SpO2Reading? {
        var i = 0
        var spo2: Int?
        var ts = Date()
        while i < b.count {
            let tag = b[i]; i += 1
            switch tag {
            case 1, 2, 5, 3, 151, 153, 174:
                guard i + 4 <= b.count else { return nil }
                if tag == 1 || tag == 2 { ts = date(fromModenSeconds: readU32(b, i)) }
                i += 4
            case 169, 170, 171, 172:
                guard i < b.count else { return nil }
                if tag == 169 { spo2 = Int(b[i]) }
                i += 1
            case 173:
                guard i + 2 <= b.count else { return nil }
                i += 2
            case 117:
                guard i + 16 <= b.count else { return nil }
                i += 16
            case 175:
                guard i + 4 <= b.count else { return nil }
                let len = Int(readU32(b, i))
                i += 4 + len
            default:
                return nil
            }
        }
        guard let v = spo2, (50...100).contains(v) else { return nil }
        return SpO2Reading(percent: v, timestamp: ts)
    }

    private static func parseWorkoutRecord(_ b: [UInt8]) -> WorkoutRecord? {
        var i = 0
        var activityType: Int?
        var startTs: Date?
        var endTs: Date?
        var calories = 0
        var distanceMeters = 0
        while i < b.count {
            let tag = b[i]; i += 1
            switch tag {
            case 1, 2, 3, 5, 151, 153:
                guard i + 4 <= b.count else { return nil }
                if tag == 1 { startTs = date(fromModenSeconds: readU32(b, i)) }
                else if tag == 2 { endTs = date(fromModenSeconds: readU32(b, i)) }
                i += 4
            case 64, 65: // activity type (u32 LE)
                guard i + 4 <= b.count else { return nil }
                if tag == 64 || activityType == nil {
                    activityType = Int(readU32(b, i))
                }
                i += 4
            case 16, 66: // calories (f32 LE)
                guard i + 4 <= b.count else { return nil }
                calories = Int(readF32(b, i).rounded())
                i += 4
            case 17, 67: // distance (f32 LE)
                guard i + 4 <= b.count else { return nil }
                distanceMeters = Int(readF32(b, i).rounded())
                i += 4
            default:
                i = b.count
            }
        }
        guard let act = activityType, let s = startTs else { return nil }
        let e = endTs ?? s
        return WorkoutRecord(activityType: act, start: s, end: max(s, e), calories: max(0, calories), distanceMeters: max(0, distanceMeters))
    }

    private static func parseDaySummaryRecord(_ b: [UInt8]) -> DaySummary? {
        var i = 0
        var steps = 0
        var calories = 0
        var distanceMeters = 0
        var floors = 0
        var ts = Date()
        var sawMetric = false
        while i < b.count {
            let tag = b[i]; i += 1
            switch tag {
            case 1, 2, 3, 5, 151, 153:
                guard i + 4 <= b.count else { return nil }
                if tag == 1 || tag == 2 { ts = date(fromModenSeconds: readU32(b, i)) }
                i += 4
            case 16: // day kcal (campo 16 / 0x7C)
                guard i + 4 <= b.count else { return nil }
                calories = Int(readF32(b, i).rounded())
                sawMetric = true
                i += 4
            case 17: // distance
                guard i + 4 <= b.count else { return nil }
                distanceMeters = Int(readF32(b, i).rounded())
                sawMetric = true
                i += 4
            case 18: // steps
                guard i + 4 <= b.count else { return nil }
                steps = Int(readU32(b, i))
                sawMetric = true
                i += 4
            case 19: // floors
                guard i + 4 <= b.count else { return nil }
                floors = Int(readU32(b, i))
                sawMetric = true
                i += 4
            default:
                return nil
            }
        }
        guard sawMetric else { return nil }
        return DaySummary(steps: max(0, steps), calories: max(0, calories), distanceMeters: max(0, distanceMeters), floors: max(0, floors), timestamp: ts)
    }

    private static func readU32(_ b: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(b[offset])
            | (UInt32(b[offset + 1]) << 8)
            | (UInt32(b[offset + 2]) << 16)
            | (UInt32(b[offset + 3]) << 24)
    }

    private static func readF32(_ b: [UInt8], _ offset: Int) -> Float {
        Float(bitPattern: readU32(b, offset))
    }
}
