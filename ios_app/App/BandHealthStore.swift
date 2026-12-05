import Foundation
import Fit3Kit
import Combine

/// Local in-app health store & SAP Service 10 (`HealthService`) sync handler.
/// Works 100% with free sideloading (no paid Apple HealthKit entitlement required).
@MainActor
final class BandHealthStore: ObservableObject {
    static let shared = BandHealthStore()

    @Published private(set) var todaySteps: Int = 0
    @Published private(set) var todayDistanceMeters: Int = 0
    @Published private(set) var todayCalories: Int = 0
    @Published private(set) var latestHeartRate: Int? = nil
    @Published private(set) var latestSpO2: Int? = nil
    @Published private(set) var latestStress: Int? = nil
    @Published private(set) var lastSleepMinutes: Int? = nil
    @Published private(set) var heartRateTimestamp: Date? = nil
    @Published private(set) var lastSyncDate: Date? = nil
    @Published private(set) var isSyncing: Bool = false
    @Published private(set) var syncStatus: String = "Not synced yet"

    private let receiver = HealthCodec.LargeDataReceiver()
    private var syncSeq: UInt16 = 1
    private var capabilityDone = false
    private var pendingSync = false
    private var lastSyncModen: UInt32 {
        get { UInt32(UserDefaults.standard.integer(forKey: "health.lastSyncModen")) }
        set { UserDefaults.standard.set(Int(newValue), forKey: "health.lastSyncModen") }
    }

    private init() {
        todaySteps = UserDefaults.standard.integer(forKey: "health.todaySteps")
        todayDistanceMeters = UserDefaults.standard.integer(forKey: "health.todayDistance")
        todayCalories = UserDefaults.standard.integer(forKey: "health.todayCalories")
        let hr = UserDefaults.standard.integer(forKey: "health.latestHR")
        if hr > 0 { latestHeartRate = hr }
        let spo2 = UserDefaults.standard.integer(forKey: "health.latestSpO2")
        if spo2 > 0 { latestSpO2 = spo2 }
        let stress = UserDefaults.standard.integer(forKey: "health.latestStress")
        if UserDefaults.standard.object(forKey: "health.latestStress") != nil { latestStress = stress }
        let sleepMin = UserDefaults.standard.integer(forKey: "health.lastSleepMinutes")
        if sleepMin > 0 { lastSleepMinutes = sleepMin }
        if let ts = UserDefaults.standard.object(forKey: "health.lastSyncDate") as? Date {
            lastSyncDate = ts
            syncStatus = "Synced"
        }
    }

    func resetSession() {
        capabilityDone = false
        pendingSync = false
        isSyncing = false
        receiver.reset()
    }

    func updateLiveHeartRate(_ reading: HealthCodec.HeartRateReading) {
        latestHeartRate = reading.bpm
        heartRateTimestamp = reading.timestamp
        UserDefaults.standard.set(reading.bpm, forKey: "health.latestHR")
    }

    func startSync(send: @escaping ([UInt8]) -> Void) {
        isSyncing = true
        syncStatus = capabilityDone ? "Syncing with band…" : "Waiting for band health handshake…"
        if !capabilityDone {
            pendingSync = true
        }
        syncSeq &+= 1
        send(HealthCodec.buildRequestData(seq: syncSeq, lastSync: lastSyncModen))
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.isSyncing else { return }
            self.isSyncing = false
            self.syncStatus = "No new data from band (try again)"
        }
    }

    func handleIncoming(_ message: [UInt8], send: @escaping ([UInt8]) -> Void) {
        guard let first = message.first else { return }

        if first == HealthCodec.ModenCommand.chunkHeader {
            if let (whole, ack) = receiver.feed(message) {
                send(ack)
                handleIncoming(whole, send: send)
            }
            return
        }

        switch first {
        case HealthCodec.ModenCommand.watchCapabilityReq:
            Logbook.shared.add("Health: watch capability request -> replying")
            send(HealthCodec.capabilityResponse())
            capabilityDone = true
            if pendingSync {
                pendingSync = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    self.startSync(send: send)
                }
            }

        case HealthCodec.ModenCommand.gmCapabilityReq:
            Logbook.shared.add("Health: GM capability request -> replying")
            send(HealthCodec.gmCapabilityResponse())
            capabilityDone = true

        case HealthCodec.ModenCommand.requestData:
            let seq = extractSeq(message) ?? 1
            send(HealthCodec.buildRequestDataResponse(seq: seq, lastSync: lastSyncModen))

        case 0x43: // REQUEST_DATA response from watch -> send mobile SYNC_DATA
            syncSeq &+= 1
            send(HealthCodec.buildMobileSyncData(seq: syncSeq, lastSync: lastSyncModen))

        case HealthCodec.ModenCommand.syncData:
            guard let parsed = HealthCodec.parseSyncMessage(message) else { return }
            let seq = parsed.seq ?? 1
            applySyncResult(parsed)
            send(HealthCodec.buildSyncAck(seq: seq, lastSync: lastSyncModen))
            isSyncing = false

        case HealthCodec.ModenCommand.syncDataAck:
            Logbook.shared.add("Health: watch acked mobile sync")

        default:
            break
        }
    }

    private func applySyncResult(_ parsed: HealthCodec.SyncResult) {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())

        let todayStepRecords = parsed.steps.filter { $0.timestamp >= todayStart }
        if !todayStepRecords.isEmpty {
            let stepsSum = todayStepRecords.reduce(0) { $0 + $1.steps }
            let distSum = todayStepRecords.reduce(0) { $0 + $1.distanceMeters }
            let calSum = todayStepRecords.reduce(0) { $0 + $1.calories }
            if stepsSum > 0 {
                todaySteps = stepsSum
                todayDistanceMeters = distSum
                todayCalories = calSum
                UserDefaults.standard.set(stepsSum, forKey: "health.todaySteps")
                UserDefaults.standard.set(distSum, forKey: "health.todayDistance")
                UserDefaults.standard.set(calSum, forKey: "health.todayCalories")
            }
        }

        if let latestHR = parsed.heartRates.max(by: { $0.timestamp < $1.timestamp }) {
            updateLiveHeartRate(latestHR)
        }
        if let spo2 = parsed.spo2s.max(by: { $0.timestamp < $1.timestamp }) {
            latestSpO2 = spo2.percent
            UserDefaults.standard.set(spo2.percent, forKey: "health.latestSpO2")
        }
        if let stress = parsed.stresses.max(by: { $0.timestamp < $1.timestamp }) {
            latestStress = stress.level
            UserDefaults.standard.set(stress.level, forKey: "health.latestStress")
        }
        if let sleep = parsed.sleeps.max(by: { $0.end < $1.end }) {
            let mins = max(0, Int(sleep.end.timeIntervalSince(sleep.start) / 60))
            if mins > 0 {
                lastSleepMinutes = mins
                UserDefaults.standard.set(mins, forKey: "health.lastSleepMinutes")
            }
        }

        let now = Date()
        lastSyncDate = now
        lastSyncModen = HealthCodec.modenSeconds(from: now)
        UserDefaults.standard.set(now, forKey: "health.lastSyncDate")
        syncStatus = "Synced \(parsed.steps.count) steps, \(parsed.heartRates.count) HR, \(parsed.spo2s.count) SpO2, \(parsed.stresses.count) stress"
        Logbook.shared.add("Health sync: \(syncStatus)")
    }

    private func extractSeq(_ message: [UInt8]) -> UInt16? {
        for idx in [1, 2] where message.count >= idx + 3 && message[idx] == 0xe0 {
            return UInt16(message[idx + 1]) | (UInt16(message[idx + 2]) << 8)
        }
        return nil
    }
}
