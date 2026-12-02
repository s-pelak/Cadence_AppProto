import Foundation

// MARK: - SyncCoordinator
//
// Aggregates weekly synced-workout stats per source for the Debug view:
// counts, loads, and what landed. This is the diagnostics surface for
// the daily sync — what arrived from each source, what was deduped, and
// what is missing — so the owner can tell "not synced" apart from
// "no data".
//
// The daily sync itself is pull-only by default (intervals.icu +
// Apple Health, ~08:40 local). The ONLY push in the entire app is the
// user-tapped Push to intervals button on a manually-added .fit ride.
//
// Stale-source guards live here too: an external value must never
// overwrite local truth (e.g. a stale external weight or FTP).

public struct SyncedSourceStats: Sendable {
    public let source: RideSource
    public let weekStartDate: Date
    /// Number of workouts that landed from this source this week.
    public let workoutCount: Int
    /// Total load (TSS / session-RPE) that landed.
    public let totalLoad: Double
    /// What landed, in words — e.g. "3 rides, 1 strength session".
    public let whatLanded: [String]
    /// What was expected but missing, in words — e.g. "no sleep logged".
    public let gaps: [String]
}

public struct DailySyncSummary: Sendable {
    public let date: Date
    public let newRides: Int
    public let newStrengthSessions: Int
    public let sleepMinutes: Int?
    public let restingHRBpm: Int?
    public let hrvMs: Double?
    public let glucoseReadings: Int
    public let gaps: [String]
}

public enum SyncCoordinator {

    /// Weekly stats per source, for the Debug view. Rides and strength
    /// sessions are counted from the local store (the store is the
    /// record of what landed, whatever the source was).
    public static func weeklyStats(
        rides: [Ride],
        strengthSessions: [StrengthSession],
        sleepLogs: [SleepLog],
        glucoseReadings: [GlucoseReading],
        weekStartDate: Date
    ) -> [SyncedSourceStats] {
        let calendar = Calendar.current
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: weekStartDate) ?? weekStartDate
        func inWeek(_ date: Date) -> Bool { date >= weekStartDate && date < weekEnd }

        var stats: [SyncedSourceStats] = []
        for source in [RideSource.fitFile, .intervalsImport, .healthKit, .manual] {
            let weekRides = rides.filter { $0.source == source && inWeek($0.startDate) }
            let weekStrength = strengthSessions.filter { $0.source == source && inWeek($0.date) }
            let load = weekRides.compactMap { $0.loadForPMC() }.reduce(0, +)
                + weekStrength.compactMap(\.sessionRPELoad).reduce(0, +)
            var landed: [String] = []
            if !weekRides.isEmpty { landed.append("\(weekRides.count) ride\(weekRides.count == 1 ? "" : "s")") }
            if !weekStrength.isEmpty { landed.append("\(weekStrength.count) strength session\(weekStrength.count == 1 ? "" : "s")") }
            stats.append(SyncedSourceStats(
                source: source,
                weekStartDate: weekStartDate,
                workoutCount: weekRides.count + weekStrength.count,
                totalLoad: load,
                whatLanded: landed,
                gaps: []
            ))
        }

        // Gaps: what was expected but missing this week. Reported in
        // words, never as a failure for a normal delay.
        var gaps: [String] = []
        let weekSleep = sleepLogs.filter { inWeek($0.morningDate) && !$0.isNap }
        if weekSleep.isEmpty { gaps.append("No sleep logged this week") }
        let weekGlucose = glucoseReadings.filter { !$0.isPending && inWeek($0.timestamp) }
        if weekGlucose.isEmpty { gaps.append("CGM not yet flowing") }
        if !gaps.isEmpty, var first = stats.first {
            first = SyncedSourceStats(
                source: first.source,
                weekStartDate: first.weekStartDate,
                workoutCount: first.workoutCount,
                totalLoad: first.totalLoad,
                whatLanded: first.whatLanded,
                gaps: gaps
            )
            stats[0] = first
        }
        return stats
    }

    /// One-line daily summary of what was new and any gaps. If nothing
    /// new arrived, say so in one line and do not re-report old data
    /// as new.
    public static func dailySummary(
        date: Date,
        newRides: [Ride],
        newStrengthSessions: [StrengthSession],
        sleep: SleepLog?,
        glucoseReadings: [GlucoseReading]
    ) -> DailySyncSummary {
        var gaps: [String] = []
        if sleep == nil { gaps.append("No sleep logged") }
        if glucoseReadings.isEmpty { gaps.append("CGM not yet flowing") }
        return DailySyncSummary(
            date: date,
            newRides: newRides.count,
            newStrengthSessions: newStrengthSessions.count,
            sleepMinutes: sleep?.totalMinutes,
            restingHRBpm: sleep?.restingHRBpm,
            hrvMs: sleep?.hrvMs,
            glucoseReadings: glucoseReadings.count,
            gaps: gaps
        )
    }

    /// Stale-source guard: an external weight or FTP must never
    /// overwrite the tracker value. Returns true when the external
    /// value may be adopted (i.e. it is newer than the local value's
    /// source date and the local value was not set by the user).
    /// In practice the tracker weight/FTP change ONLY from a new
    /// in-app weigh-in / logged FTP test.
    public static func mayAdoptExternalValue(
        externalDate: Date?,
        localDate: Date?,
        localValueWasUserSet: Bool
    ) -> Bool {
        if localValueWasUserSet { return false }
        guard let externalDate, let localDate else { return false }
        return externalDate > localDate
    }
}
