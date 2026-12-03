// StrengthBuilder.swift
//
// Dynamic strength builder: builds one week's strength sessions from the
// 50-exercise library, plus the RPE/RIR autoregulation ladder and the
// owned-equipment rack snapper.
//
// Four inputs (per spec): (1) muscle groups actually trained in the last
// logged week — gaps lead; (2) the user's ranked strength goals; (3) the
// week's on-bike demands; (4) owned equipment. Never to failure is a hard
// rule at any setting.
//
// Wiring note: this file works on view-local TrainExercise and on plain
// inputs (last week's trained groups, ranked goals, bike load) so it compiles
// before the store lands. The coordinator resolves a logged StrengthSession's
// SessionExercise rows to TrainMuscleGroup values via the library and passes
// them in — the builder never guesses a session's muscles from its title.

import Foundation

// MARK: - Rack snapping
//
// Weight suggestions snap to weights the user actually owns; progressions
// step to the next owned weight up. At the heaviest owned weight the UI shows
// "top of your rack — progress with reps / tempo instead" — never a weight
// the user does not own.

enum TrainRackSnapper {
    /// Owned weights, ascending, in kg, from the user's equipment list.
    /// EquipmentItem.weightKg is the source; items without a weight (bands,
    /// pull-up bar) carry no rack weight and are ignored here.
    static func ownedWeights(from equipment: [EquipmentItem]) -> [Double] {
        Array(Set(equipment.compactMap(\.weightKg))).sorted()
    }

    /// Nearest owned weight to a target (ties go down — never overshoot).
    static func snap(_ target: Double, owned: [Double]) -> Double? {
        guard !owned.isEmpty else { return nil }
        return owned.min(by: { abs($0 - target) < abs($1 - target) })
    }

    /// Next owned weight above the current one, or nil at the top of the rack.
    static func stepUp(from current: Double, owned: [Double]) -> Double? {
        owned.first(where: { $0 > current + 0.001 })
    }

    /// Next owned weight below the current one, or nil at the bottom.
    static func stepDown(from current: Double, owned: [Double]) -> Double? {
        owned.reversed().first(where: { $0 < current - 0.001 })
    }

    static func isTopOfRack(_ weight: Double, owned: [Double]) -> Bool {
        guard let max = owned.max() else { return false }
        return weight >= max - 0.001
    }
}

// MARK: - Builder inputs / outputs

/// How hard the bike work is this week — one input, never the whole brief.
/// High bike load eases the legs session; it never cancels strength outright.
enum TrainBikeLoad: String, CaseIterable {
    case low, moderate, high
}

/// One built exercise row, ready for the logger.
struct TrainBuiltExercise: Identifiable {
    let id = UUID()
    let exercise: TrainExercise
    let sets: Int
    /// Target reps per set (coach sets the target; the user logs actuals).
    let targetReps: ClosedRange<Int>
    /// Suggested weight in kg, snapped to the rack. Nil for bodyweight moves.
    let suggestedWeightKg: Double?
    /// True when this is the heaviest owned weight — the row shows the
    /// top-of-rack note instead of a raise cue.
    let isTopOfRack: Bool
    /// Progression direction + reason shown on the row, e.g. "↑ one rack step — all sets topped at RPE 7".
    let progressionNote: String?
    /// Planned cost of this row (sets × reps × weight, per-side
    /// doubled), for the session sub-budget. Nil for unweighted rows.
    let costKg: Double?
}

/// One built session, with its one-line why.
struct TrainBuiltSession: Identifiable {
    let id = UUID()
    let kind: TrainSessionKind
    let title: String
    /// One-line why, e.g. "Legs were the gap last week; bike load is high, so volume stays light."
    let why: String
    let exercises: [TrainBuiltExercise]
    /// ~20-minute Express variant of the same session, for low-motivation days.
    let express: [TrainBuiltExercise]
}

/// Last session's outcome for one exercise, driving the autoregulation ladder.
struct TrainLastExerciseOutcome {
    /// Highest RPE the user logged on any set (topped RPE).
    let toppedRPE: Int?
    /// True when any set missed its target reps.
    let missedReps: Bool
}

// MARK: - Autoregulation ladder (RPE/RIR, never to failure)
//
// - Topped RPE <= 7  -> up one rack step (then reps, then a set)
// - Topped RPE 8     -> hold load, reps +1
// - Missed reps or RPE 9-10 -> step down one rack step
// - Recovery week, or two straight RPE 9+ sessions -> light deload week

enum TrainAutoregulation {
    enum Decision {
        case raiseLoad(reason: String)
        case holdLoadRepsUp(reason: String)
        case stepDown(reason: String)
        case deload(reason: String)
        case keep(reason: String)
    }

    static func decide(
        outcome: TrainLastExerciseOutcome?,
        isRecoveryWeek: Bool,
        straightHardSessions: Int
    ) -> Decision {
        if isRecoveryWeek || straightHardSessions >= 2 {
            return .deload(reason: "Deload — recovery week or two straight hard sessions")
        }
        guard let outcome else { return .keep(reason: "First time logging this move — starting light") }
        if outcome.missedReps || (outcome.toppedRPE ?? 0) >= 9 {
            return .stepDown(reason: "Step down — missed reps or RPE 9–10 last time")
        }
        switch outcome.toppedRPE {
        case .some(let rpe) where rpe <= 7:
            return .raiseLoad(reason: "Raise — all sets topped at RPE \(rpe)")
        case .some(8):
            return .holdLoadRepsUp(reason: "Hold load, reps +1 — topped at RPE 8")
        default:
            return .keep(reason: "Keep — no clear signal to move")
        }
    }
}

// MARK: - Dynamic builder

enum StrengthBuilder {
    /// Build one session for the week.
    ///
    /// - Parameters:
    ///   - kind: A-legs or B-upper+core (custom builds from the custom pool).
    ///   - library: the 50-exercise library (or a filtered subset).
    ///   - ownedEquipmentTags: equipment tags the user owns ("Kettlebell",
    ///     "Band", "Pull-up bar", "Jump rope"); bodyweight is always in.
    ///   - ownedWeightsKg: rack weights, ascending.
    ///   - lastWeekTrainedGroups: muscle groups actually trained last logged
    ///     week. Groups NOT in this set are the gaps and lead selection.
    ///   - rankedGoals: the user's ranked strength goals, as muscle groups,
    ///     highest priority first. Ranking is emphasis only, never a cap.
    ///   - bikeLoad: this week's on-bike demand.
    ///   - isRecoveryWeek: deloads the session.
    ///   - lastOutcomes: previous outcome per exercise name, for the ladder.
    ///   - phaseWeek: 1-2 = learning (2 sets, 8-10, 2-3 RIR); 3-6 = 3 sets,
    ///     8-10; 7+ = main lifts 3-4 sets of 6-8, still 1-2 RIR.
    ///   - targetMinutes: ~40 normally; Express uses ~20.
    ///   - history: logged history per exercise name, for the ladder
    ///     gate — a pick is allowed only at/below the demonstrated
    ///     rung (ladderAllows). Empty history means the seed rung
    ///     applies (experience tier, via experienceSeeds).
    ///   - experienceSeeds: per-chain seed rung when there is no
    ///     history (new = bottom, experienced = middle, elite = one
    ///     below top). Nil = bottom rung.
    static func build(
        kind: TrainSessionKind,
        library: [TrainExercise] = ExerciseLibrary.all,
        ownedEquipmentTags: Set<String>,
        ownedWeightsKg: [Double],
        lastWeekTrainedGroups: Set<TrainMuscleGroup>,
        rankedGoals: [TrainMuscleGroup],
        bikeLoad: TrainBikeLoad,
        isRecoveryWeek: Bool,
        lastOutcomes: [String: TrainLastExerciseOutcome] = [:],
        straightHardSessions: Int = 0,
        phaseWeek: Int = 1,
        history: [String: ExerciseHistory] = [:],
        experienceSeeds: [String: Int]? = nil
    ) -> TrainBuiltSession {
        let pool = library.filter { $0.sessionKind == kind }
            .filter { $0.isBodyweight || ownedEquipmentTags.contains($0.equipment) }
            // Ladder gate (v55): prescribe only at/below the
            // demonstrated rung. History overrides the seed; with no
            // history the seed rung applies. Entries with no chain
            // (the curated 50) pass through — the gate only knows
            // the web library's chains.
            .filter { exercise in
                guard let lib = libraryExercise(named: exercise.name) else { return true }
                return ladderAllows(exercise: lib, history: history, seeds: experienceSeeds)
            }

        // Order: gaps first (groups not trained last week), then ranked goals,
        // then everything else. Stable within a group by library order.
        func priority(of exercise: TrainExercise) -> Int {
            var score = 0
            if !lastWeekTrainedGroups.contains(exercise.muscleGroup) { score -= 100 }
            if let rank = rankedGoals.firstIndex(of: exercise.muscleGroup) { score -= (rankedGoals.count - rank) * 10 }
            return score
        }
        let ordered = pool.sorted { priority(of: $0) < priority(of: $1) }

        // Session size: legs get 5 moves, upper+core 4; high bike load trims
        // the legs session first (cut volume, never the ride's legs entirely).
        var count = kind == .legs ? 5 : 4
        if kind == .legs && bikeLoad == .high { count = 4 }
        if isRecoveryWeek { count = max(3, count - 1) }
        let picked = Array(ordered.prefix(count))

        let baseSets: Int = {
            if isRecoveryWeek { return 2 }
            switch phaseWeek {
            case 1...2: return 2
            case 3...6: return 3
            default: return 3
            }
        }()
        let repRange: ClosedRange<Int> = phaseWeek >= 7 ? 6...8 : 8...10

        func buildRow(_ exercise: TrainExercise, sets: Int, reps: ClosedRange<Int>) -> TrainBuiltExercise {
            let outcome = lastOutcomes[exercise.name]
            let decision = TrainAutoregulation.decide(
                outcome: outcome, isRecoveryWeek: isRecoveryWeek,
                straightHardSessions: straightHardSessions)
            // Suggested weight: start from the lightest owned weight for a new
            // move; otherwise hold the last weight unless the ladder moves it.
            // The last logged weight is not passed here — the logger carries
            // it forward per set (see StrengthLoggerView). The builder only
            // decides the direction; the logger snaps it to the rack.
            let suggested: Double? = exercise.isBodyweight ? nil : ownedWeightsKg.first
            let note: String? = {
                switch decision {
                case .raiseLoad(let r): return "↑ \(r)"
                case .holdLoadRepsUp(let r): return "→ \(r)"
                case .stepDown(let r): return "↓ \(r)"
                case .deload(let r): return "↓ \(r)"
                case .keep(let r): return r
                }
            }()
            var finalSets = sets
            var finalReps = reps
            if case .deload = decision { finalSets = max(2, sets - 1) }
            if case .holdLoadRepsUp = decision {
                finalReps = (reps.lowerBound + 1)...(reps.upperBound + 1)
            }
            // Planned cost for the session sub-budget: sets × reps ×
            // weight, per-side doubled. Unweighted rows have no cost.
            let lib = libraryExercise(named: exercise.name)
            let rowCost = StrengthVolume.prescriptionCostKg(
                sets: finalSets,
                reps: exercise.isTimed ? nil : finalReps.upperBound,
                seconds: exercise.isTimed ? (lib?.seconds ?? 30) : nil,
                perSide: lib?.perSide ?? false,
                weightKg: suggested,
                isBand: exercise.equipment.lowercased() == "band",
                bandWeightKg: nil)
            return TrainBuiltExercise(
                exercise: exercise, sets: finalSets, targetReps: finalReps,
                suggestedWeightKg: suggested,
                isTopOfRack: suggested.map { TrainRackSnapper.isTopOfRack($0, owned: ownedWeightsKg) } ?? false,
                progressionNote: note,
                costKg: rowCost)
        }

        let rows = picked.map { buildRow($0, sets: baseSets, reps: repRange) }
        // Express variant: same moves, fewer sets, ~20 minutes.
        let express = picked.map { buildRow($0, sets: 2, reps: repRange) }

        let gaps = TrainMuscleGroup.allCases.filter { !lastWeekTrainedGroups.contains($0) }
        let gapText = gaps.isEmpty
            ? "every group was covered last week"
            : "\(gaps.map(\.displayName).joined(separator: ", ")) \(gaps.count == 1 ? "was" : "were") the gap\(gaps.count == 1 ? "" : "s") last week"
        let bikeText: String = {
            switch bikeLoad {
            case .low: return "bike load is light"
            case .moderate: return "bike load is moderate"
            case .high: return kind == .legs ? "bike load is high, so leg volume stays light" : "bike load is high"
            }
        }()
        let why = "\(kind.displayName): \(gapText); \(bikeText)."
            + (isRecoveryWeek ? " Deload week — lighter by design." : "")

        return TrainBuiltSession(
            kind: kind,
            title: kind.displayName,
            why: why,
            exercises: rows,
            express: express)
    }
}
