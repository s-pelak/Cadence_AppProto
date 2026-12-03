package com.cadence.app.engine

/**
 * WeekPlanner — the mid-term weekly re-plan shape, from the live v3
 * snapshot (Dec 1) and the Swift planning model
 * (`Cadence/Models/Planning.swift`).
 *
 * - pool = max(hours/week * 60 - 45 * strength days, 45 * ride days)
 * - quality min = clamp(round5(pool * quality factor), 60, 105),
 *   factor by push {1:0.14, 2:0.16, 3:0.18, 4:0.20, 5:0.22}
 * - long ride = clamp(round5(pool * 0.35), 90, 300)
 * - weekly budget = max(160, hours/week * 55) * push multiplier
 *   {1:0.8, 2:0.9, 3:1.0, 4:1.1, 5:1.2}
 *
 * Example check (6 h/week, push 3, 3 ride days, 2 strength days):
 * pool 270 min, quality 60 min (clamped), long 95 min, weekly budget 330.
 */
object WeekPlanner {

    data class WeekShape(
        /** Ride minutes available after strength is accounted for. */
        val poolMinutes: Int,
        /** Quality minutes for the week (one quality session). */
        val qualityMinutes: Int,
        val qualitySessions: Int,
        val longRideMinutes: Int,
        val rideDays: Int,
        val strengthDays: Int,
        val restDays: Int,
        val weeklyBudgetLoad: Double
    )

    fun round5(value: Double): Int = (kotlin.math.round(value / 5.0) * 5).toInt()

    fun poolMinutes(hoursPerWeek: Double, strengthDays: Int, rideDays: Int): Int {
        val pool = hoursPerWeek * 60.0 - ModelConstants.STRENGTH_SESSION_MIN * strengthDays
        val floor = ModelConstants.STRENGTH_SESSION_MIN * rideDays
        return maxOf(pool, floor.toDouble()).toInt()
    }

    fun qualityMinutes(poolMinutes: Int, push: Int): Int {
        val factor = ModelConstants.QUALITY_FACTOR_BY_PUSH[ModelConstants.clampPush(push)] ?: 0.18
        return round5(poolMinutes * factor)
            .coerceIn(ModelConstants.QUALITY_MIN_MIN, ModelConstants.QUALITY_MAX_MIN)
    }

    fun longRideMinutes(poolMinutes: Int): Int =
        round5(poolMinutes * ModelConstants.LONG_RIDE_FRACTION)
            .coerceIn(ModelConstants.LONG_RIDE_MIN_MIN, ModelConstants.LONG_RIDE_MAX_MIN)

    /** Weekly budget = max(160, hours/week * 55) * push multiplier. */
    fun weeklyBudgetLoad(hoursPerWeek: Double, push: Int): Double {
        val base = maxOf(ModelConstants.WEEKLY_BUDGET_BASE, hoursPerWeek * ModelConstants.WEEKLY_BUDGET_PER_HOUR)
        val mult = ModelConstants.WEEKLY_BUDGET_PUSH_MULTIPLIER[ModelConstants.clampPush(push)] ?: 1.0
        return base * mult
    }

    /**
     * Weekly budget split across muscle groups (snapshot splits, which
     * sum to 1.27 by design — they are overlapping shares of the same
     * budget, not a partition).
     */
    fun weeklyBudgetSplit(weeklyBudgetLoad: Double): Map<String, Double> = mapOf(
        "Legs" to weeklyBudgetLoad * ModelConstants.SPLIT_LEGS,
        "Core" to weeklyBudgetLoad * ModelConstants.SPLIT_CORE,
        "Arms / shoulders" to weeklyBudgetLoad * ModelConstants.SPLIT_ARMS_SHOULDERS,
        "Back / lats" to weeklyBudgetLoad * ModelConstants.SPLIT_BACK_LATS,
        "Chest" to weeklyBudgetLoad * ModelConstants.SPLIT_CHEST
    )

    /**
     * Session sub-budgets (web v53): the weekly budget split by each
     * session's share of the week's planned load — sub-budget =
     * weekly budget × session planned load ÷ week planned load.
     * At 8 h/week, push 4: weekly budget is 484 load.
     */
    fun sessionSubBudgets(weeklyBudgetLoad: Double, plannedLoads: Map<String, Double>): Map<String, Double> =
        StrengthProgression.subBudgets(weeklyBudgetLoad, plannedLoads)

    fun planWeek(
        hoursPerWeek: Double,
        push: Int,
        rideDays: Int,
        strengthDays: Int,
        restDays: Int
    ): WeekShape {
        val pool = poolMinutes(hoursPerWeek, strengthDays, rideDays)
        return WeekShape(
            poolMinutes = pool,
            qualityMinutes = qualityMinutes(pool, push),
            qualitySessions = 1,
            longRideMinutes = longRideMinutes(pool),
            rideDays = rideDays,
            strengthDays = strengthDays,
            restDays = restDays,
            weeklyBudgetLoad = weeklyBudgetLoad(hoursPerWeek, push)
        )
    }
}
