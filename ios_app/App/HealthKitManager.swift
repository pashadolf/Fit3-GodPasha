import Foundation
import HealthKit
import Combine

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
            oxygenSaturationType,
            sleepAnalysisType,
            workoutType
        ]
        let readTypes: Set<HKObjectType> = [
            heartRateType,
            stepCountType,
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
