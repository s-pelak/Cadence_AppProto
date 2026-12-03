import Foundation

// MARK: - CapabilityTracker
//
// Per-zone capability levels, 1–10 per sport, in the spirit of
// TrainerRoad Progression Levels. Levels are scored from completed
// workouts and post-workout surveys; they move independently per sport
// and per zone, and they DECAY after missed time.
//
// - Nail sessions (completed at target, RPE derivative rule: ≤ 2
//   once, or two ≤ 5 in the same rung) → the level moves up; the
//   next session in that zone gets harder. No RPE → never up.
// - Struggle (missed reps / targets, RPE 9–10) → the level moves down;
//   the next session gets easier.
// - Decay: a zone with no completed session for 14+ days loses a level
//   per additional 14 days, down to a floor of 1. Fitness is not kept
//   on paper after months away.
//
// Levels are the mid-term memory of the weekly re-plan. They are never
// shown as a rank against other riders and never invented: a zone with
// no completed workouts has no level (nil), not a starting level.

public struct CapabilityLevel: Sendable, Codable {
    public let sport: Sport
    /// e.g. "Endurance", "Sweet spot", "Threshold", "VO2max", "Sprint".
    public let zone: String
    /// 1–10.
    public let level: Int
    public let lastSessionDate: Date?
    public let sessionsCompleted: Int
}

public enum CapabilityTracker {

    public static let minLevel = 1
    public static let maxLevel = 10
    /// Decay starts after this many days without a session in the zone.
    public static let decayGraceDays = 14
    /// One level lost per additional block of days without training.
    public static let decayBlockDays = 14

    // MARK: Ratio-based capability levels (verified live model)

    /// One cycling zone's capability spec: best mean-max power over
    /// `durationSec` in the last 42 days, divided by FTP × `fractionOfFTP`.
    public struct ZoneSpec: Sendable {
        public let zone: String
        public let durationSec: Int
        public let fractionOfFTP: Double
    }

    /// Endurance 60 min × 0.65 · Tempo 20 min × 0.80 · Sweet spot
    /// 20 min × 0.90 · Threshold 20 min × 1.00 · VO2max 5 min × 1.15.
    public static let cyclingZoneSpecs: [ZoneSpec] = [
        ZoneSpec(zone: "Endurance", durationSec: 3600, fractionOfFTP: 0.65),
        ZoneSpec(zone: "Tempo", durationSec: 1200, fractionOfFTP: 0.80),
        ZoneSpec(zone: "Sweet spot", durationSec: 1200, fractionOfFTP: 0.90),
        ZoneSpec(zone: "Threshold", durationSec: 1200, fractionOfFTP: 1.00),
        ZoneSpec(zone: "VO2max", durationSec: 300, fractionOfFTP: 1.15),
    ]

    /// Ratio bands (verified live model): ≥1.05 → L5, ≥1.00 → L4,
    /// ≥0.95 → L3, ≥0.88 → L2, else L1. Practice, not physiology
    /// (TrainerRoad-style progression levels, adapted).
    public static func levelFromRatio(_ ratio: Double) -> Int {
        if ratio >= 1.05 { return 5 }
        if ratio >= 1.00 { return 4 }
        if ratio >= 0.95 { return 3 }
        if ratio >= 0.88 { return 2 }
        return 1
    }

    /// Capability level for one zone from the best mean-max power in the
    /// last 42 days. Nil when there are no efforts — never an invented
    /// level.
    public static func level(zone: ZoneSpec, bestWatts: Int?, ftpWatts: Int) -> Int? {
        guard let bestWatts, ftpWatts > 0 else { return nil }
        return levelFromRatio(Double(bestWatts) / (Double(ftpWatts) * zone.fractionOfFTP))
    }

    /// Level after one completed session in the zone — the RPE
    /// derivative rule (v57), the ONE engine. It reads the last two
    /// RPEs IN THE SAME RUNG (most recent first), not one session in
    /// isolation:
    /// - No RPE logged → HOLD, never up. A completed on-target ride
    ///   with no RPE is a demonstration, not ownership.
    /// - RPE ≤ 2 once → up a rung (the work was trivially easy).
    /// - Two RPEs ≤ 5 in a row → up a rung (owned).
    /// - RPE ≥ 9 once → down a rung.
    /// - Missed targets / reps, or a real bail → down a rung.
    /// - Everything else → hold.
    ///
    /// SUPERSEDED (Dec 3): the old cycling owned rule — "completed
    /// at target with RPE ≤ 7 moves up", and especially "no RPE moves
    /// up" — is removed. RPE ≤ 7 is the STRENGTH rule only
    /// (StrengthProgression.nextStep, per-set RIR, Helms/Zourdos),
    /// where it still stands. Strength uses a two-session
    /// repeatability gate before any rung graduation; cycling uses
    /// the two-in-a-rung table above.
    public static func levelAfterSession(
        currentLevel: Int?,
        completedAtTarget: Bool,
        lastTwoRpesInSameRung: [Int?]
    ) -> Int {
        // No history yet: a first completed session establishes level 1
        // (or 2 when it was nailed outright — RPE ≤ 2). Nothing is assumed.
        guard let current = currentLevel else {
            if completedAtTarget, let rpe = lastTwoRpesInSameRung.first, let rpe, rpe <= 2 { return 2 }
            return 1
        }
        var level = current
        if completedAtTarget {
            let rpes = lastTwoRpesInSameRung
            let latest = rpes.first ?? nil
            let previous = rpes.count > 1 ? rpes[1] : nil
            if let latest, latest <= 2 {
                level += 1
            } else if let latest, let previous, latest <= 5, previous <= 5 {
                level += 1
            } else if let latest, latest >= 9 {
                level -= 1
            }
            // No RPE, or an RPE in 3–8 without a second ≤ 5: hold.
        } else {
            // Missed targets / reps → step down.
            level -= 1
        }
        return min(maxLevel, max(minLevel, level))
    }

    /// Decay after missed time. Returns the decayed level and whether
    /// it changed, so the weekly re-plan can say why in one line.
    public static func decayedLevel(
        level: Int,
        lastSessionDate: Date?,
        today: Date = Date()
    ) -> (level: Int, decayed: Bool) {
        guard let last = lastSessionDate else { return (level, false) }
        let daysSince = Calendar.current.dateComponents([.day], from: last, to: today).day ?? 0
        guard daysSince > decayGraceDays else { return (level, false) }
        let blocks = (daysSince - decayGraceDays) / decayBlockDays + 1
        let decayed = max(minLevel, level - blocks)
        return (decayed, decayed != level)
    }

    /// Capability gate for the weekly re-plan: zones with no completed
    /// sessions have no level and are planned at the entry level, with
    /// the plan labelled as an entry week — never as a level the user
    /// has not earned.
    public static func entryLevel(forExperience experience: ExperienceLevel) -> Int {
        switch experience {
        case .newbie: return 1
        case .intermediate: return 3
        case .experienced: return 5
        }
    }
}
