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
     * - rpe: session RPE, when logged.
     *
     * CORRECTED RULE (web v57): completion proves CAPABILITY, not ease —
     * a completed session with NO RPE logged HOLDS the level, never moves
     * it up; only an RPE can move a rung up (the RPE derivative model in
     * RpeProgressionEngine owns rung movement). The old rule that a
     * completed session with no RPE moved the level up is superseded and
     * removed. A completed session at RPE <= 5 (the owned bar) moves up;
     * RPE 9-10 holds (a struggle, not a nail); missed targets step down.
     */
    fun levelAfterSession(
        currentLevel: Int?,
        completedAtTarget: Boolean,
        rpe: Int?,
        targetRPE: Int? = null
    ): Int {
        val current = currentLevel ?: return if (completedAtTarget && rpe != null && rpe <= OWNED_RPE_MAX) 2 else 1
        var level = current
        if (completedAtTarget) {
            // Owned: RPE <= 5 at target -> move up (the repeatability bar).
            if (rpe != null && rpe <= OWNED_RPE_MAX) {
                level += 1
            }
            // No RPE: hold. Completion alone never moves a rung up.
            // Completed at target but RPE 9-10 is a struggle — hold, don't progress.
            if (rpe != null && rpe >= 9) {
                level = current
            }
        } else {
            // Missed targets / reps -> step down.
            level -= 1
        }
        return level.coerceIn(minLevel, maxLevel)
    }

    companion object {
        /** Owned bar (web v57): two sessions at RPE <= 5 in the same rung. */
        const val OWNED_RPE_MAX = 5
        /** Capability window (web v57): best mean-max power in the last 42 days. */
        const val CAPABILITY_WINDOW_DAYS = 42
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
