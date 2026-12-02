import Foundation

// MARK: - MuscleBudget
//
// Muscle-group budget for ALL groups, not just legs: legs,
// arms/shoulders, back/lats, chest, core. Every session writes load
// into each group it taxes, across all selected sports, and the daily
// pass reads recent load per group before deciding a session.
//
// Example of why this exists: swim uses arms and so does a lift day;
// bike uses core. Without a shared budget the model stacks them.
//
// A budget is a weekly load allowance per group, scaled from the user's
// hours/week and experience. Used load is the sum of session-RPE load
// (or TSS where power exists) distributed by the session's per-group
// fractions over the last 7 days. Over budget → the daily pass eases
// or moves the session that would tax that group, and says why in
// one line.

public struct MuscleGroupBudget: Sendable {
    public let group: MuscleGroup
    /// Weekly allowance, in load units (TSS / session-RPE load).
    public let budgetLoad: Double
    /// Load used in the last 7 days.
    public let usedLoad: Double

    public var remainingLoad: Double { max(0, budgetLoad - usedLoad) }
    public var utilisation: Double { budgetLoad > 0 ? usedLoad / budgetLoad : 0 }
    public var isOverBudget: Bool { usedLoad > budgetLoad }
    public var isNearBudget: Bool { utilisation >= 0.8 && !isOverBudget }
}

public enum MuscleBudget {

    /// Weekly load budget, the base the muscle budgets and week shape
    /// scale from (verified live model): budget = max(160, hours/week × 55)
    /// × push multiplier {1: 0.8, 2: 0.9, 3: 1.0, 4: 1.1, 5: 1.2}.
    /// FLAGGED in the science check: 55 load per hour, the 160 floor and
    /// the push multipliers are the model's own calibration, no published
    /// source.
    public static func weeklyLoadBudget(hoursPerWeek: Double, push: Int) -> Double {
        max(160, hoursPerWeek * 55) * ModelTuning.pushMultiplier(push)
    }

    /// Muscle-group budget splits (verified live model). Sums to 1.27 by
    /// design — groups overlap, so the split is not a partition.
    public static let groupSplits: [MuscleGroup: Double] = [
        .legs: 0.50, .core: 0.25, .armsShoulders: 0.22, .backLats: 0.18, .chest: 0.12,
    ]

    /// Weekly budget per group: weekly load budget × group split.
    public static func weeklyBudget(
        for group: MuscleGroup,
        hoursPerWeek: Double,
        push: Int
    ) -> Double {
        weeklyLoadBudget(hoursPerWeek: hoursPerWeek, push: push) * (groupSplits[group] ?? 0)
    }

    /// Weekly budget per group. Base 100 load units per group at a
    /// moderate week, scaled by hours/week and experience. Legs get a
    /// larger share for a cyclist; the split is a starting heuristic,
    /// shown in Debug, and the budget itself is never a hard physiological
    /// claim — it is a stacking guard.
    ///
    /// NOTE: the live model now scales budgets from the weekly load
    /// budget (see `weeklyBudget(for:hoursPerWeek:push:)`). This
    /// experience-scaled variant is kept for callers that only know
    /// experience, not push level.
    public static func weeklyBudget(
        for group: MuscleGroup,
        hoursPerWeek: Double,
        experience: ExperienceLevel
    ) -> Double {
        let hoursFactor = max(0.5, min(2.0, hoursPerWeek / 7.0))
        let experienceFactor: Double
        switch experience {
        case .newbie: experienceFactor = 0.7
        case .intermediate: experienceFactor = 1.0
        case .experienced: experienceFactor = 1.3
        }
        let groupShare: Double
        switch group {
        case .legs: groupShare = 1.4
        case .armsShoulders: groupShare = 1.0
        case .backLats: groupShare = 1.0
        case .chest: groupShare = 0.9
        case .core: groupShare = 1.1
        }
        return 100 * hoursFactor * experienceFactor * groupShare
    }

    /// How one session distributes its load across muscle groups.
    /// Fractions sum to 1.0. These are stated heuristics (visible in
    /// Debug and in Learn's science check), not measured physiology.
    /// Verified live model: cycling legs 70% / core 20% / arms 10%;
    /// running legs 75% / core 15% / arms 10%; swimming arms 40% /
    /// back 25% / chest 15% / core 10% / legs 10%.
    public static func loadFractions(
        sport: Sport,
        sessionKind: String
    ) -> [MuscleGroup: Double] {
        switch sport {
        case .cycling:
            // Bike: mostly legs, meaningful core.
            return [.legs: 0.7, .core: 0.2, .armsShoulders: 0.1]
        case .running:
            return [.legs: 0.75, .core: 0.15, .armsShoulders: 0.1]
        case .swimming:
            return [.armsShoulders: 0.4, .backLats: 0.25, .chest: 0.15, .core: 0.1, .legs: 0.1]
        case .strength:
            if sessionKind == StrengthSessionKind.aLegs.rawValue {
                return [.legs: 0.8, .core: 0.2]
            } else if sessionKind == StrengthSessionKind.bUpperCore.rawValue {
                return [.armsShoulders: 0.35, .backLats: 0.3, .chest: 0.2, .core: 0.15]
            } else {
                return [.legs: 0.3, .armsShoulders: 0.25, .backLats: 0.2, .chest: 0.1, .core: 0.15]
            }
        case .other:
            return [.legs: 0.3, .armsShoulders: 0.2, .backLats: 0.15, .chest: 0.1, .core: 0.25]
        }
    }

    /// Strength writes from logged sets (verified live model): +3 load to
    /// each primary muscle's group per completed set, +1.5 to each
    /// secondary group. The exercise's own group is its primary; its
    /// `secondaryMuscleGroups` are the secondaries.
    public static func strengthSetWrites(
        exercises: [(definition: ExerciseDefinition, completedSets: Int)]
    ) -> [MuscleGroup: Double] {
        var writes: [MuscleGroup: Double] = [:]
        for (definition, sets) in exercises {
            guard sets > 0 else { continue }
            writes[definition.muscleGroup, default: 0] += 3 * Double(sets)
            for secondary in definition.secondaryMuscleGroups {
                writes[secondary, default: 0] += 1.5 * Double(sets)
            }
        }
        return writes
    }

    /// Budgets for all groups from the last 7 days of sessions.
    /// Each session is (sport, sessionKind, load). Only sessions from
    /// SELECTED sports count — a non-selected sport contributes zero.
    public static func budgets(
        sessionsLast7Days: [(sport: Sport, sessionKind: String, load: Double)],
        selectedSports: Set<Sport>,
        hoursPerWeek: Double,
        experience: ExperienceLevel
    ) -> [MuscleGroupBudget] {
        var used: [MuscleGroup: Double] = [:]
        for session in sessionsLast7Days where selectedSports.contains(session.sport) {
            for (group, fraction) in loadFractions(sport: session.sport, sessionKind: session.sessionKind) {
                used[group, default: 0] += session.load * fraction
            }
        }
        return MuscleGroup.allCases.map { group in
            MuscleGroupBudget(
                group: group,
                budgetLoad: weeklyBudget(for: group, hoursPerWeek: hoursPerWeek, experience: experience),
                usedLoad: used[group] ?? 0
            )
        }
    }

    /// Groups that are over (or near) budget — the daily pass checks
    /// these before prescribing a session that taxes them.
    public static func groupsOverBudget(_ budgets: [MuscleGroupBudget]) -> [MuscleGroup] {
        budgets.filter(\.isOverBudget).map(\.group)
    }
}
