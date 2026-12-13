import Foundation
import Fit3Kit
import Combine

/// Local in-app health store & SAP Service 10 (`HealthService`) sync handler.
/// Works 100% with free sideloading (no paid Apple HealthKit entitlement required).
@MainActor
final class BandHealthStore: ObservableObject {
    static let shared = BandHealthStore()

    struct StoredWorkout: Codable, Equatable {
        let activityType: Int
        let name: String
        let start: Date
        let end: Date
        let calories: Int
        let distanceMeters: Int

        var durationMinutes: Int {
            max(1, Int(end.timeIntervalSince(start) / 60))
        }
    }

    struct DailyActivityEntry: Codable, Equatable, Identifiable {
        var id: String { dateKey }
        let dateKey: String // yyyy-MM-dd
        var date: Date
        var steps: Int
        var distanceMeters: Int
        var calories: Int
        var floors: Int
    }

    struct HourlyStepEntry: Codable, Equatable, Identifiable {
        var id: Date { date }
        let date: Date
        var steps: Int
        var calories: Int
    }

    struct HistoryArchive: Codable {
        var dailyActivities: [DailyActivityEntry] = []
        var hourlySteps: [HourlyStepEntry] = []
        var heartRates: [HealthCodec.HeartRateReading] = []
        var spo2s: [HealthCodec.SpO2Reading] = []
        var stresses: [HealthCodec.StressReading] = []
        var sleeps: [HealthCodec.SleepSession] = []
        var workouts: [HealthCodec.WorkoutRecord] = []
    }

    @Published private(set) var history = HistoryArchive()

    @Published private(set) var todaySteps: Int = 0
    @Published private(set) var todayDistanceMeters: Int = 0
    @Published private(set) var todayCalories: Int = 0
    @Published private(set) var todayFloors: Int = 0
    @Published private(set) var latestHeartRate: Int? = nil
    @Published private(set) var heartRateMin: Int? = nil
    @Published private(set) var heartRateMax: Int? = nil
    @Published private(set) var heartRateMean: Int? = nil
    @Published private(set) var latestSpO2: Int? = nil
    @Published private(set) var latestStress: Int? = nil
    @Published private(set) var lastSleepMinutes: Int? = nil
    @Published private(set) var lastSleepDeepMinutes: Int? = nil
    @Published private(set) var lastSleepLightMinutes: Int? = nil
    @Published private(set) var lastSleepRemMinutes: Int? = nil
    @Published private(set) var latestWorkout: StoredWorkout? = nil
    @Published private(set) var heartRateTimestamp: Date? = nil
    @Published private(set) var lastSyncDate: Date? = nil
    @Published private(set) var isSyncing: Bool = false
    @Published private(set) var syncStatus: String = ""

    private let receiver = HealthCodec.LargeDataReceiver()
    private var syncSeq: UInt16 = 1
    private var capabilityDone = false
    private var pendingSync = false
    private var pendingFullSync = false
    private var activeSyncSince: UInt32 = 0
    private var syncStatusClearWork: DispatchWorkItem?
    private var lastSyncModen: UInt32 {
        get { UInt32(UserDefaults.standard.integer(forKey: "health.lastSyncModen")) }
        set { UserDefaults.standard.set(Int(newValue), forKey: "health.lastSyncModen") }
    }

    private init() {
        todaySteps = UserDefaults.standard.integer(forKey: "health.todaySteps")
        todayDistanceMeters = UserDefaults.standard.integer(forKey: "health.todayDistance")
        todayCalories = UserDefaults.standard.integer(forKey: "health.todayCalories")
        todayFloors = UserDefaults.standard.integer(forKey: "health.todayFloors")
        let hr = UserDefaults.standard.integer(forKey: "health.latestHR")
        if hr > 0 { latestHeartRate = hr }
        let hrMin = UserDefaults.standard.integer(forKey: "health.hrMin")
        if hrMin > 0 { heartRateMin = hrMin }
        let hrMax = UserDefaults.standard.integer(forKey: "health.hrMax")
        if hrMax > 0 { heartRateMax = hrMax }
        let hrMean = UserDefaults.standard.integer(forKey: "health.hrMean")
        if hrMean > 0 { heartRateMean = hrMean }
        let spo2 = UserDefaults.standard.integer(forKey: "health.latestSpO2")
        if spo2 > 0 { latestSpO2 = spo2 }
        let stress = UserDefaults.standard.integer(forKey: "health.latestStress")
        if UserDefaults.standard.object(forKey: "health.latestStress") != nil { latestStress = stress }
        let sleepMin = UserDefaults.standard.integer(forKey: "health.lastSleepMinutes")
        if sleepMin > 0 { lastSleepMinutes = sleepMin }
        let sleepDeep = UserDefaults.standard.integer(forKey: "health.lastSleepDeep")
        if sleepDeep > 0 { lastSleepDeepMinutes = sleepDeep }
        let sleepLight = UserDefaults.standard.integer(forKey: "health.lastSleepLight")
        if sleepLight > 0 { lastSleepLightMinutes = sleepLight }
        let sleepRem = UserDefaults.standard.integer(forKey: "health.lastSleepRem")
        if sleepRem > 0 { lastSleepRemMinutes = sleepRem }
        if let data = UserDefaults.standard.data(forKey: "health.latestWorkout"),
           let decoded = try? JSONDecoder().decode(StoredWorkout.self, from: data) {
            latestWorkout = decoded
        }
        if let ts = UserDefaults.standard.object(forKey: "health.lastSyncDate") as? Date {
            lastSyncDate = ts
        }
        loadHistory()
    }

    func resetSession() {
        capabilityDone = false
        pendingSync = false
        pendingFullSync = false
        isSyncing = false
        receiver.reset()
    }

    func updateLiveHeartRate(_ reading: HealthCodec.HeartRateReading) {
        latestHeartRate = reading.bpm
        heartRateTimestamp = reading.timestamp
        UserDefaults.standard.set(reading.bpm, forKey: "health.latestHR")
    }

    private func setTransientSyncStatus(_ text: String, clearAfter seconds: TimeInterval = 3) {
        syncStatusClearWork?.cancel()
        syncStatus = text
        let work = DispatchWorkItem { [weak self] in
            self?.syncStatus = ""
        }
        syncStatusClearWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func startSync(fullSync: Bool = false, send: @escaping ([UInt8]) -> Void) {
        syncStatusClearWork?.cancel()
        syncStatusClearWork = nil
        isSyncing = true
        activeSyncSince = fullSync ? 0 : lastSyncModen
        if !capabilityDone {
            pendingSync = true
            pendingFullSync = fullSync
            syncStatus = "Waiting for band health handshake…"
        } else {
            syncStatus = fullSync ? "Full sync with band…" : "Syncing with band…"
            syncSeq &+= 1
            send(HealthCodec.buildRequestData(seq: syncSeq, lastSync: activeSyncSince))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.isSyncing else { return }
            self.isSyncing = false
            self.setTransientSyncStatus("No new data from band (try Full Sync)")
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

        let syncSince = isSyncing ? activeSyncSince : lastSyncModen

        switch first {
        case HealthCodec.ModenCommand.watchCapabilityReq:
            Logbook.shared.add("Health: watch capability request -> replying")
            send(HealthCodec.capabilityResponse())
            capabilityDone = true
            if pendingSync {
                pendingSync = false
                let full = pendingFullSync
                pendingFullSync = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    self.startSync(fullSync: full, send: send)
                }
            }

        case HealthCodec.ModenCommand.gmCapabilityReq:
            Logbook.shared.add("Health: GM capability request -> replying")
            send(HealthCodec.gmCapabilityResponse())
            capabilityDone = true

        case HealthCodec.ModenCommand.requestData:
            let seq = extractSeq(message) ?? 1
            send(HealthCodec.buildRequestDataResponse(seq: seq, lastSync: syncSince))

        case 0x43: // REQUEST_DATA response from watch -> send mobile SYNC_DATA
            syncSeq &+= 1
            send(HealthCodec.buildMobileSyncData(seq: syncSeq, lastSync: syncSince))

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

        let todayDaySummaries = parsed.daySummaries.filter { $0.timestamp >= todayStart }
        if let summary = todayDaySummaries.max(by: { $0.timestamp < $1.timestamp }) {
            if summary.steps > 0 {
                todaySteps = max(todaySteps, summary.steps)
                UserDefaults.standard.set(todaySteps, forKey: "health.todaySteps")
            }
            if summary.distanceMeters > 0 {
                todayDistanceMeters = max(todayDistanceMeters, summary.distanceMeters)
                UserDefaults.standard.set(todayDistanceMeters, forKey: "health.todayDistance")
            }
            if summary.calories > 0 {
                todayCalories = max(todayCalories, summary.calories)
                UserDefaults.standard.set(todayCalories, forKey: "health.todayCalories")
            }
            if summary.floors > 0 {
                todayFloors = summary.floors
                UserDefaults.standard.set(summary.floors, forKey: "health.todayFloors")
            }
        }

        if let hrSummary = HealthCodec.summarizeHeartRates(parsed.heartRates) {
            updateLiveHeartRate(hrSummary.latest)
            heartRateMin = hrSummary.min
            heartRateMax = hrSummary.max
            heartRateMean = hrSummary.mean
            UserDefaults.standard.set(hrSummary.min, forKey: "health.hrMin")
            UserDefaults.standard.set(hrSummary.max, forKey: "health.hrMax")
            UserDefaults.standard.set(hrSummary.mean, forKey: "health.hrMean")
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
            let mins = sleep.totalMinutes
            if mins > 0 {
                lastSleepMinutes = mins
                lastSleepDeepMinutes = sleep.deepMinutes
                lastSleepLightMinutes = sleep.lightMinutes
                lastSleepRemMinutes = sleep.remMinutes
                UserDefaults.standard.set(mins, forKey: "health.lastSleepMinutes")
                UserDefaults.standard.set(sleep.deepMinutes, forKey: "health.lastSleepDeep")
                UserDefaults.standard.set(sleep.lightMinutes, forKey: "health.lastSleepLight")
                UserDefaults.standard.set(sleep.remMinutes, forKey: "health.lastSleepRem")
            }
        }
        if let workout = parsed.workouts.max(by: { $0.end < $1.end }) {
            let stored = StoredWorkout(
                activityType: workout.activityType,
                name: workout.name,
                start: workout.start,
                end: workout.end,
                calories: workout.calories,
                distanceMeters: workout.distanceMeters
            )
            latestWorkout = stored
            if let data = try? JSONEncoder().encode(stored) {
                UserDefaults.standard.set(data, forKey: "health.latestWorkout")
            }
        }

        let now = Date()
        lastSyncDate = now
        if let maxTs = parsed.maxModenTimestamp, maxTs > lastSyncModen {
            lastSyncModen = maxTs
        }
        UserDefaults.standard.set(now, forKey: "health.lastSyncDate")
        mergeIntoHistory(parsed)
        let summary = "Synced \(parsed.steps.count) steps, \(parsed.heartRates.count) HR, \(parsed.sleeps.count) sleep, \(parsed.workouts.count) workouts"
        setTransientSyncStatus(summary)
        Logbook.shared.add("Health sync: \(summary)")

        if HealthKitManager.shared.isAuthorized {
            let hk = HealthKitManager.shared
            let stepsToSave = todaySteps
            let floorsToSave = todayFloors
            let hrsToSave = parsed.heartRates
            let spo2sToSave = parsed.spo2s
            let sleepsToSave = parsed.sleeps
            let workoutsToSave = parsed.workouts
            Task {
                if stepsToSave > 0 {
                    _ = await hk.writeStepCount(stepsToSave, start: todayStart, end: now)
                }
                if floorsToSave > 0 {
                    _ = await hk.writeFlightsClimbed(floorsToSave, start: todayStart, end: now)
                }
                for hr in hrsToSave {
                    _ = await hk.writeHeartRateSample(bpm: hr.bpm, timestamp: hr.timestamp, sensorContact: hr.sensorContact)
                }
                for spo2 in spo2sToSave {
                    _ = await hk.writeOxygenSaturation(percent: Double(spo2.percent), timestamp: spo2.timestamp)
                }
                for sleep in sleepsToSave {
                    _ = await hk.writeSleepSession(sleep)
                }
                for workout in workoutsToSave {
                    _ = await hk.writeWorkout(workout)
                }
            }
        }
    }

    private func extractSeq(_ message: [UInt8]) -> UInt16? {
        for idx in [1, 2] where message.count >= idx + 3 && message[idx] == 0xe0 {
            return UInt16(message[idx + 1]) | (UInt16(message[idx + 2]) << 8)
        }
        return nil
    }

    // MARK: - 60-Day Local History Persistence

    private static var historyFileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("BandHealthHistory.json")
    }

    private static func dayKey(for date: Date) -> String {
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    private func loadHistory() {
        let url = Self.historyFileURL
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(HistoryArchive.self, from: data) else {
            seedTodayActivityIfNeeded()
            return
        }
        history = decoded
        seedTodayActivityIfNeeded()
    }

    private func seedTodayActivityIfNeeded() {
        let key = Self.dayKey(for: Date())
        if !history.dailyActivities.contains(where: { $0.dateKey == key }), todaySteps > 0 {
            history.dailyActivities.append(DailyActivityEntry(
                dateKey: key,
                date: Calendar.current.startOfDay(for: Date()),
                steps: todaySteps,
                distanceMeters: todayDistanceMeters,
                calories: todayCalories,
                floors: todayFloors
            ))
        }
    }

    private func mergeIntoHistory(_ parsed: HealthCodec.SyncResult) {
        let cal = Calendar.current
        var byDay: [String: DailyActivityEntry] = Dictionary(
            uniqueKeysWithValues: history.dailyActivities.map { ($0.dateKey, $0) }
        )

        let groupedSteps = Dictionary(grouping: parsed.steps) { Self.dayKey(for: $0.timestamp) }
        for (key, records) in groupedSteps {
            let steps = records.reduce(0) { $0 + $1.steps }
            let dist = records.reduce(0) { $0 + $1.distanceMeters }
            let cals = records.reduce(0) { $0 + $1.calories }
            let dayDate = cal.startOfDay(for: records[0].timestamp)
            var entry = byDay[key] ?? DailyActivityEntry(
                dateKey: key, date: dayDate, steps: 0, distanceMeters: 0, calories: 0, floors: 0
            )
            entry.steps = max(entry.steps, steps)
            entry.distanceMeters = max(entry.distanceMeters, dist)
            entry.calories = max(entry.calories, cals)
            byDay[key] = entry
        }

        for summary in parsed.daySummaries {
            let key = Self.dayKey(for: summary.timestamp)
            let dayDate = cal.startOfDay(for: summary.timestamp)
            var entry = byDay[key] ?? DailyActivityEntry(
                dateKey: key, date: dayDate, steps: 0, distanceMeters: 0, calories: 0, floors: 0
            )
            entry.steps = max(entry.steps, summary.steps)
            entry.distanceMeters = max(entry.distanceMeters, summary.distanceMeters)
            entry.calories = max(entry.calories, summary.calories)
            entry.floors = max(entry.floors, summary.floors)
            byDay[key] = entry
        }

        let cutoff = cal.date(byAdding: .day, value: -60, to: Date()) ?? Date.distantPast

        history.dailyActivities = byDay.values
            .filter { $0.date >= cutoff }
            .sorted { $0.date < $1.date }

        let hourlyCutoff = cal.date(byAdding: .day, value: -7, to: Date()) ?? Date.distantPast
        var byHour: [Date: HourlyStepEntry] = Dictionary(
            uniqueKeysWithValues: history.hourlySteps.map { ($0.date, $0) }
        )
        for step in parsed.steps {
            let comps = cal.dateComponents([.year, .month, .day, .hour], from: step.timestamp)
            guard let hourDate = cal.date(from: comps) else { continue }
            var entry = byHour[hourDate] ?? HourlyStepEntry(date: hourDate, steps: 0, calories: 0)
            entry.steps = max(entry.steps, step.steps)
            entry.calories = max(entry.calories, step.calories)
            byHour[hourDate] = entry
        }
        history.hourlySteps = byHour.values
            .filter { $0.date >= hourlyCutoff }
            .sorted { $0.date < $1.date }

        let existingHR = Set(history.heartRates.map { Int($0.timestamp.timeIntervalSince1970) })
        for hr in parsed.heartRates where !existingHR.contains(Int(hr.timestamp.timeIntervalSince1970)) {
            history.heartRates.append(hr)
        }
        history.heartRates = history.heartRates.filter { $0.timestamp >= cutoff }.sorted { $0.timestamp < $1.timestamp }

        let existingSpO2 = Set(history.spo2s.map { Int($0.timestamp.timeIntervalSince1970) })
        for s in parsed.spo2s where !existingSpO2.contains(Int(s.timestamp.timeIntervalSince1970)) {
            history.spo2s.append(s)
        }
        history.spo2s = history.spo2s.filter { $0.timestamp >= cutoff }.sorted { $0.timestamp < $1.timestamp }

        let existingStress = Set(history.stresses.map { Int($0.timestamp.timeIntervalSince1970) })
        for st in parsed.stresses where !existingStress.contains(Int(st.timestamp.timeIntervalSince1970)) {
            history.stresses.append(st)
        }
        history.stresses = history.stresses.filter { $0.timestamp >= cutoff }.sorted { $0.timestamp < $1.timestamp }

        let existingSleep = Set(history.sleeps.map { Int($0.start.timeIntervalSince1970) })
        for sl in parsed.sleeps where !existingSleep.contains(Int(sl.start.timeIntervalSince1970)) {
            history.sleeps.append(sl)
        }
        history.sleeps = history.sleeps.filter { $0.end >= cutoff }.sorted { $0.start < $1.start }

        let existingWorkouts = Set(history.workouts.map { Int($0.start.timeIntervalSince1970) })
        for w in parsed.workouts where !existingWorkouts.contains(Int(w.start.timeIntervalSince1970)) {
            history.workouts.append(w)
        }
        history.workouts = history.workouts.filter { $0.end >= cutoff }.sorted { $0.start < $1.start }

        if let encoded = try? JSONEncoder().encode(history) {
            try? encoded.write(to: Self.historyFileURL, options: .atomic)
        }
    }
}
