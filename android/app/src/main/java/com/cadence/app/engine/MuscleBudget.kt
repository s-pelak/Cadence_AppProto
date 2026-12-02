package com.cadence.app.engine

import com.cadence.app.model.ExperienceLevel
import com.cadence.app.model.MuscleGroup
import com.cadence.app.model.Sport
import com.cadence.app.model.StrengthSessionKind

/**
 * MuscleBudget — hand-port of Swift `Cadence/Engine/MuscleBudget.swift`.
 *
 * Muscle-group budget for ALL groups, not just legs: legs,
 * arms/shoulders, back/lats, chest, core. Every session writes load
 * into each group it taxes, across all selected sports, and the daily
 * pass reads recent load per group before deciding a session.
 *
 * A budget is a weekly load allowance per group, scaled from the user's
 * hours/week and experience. Used load is the sum of session-RPE load
 * (or TSS where power exists) distributed by the session's per-group
 * fractions over the last 7 days. Over budget -> the daily pass eases
 * or moves the session that would tax that group, and says why in
 * one line.
 */
object MuscleBudget {

    data class MuscleGroupBudget(
        val group: MuscleGroup,
        /** Weekly allowance, in load units (TSS / session-RPE load). */
        val budgetLoad: Double,
        /** Load used in the last 7 days. */
        val usedLoad: Double
    ) {
        val remainingLoad: Double get() = maxOf(0.0, budgetLoad - usedLoad)
        val utilisation: Double get() = if (budgetLoad > 0) usedLoad / budgetLoad else 0.0
        val isOverBudget: Boolean get() = usedLoad > budgetLoad
        val isNearBudget: Boolean get() = utilisation >= 0.8 && !isOverBudget
    }

    /**
     * Weekly budget per group. Base 100 load units per group at a
     * moderate week, scaled by hours/week and experience. Legs get a
     * larger share for a cyclist; the split is a starting heuristic,
     * shown in Debug, and the budget itself is never a hard
     * physiological claim — it is a stacking guard.
     */
    fun weeklyBudget(
        group: MuscleGroup,
        hoursPerWeek: Double,
        experience: ExperienceLevel
    ): Double {
        val hoursFactor = (hoursPerWeek / 7.0).coerceIn(0.5, 2.0)
        val experienceFactor = when (experience) {
            ExperienceLevel.NEWBIE -> 0.7
            ExperienceLevel.INTERMEDIATE -> 1.0
            ExperienceLevel.EXPERIENCED -> 1.3
        }
        val groupShare = when (group) {
            MuscleGroup.LEGS -> 1.4
            MuscleGroup.ARMS_SHOULDERS -> 1.0
            MuscleGroup.BACK_LATS -> 1.0
            MuscleGroup.CHEST -> 0.9
            MuscleGroup.CORE -> 1.1
        }
        return 100.0 * hoursFactor * experienceFactor * groupShare
    }

    /**
     * How one session distributes its load across muscle groups.
     * Fractions sum to 1.0. These are stated heuristics (visible in
     * Debug and in Learn's science check), not measured physiology.
     *
     * Live snapshot ("muscle writes"): cycling legs 70% / core 20% /
     * arms 10%; running legs 75% / core 15% / arms 10%; swimming arms
     * 40% / back 25% / chest 15% / core 10% / legs 10%.
     */
    fun loadFractions(sport: Sport, sessionKind: String): Map<MuscleGroup, Double> =
        when (sport) {
            Sport.CYCLING -> mapOf(
                MuscleGroup.LEGS to 0.7,
                MuscleGroup.CORE to 0.2,
                MuscleGroup.ARMS_SHOULDERS to 0.1
            )
            Sport.RUNNING -> mapOf(
                MuscleGroup.LEGS to 0.75,
                MuscleGroup.CORE to 0.15,
                MuscleGroup.ARMS_SHOULDERS to 0.1
            )
            Sport.SWIMMING -> mapOf(
                MuscleGroup.ARMS_SHOULDERS to 0.4,
                MuscleGroup.BACK_LATS to 0.25,
                MuscleGroup.CHEST to 0.15,
                MuscleGroup.CORE to 0.1,
                MuscleGroup.LEGS to 0.1
            )
            Sport.STRENGTH -> when (sessionKind) {
                StrengthSessionKind.A_LEGS.rawValue -> mapOf(
                    MuscleGroup.LEGS to 0.8,
                    MuscleGroup.CORE to 0.2
                )
                StrengthSessionKind.B_UPPER_CORE.rawValue -> mapOf(
                    MuscleGroup.ARMS_SHOULDERS to 0.35,
                    MuscleGroup.BACK_LATS to 0.3,
                    MuscleGroup.CHEST to 0.2,
                    MuscleGroup.CORE to 0.15
                )
                else -> mapOf(
                    MuscleGroup.LEGS to 0.3,
                    MuscleGroup.ARMS_SHOULDERS to 0.25,
                    MuscleGroup.BACK_LATS to 0.2,
                    MuscleGroup.CHEST to 0.1,
                    MuscleGroup.CORE to 0.15
                )
            }
            Sport.OTHER -> mapOf(
                MuscleGroup.LEGS to 0.3,
                MuscleGroup.ARMS_SHOULDERS to 0.2,
                MuscleGroup.BACK_LATS to 0.15,
                MuscleGroup.CHEST to 0.1,
                MuscleGroup.CORE to 0.25
            )
        }

    data class SessionLoad(val sport: Sport, val sessionKind: String, val load: Double)

    /**
     * Budgets for all groups from the last 7 days of sessions.
     * Only sessions from SELECTED sports count — a non-selected sport
     * contributes zero.
     */
    fun budgets(
        sessionsLast7Days: List<SessionLoad>,
        selectedSports: Set<Sport>,
        hoursPerWeek: Double,
        experience: ExperienceLevel
    ): List<MuscleGroupBudget> {
        val used = mutableMapOf<MuscleGroup, Double>()
        for (session in sessionsLast7Days) {
            if (!selectedSports.contains(session.sport)) continue
            for ((group, fraction) in loadFractions(session.sport, session.sessionKind)) {
                used[group] = (used[group] ?: 0.0) + session.load * fraction
            }
        }
        return MuscleGroup.entries.map { group ->
            MuscleGroupBudget(
                group = group,
                budgetLoad = weeklyBudget(group, hoursPerWeek, experience),
                usedLoad = used[group] ?: 0.0
            )
        }
    }

    /** Groups that are over (or near) budget — the daily pass checks these before prescribing a session that taxes them. */
    fun groupsOverBudget(budgets: List<MuscleGroupBudget>): List<MuscleGroup> =
        budgets.filter { it.isOverBudget }.map { it.group }
}
