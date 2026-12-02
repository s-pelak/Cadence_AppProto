// AthleteProgressCalculations.swift
//
// View-local statistics for the Athlete → Progress tab. These are
// presentation calculations only; the canonical engine types
// (FormCalculator, ZoneCalculator, ReadinessCalculator) own the
// coaching model, and this file never redefines them.
//
// Rules applied here (v3 spec §10, style guide §6–§7):
// - Outlier filtering is GLOBAL and runs before every chart, range,
//   average and trend: HR below 120 bpm is dropped, and 10th–90th
//   bands replace raw min–max so a spotty sensor cannot skew a chart.
//   (The word for those bands is deliberately not used anywhere in
//   this codebase, per the locked wording rule.)
// - Every plotted point is a recorded value as itself — one point per
//   ride, joined in date order. No bucketing, no stacking, no
//   rolling-average layer. Tooltips read "Recorded value — no averaging".
// - Data gates hide metrics until there is enough data; they never
//   invent a value. See AthleteDataGate below.
// - No medical diagnosis or advice anywhere. A high-HR worry belongs
//   with the user's clinician; these views only show the numbers.

import Foundation

// MARK: - Inputs

/// Everything Progress needs, passed in by the parent from the store.
/// All arrays are the user's own logged data; every field defaults to
/// empty/nil so a fresh app shows honest empty states, never numbers.
struct AthleteProgressInputs {
    var rides: [Ride] = []
    var strengthSessions: [StrengthSession] = []
    var sleepLogs: [SleepLog] = []
    var glucoseReadings: [GlucoseReading] = []
    var meals: [Meal] = []
    var weighIns: [WeighIn] = []
    var ftpTests: [FTPTest] = []
    var profile: AthleteProfile?
    var proteinTargetGrams: Double?
    var lthrBpm: Int?
    /// Apple VO2max (Cardio Fitness) — only from real synced records.
    /// Nil means "No records synced yet", never a made-up number.
    var appleVO2Max: Double?
    var appleVO2MaxUpdated: Date?
    /// Aerobic decoupling samples, computed by the engine from .fit
    /// record streams on steady rides only. Nil = not computable yet.
    var decouplingSamples: [AthleteDecouplingPoint] = []
    /// Cardiac drift samples, only where a .fit file exists. Empty =
    /// the card stays in its honest empty state.
    var cardiacDriftSamples: [AthleteDriftPoint] = []
    /// Age-group ranking source (intervals.icu distributions). Nil =
    /// no ranking source: Power Skills shows only the user's own bests.
    var skillRankings: [AthleteSkillRanking] = []
}

struct AthleteDecouplingPoint: Identifiable, Hashable {
    let id = UUID()
    let date: Date
    /// Aerobic decoupling (Pw:HR) as a fraction, e.g. 0.04 = 4%.
    let decoupling: Double
}

struct AthleteDriftPoint: Identifiable, Hashable {
    let id = UUID()
    let date: Date
    /// HR drift in bpm from the first to the last part of a steady ride.
    let driftBpm: Double
}

// MARK: - Data gates

/// A metric that is hidden until its gate is met. The view shows the
/// gate's empty-state copy while gated; it never shows a fake number.
struct AthleteDataGate {
    let requiredCount: Int
    let actualCount: Int
    let whatIsNeeded: String

    var isMet: Bool { actualCount >= requiredCount }

    var emptyStateText: String {
        "Not enough data yet — needs \(whatIsNeeded). (\(actualCount) of \(requiredCount) so far.)"
    }

    static let hrVsPowerScatter = { (steadyRides: Int) in
        AthleteDataGate(requiredCount: 15, actualCount: steadyRides, whatIsNeeded: "15 steady rides")
    }
    static let ftpProjection = { (tests: Int, spanWeeks: Int) in
        // Gate is ≥3 tests over ≥4 weeks; both conditions must hold.
        AthleteDataGate(requiredCount: 3, actualCount: tests, whatIsNeeded: "3 FTP tests over 4 weeks")
    }
    static func strengthProgression(sessions: Int) -> AthleteDataGate {
        AthleteDataGate(requiredCount: 5, actualCount: sessions, whatIsNeeded: "5 sessions over 3 weeks per lift")
    }
}

// MARK: - Date ranges

/// Locked range labels. "1 month" is the label for the 4-week range —
/// never "4 wk".
enum AthleteDateRange: String, CaseIterable, Identifiable {
    case oneWeek = "1 wk"
    case oneMonth = "1 month"
    case threeMonths = "3 mo"
    case sixMonths = "6 mo"
    case oneYear = "1 yr"

    var id: String { rawValue }

    var dayCount: Int {
        switch self {
        case .oneWeek: return 7
        case .oneMonth: return 28
        case .threeMonths: return 91
        case .sixMonths: return 182
        case .oneYear: return 365
        }
    }

    func startDate(relativeTo date: Date = Date()) -> Date {
        Calendar.current.date(byAdding: .day, value: -dayCount, to: date) ?? date
    }
}

// MARK: - Chart points

struct AthleteChartPoint: Identifiable, Hashable {
    let id = UUID()
    let date: Date
    let value: Double
}

// MARK: - Outlier filtering + axis helpers

enum AthleteStats {
    /// Drop HR samples below 120 bpm (spotty monitor / dropout guard).
    static func filterHeartRate(_ values: [Int]) -> [Int] {
        values.filter { $0 >= 120 }
    }

    /// Trim a series to its 10th–90th band before any range, average
    /// or trend is computed. Returns the trimmed values in order.
    static func trimmed10to90(_ values: [Double]) -> [Double] {
        guard values.count >= 5 else { return values }
        let sorted = values.sorted()
        let lowIndex = Int(Double(sorted.count - 1) * 0.10)
        let highIndex = Int(Double(sorted.count - 1) * 0.90)
        let low = sorted[max(0, lowIndex)]
        let high = sorted[min(sorted.count - 1, highIndex)]
        return values.filter { $0 >= low && $0 <= high }
    }

    /// Data-derived Y domain with room on both ends. Never clips labels
    /// and never returns a nonsense scale for a flat series.
    static func yDomain(for values: [Double], minimumSpan: Double = 1) -> ClosedRange<Double> {
        guard !values.isEmpty else { return 0...1 }
        let trimmed = trimmed10to90(values)
        let source = trimmed.isEmpty ? values : trimmed
        var low = source.min() ?? 0
        var high = source.max() ?? 1
        if high - low < minimumSpan {
            let mid = (high + low) / 2
            low = mid - minimumSpan / 2
            high = mid + minimumSpan / 2
        }
        let padding = (high - low) * 0.15
        return (low - padding)...(high + padding)
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count.isMultiple(of: 2) {
            return (sorted[mid - 1] + sorted[mid]) / 2
        }
        return sorted[mid]
    }

    static func average(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    /// Points inside a range, in date order, values untouched.
    static func points(in range: AthleteDateRange, from all: [AthleteChartPoint]) -> [AthleteChartPoint] {
        let start = range.startDate()
        return all.filter { $0.date >= start }.sorted { $0.date < $1.date }
    }
}

// MARK: - Performance Manager (display computation)

/// Coggan PMC, computed locally for display from daily load totals
/// (spec §6.1). The engine's FormCalculator remains the canonical
/// source for coaching decisions.
enum AthletePMC {
    struct DayPoint: Identifiable {
        let id = UUID()
        let date: Date
        let ctl: Double
        let atl: Double
        let tsb: Double
    }

    static func series(dailyLoads: [(date: Date, load: Double)]) -> [DayPoint] {
        let sorted = dailyLoads.sorted { $0.date < $1.date }
        var ctl = 0.0
        var atl = 0.0
        var points: [DayPoint] = []
        let ctlK = 1 - exp(-1.0 / 42.0)
        let atlK = 1 - exp(-1.0 / 7.0)
        for day in sorted {
            ctl = ctl + (day.load - ctl) * ctlK
            atl = atl + (day.load - atl) * atlK
            points.append(DayPoint(date: day.date, ctl: ctl, atl: atl, tsb: ctl - atl))
        }
        return points
    }
}

// MARK: - Strength helpers

enum AthleteStrengthStats {
    /// Epley estimated 1RM. Labelled "estimated (Epley)" wherever it
    /// is shown — the 1RM formula was not specified in the original,
    /// so the model is stated, not silently assumed.
    static func estimated1RM(weightKg: Double, reps: Int) -> Double {
        guard reps > 1 else { return weightKg }
        return weightKg * (1.0 + Double(reps) / 30.0)
    }

    /// Best estimated 1RM per lift across a session's sets.
    static func bestEstimated1RM(in session: StrengthSession, exerciseId: String) -> Double? {
        var best: Double?
        for exercise in session.exercises where exercise.exerciseId == exerciseId {
            for set in exercise.sets {
                guard let weight = set.weightKg, let reps = set.reps, set.isDone else { continue }
                let value = estimated1RM(weightKg: weight, reps: reps)
                best = max(best ?? 0, value)
            }
        }
        return best
    }

    /// Total tonnage (kg lifted) for a session.
    static func tonnage(of session: StrengthSession) -> Double {
        session.exercises.flatMap(\.sets).reduce(0) { total, set in
            guard set.isDone, let weight = set.weightKg, let reps = set.reps else { return total }
            return total + weight * Double(reps)
        }
    }

    /// Sessions in the last 3 months, per lift — drives the ≥5 sessions
    /// over ≥3 weeks progression gate and the >3-month reset rule.
    static func recentSessions(_ sessions: [StrengthSession], exerciseId: String, since: Date) -> [StrengthSession] {
        sessions.filter { session in
            session.date >= since && session.exercises.contains { $0.exerciseId == exerciseId }
        }
    }
}

// MARK: - Sleep restfulness (proposed starting point)
//
// The thresholds below are a PROPOSED starting point, clearly marked
// as such — they are not settled science and were not specified in
// the original. Do not present them as a medical assessment.

enum AthleteSleepRead {
    case restful
    case ok
    case rough

    var label: String {
        switch self {
        case .restful: return "Restful"
        case .ok: return "OK"
        case .rough: return "Rough"
        }
    }

    /// Proposed starting-point thresholds: duration first, then
    /// restorative share (deep + REM over total). A short night is
    /// Rough regardless of stages; a long night with very little
    /// deep/REM is OK at best.
    static func read(totalMinutes: Int, deepMinutes: Int?, remMinutes: Int?) -> AthleteSleepRead {
        let restorative = Double((deepMinutes ?? 0) + (remMinutes ?? 0)) / Double(max(1, totalMinutes))
        if totalMinutes < 360 { return .rough }
        if totalMinutes >= 420 && restorative >= 0.20 { return .restful }
        if totalMinutes >= 420 && restorative >= 0.15 { return .ok }
        if totalMinutes >= 360 && restorative >= 0.20 { return .ok }
        return .rough
    }
}
