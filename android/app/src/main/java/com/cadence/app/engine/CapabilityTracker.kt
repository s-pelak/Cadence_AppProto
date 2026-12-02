package com.cadence.app.engine

import com.cadence.app.model.ExperienceLevel
import com.cadence.app.model.Sport
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * CapabilityTracker — hand-port of Swift
 * `Cadence/Engine/CapabilityTracker.swift` (1-10 per-zone levels, in
 * the spirit of TrainerRoad Progression Levels), plus the live v3
 * 1-5 ratio bands from the Dec 1 snapshot.
 *
 * Levels are scored from completed workouts and post-workout surveys;
 * they move independently per sport and per zone, and they DECAY after
 * missed time. A zone with no completed workouts has no level (null),
 * not a starting level. Levels are never shown as a rank against other
 * riders and never invented.
 */
object CapabilityTracker {

    const val minLevel = ModelConstants.CAP_MIN_LEVEL
    const val maxLevel = ModelConstants.CAP_MAX_LEVEL
    const val decayGraceDays = ModelConstants.CAP_DECAY_GRACE_DAYS
    const val decayBlockDays = ModelConstants.CAP_DECAY_BLOCK_DAYS

    data class CapabilityLevel(
        val sport: Sport,
        /** e.g. "Endurance", "Sweet spot", "Threshold", "VO2max", "Sprint". */
        val zone: String,
        /** 1-10. */
        val level: Int,
        val lastSessionDate: LocalDate?,
        val sessionsCompleted: Int
    )

    /**
     * Level after one completed session in the zone.
     * - completedAtTarget: the session hit its prescribed target.
     * - rpe: session RPE, when logged. Null RPE means the level moves
     *   only on completion, never on feel.
     * No history yet: a first completed session establishes level 1
     * (or 2 when it was nailed outright). Nothing is assumed.
     */
    fun levelAfterSession(
        currentLevel: Int?,
        completedAtTarget: Boolean,
        rpe: Int?,
        targetRPE: Int? = null
    ): Int {
        val current = currentLevel ?: return if (completedAtTarget) 2 else 1
        var level = current
        if (completedAtTarget) {
            // Nailed it at or below the target RPE -> move up.
            if (rpe != null && targetRPE != null && rpe <= targetRPE) {
                level += 1
            } else if (rpe == null) {
                level += 1
            }
            // Completed at target but harder than expected (RPE 9-10)
            // is a struggle, not a nail — hold, don't progress.
            if (rpe != null && rpe >= 9) {
                level = current
            }
        } else {
            // Missed targets / reps -> step down.
            level -= 1
        }
        return level.coerceIn(minLevel, maxLevel)
    }

    /**
     * Decay after missed time. Returns the decayed level and whether
     * it changed. A zone with no completed session for 14+ days loses
     * a level per additional 14 days, down to a floor of 1.
     */
    fun decayedLevel(
        level: Int,
        lastSessionDate: LocalDate?,
        today: LocalDate = LocalDate.now()
    ): Pair<Int, Boolean> {
        if (lastSessionDate == null) return level to false
        val daysSince = ChronoUnit.DAYS.between(lastSessionDate, today).toInt()
        if (daysSince <= decayGraceDays) return level to false
        val blocks = (daysSince - decayGraceDays) / decayBlockDays + 1
        val decayed = maxOf(minLevel, level - blocks)
        return decayed to (decayed != level)
    }

    /**
     * Capability gate for the weekly re-plan: zones with no completed
     * sessions have no level and are planned at the entry level, with
     * the plan labelled as an entry week — never as a level the user
     * has not earned.
     */
    fun entryLevel(forExperience: ExperienceLevel): Int = when (forExperience) {
        ExperienceLevel.NEWBIE -> 1
        ExperienceLevel.INTERMEDIATE -> 3
        ExperienceLevel.EXPERIENCED -> 5
    }

    // --- Live v3 1-5 ratio bands (Dec 1 snapshot) ---

    /**
     * Live v3 capability level (1-5) from a performance ratio
     * (actual / target for the zone): >=1.05 -> 5, >=1.00 -> 4,
     * >=0.95 -> 3, >=0.88 -> 2, else 1.
     */
    fun levelFromRatio(ratio: Double): Int = when {
        ratio >= ModelConstants.CAP_L5_RATIO -> 5
        ratio >= ModelConstants.CAP_L4_RATIO -> 4
        ratio >= ModelConstants.CAP_L3_RATIO -> 3
        ratio >= ModelConstants.CAP_L2_RATIO -> 2
        else -> 1
    }
}
