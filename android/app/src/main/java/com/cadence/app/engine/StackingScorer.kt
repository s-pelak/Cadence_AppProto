package com.cadence.app.engine

/**
 * StackingScorer — the readiness "stacking" factor from the live v3
 * snapshot (Dec 1).
 *
 * Scores how yesterday's hard work stacks against today's plan.
 * Higher is better (less stacking risk):
 * - hard ride yesterday + hard today -> 30 (65 if today easy)
 * - hard legs yesterday + hard ride today -> 35 (70 if easy)
 * - any hard day yesterday -> 55
 * - two hard days banked -> cap 20
 *
 * Science verdict: heuristic (see [ScienceVerdict]) — the numbers are
 * the model's stated stacking guard, not measured physiology.
 */
object StackingScorer {

    enum class DayHardness { EASY, HARD, REST }

    /**
     * @param yesterdayHardRide yesterday included a hard ride
     * @param yesterdayHardLegs yesterday included a hard legs session
     * @param yesterdayAnyHard yesterday was hard in any way
     * @param todayHard today's plan is hard
     * @param hardDaysBanked number of hard days already banked in a row
     */
    fun score(
        yesterdayHardRide: Boolean,
        yesterdayHardLegs: Boolean,
        yesterdayAnyHard: Boolean,
        todayHard: Boolean,
        hardDaysBanked: Int
    ): Double {
        // Two hard days banked caps the score at 20.
        if (hardDaysBanked >= 2) return 20.0
        if (yesterdayHardRide) {
            return if (todayHard) 30.0 else 65.0
        }
        if (yesterdayHardLegs) {
            return if (todayHard) 35.0 else 70.0
        }
        if (yesterdayAnyHard) {
            return 55.0
        }
        return 100.0
    }
}
