import Foundation
import SwiftData

// MARK: - GlucoseReading
//
// One CGM or finger-stick reading. Glucose is observational and
// analytical only: it NEVER feeds readiness or any training decision,
// and it NEVER produces dosing advice. Trends, not treatment decisions.
//
// Data-quality rules:
// - Raw 5-minute samples are tried first. An hourly fallback must be
//   tagged explicitly as hourly (granularity = .hourly) and never
//   presented as 5-minute readings.
// - Imported batches stay pending (isPending = true, invisible to all
//   charts and Coach) until the user activates them.
// - Dedupe: date + time + value.
// - CGM reaches Apple Health with a 3-hour Dexcom delay: an empty
//   current morning is normal and is reported as "not yet flowing",
//   not as an error.
// - Charts break the line across gaps; never interpolate across months.

@Model
public final class GlucoseReading {
    public var id: UUID
    var timestamp: Date
    /// mg/dL.
    var valueMgDl: Double
    var context: GlucoseContext
    var source: GlucoseSource
    var granularity: GlucoseGranularity
    /// Pending imported batches are invisible to charts/Coach until activated.
    var isPending: Bool

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        valueMgDl: Double,
        context: GlucoseContext = .cgm,
        source: GlucoseSource = .healthKit,
        granularity: GlucoseGranularity = .fiveMinute,
        isPending: Bool = false
    ) {
        self.id = id
        self.timestamp = timestamp
        self.valueMgDl = valueMgDl
        self.context = context
        self.source = source
        self.granularity = granularity
        self.isPending = isPending
    }
}

// MARK: - Glucose statistics helpers (Clarity-style)
//
// Time in range, average, GMI and CV. These are descriptive statistics
// over the user's own readings — never a treatment recommendation.

public enum GlucoseStats {
    /// Time in range: share of readings inside the user's target range.
    /// The standard 70–180 mg/dL band is the default; the user's own
    /// range (AppSettings) is what "stable" means for them.
    public static func timeInRange(
        readings: [GlucoseReading],
        lowMgDl: Double,
        highMgDl: Double
    ) -> Double? {
        let values = readings.filter { !$0.isPending }.map(\.valueMgDl)
        guard !values.isEmpty else { return nil }
        let inRange = values.filter { $0 >= lowMgDl && $0 <= highMgDl }.count
        return Double(inRange) / Double(values.count)
    }

    public static func averageMgDl(readings: [GlucoseReading]) -> Double? {
        let values = readings.filter { !$0.isPending }.map(\.valueMgDl)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    /// GMI (%) = 3.31 + 0.02392 × mean glucose in mg/dL.
    public static func gmi(meanMgDl: Double) -> Double {
        3.31 + 0.02392 * meanMgDl
    }

    /// Coefficient of variation (%) = (SD / mean) × 100.
    public static func coefficientOfVariation(readings: [GlucoseReading]) -> Double? {
        let values = readings.filter { !$0.isPending }.map(\.valueMgDl)
        guard values.count > 1 else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        guard mean > 0 else { return nil }
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
        return (variance.squareRoot() / mean) * 100
    }

    /// Exercise glucose trends need 5-minute readings. Hourly data is
    /// too coarse and must be flagged as such with an honest empty
    /// state — never presented as 5-minute readings.
    public static func hasFiveMinuteCoverage(readings: [GlucoseReading], in window: ClosedRange<Date>) -> Bool {
        readings.contains { !$0.isPending && $0.granularity == .fiveMinute && window.contains($0.timestamp) }
    }
}

// MARK: - SleepLog
//
// One night of sleep, keyed by morning date. Total = Core + Deep + REM
// + Unspecified asleep stages (awake and in-bed excluded). Daytime naps
// are excluded from night totals. Manual entry is the fallback; the
// app never writes sleep to HealthKit.

@Model
public final class SleepLog {
    public var id: UUID
    /// Keyed by morning date.
    var morningDate: Date
    var totalMinutes: Int
    var coreMinutes: Int?
    var deepMinutes: Int?
    var remMinutes: Int?
    var awakeMinutes: Int?
    var restingHRBpm: Int?
    var hrvMs: Double?
    var restfulnessLabel: RestfulnessLabel?
    var source: SleepSource
    /// True for a daytime nap; naps are excluded from night totals.
    var isNap: Bool

    init(
        id: UUID = UUID(),
        morningDate: Date = Date(),
        totalMinutes: Int = 0,
        coreMinutes: Int? = nil,
        deepMinutes: Int? = nil,
        remMinutes: Int? = nil,
        awakeMinutes: Int? = nil,
        restingHRBpm: Int? = nil,
        hrvMs: Double? = nil,
        restfulnessLabel: RestfulnessLabel? = nil,
        source: SleepSource = .manual,
        isNap: Bool = false
    ) {
        self.id = id
        self.morningDate = morningDate
        self.totalMinutes = totalMinutes
        self.coreMinutes = coreMinutes
        self.deepMinutes = deepMinutes
        self.remMinutes = remMinutes
        self.awakeMinutes = awakeMinutes
        self.restingHRBpm = restingHRBpm
        self.hrvMs = hrvMs
        self.restfulnessLabel = restfulnessLabel
        self.source = source
        self.isNap = isNap
    }

    /// Restorative share = (deep + REM) / total.
    var restorativeShare: Double? {
        guard totalMinutes > 0 else { return nil }
        let restorative = Double((deepMinutes ?? 0) + (remMinutes ?? 0))
        return restorative / Double(totalMinutes)
    }
}
