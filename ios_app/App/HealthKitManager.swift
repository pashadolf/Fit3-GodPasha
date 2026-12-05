import Foundation
import HealthKit
import Combine
import Fit3Kit

@MainActor
final class HealthKitManager: ObservableObject {
    static let shared = HealthKitManager()

    @Published private(set) var isAuthorized: Bool = false
    @Published private(set) var lastSyncDate: Date? = nil
    @Published private(set) var isSyncing: Bool = false
    @Published private(set) var authorizationError: String? = nil

    private let healthStore = HKHealthStore()
    private let log = Logbook.shared

    private let heartRateType = HKQuantityType.quantityType(forIdentifier: .heartRate)!
    private let stepCountType = HKQuantityType.quantityType(forIdentifier: .stepCount)!
    private let flightsClimbedType = HKQuantityType.quantityType(forIdentifier: .flightsClimbed)!
    private let oxygenSaturationType = HKQuantityType.quantityType(forIdentifier: .oxygenSaturation)!
    private let sleepAnalysisType = HKCategoryType.categoryType(forIdentifier: .sleepAnalysis)!
    private let workoutType = HKObjectType.workoutType()

    private init() {
        checkAuthorizationStatus()
    }

    func checkAuthorizationStatus() {
        guard HKHealthStore.isHealthDataAvailable() else {
            isAuthorized = false
            return
        }
        let status = healthStore.authorizationStatus(for: heartRateType)
        isAuthorized = (status == .sharingAuthorized)
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else {
            authorizationError = "HealthKit is not available on this device"
            return false
        }

        // Verify required Info.plist purpose strings before calling HealthKit to prevent unhandled NSException
        guard Bundle.main.object(forInfoDictionaryKey: "NSHealthShareUsageDescription") != nil,
              Bundle.main.object(forInfoDictionaryKey: "NSHealthUpdateUsageDescription") != nil else {
            log.add("HealthKit usage descriptions missing in Info.plist; skipping authorization")
            authorizationError = "HealthKit permissions not configured in app bundle"
            return false
        }

        let writeTypes: Set<HKSampleType> = [
            heartRateType,
            stepCountType,
            flightsClimbedType,
            oxygenSaturationType,
            sleepAnalysisType,
            workoutType
        ]
        let readTypes: Set<HKObjectType> = [
            heartRateType,
            stepCountType,
            flightsClimbedType,
            oxygenSaturationType,
            sleepAnalysisType,
            workoutType
        ]

        do {
            try await healthStore.requestAuthorization(toShare: writeTypes, read: readTypes)
            checkAuthorizationStatus()
            authorizationError = nil
            log.add("HealthKit authorization requested (authorized=\(isAuthorized))")
            return isAuthorized
        } catch {
            authorizationError = error.localizedDescription
            log.add("HealthKit authorization failed: \(error.localizedDescription)")
            return false
        }
    }

    /// Writes a single heart rate sample with ±30s duplicate prevention.
    func writeHeartRateSample(bpm: Int, timestamp: Date, source: String = "Galaxy Fit3", sensorContact: Bool = true) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(), isAuthorized else { return false }

        let windowStart = timestamp.addingTimeInterval(-30)
        let windowEnd = timestamp.addingTimeInterval(30)
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: windowEnd, options: .strictStartDate)

        if await hasSample(ofType: heartRateType, predicate: predicate) {
            return true
        }

        let bpmUnit = HKUnit.count().unitDivided(by: .minute())
        let quantity = HKQuantity(unit: bpmUnit, doubleValue: Double(bpm))

        var metadata: [String: Any] = [
            HKMetadataKeyDeviceSerialNumber: source,
            HKMetadataKeyWasUserEntered: false
        ]
        if sensorContact {
            metadata[HKMetadataKeyHeartRateSensorLocation] = HKHeartRateSensorLocation.wrist.rawValue
        }

        let hkSample = HKQuantitySample(
            type: heartRateType,
            quantity: quantity,
            start: timestamp,
            end: timestamp,
            metadata: metadata
        )

        do {
            try await healthStore.save(hkSample)
            lastSyncDate = Date()
            return true
        } catch {
            log.add("Failed to save HR sample (\(bpm) bpm): \(error.localizedDescription)")
            return false
        }
    }

    /// Writes a step count sample for a time interval.
    func writeStepCount(_ steps: Int, start: Date, end: Date, source: String = "Galaxy Fit3") async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(), isAuthorized, steps > 0 else { return false }

        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        if await hasSample(ofType: stepCountType, predicate: predicate) {
            return true
        }

        let quantity = HKQuantity(unit: .count(), doubleValue: Double(steps))
        let metadata: [String: Any] = [
            HKMetadataKeyDeviceSerialNumber: source,
            HKMetadataKeyWasUserEntered: false
        ]
        let sample = HKQuantitySample(
            type: stepCountType,
            quantity: quantity,
            start: start,
            end: end,
            metadata: metadata
        )

        do {
            try await healthStore.save(sample)
            lastSyncDate = Date()
            return true
        } catch {
            log.add("Failed to save step count (\(steps)): \(error.localizedDescription)")
            return false
        }
    }

    /// Writes a blood oxygen (SpO2) percentage sample (0...100).
    func writeOxygenSaturation(percent: Double, timestamp: Date, source: String = "Galaxy Fit3") async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(), isAuthorized else { return false }

        let windowStart = timestamp.addingTimeInterval(-30)
        let windowEnd = timestamp.addingTimeInterval(30)
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: windowEnd, options: .strictStartDate)
        if await hasSample(ofType: oxygenSaturationType, predicate: predicate) {
            return true
        }

        let fraction = max(0.0, min(1.0, percent / 100.0))
        let quantity = HKQuantity(unit: .percent(), doubleValue: fraction)
        let metadata: [String: Any] = [
            HKMetadataKeyDeviceSerialNumber: source,
            HKMetadataKeyWasUserEntered: false
        ]
        let sample = HKQuantitySample(
            type: oxygenSaturationType,
            quantity: quantity,
            start: timestamp,
            end: timestamp,
            metadata: metadata
        )

        do {
            try await healthStore.save(sample)
            lastSyncDate = Date()
            return true
        } catch {
            log.add("Failed to save SpO2 sample (\(percent)%): \(error.localizedDescription)")
            return false
        }
    }

    /// Writes a flights climbed (floors) sample for a time interval with duplicate prevention.
    func writeFlightsClimbed(_ floors: Int, start: Date, end: Date, source: String = "Galaxy Fit3") async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(), isAuthorized, floors > 0 else { return false }

        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        if await hasSample(ofType: flightsClimbedType, predicate: predicate) {
            return true
        }

        let quantity = HKQuantity(unit: .count(), doubleValue: Double(floors))
        let metadata: [String: Any] = [
            HKMetadataKeyDeviceSerialNumber: source,
            HKMetadataKeyWasUserEntered: false
        ]
        let sample = HKQuantitySample(
            type: flightsClimbedType,
            quantity: quantity,
            start: start,
            end: end,
            metadata: metadata
        )

        do {
            try await healthStore.save(sample)
            lastSyncDate = Date()
            return true
        } catch {
            log.add("Failed to save flights climbed (\(floors)): \(error.localizedDescription)")
            return false
        }
    }

    /// Writes a sleep session with deep/core/REM segments and duplicate prevention.
    func writeSleepSession(_ sleep: HealthCodec.SleepSession, source: String = "Galaxy Fit3") async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(), isAuthorized,
              sleep.totalMinutes > 0, sleep.end > sleep.start else { return false }

        let predicate = HKQuery.predicateForSamples(
            withStart: sleep.start.addingTimeInterval(-60),
            end: sleep.end.addingTimeInterval(60),
            options: .strictStartDate
        )
        if await hasSample(ofType: sleepAnalysisType, predicate: predicate) {
            return true
        }

        let metadata: [String: Any] = [
            HKMetadataKeyDeviceSerialNumber: source,
            HKMetadataKeyWasUserEntered: false
        ]

        var samples: [HKCategorySample] = []
        var cursor = sleep.start

        let stageMinutes: [(HKCategoryValueSleepAnalysis, Int)] = [
            (.asleepDeep, sleep.deepMinutes),
            (.asleepCore, sleep.lightMinutes),
            (.asleepREM, sleep.remMinutes)
        ]

        for (stage, mins) in stageMinutes where mins > 0 {
            let segEnd = min(sleep.end, cursor.addingTimeInterval(TimeInterval(mins * 60)))
            if segEnd > cursor {
                samples.append(HKCategorySample(
                    type: sleepAnalysisType,
                    value: stage.rawValue,
                    start: cursor,
                    end: segEnd,
                    metadata: metadata
                ))
                cursor = segEnd
            }
        }

        if samples.isEmpty {
            samples.append(HKCategorySample(
                type: sleepAnalysisType,
                value: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                start: sleep.start,
                end: sleep.end,
                metadata: metadata
            ))
        }

        do {
            try await healthStore.save(samples)
            lastSyncDate = Date()
            return true
        } catch {
            log.add("Failed to save sleep session: \(error.localizedDescription)")
            return false
        }
    }

    /// Writes a workout to Apple Health using HKWorkoutBuilder with duplicate prevention.
    func writeWorkout(_ workout: HealthCodec.WorkoutRecord, source: String = "Galaxy Fit3") async -> Bool {
        guard HKHealthStore.isHealthDataAvailable(), isAuthorized,
              workout.end > workout.start else { return false }

        let predicate = HKQuery.predicateForSamples(
            withStart: workout.start.addingTimeInterval(-30),
            end: workout.end.addingTimeInterval(30),
            options: .strictStartDate
        )
        if await hasSample(ofType: workoutType, predicate: predicate) {
            return true
        }

        let activityType = Self.hkWorkoutActivityType(for: workout.activityType, name: workout.name)
        let config = HKWorkoutConfiguration()
        config.activityType = activityType
        let builder = HKWorkoutBuilder(healthStore: healthStore, configuration: config, device: nil)

        do {
            try await builder.beginCollection(at: workout.start)

            var samples: [HKSample] = []
            if workout.calories > 0,
               let energyType = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) {
                let qty = HKQuantity(unit: .kilocalorie(), doubleValue: Double(workout.calories))
                samples.append(HKQuantitySample(type: energyType, quantity: qty, start: workout.start, end: workout.end))
            }
            if workout.distanceMeters > 0 {
                let distId: HKQuantityTypeIdentifier = activityType == .cycling ? .distanceCycling
                    : activityType == .swimming ? .distanceSwimming
                    : .distanceWalkingRunning
                if let distType = HKQuantityType.quantityType(forIdentifier: distId) {
                    let qty = HKQuantity(unit: .meter(), doubleValue: Double(workout.distanceMeters))
                    samples.append(HKQuantitySample(type: distType, quantity: qty, start: workout.start, end: workout.end))
                }
            }
            if !samples.isEmpty {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    builder.add(samples) { _, error in
                        if let error {
                            continuation.resume(throwing: error)
                        } else {
                            continuation.resume(returning: ())
                        }
                    }
                }
            }

            try await builder.endCollection(at: workout.end)
            _ = try await builder.finishWorkout()
            lastSyncDate = Date()
            return true
        } catch {
            log.add("Failed to save workout (\(workout.name)): \(error.localizedDescription)")
            return false
        }
    }

    private static func hkWorkoutActivityType(for samsungType: Int, name: String) -> HKWorkoutActivityType {
        let lower = name.lowercased()
        if lower.contains("run") || lower.contains("treadmill") || lower.contains("jog") { return .running }
        if lower.contains("walk") { return .walking }
        if lower.contains("cycl") || lower.contains("bike") || lower.contains("spinning") { return .cycling }
        if lower.contains("swim") { return .swimming }
        if lower.contains("hik") { return .hiking }
        if lower.contains("yoga") { return .yoga }
        if lower.contains("pilates") { return .pilates }
        if lower.contains("elliptical") { return .elliptical }
        if lower.contains("row") { return .rowing }
        if lower.contains("stair") || lower.contains("step machine") { return .stairClimbing }
        if lower.contains("weight") || lower.contains("strength") || lower.contains("squat") || lower.contains("deadlift") {
            return .traditionalStrengthTraining
        }
        if lower.contains("hiit") || lower.contains("circuit") || lower.contains("interval") {
            return .highIntensityIntervalTraining
        }
        if lower.contains("dance") { return .socialDance }
        if lower.contains("box") || lower.contains("martial") { return .boxing }
        if lower.contains("tennis") { return .tennis }
        if lower.contains("badminton") { return .badminton }
        if lower.contains("basketball") { return .basketball }
        if lower.contains("soccer") || lower.contains("football") { return .soccer }
        if lower.contains("jump rope") { return .jumpRope }
        if lower.contains("ski") { return .downhillSkiing }
        return .other
    }

    private func hasSample(ofType sampleType: HKSampleType, predicate: NSPredicate) async -> Bool {
        await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sampleType,
                predicate: predicate,
                limit: 1,
                sortDescriptors: nil
            ) { _, results, _ in
                continuation.resume(returning: !(results?.isEmpty ?? true))
            }
            healthStore.execute(query)
        }
    }
}
