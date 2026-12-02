import Foundation

// MARK: - StrengthProgression
//
// RPE/RIR autoregulation for strength. Rules (v3 spec §6/§7):
// - Never to failure is a HARD RULE at any aggressiveness setting.
//   Coach 1–2 reps in reserve, always.
// - All sets topped at RPE ≤7 → up one rack step (then reps, then a set).
// - Topped at RPE 8 → hold load, reps +1.
// - Missed reps/sets or RPE 9–10 → step down.
// - Recovery week, or two straight RPE 9+ sessions → light deload week.
// - Suggested, carried-over and Keep/Lower/Raise weights must snap to
//   owned equipment only — never suggest a weight the user does not own.
// - At the heaviest owned weight: "top of your rack — progress with
//   reps / tempo instead".
// - Target vs actual reps: the coach sets the target, the user logs
//   actuals per set. An incomplete set is flagged and repeated rather
//   than progressed.
// - >3-month gap in strength history resets progression to beginner:
//   old sessions from months ago must not make the app assume current
//   strength. The reset is silent logic — no shaming.

public enum StrengthProgression {

    public static let topOfRackNote = "top of your rack — progress with reps / tempo instead"

    public enum NextStep: Sendable {
        /// Move to the next owned weight up.
        case stepUp(weightKg: Double)
        /// Hold the load, add a rep.
        case holdAddRep
        /// Step down one owned weight.
        case stepDown(weightKg: Double)
        /// Keep everything as-is.
        case hold
        /// Light deload week.
        case deload
    }

    public struct SessionOutcome: Sendable {
        /// RPE per set, in order, when logged.
        public let setRPEs: [Int]
        /// Whether every set hit the top of its rep range.
        public let allSetsAtTopOfRange: Bool
        /// Whether any set missed reps or was incomplete.
        public let missedRepsOrIncomplete: Bool
    }

    /// Snap a desired weight to the nearest owned weight. When the
    /// desired weight is above the heaviest owned weight, snap DOWN to
    /// the heaviest owned weight (never suggest a weight not owned).
    public static func snapToRack(desiredKg: Double, ownedWeightsKg: [Double]) -> Double? {
        let sorted = ownedWeightsKg.sorted()
        guard !sorted.isEmpty else { return nil }
        // Nearest owned weight at or below the desired weight; if the
        // desired weight is below the lightest owned weight, take the
        // lightest (bodyweight fallback is handled by the caller).
        let atOrBelow = sorted.filter { $0 <= desiredKg }
        return atOrBelow.last ?? sorted.first
    }

    /// Next owned weight up from the current weight. Nil when already
    /// at the top of the rack.
    public static func nextWeightUp(from currentKg: Double, ownedWeightsKg: [Double]) -> Double? {
        ownedWeightsKg.sorted().first { $0 > currentKg }
    }

    /// Next owned weight down from the current weight. Nil when already
    /// at the lightest owned weight.
    public static func nextWeightDown(from currentKg: Double, ownedWeightsKg: [Double]) -> Double? {
        ownedWeightsKg.sorted().last { $0 < currentKg }
    }

    /// The autoregulation decision for the next session of this lift.
    public static func nextStep(
        outcome: SessionOutcome,
        currentWeightKg: Double?,
        ownedWeightsKg: [Double],
        consecutiveHardSessions: Int,
        isRecoveryWeek: Bool
    ) -> NextStep {
        if isRecoveryWeek || consecutiveHardSessions >= 2 {
            return .deload
        }
        if outcome.missedRepsOrIncomplete {
            if let current = currentWeightKg,
               let down = nextWeightDown(from: current, ownedWeightsKg: ownedWeightsKg) {
                return .stepDown(weightKg: down)
            }
            return .hold
        }
        let maxRPE = outcome.setRPEs.max() ?? 0
        if maxRPE >= 9 {
            if let current = currentWeightKg,
               let down = nextWeightDown(from: current, ownedWeightsKg: ownedWeightsKg) {
                return .stepDown(weightKg: down)
            }
            return .hold
        }
        if maxRPE == 8 {
            return .holdAddRep
        }
        // RPE ≤7 and all sets at the top of the rep range → step up.
        if outcome.allSetsAtTopOfRange, maxRPE <= 7 {
            if let current = currentWeightKg {
                if let up = nextWeightUp(from: current, ownedWeightsKg: ownedWeightsKg) {
                    return .stepUp(weightKg: up)
                }
                // At the top of the rack: progress with reps / tempo.
                return .holdAddRep
            }
            return .hold
        }
        return .hold
    }

    /// One-line reason for the ↑/↓ shown on the row.
    public static func reason(for step: NextStep) -> String {
        switch step {
        case .stepUp(let weight):
            return "Up one rack step to \(weight) kg — all sets topped at RPE ≤7"
        case .holdAddRep:
            return "Hold load, reps +1"
        case .stepDown(let weight):
            return "Down one rack step to \(weight) kg — missed reps or RPE 9–10"
        case .hold:
            return "Hold — same load"
        case .deload:
            return "Light deload week"
        }
    }

    /// >3-month gap rule: progression resets to beginner. Returns true
    /// when the gap between the last strength session and today exceeds
    /// 3 months. Silent logic — the UI never shames the user for it.
    public static func shouldResetProgression(lastStrengthSessionDate: Date?, today: Date = Date()) -> Bool {
        guard let last = lastStrengthSessionDate else { return false }
        let threeMonthsAgo = Calendar.current.date(byAdding: .month, value: -3, to: today) ?? today
        return last < threeMonthsAgo
    }

    /// Phase loading (weeks 1–2: 2 sets of 8–10, 2–3 RIR; weeks 3–6:
    /// 3 sets of 8–10; weeks 7+: main lifts 3–4 sets of 6–8, heavier,
    /// still 1–2 RIR). Returns (sets, repLow, repHigh, rirLow, rirHigh).
    public static func phasePrescription(weekNumber: Int) -> (sets: Int, repLow: Int, repHigh: Int, rirLow: Int, rirHigh: Int) {
        switch weekNumber {
        case 1...2: return (2, 8, 10, 2, 3)
        case 3...6: return (3, 8, 10, 1, 2)
        default: return (3, 6, 8, 1, 2)
        }
    }

    /// Estimated 1RM (Epley) from a logged set. Labelled as an estimate
    /// wherever shown; the formula is stated in Learn's science check.
    public static func estimatedOneRepMax(weightKg: Double, reps: Int) -> Double {
        guard reps > 0 else { return weightKg }
        if reps == 1 { return weightKg }
        return weightKg * (1 + Double(reps) / 30.0)
    }

    /// Keep / Lower / Raise (Coach → Strength coach) applies as one
    /// owned-weight step down / up per exercise — not an invented
    /// percentage.
    public static func coachDecisionWeight(
        decision: WeeklyStrengthDecision,
        currentWeightKg: Double,
        ownedWeightsKg: [Double]
    ) -> Double {
        switch decision {
        case .keep:
            return currentWeightKg
        case .lower:
            return nextWeightDown(from: currentWeightKg, ownedWeightsKg: ownedWeightsKg) ?? currentWeightKg
        case .raise:
            return nextWeightUp(from: currentWeightKg, ownedWeightsKg: ownedWeightsKg) ?? currentWeightKg
        }
    }
}
