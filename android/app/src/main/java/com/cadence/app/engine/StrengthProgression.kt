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

    // MARK: - Per-exercise progression record (web v53, migration 0029)
    // Port of fitness-tracker-v3 progressionCore / progressionFromHistory /
    // recomputeExerciseProgression / prescriptionCostKg / strengthLoadFromCost.
    //
    // OVERRIDE PRECEDENCE (decided, binding): the RECORD is the planning
    // source of truth — its next weight, direction and note derive from
    // logged history ALONE; a coach override is never baked into the
    // record's derivation. A live, unexpired override still wins for the
    // PLANNED weight at plan time only (pass it as overrideKg to
    // progressionFromHistory). Light/deload weeks are plan-time only too.

    /** One exercise's last logged performance, as the planner reads it. */
    data class ExerciseHistory(
        val date: String,
        val sessionRpe: Int?,
        val topWeightKg: Double?,
        val setsLogged: Int,
        val setsCompleted: Int,
        val bestReps: Int?,
        val bestSeconds: Int?,
        /** Whether the session BEFORE last topped the range at RPE <= 7 (repeatability gate). */
        val prevToppedOwned: Boolean? = null
    )

    /** Library entry, as the progression core reads it (cf. web STRENGTH_LIBRARY). */
    data class LibExercise(
        val name: String,
        val equip: String, // "bodyweight" | "kettlebell" | "band" | "barbell" | ...
        val reps: Int?,
        val seconds: Int?,
        val sets: Int,
        val target: String, // e.g. "8–10", "30–60 sec", "8–10 / side"
        val perSide: Boolean,
        val weighted: Boolean
    )

    data class ProgResult(
        val weightKg: Double?,
        val reps: Int?,
        val seconds: Int?,
        val sets: Int,
        val target: String,
        val dir: String, // "up" | "down" | "hold" | "new"
        val note: String,
        val nextExercise: String? = null
    )

    /** The persisted per-exercise progression record (migration 0029). */
    data class ExerciseProgressionRecord(
        val exercise: String,
        val bestWeightKg: Double?,
        val bestRepsAtBestWeight: Int?,
        val direction: String,
        val nextWeightKg: Double?,
        val nextReps: Int?,
        val nextSets: Int?,
        val nextExercise: String?,
        val vsTarget: String?, // "below" | "at" | "above"
        val note: String,
        val lastDate: String?,
        val lastSessionId: String?,
        val costKg: Double?,
        val prevOwned: Boolean?,
        val lastTopWeightKg: Double? = null,
        val lastBestReps: Int? = null,
        val lastBestSeconds: Int? = null,
        val lastSetsLogged: Int = 0,
        val lastSetsCompleted: Int = 0,
        val lastSessionRpe: Int? = null
    )

    /** Parse the lo/hi of a library target label ("8–10" -> 8..10; "30–60 sec" -> 30..60). */
    fun targetRange(ex: LibExercise): Pair<Int, Int> {
        val nums = Regex("\\d+").findAll(ex.target).map { it.value.toInt() }.toList()
        return when {
            nums.size >= 2 -> nums[0] to nums[1]
            nums.size == 1 -> nums[0] to nums[0]
            else -> (ex.reps ?: ex.seconds ?: 0) to (ex.reps ?: ex.seconds ?: 0)
        }
    }

    fun targetLabel(ex: LibExercise, reps: Int?, seconds: Int?): String = when {
        seconds != null -> "${seconds} sec"
        reps != null -> if (ex.perSide) "$reps / side" else "$reps"
        else -> ex.target
    }

    /** Rung owned: top of the range on every set, with RPE <= 7. An UNRATED session never owns a rung. */
    fun historyOwned(ex: LibExercise, hist: ExerciseHistory): Boolean {
        val (_, hi) = targetRange(ex)
        val best = if (ex.seconds != null) hist.bestSeconds else hist.bestReps
        return hist.setsLogged > 0 && hist.setsCompleted >= hist.setsLogged &&
            best != null && best >= hi && hist.sessionRpe != null && hist.sessionRpe <= 7
    }

    /** Topped the range (RPE unrated counts here — the graduation note, not the ownership bar). */
    fun historyTopped(ex: LibExercise, hist: ExerciseHistory): Boolean {
        val (_, hi) = targetRange(ex)
        val best = if (ex.seconds != null) hist.bestSeconds else hist.bestReps
        return hist.setsLogged > 0 && hist.setsCompleted >= hist.setsLogged &&
            best != null && best >= hi && (hist.sessionRpe == null || hist.sessionRpe <= 7)
    }

    /**
     * The decision core: reps-vs-target primary, RPE secondary.
     * Topped at RPE <= 7 -> one rack step up (then reps, then a set).
     * Topped at RPE 8 -> reps +1, load held. Missed reps/sets or
     * RPE 9–10 -> step down. Light week -> a step down / a set fewer.
     * Band loads are planned only inside the band's rated span.
     */
    fun progressionCore(
        ex: LibExercise,
        hist: ExerciseHistory?,
        rack: List<Double>,
        overrideKg: Double?,
        light: Boolean,
        bandWeightKg: Double? = null,
        bandRangeKg: Pair<Double?, Double?>? = null
    ): ProgResult {
        val base = ProgResult(
            weightKg = null, reps = ex.reps, seconds = ex.seconds, sets = ex.sets,
            target = ex.target, dir = "new", note = ""
        )
        val isBand = ex.equip == "band"
        if (hist == null) {
            return base.copy(
                weightKg = overrideKg ?: if (isBand) bandWeightKg else null,
                dir = "new", note = "New — start light, 2–3 reps in reserve."
            )
        }
        val (lo, hi) = targetRange(ex)
        val timed = ex.seconds != null
        val best = if (timed) hist.bestSeconds else hist.bestReps
        val allDone = hist.setsLogged > 0 && hist.setsCompleted >= hist.setsLogged
        val missed = !allDone || (best != null && best < lo)
        val topped = allDone && best != null && best >= hi
        val rpe = hist.sessionRpe
        val rawWeightKg = overrideKg ?: hist.topWeightKg ?: if (isBand) bandWeightKg else null
        val bandLo = if (isBand) bandRangeKg?.first else null
        val bandHi = if (isBand) bandRangeKg?.second else null
        val weightKg = if (rawWeightKg != null && (bandLo != null || bandHi != null))
            minOf(bandHi ?: Double.MAX_VALUE, maxOf(bandLo ?: -Double.MAX_VALUE, rawWeightKg))
        else rawWeightKg
        val stepRack = if (isBand && (bandLo != null || bandHi != null))
            rack.filter { (bandLo == null || it >= bandLo - 0.001) && (bandHi == null || it <= bandHi + 0.001) }
        else rack
        val stepUp = if (weightKg != null) stepRack.firstOrNull { it > weightKg + 0.001 } else null
        val stepDown = if (weightKg != null) stepRack.lastOrNull { it < weightKg - 0.001 } else null
        val canLoad = (ex.weighted || isBand) && weightKg != null
        if (light) {
            val w = if (canLoad && stepDown != null) stepDown else weightKg
            return ProgResult(
                weightKg = w, reps = ex.reps, seconds = ex.seconds,
                sets = maxOf(2, ex.sets - 1), target = ex.target,
                dir = if (w != weightKg) "down" else "hold",
                note = if (w != weightKg) "Deload — load a step down this week." else "Deload — a set fewer, same movement."
            )
        }
        if (missed || (rpe != null && rpe >= 9 && !topped)) {
            val whyMiss = if (!allDone) "only ${hist.setsCompleted} of ${hist.setsLogged} sets were completed last time"
            else if (best != null && best < lo) "the best set last time was $best against a $lo–$hi target"
            else "the session ran RPE $rpe — work at RPE 9–10 gets held or eased, never pushed"
            if (canLoad && stepDown != null) {
                return ProgResult(weightKg = stepDown, reps = ex.reps, seconds = ex.seconds, sets = ex.sets, target = ex.target, dir = "down", note = "Down $weightKg → $stepDown kg: $whyMiss. Earn it back with clean sets.")
            }
            if (!timed && ex.reps != null && ex.reps > lo) {
                return ProgResult(weightKg = weightKg, reps = lo, seconds = null, sets = ex.sets, target = targetLabel(ex, lo, null), dir = "down", note = "Reps eased to $lo: $whyMiss. Clean reps at the bottom of the range first.")
            }
            return ProgResult(weightKg = weightKg, reps = ex.reps, seconds = ex.seconds, sets = ex.sets, target = ex.target, dir = "down", note = "Eased this week: $whyMiss. Same prescription — finish it cleanly and it progresses next time.")
        }
        if (topped && (rpe == null || rpe <= 7)) {
            val rpeTxt = if (rpe != null) " at session RPE $rpe" else ""
            if (canLoad && stepUp != null) {
                return ProgResult(weightKg = stepUp, reps = ex.reps, seconds = ex.seconds, sets = ex.sets, target = ex.target, dir = "up", note = "Up $weightKg → $stepUp kg: every set topped the range ($best vs $hi)$rpeTxt — one rack step, the smallest increment.")
            }
            if (!timed && ex.reps != null && ex.reps < hi + 4) {
                val nr = minOf(hi + 4, ex.reps + 2)
                return ProgResult(weightKg = weightKg, reps = nr, seconds = null, sets = ex.sets, target = targetLabel(ex, nr, null), dir = "up", note = "Reps up to $nr: every set topped the range$rpeTxt and there's no heavier step to take — volume is the overload dial here.")
            }
            if (timed && ex.seconds != null && ex.seconds < hi + 30) {
                val ns = minOf(hi + 30, ex.seconds + 10)
                return ProgResult(weightKg = weightKg, reps = null, seconds = ns, sets = ex.sets, target = targetLabel(ex, null, ns), dir = "up", note = "Holds up to $ns sec: every set topped the range$rpeTxt — time under tension is the overload dial here.")
            }
            if (ex.sets < 5) {
                return ProgResult(weightKg = weightKg, reps = ex.reps, seconds = ex.seconds, sets = ex.sets + 1, target = ex.target, dir = "up", note = "A set added (${ex.sets} → ${ex.sets + 1}): reps are maxed at this load, so volume steps up.")
            }
            return ProgResult(weightKg = weightKg, reps = ex.reps, seconds = ex.seconds, sets = ex.sets, target = ex.target, dir = "hold", note = "Top of what's available — hold and keep the reps clean.")
        }
        if (topped && rpe == 8 && !timed && ex.reps != null && ex.reps < hi + 4) {
            val nr = ex.reps + 1
            return ProgResult(weightKg = weightKg, reps = nr, seconds = null, sets = ex.sets, target = targetLabel(ex, nr, null), dir = "up", note = "Reps nudge to $nr, load held: the range was topped at RPE 8 — the load is right, so volume inches up instead.")
        }
        return ProgResult(weightKg = weightKg, reps = ex.reps, seconds = ex.seconds, sets = ex.sets, target = ex.target, dir = "hold", note = "")
    }

    /**
     * Decision core + ladder: graduation to the next rung and the
     * small-dose cap. An unweighted, non-band exercise that TOPPED its
     * range and is owned two sessions in a row moves to the NEXT RUNG
     * (a different exercise); one topped session only earns the note
     * that one more earns the next rung. Weighted work keeps the load
     * dial. Small-dose eccentrics cap at 2×3 until the strict version
     * is owned.
     */
    fun progressionFromHistory(
        ex: LibExercise,
        hist: ExerciseHistory?,
        rack: List<Double>,
        overrideKg: Double?,
        light: Boolean,
        bandWeightKg: Double? = null,
        bandRangeKg: Pair<Double?, Double?>? = null,
        doseOwned: Boolean = true,
        nextRungLib: LibExercise? = null
    ): ProgResult {
        val core = progressionCore(ex, hist, rack, overrideKg, light, bandWeightKg, bandRangeKg)
        var out = core.copy(nextExercise = null)
        if (hist != null && !light && !ex.weighted && ex.equip != "band" && core.dir == "up") {
            val nxtName = ProgressionChains.NEXT_RUNG[ex.name]
            if (nxtName != null && nextRungLib != null && historyOwned(ex, hist) && hist.prevToppedOwned == true) {
                out = ProgResult(
                    weightKg = null, reps = nextRungLib.reps, seconds = nextRungLib.seconds,
                    sets = nextRungLib.sets, target = nextRungLib.target, dir = "up",
                    nextExercise = nxtName,
                    note = "Graduated to $nxtName: ${ex.name} topped the range two sessions in a row — the next rung is a harder variation, not just more reps. Start it light, 2–3 reps in reserve."
                )
            } else if (nxtName != null && nextRungLib != null && historyOwned(ex, hist)) {
                out = out.copy(note = "${out.note}${if (out.note.isNotEmpty()) " " else ""}One more topped session at RPE ≤ 7 in a row earns $nxtName — graduation takes two in a row, not one.")
            }
        }
        if (ProgressionChains.SMALL_DOSE.contains(ex.name) && !doseOwned) {
            val sets = minOf(out.sets, ProgressionChains.SMALL_DOSE_MAX_SETS)
            val reps = if (out.reps != null) minOf(out.reps, ProgressionChains.SMALL_DOSE_MAX_REPS) else out.reps
            out = out.copy(
                sets = sets, reps = reps,
                target = if (reps != null) targetLabel(ex, reps, null) else out.target,
                note = "${out.note}${if (out.note.isNotEmpty()) " " else ""}Small dose while this rung is being built — eccentrics stay capped at ${ProgressionChains.SMALL_DOSE_MAX_SETS} × ${ProgressionChains.SMALL_DOSE_MAX_REPS} until the strict version is owned."
            )
        }
        return out
    }

    /** Planned weight at plan time: the record's next weight, with a live unexpired override applied as the base weight. Never writes into the record. */
    fun plannedWeightWithOverride(recordNextKg: Double?, liveOverrideKg: Double?): Double? =
        liveOverrideKg ?: recordNextKg

    // MARK: - Cost, load, sub-budgets (web v53)

    /** Cost of one prescription: sets × reps (or seconds) × weight, per-side doubled. Null when no weight resolves. */
    fun prescriptionCostKg(
        sets: Int, reps: Int?, seconds: Int?, perSide: Boolean,
        weightKg: Double?, isBand: Boolean, bandWeightKg: Double?
    ): Double? {
        val effW = weightKg ?: if (isBand) bandWeightKg else null
        if (effW == null) return null
        val count = reps ?: seconds ?: return null
        return Math.round(sets * count * effW * (if (perSide) 2 else 1) * 100) / 100.0
    }

    /** Session load from summed exercise costs: cost ÷ divisor (82.7, calibrated 3721 ÷ 45, tunable in Debug → Model tuning). */
    fun strengthLoadFromCost(totalCostKg: Double, divisor: Double): Double =
        Math.round(totalCostKg / divisor * 10) / 10.0

    /**
     * Strength load for the PMC, ONE model everywhere: sessions WITH
     * sets read their load from the work actually in them (cost ÷
     * divisor); sessions WITHOUT sets keep strengthTss (RPE × duration).
     */
    fun strengthSessionLoad(durationMin: Int?, rpe: Int?, costKg: Double?, divisor: Double): Double {
        if (costKg != null && costKg > 0) return strengthLoadFromCost(costKg, divisor)
        return strengthTss(durationMin, rpe)
    }

    /** RPE × duration estimate (Foster-style): a hard 40-minute session ≈ 45 load. Fallback and cross-check only. */
    fun strengthTss(durationMin: Int?, rpe: Int?): Double {
        val dur = (durationMin ?: 40).toDouble()
        val perMin = if (rpe != null) 0.45 + rpe * 0.08 else 0.95
        return Math.round(dur * perMin * 10) / 10.0
    }

    /**
     * loadEstimated (P0): true ONLY when RPE is missing AND there is no
     * cost — i.e. the load is genuinely an estimate. A session with sets
     * (cost) or an RPE is never flagged estimated.
     */
    fun loadEstimated(costKg: Double?, rpe: Int?): Boolean =
        !(costKg != null && costKg > 0) && rpe == null

    /** Session sub-budget: weekly budget × session planned load ÷ week planned load. */
    fun sessionSubBudget(weeklyBudget: Double, sessionPlannedLoad: Double, weekPlannedLoad: Double): Double {
        if (weekPlannedLoad <= 0) return 0.0
        return Math.round(weeklyBudget * sessionPlannedLoad / weekPlannedLoad * 10) / 10.0
    }

    fun subBudgets(weeklyBudget: Double, plannedLoads: Map<String, Double>): Map<String, Double> {
        val total = plannedLoads.values.sum()
        if (total <= 0) return plannedLoads.mapValues { 0.0 }
        return plannedLoads.mapValues { (_, load) -> sessionSubBudget(weeklyBudget, load, total) }
    }

    /** Live weekly-budget string for Debug: "8 h × 55 → base 440 · × 1.1 (push 4) = 484 load". */
    fun weeklyBudgetLiveString(hoursPerWeek: Double, push: Int): String {
        val base = maxOf(160.0, hoursPerWeek * 55.0)
        val mult = ModelTuning.pushMultiplier(push)
        val total = Math.round(base * mult)
        return "${hoursPerWeek.toInt()} h × 55 → base ${base.roundToInt()} · × $mult (push $push) = $total load"
    }

    private fun Double.roundToInt(): Int = kotlin.math.round(this).toInt()

    // MARK: - Record derivation (pure; the repository persists the result)

    /** One logged set, as the record derivation reads it. */
    data class LoggedSetInput(
        val sessionId: String,
        val date: String,
        val sessionRpe: Int?,
        val weightKg: Double?,
        val bodyweight: Boolean,
        val reps: Int?,
        val seconds: Int?,
        val perSide: Boolean,
        val completed: Boolean
    )

    /**
     * Derive the progression record from logged history ALONE
     * (overrideKg = null, non-light). A session saved with no
     * completion ticks at all counts its sets as done. Bests are
     * computed over the current 3-month block; the record is deleted
     * when the exercise has no logged sets (caller handles that).
     */
    fun deriveProgressionRecord(
        exercise: String,
        lib: LibExercise?,
        sets: List<LoggedSetInput>,
        rack: List<Double>,
        bandWeightKg: Double? = null,
        bandRangeKg: Pair<Double?, Double?>? = null,
        bodyKg: Double? = null,
        doseOwned: Boolean = true,
        nextRungLib: LibExercise? = null
    ): ExerciseProgressionRecord? {
        if (sets.isEmpty()) return null
        val bySession = sets.groupBy { it.sessionId }
        fun effCompleted(s: LoggedSetInput): Boolean {
            val sibs = bySession[s.sessionId] ?: emptyList()
            return if (sibs.any { it.completed }) s.completed else true
        }
        data class Agg(val topWeightKg: Double?, val setsLogged: Int, val setsCompleted: Int, val bestReps: Int?, val bestSeconds: Int?)
        fun aggFor(sessionId: String): Agg {
            val own = bySession[sessionId] ?: emptyList()
            var top: Double? = null; var anyW: Double? = null
            var logged = 0; var done = 0; var bestR: Int? = null; var bestS: Int? = null
            for (st in own) {
                logged += 1
                if (st.weightKg != null) anyW = if (anyW == null) st.weightKg else maxOf(anyW, st.weightKg)
                if (!effCompleted(st)) continue
                done += 1
                if (st.weightKg != null) top = if (top == null) st.weightKg else maxOf(top, st.weightKg)
                if (st.reps != null) bestR = if (bestR == null) st.reps else maxOf(bestR, st.reps)
                if (st.seconds != null) bestS = if (bestS == null) st.seconds else maxOf(bestS, st.seconds)
            }
            return Agg(top ?: anyW, logged, done, bestR, bestS)
        }
        val sessionDates = bySession.keys.associateWith { id -> bySession[id]!!.first().date }
        val sorted = bySession.keys.sortedWith(compareByDescending<String> { sessionDates[it] ?: "" }.thenByDescending { it })
        val lastId = sorted.firstOrNull() ?: return null
        val lastAgg = aggFor(lastId)
        val lastDate = sessionDates[lastId]
        val hist = ExerciseHistory(
            date = lastDate ?: "", sessionRpe = bySession[lastId]!!.first().sessionRpe,
            topWeightKg = lastAgg.topWeightKg, setsLogged = lastAgg.setsLogged,
            setsCompleted = lastAgg.setsCompleted, bestReps = lastAgg.bestReps, bestSeconds = lastAgg.bestSeconds
        )
        var prevOwned: Boolean? = null
        val prevId = sorted.getOrNull(1)
        if (prevId != null && lib != null) {
            val pa = aggFor(prevId)
            prevOwned = historyOwned(lib, ExerciseHistory(
                date = sessionDates[prevId] ?: "", sessionRpe = bySession[prevId]!!.first().sessionRpe,
                topWeightKg = pa.topWeightKg, setsLogged = pa.setsLogged, setsCompleted = pa.setsCompleted,
                bestReps = pa.bestReps, bestSeconds = pa.bestSeconds
            ))
        }
        val histWithPrev = hist.copy(prevToppedOwned = prevOwned)
        // Bests across the current 3-month block; the record is deleted
        // when the exercise has no logged sets (caller handles that).
        var bestWeightKg: Double? = null
        for (id in bySession.keys) {
            val a = aggFor(id)
            if (a.topWeightKg != null && (bestWeightKg == null || a.topWeightKg > bestWeightKg)) bestWeightKg = a.topWeightKg
        }
        var bestRepsAtBestWeight: Int? = null
        if (bestWeightKg != null) {
            for (st in sets) {
                if (!effCompleted(st) || st.weightKg != bestWeightKg) continue
                if (st.reps != null) bestRepsAtBestWeight = if (bestRepsAtBestWeight == null) st.reps else maxOf(bestRepsAtBestWeight, st.reps)
                else if (st.seconds != null && bestRepsAtBestWeight == null) bestRepsAtBestWeight = st.seconds
            }
        }
        if (lib == null) {
            return ExerciseProgressionRecord(
                exercise = exercise, bestWeightKg = bestWeightKg,
                bestRepsAtBestWeight = bestRepsAtBestWeight, direction = "hold",
                nextWeightKg = hist.topWeightKg, nextReps = null, nextSets = null,
                nextExercise = null, vsTarget = null, note = "",
                lastDate = lastDate, lastSessionId = lastId, costKg = null, prevOwned = prevOwned,
                lastTopWeightKg = hist.topWeightKg, lastBestReps = hist.bestReps,
                lastBestSeconds = hist.bestSeconds, lastSetsLogged = hist.setsLogged,
                lastSetsCompleted = hist.setsCompleted, lastSessionRpe = hist.sessionRpe
            )
        }
        val (lo, hi) = targetRange(lib)
        val best = if (lib.seconds != null) hist.bestSeconds else hist.bestReps
        val vsTarget = if (best == null) null else if (best < lo) "below" else if (best > hi) "above" else "at"
        val d = progressionFromHistory(lib, histWithPrev, rack, null, false, bandWeightKg, bandRangeKg, doseOwned, nextRungLib)
        var costKg = prescriptionCostKg(d.sets, d.reps, d.seconds, lib.perSide, d.weightKg, lib.equip == "band", bandWeightKg)
        if (costKg == null && d.weightKg == null && d.reps != null && bodyKg != null) {
            val lastSets = bySession[lastId] ?: emptyList()
            if (lastSets.any { it.bodyweight && it.weightKg == null }) {
                costKg = Math.round(d.sets * d.reps * bodyKg * (if (lib.perSide) 2 else 1) * 100) / 100.0
            }
        }
        return ExerciseProgressionRecord(
            exercise = exercise, bestWeightKg = bestWeightKg,
            bestRepsAtBestWeight = bestRepsAtBestWeight, direction = d.dir,
            nextWeightKg = d.weightKg, nextReps = d.reps, nextSets = d.sets,
            nextExercise = d.nextExercise, vsTarget = vsTarget, note = d.note,
            lastDate = lastDate, lastSessionId = lastId, costKg = costKg, prevOwned = prevOwned,
            lastTopWeightKg = hist.topWeightKg, lastBestReps = hist.bestReps,
            lastBestSeconds = hist.bestSeconds, lastSetsLogged = hist.setsLogged,
            lastSetsCompleted = hist.setsCompleted, lastSessionRpe = hist.sessionRpe
        )
    }
}
