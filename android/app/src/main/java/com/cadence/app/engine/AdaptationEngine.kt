package com.cadence.app.engine

import com.cadence.app.model.ExperienceLevel

/**
 * AdaptationEngine — hand-port of Swift
 * `Cadence/Engine/AdaptationEngine.swift`.
 *
 * The Phase 1 coaching model. Three timescales:
 *   (1) DAILY — today's session, ease / harden / keep, from today's
 *       readiness, form/TSB, fatigue/ATL, ACWR, sleep, HRV, and the
 *       last 48-72h of what actually happened (completion + RPE).
 *   (2) MID-TERM weekly re-plan — per-zone capability levels, next
 *       week's shape, volume, quality placement, from the previous week.
 *   (3) LONG-TERM phase trajectory — base -> build -> peak, with
 *       specificity ramping as a race nears.
 *
 * Decision order (bidirectional, grounded in metrics, never vibes):
 *   fatigue check first (ACWR 0.8-1.3 sweet spot per Gabbett; above ->
 *   ease/rest; below 0.8 + High/Prime readiness -> may push), readiness
 *   second (Poor/Low -> ease regardless; Moderate -> keep; High/Prime ->
 *   keep or push), capability third. Caps: one change/day, weekly load
 *   swing bounded. The plan projects form against a floor set by the
 *   push level and eases quality work that would breach it.
 *
 * Aggressiveness (1-5) sets the RATE of adaptation at every timescale:
 * form-floor depth, daily step sizes, capability movement speed, weekly
 * load swing caps. It NEVER overrides physiology — post-race recovery
 * and beginner gates still apply.
 *
 * The why is one short line of actual numbers — never "you asked"
 * without numbers. Undo is supported on the Today card and every
 * adapted row, flowing through to Train and the files.
 *
 * Hard constraints:
 * - "Days I can't train" is a HARD mandatory rest day — nothing is ever
 *   scheduled on it. If a preferred day conflicts with a can't-train
 *   day, the hard constraint wins and the model says so in one line.
 * - Desired rest days are soft: the model can ADD rest when the data
 *   says recovery is insufficient, but it never REMOVES a rest day the
 *   user selected.
 * - Easier/Harder overrides are a small input to the model — considered,
 *   small weight — unless the workout data already gives that signal,
 *   in which case the data wins. Repeated overrides against the model's
 *   calls are flagged in one line (the setting is fighting the body).
 * - Gentle warnings are one line, never blocking, never a lecture.
 * - Phases and cadence are dictated by the MODEL and SCIENCE, not by
 *   user anecdote. No hard-coded calendar bans.
 */
object AdaptationEngine {

    enum class DailyAdaptation(val label: String) {
        EASE("Ease"),
        KEEP("Keep"),
        HARDEN("Harden"),
        REST("Rest")
    }

    data class AdaptationInputs(
        val readinessScore: Int? = null,
        val readinessBand: String? = null,
        val formTSB: Double? = null,
        val atl: Double? = null,
        val ctl: Double? = null,
        val acwr: Double? = null,
        val sleepHours: Double? = null,
        val hrvMs: Double? = null,
        val recentLoad48to72h: Double? = null,
        val lastSessionCompleted: Boolean? = null,
        val lastSessionRPE: Int? = null,
        val muscleGroupsOverBudget: List<String> = emptyList(),
        val userOverride: String? = null,
        val consecutivePoorReadinessDays: Int = 0,
        val consecutiveFormBelowFloorDays: Int = 0
    )

    data class DailyDecision(
        val adaptation: DailyAdaptation,
        /** One short line of actual numbers. */
        val whyLine: String,
        /** Full inputs, for the AdaptationRecord / Debug view. */
        val inputs: AdaptationInputs
    )

    enum class TrainingPhase(val label: String) {
        PRE_BASE("Pre-base"),
        BASE("Base"),
        BUILD1("Build 1"),
        BUILD2("Build 2"),
        BUILD3("Build 3"),
        TAPER("Taper"),
        PEAK("Peak"),
        RECOVERY("Recovery")
    }

    data class PhaseTrajectory(
        val phase: TrainingPhase,
        val weekInPhase: Int,
        val weeksInPhase: Int,
        val daysUntilARace: Int?
    ) {
        val label: String get() = "${phase.label} week $weekInPhase of $weeksInPhase"
    }

    // MARK: Aggressiveness-derived parameters

    /** The form floor: quality work that would push form below this is eased. More aggressive = deeper floor (more negative). */
    fun formFloor(aggressiveness: Int): Double =
        ModelConstants.formFloor(aggressiveness)

    /** Weekly load swing caps: ~10% down / ~15% up at the middle, narrower for beginners, wider for experienced athletes. */
    fun weeklyLoadSwingCaps(aggressiveness: Int): Pair<Double, Double> {
        val push = ModelConstants.clampPush(aggressiveness)
        return ModelConstants.WEEKLY_SWING_CAPS_BY_PUSH[push] ?: (0.10 to 0.15)
    }

    /** Daily step size (how much a single ease/harden moves a session), as a fraction of the session's target. */
    fun dailyStepSize(aggressiveness: Int): Double {
        val push = ModelConstants.clampPush(aggressiveness)
        return ModelConstants.DAILY_STEP_BY_PUSH[push] ?: 0.10
    }

    // MARK: Daily decision

    /**
     * One change per day max is enforced by the caller (the daily pass
     * runs once). The decision order is fatigue -> readiness -> capability.
     */
    fun dailyDecision(
        inputs: AdaptationInputs,
        aggressiveness: Int,
        isBeginner: Boolean
    ): DailyDecision {
        val floor = formFloor(aggressiveness)

        // 1) Fatigue check first.
        if (inputs.acwr != null && inputs.acwr > ModelConstants.ACWR_TRIGGER) {
            return DailyDecision(
                DailyAdaptation.EASE,
                "Eased — ACWR ${"%.1f".format(inputs.acwr)} above 1.3 sweet spot",
                inputs
            )
        }
        if (inputs.consecutiveFormBelowFloorDays >= 2 &&
            inputs.formTSB != null && inputs.formTSB < floor
        ) {
            return DailyDecision(
                DailyAdaptation.REST,
                "Rest added — form ${inputs.formTSB.toInt()} below floor ${floor.toInt()} two days running",
                inputs
            )
        }
        if (inputs.consecutivePoorReadinessDays >= 2) {
            return DailyDecision(
                DailyAdaptation.REST,
                "Rest added — readiness Poor/Low two mornings running",
                inputs
            )
        }
        if (inputs.muscleGroupsOverBudget.isNotEmpty()) {
            return DailyDecision(
                DailyAdaptation.EASE,
                "Eased — ${inputs.muscleGroupsOverBudget.joinToString(", ")} over budget",
                inputs
            )
        }

        // 2) Readiness second. Poor/Low eases regardless.
        when (inputs.readinessBand) {
            "Poor", "Low" -> {
                val score = inputs.readinessScore?.let { " ($it)" } ?: ""
                return DailyDecision(
                    DailyAdaptation.EASE,
                    "Eased — readiness ${inputs.readinessBand}$score",
                    inputs
                )
            }
            "Moderate" -> { /* keep, unless fatigue already decided */ }
            "High", "Prime" -> {
                // May push — but only if fatigue allows and the last
                // session was completed.
                if (inputs.acwr != null && inputs.acwr < ModelConstants.ACWR_SWEET_LOW &&
                    inputs.lastSessionCompleted == true
                ) {
                    val score = inputs.readinessScore?.let { " ($it)" } ?: ""
                    return DailyDecision(
                        DailyAdaptation.HARDEN,
                        "Hardened — readiness ${inputs.readinessBand}$score, ACWR ${"%.1f".format(inputs.acwr)} below 0.8",
                        inputs
                    )
                }
            }
            else -> { /* no readiness input: fall through */ }
        }

        // 3) Capability third: a struggled last session eases today.
        if (inputs.lastSessionRPE != null && inputs.lastSessionRPE >= 9) {
            return DailyDecision(
                DailyAdaptation.EASE,
                "Eased — last session RPE ${inputs.lastSessionRPE}",
                inputs
            )
        }

        // User override: a small input, considered — unless the workout
        // data already gave that signal, in which case the data wins
        // (handled above).
        when (inputs.userOverride) {
            "Easier" -> return DailyDecision(
                DailyAdaptation.EASE,
                "Eased — Easier override (small step)",
                inputs
            )
            "Harder" -> {
                // Beginners do not get hardened on an override alone.
                if (!isBeginner) {
                    return DailyDecision(
                        DailyAdaptation.HARDEN,
                        "Hardened — Harder override (small step)",
                        inputs
                    )
                }
            }
            else -> { /* no override */ }
        }

        val scoreText = inputs.readinessScore?.let { "readiness $it" } ?: "no readiness input"
        val formText = inputs.formTSB?.let { "form ${it.toInt()}" } ?: "no form input"
        return DailyDecision(
            DailyAdaptation.KEEP,
            "Kept — $scoreText, $formText",
            inputs
        )
    }

    // MARK: Weekly re-plan

    /** Caps next week's total load inside the aggressiveness swing caps. */
    fun cappedWeeklyLoad(
        proposedLoad: Double,
        lastWeekLoad: Double,
        aggressiveness: Int
    ): Double {
        if (lastWeekLoad <= 0) return proposedLoad
        val (down, up) = weeklyLoadSwingCaps(aggressiveness)
        val lower = lastWeekLoad * (1 - down)
        val upper = lastWeekLoad * (1 + up)
        return proposedLoad.coerceIn(lower, upper)
    }

    // MARK: Phase trajectory

    /**
     * Base -> build -> peak, with specificity ramping as an A race
     * nears. Each Build is 3 build weeks + 1 recovery week.
     * The model decides from data; no hard-coded calendar bans.
     * Long-term rule (snapshot): 4-week mesocycles (3 load + 1
     * recovery); A-race taper when the race falls in [Monday,
     * Monday+13d]; the week after an A race is recovery; a B race
     * gets a short taper only; a C race gets no change.
     */
    fun phaseTrajectory(
        weeksUntilARace: Int?,
        currentPhase: TrainingPhase,
        weekInPhase: Int
    ): PhaseTrajectory {
        if (weeksUntilARace != null) {
            val weeks = weeksUntilARace
            return when {
                weeks <= 0 -> PhaseTrajectory(TrainingPhase.PEAK, 1, 1, weeks * 7)
                weeks == 1 -> PhaseTrajectory(TrainingPhase.TAPER, 1, 1, weeks * 7)
                weeks <= 4 -> PhaseTrajectory(TrainingPhase.BUILD3, minOf(weekInPhase, 3), 4, weeks * 7)
                weeks <= 8 -> PhaseTrajectory(TrainingPhase.BUILD2, minOf(weekInPhase, 3), 4, weeks * 7)
                weeks <= 12 -> PhaseTrajectory(TrainingPhase.BUILD1, minOf(weekInPhase, 3), 4, weeks * 7)
                else -> PhaseTrajectory(TrainingPhase.BASE, minOf(weekInPhase, 3), 3, weeks * 7)
            }
        }
        return PhaseTrajectory(currentPhase, weekInPhase, 3, null)
    }

    /** True when the week after an A race should be a recovery week. */
    fun isPostARaceRecoveryWeek(daysSinceARace: Int?): Boolean =
        daysSinceARace != null && daysSinceARace in 0..6

    // MARK: Hard / soft day rules

    /** True when a session may be scheduled on this weekday. Can't-train days are HARD: nothing is ever scheduled on them. */
    fun maySchedule(weekday: Int, cantTrainDays: List<Int>): Boolean =
        !cantTrainDays.contains(weekday)

    /** One-line note when a preferred day conflicts with a can't-train day. The hard constraint wins and the model says so. */
    fun preferredDayConflictNote(weekday: Int, cantTrainDays: List<Int>): String? {
        if (!cantTrainDays.contains(weekday)) return null
        return "Preferred day falls on a can't-train day — hard rest wins"
    }

    // MARK: Gentle warnings (one line, never blocking, never a lecture)

    /** Fired on input in onboarding and Plan Setup, re-fired on change. */
    fun warnings(
        experience: ExperienceLevel,
        aggressiveness: Int,
        hoursPerWeek: Double,
        restDaysDesired: Int
    ): List<String> {
        val warnings = mutableListOf<String>()
        if (experience == ExperienceLevel.NEWBIE && aggressiveness >= 4) {
            warnings.add("This might be too aggressive")
        }
        if (hoursPerWeek > 0 && hoursPerWeek < 3) {
            warnings.add("Suggest more hours")
        }
        if (hoursPerWeek >= 20) {
            warnings.add("20 hours a week is a lot — consider less")
        }
        if (restDaysDesired == 0) {
            warnings.add("No rest days planned — recovery matters")
        }
        return warnings
    }

    /** Flag repeated overrides against the model's calls in one line: the setting is fighting the body. */
    fun overrideConflictNote(
        overrideCountAgainstModel: Int,
        windowDays: Int = 14
    ): String? {
        if (overrideCountAgainstModel < 3) return null
        return "Your Easier/Harder taps keep going against the model's calls — the setting is fighting the body"
    }
}
