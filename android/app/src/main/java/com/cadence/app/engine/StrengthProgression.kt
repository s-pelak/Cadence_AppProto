package com.cadence.app.engine

import java.time.LocalDate

/**
 * StrengthProgression — hand-port of Swift
 * `Cadence/Engine/StrengthProgression.swift`.
 *
 * RPE/RIR autoregulation for strength. Rules (v3 spec §6/§7):
 * - Never to failure is a HARD RULE at any aggressiveness setting.
 *   Coach 1-2 reps in reserve, always.
 * - All sets topped at RPE <=7 -> up one rack step (then reps, then a set).
 * - Topped at RPE 8 -> hold load, reps +1.
 * - Missed reps/sets or RPE 9-10 -> step down.
 * - Recovery week, or two straight RPE 9+ sessions -> light deload week.
 * - Suggested, carried-over and Keep/Lower/Raise weights must snap to
 *   owned equipment only — never suggest a weight the user does not own.
 * - At the heaviest owned weight: "top of your rack — progress with
 *   reps / tempo instead".
 * - Target vs actual reps: the coach sets the target, the user logs
 *   actuals per set. An incomplete set is flagged and repeated rather
 *   than progressed.
 * - >3-month gap in strength history resets progression to beginner:
 *   old sessions from months ago must not make the app assume current
 *   strength. The reset is silent logic — no shaming.
 */
object StrengthProgression {

    const val TOP_OF_RACK_NOTE = "top of your rack — progress with reps / tempo instead"

    sealed interface NextStep {
        /** Move to the next owned weight up. */
        data class StepUp(val weightKg: Double) : NextStep
        /** Hold the load, add a rep. */
        data object HoldAddRep : NextStep
        /** Step down one owned weight. */
        data class StepDown(val weightKg: Double) : NextStep
        /** Keep everything as-is. */
        data object Hold : NextStep
        /** Light deload week. */
        data object Deload : NextStep
    }

    data class SessionOutcome(
        /** RPE per set, in order, when logged. */
        val setRPEs: List<Int>,
        /** Whether every set hit the top of its rep range. */
        val allSetsAtTopOfRange: Boolean,
        /** Whether any set missed reps or was incomplete. */
        val missedRepsOrIncomplete: Boolean
    )

    /**
     * Snap a desired weight to the nearest owned weight. When the
     * desired weight is above the heaviest owned weight, snap DOWN to
     * the heaviest owned weight (never suggest a weight not owned).
     */
    fun snapToRack(desiredKg: Double, ownedWeightsKg: List<Double>): Double? {
        val sorted = ownedWeightsKg.sorted()
        if (sorted.isEmpty()) return null
        val atOrBelow = sorted.filter { it <= desiredKg }
        return atOrBelow.lastOrNull() ?: sorted.first()
    }

    /** Next owned weight up from the current weight. Null when already at the top of the rack. */
    fun nextWeightUp(from: Double, ownedWeightsKg: List<Double>): Double? =
        ownedWeightsKg.sorted().firstOrNull { it > from }

    /** Next owned weight down from the current weight. Null when already at the lightest owned weight. */
    fun nextWeightDown(from: Double, ownedWeightsKg: List<Double>): Double? =
        ownedWeightsKg.sorted().lastOrNull { it < from }

    /** The autoregulation decision for the next session of this lift. */
    fun nextStep(
        outcome: SessionOutcome,
        currentWeightKg: Double?,
        ownedWeightsKg: List<Double>,
        consecutiveHardSessions: Int,
        isRecoveryWeek: Boolean
    ): NextStep {
        if (isRecoveryWeek || consecutiveHardSessions >= 2) {
            return NextStep.Deload
        }
        if (outcome.missedRepsOrIncomplete) {
            if (currentWeightKg != null) {
                val down = nextWeightDown(currentWeightKg, ownedWeightsKg)
                if (down != null) return NextStep.StepDown(down)
            }
            return NextStep.Hold
        }
        val maxRPE = outcome.setRPEs.maxOrNull() ?: 0
        if (maxRPE >= 9) {
            if (currentWeightKg != null) {
                val down = nextWeightDown(currentWeightKg, ownedWeightsKg)
                if (down != null) return NextStep.StepDown(down)
            }
            return NextStep.Hold
        }
        if (maxRPE == 8) {
            return NextStep.HoldAddRep
        }
        // RPE <=7 and all sets at the top of the rep range -> step up.
        if (outcome.allSetsAtTopOfRange && maxRPE <= 7) {
            if (currentWeightKg != null) {
                val up = nextWeightUp(currentWeightKg, ownedWeightsKg)
                if (up != null) return NextStep.StepUp(up)
                // At the top of the rack: progress with reps / tempo.
                return NextStep.HoldAddRep
            }
            return NextStep.Hold
        }
        return NextStep.Hold
    }

    /** One-line reason for the up/down shown on the row. */
    fun reason(step: NextStep): String = when (step) {
        is NextStep.StepUp -> "Up one rack step to ${step.weightKg} kg — all sets topped at RPE ≤7"
        NextStep.HoldAddRep -> "Hold load, reps +1"
        is NextStep.StepDown -> "Down one rack step to ${step.weightKg} kg — missed reps or RPE 9–10"
        NextStep.Hold -> "Hold — same load"
        NextStep.Deload -> "Light deload week"
    }

    /**
     * >3-month gap rule: progression resets to beginner. Returns true
     * when the gap between the last strength session and today exceeds
     * 3 months. Silent logic — the UI never shames the user for it.
     */
    fun shouldResetProgression(
        lastStrengthSessionDate: LocalDate?,
        today: LocalDate = LocalDate.now()
    ): Boolean {
        if (lastStrengthSessionDate == null) return false
        val threeMonthsAgo = today.minusMonths(ModelConstants.STRENGTH_RESET_GAP_MONTHS.toLong())
        return lastStrengthSessionDate.isBefore(threeMonthsAgo)
    }

    /**
     * Phase loading (weeks 1-2: 2 sets of 8-10, 2-3 RIR; weeks 3-6:
     * 3 sets of 8-10; weeks 7+: main lifts 3-4 sets of 6-8, heavier,
     * still 1-2 RIR). Returns (sets, repLow, repHigh, rirLow, rirHigh).
     */
    data class PhasePrescription(
        val sets: Int, val repLow: Int, val repHigh: Int, val rirLow: Int, val rirHigh: Int
    )

    fun phasePrescription(weekNumber: Int): PhasePrescription = when (weekNumber) {
        in 1..2 -> PhasePrescription(2, 8, 10, 2, 3)
        in 3..6 -> PhasePrescription(3, 8, 10, 1, 2)
        else -> PhasePrescription(3, 6, 8, 1, 2)
    }

    /** Estimated 1RM (Epley) from a logged set. Labelled as an estimate wherever shown. */
    fun estimatedOneRepMax(weightKg: Double, reps: Int): Double {
        if (reps <= 0) return weightKg
        if (reps == 1) return weightKg
        return weightKg * (1 + reps / 30.0)
    }

    /**
     * Keep / Lower / Raise (Coach -> Strength coach) applies as one
     * owned-weight step down / up per exercise — not an invented
     * percentage.
     */
    fun coachDecisionWeight(
        decision: WeeklyStrengthDecision,
        currentWeightKg: Double,
        ownedWeightsKg: List<Double>
    ): Double = when (decision) {
        WeeklyStrengthDecision.KEEP -> currentWeightKg
        WeeklyStrengthDecision.LOWER ->
            nextWeightDown(currentWeightKg, ownedWeightsKg) ?: currentWeightKg
        WeeklyStrengthDecision.RAISE ->
            nextWeightUp(currentWeightKg, ownedWeightsKg) ?: currentWeightKg
    }

    enum class WeeklyStrengthDecision { KEEP, LOWER, RAISE }
}
