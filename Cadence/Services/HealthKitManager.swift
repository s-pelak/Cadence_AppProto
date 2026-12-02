import Foundation
import HealthKit

// MARK: - HealthKitManager
//
// Apple Health / HealthKit access for the iOS rebuild. The original
// tracker reached Apple Health through an external pull; this is the
// iOS rebuild's HealthKit contract, mapped 1:1 from the data that pull
// actually queried.
//
// AUTHORISATION (read-only):
//   bloodGlucose, sleepAnalysis, restingHeartRate,
//   heartRateVariabilitySDNN, heartRate, workouts, bodyMass.
// WRITE SET: NONE. The app never writes any HealthKit type. If the user
// denies a type, that section shows its manual-entry fallback (sleep,
// weight) or an honest empty state (CGM) — never a crash or a blocking
// wall.
//
// Dexcom delay rule: CGM glucose reaches Apple Health with a 3-hour
// delay. An empty current morning is normal — display "not yet
// flowing", not an error. See glucoseStatus(lastReading:).
//
// SOURCE-OF-TRUTH RULE: ride power/HR/cadence come from the stored .fit
// record stream, never from HealthKit aggregates. HealthKit workouts
// are a supplementary cross-check / gap-detection source only.

public enum GlucoseFlowStatus: Sendable {
    /// Readings are arriving (last reading within the expected window).
    case flowing
    /// Nothing yet this morning, but within the 3-hour Dexcom delay —
    /// normal, not an error.
    case notYetFlowing
    /// No readings for several days — show the Dexcom fix instructions.
    case absent
}

public final class HealthKitManager: Sendable {
    private let store = HKHealthStore()

    public init() {}

    // MARK: Types

    public static var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = []
        if let glucose = HKObjectType.quantityType(forIdentifier: .bloodGlucose) { types.insert(glucose) }
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.insert(sleep) }
        if let rhr = HKObjectType.quantityType(forIdentifier: .restingHeartRate) { types.insert(rhr) }
        if let hrv = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) { types.insert(hrv) }
        if let hr = HKObjectType.quantityType(forIdentifier: .heartRate) { types.insert(hr) }
        if let workouts = HKObjectType.workoutType() { types.insert(workouts) }
        if let mass = HKObjectType.quantityType(forIdentifier: .bodyMass) { types.insert(mass) }
        return types
    }

    /// Write set: none. This app never writes to HealthKit.
    public static var writeTypes: Set<HKSampleType> { [] }

    public var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    // MARK: Authorisation

    public func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: Self.writeTypes, read: Self.readTypes)
    }

    public func authorizationStatus(for type: HKObjectType) -> HKAuthorizationStatus {
        store.authorizationStatus(for: type)
    }

    // MARK: Blood glucose

    /// Raw blood-glucose samples (mg/dL) in the range. Raw samples are
    /// tried first; any hourly fallback is tagged explicitly as hourly
    /// by the caller and never presented as 5-minute readings.
    public func bloodGlucoseSamples(from start: Date, to end: Date) async throws -> [GlucoseReading] {
        guard let type = HKObjectType.quantityType(forIdentifier: .bloodGlucose) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let samples = try await querySamples(type: type, predicate: predicate)
        let unit = HKUnit(from: "mg/dL")
        return samples.compactMap { sample in
            guard let quantitySample = sample as? HKQuantitySample else { return nil }
            return GlucoseReading(
                timestamp: quantitySample.startDate,
                valueMgDl: quantitySample.quantity.doubleValue(for: unit),
                context: .cgm,
                source: .healthKit,
                granularity: .fiveMinute,
                isPending: false
            )
        }
    }

    /// Glucose flow status for the "not yet flowing" wording. Dexcom
    /// reaches Apple Health with a 3-hour delay, so an empty current
    /// morning is normal early on.
    public func glucoseStatus(lastReading: Date?, now: Date = Date()) -> GlucoseFlowStatus {
        guard let last = lastReading else { return .absent }
        let hoursSince = now.timeIntervalSince(last) / 3600
        if hoursSince <= 4 { return .flowing }
        if hoursSince <= 72 { return .notYetFlowing }
        return .absent
    }

    // MARK: Sleep

    public struct NightSleep: Sendable {
        public let morningDate: Date
        public let totalMinutes: Int
        public let coreMinutes: Int?
        public let deepMinutes: Int?
        public let remMinutes: Int?
        public let awakeMinutes: Int?
    }

    /// Sleep for one night, keyed by morning date. Total = Core + Deep
    /// + REM + Unspecified asleep stages (awake and in-bed excluded).
    /// Daytime naps are excluded from night totals by the caller
    /// (samples whose morning date is not the queried morning).
    public func sleep(forMorningDate morning: Date) async throws -> NightSleep? {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }
        let calendar = Calendar.current
        let nightStart = calendar.date(byAdding: .hour, value: -12, to: calendar.startOfDay(for: morning)) ?? morning
        let predicate = HKQuery.predicateForSamples(withStart: nightStart, end: morning, options: .strictStartDate)
        let samples = try await querySamples(type: type, predicate: predicate)
        var core = 0, deep = 0, rem = 0, unspecified = 0, awake = 0
        for sample in samples {
            guard let category = sample as? HKCategorySample else { continue }
            let minutes = Int(category.endDate.timeIntervalSince(category.startDate) / 60)
            switch category.value {
            case HKCategoryValueSleepAnalysis.asleepCore.rawValue: core += minutes
            case HKCategoryValueSleepAnalysis.asleepDeep.rawValue: deep += minutes
            case HKCategoryValueSleepAnalysis.asleepREM.rawValue: rem += minutes
            case HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue: unspecified += minutes
            case HKCategoryValueSleepAnalysis.awake.rawValue: awake += minutes
            default: break // inBed and others do not count as sleep
            }
        }
        let total = core + deep + rem + unspecified
        guard total > 0 else { return nil }
        return NightSleep(
            morningDate: morning,
            totalMinutes: total,
            coreMinutes: core,
            deepMinutes: deep,
            remMinutes: rem,
            awakeMinutes: awake
        )
    }

    // MARK: Daily metrics (RHR / HRV / body mass)

    /// Most recent value of a quantity type before a date, or nil.
    public func latestQuantity(
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        before date: Date = Date()
    ) async throws -> (value: Double, date: Date)? {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: nil, end: date, options: .strictEndDate)
        let descriptor = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)
        let samples = try await querySamples(type: type, predicate: predicate, limit: 1, sortDescriptors: [descriptor])
        guard let sample = samples.first as? HKQuantitySample else { return nil }
        return (sample.quantity.doubleValue(for: unit), sample.startDate)
    }

    // MARK: Workouts

    /// HealthKit workouts in the range. Supplementary only — the .fit
    /// file / intervals.icu is the cycling source of truth (power exists
    /// there, not in Health). Used for cross-check / gap detection.
    public func workouts(from start: Date, to end: Date) async throws -> [HKWorkout] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
            ) { _, samples, error in
                if let error { continuation.resume(throwing: error); return }
                continuation.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            store.execute(query)
        }
    }

    // MARK: Private query helper

    private func querySamples(
        type: HKSampleType,
        predicate: NSPredicate,
        limit: Int = HKObjectQueryNoLimit,
        sortDescriptors: [NSSortDescriptor] = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
    ) async throws -> [HKSample] {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: type,
                predicate: predicate,
                limit: limit,
                sortDescriptors: sortDescriptors
            ) { _, samples, error in
                if let error { continuation.resume(throwing: error); return }
                continuation.resume(returning: samples ?? [])
            }
            store.execute(query)
        }
    }
}
