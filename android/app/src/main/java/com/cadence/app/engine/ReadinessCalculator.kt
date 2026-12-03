package com.cadence.app.engine

/**
 * ReadinessCalculator — hand-port of Swift
 * `Cadence/Engine/ReadinessCalculator.swift`, extended to the live v3
 * composite from the Dec 1 model snapshot.
 *
 * SAFETY — GLUCOSE IS NEVER AN INPUT. Glucose is observational and
 * analytical only; it never feeds readiness or any training decision,
 * and it never produces dosing advice. There is deliberately no glucose
 * field anywhere in the readiness input. Do not add one.
 *
 * Two layers:
 *  1. [calculateSwift] — the iOS engine exactly: six factors with the
 *     Swift weights (sleep 0.30, HRV 0.25, RHR 0.15, form 0.15, recent
 *     load 0.15, check-in 0.10), staleness down-weighting (sleep >3d,
 *     HRV >2d keep 25% of weight).
 *  2. [calculate] — the live v3 composite (snapshot Dec 1):
 *     score = sum(factorScore * weight) / sum(weight) over factors
 *     present. Effective weights: sleep 22, sleepHist 8, hrv 20,
 *     rhr 10, load 20, recovery 10, feel 10, stacking 10.
 *     The per-factor scorers are the Swift ones; the factor set and
 *     weights are the snapshot's. Where the snapshot does not specify
 *     a scorer (sleepHist, stacking), the scorer is documented in
 *     [ScienceVerdict] as a heuristic.
 *
 * Bands (both layers): >=95 Prime, 75-94 High, 50-74 Moderate,
 * 25-49 Low, 1-24 Poor.
 *
 * With NO inputs at all the result is null and the UI shows the honest
 * empty state "Not enough data yet" — never a score.
 */
object ReadinessCalculator {

    enum class ReadinessBand(val label: String, val colourName: String) {
        POOR("Poor", "red"),
        LOW("Low", "orange"),
        MODERATE("Moderate", "yellow"),
        HIGH("High", "green"),
        PRIME("Prime", "blue");

        companion object {
            fun bandForScore(score: Int): ReadinessBand = when (score) {
                in 95..100 -> PRIME
                in 75..94 -> HIGH
                in 50..74 -> MODERATE
                in 25..49 -> LOW
                else -> POOR
            }
        }
    }

    /** Today's readiness-check slider values (Sleep / Energy / Soreness / Mood). Soreness is inverted in the score: low soreness is good. */
    data class ReadinessCheckIn(
        val sleep: Int,
        val energy: Int,
        val soreness: Int,
        val mood: Int
    )

    data class ReadinessInput(
        val sleepHours: Double? = null,
        val sleepAgeDays: Double = Double.POSITIVE_INFINITY,
        /** Mean sleep over the last 7 days, for the sleep-history factor. */
        val sleepHistoryHours: Double? = null,
        val hrvMs: Double? = null,
        val hrvBaselineMs: Double? = null,
        val hrvAgeDays: Double = Double.POSITIVE_INFINITY,
        val restingHRBpm: Int? = null,
        val restingHRBaselineBpm: Int? = null,
        /** Form (TSB) in TSS points, from the PMC. */
        val formTSB: Double? = null,
        /** Total load (TSS or session-RPE) over the last 48-72h. */
        val recentLoad48to72h: Double? = null,
        /** Mean daily load over the last 28 days, for context. */
        val typicalDailyLoad: Double? = null,
        val checkIn: ReadinessCheckIn? = null,
        /** Stacking score 0-100 from [StackingScorer] (see that file). */
        val stackingScore: Double? = null
    )

    data class ReadinessFactor(
        val name: String,
        val value: Double?,
        /** Weight before staleness down-weighting. */
        val weight: Double,
        /** Contribution to the final score (points). */
        val contribution: Double,
        /** How much the input was down-weighted for staleness (1.0 = fresh). */
        val stalenessMultiplier: Double
    )

    data class ReadinessResult(
        /** Null when there is not enough data to score honestly. */
        val score: Int?,
        val band: ReadinessBand?,
        val factors: List<ReadinessFactor>
    ) {
        val isEmptyState: Boolean get() = score == null
    }

    /** Staleness rules: sleep >3 days old, HRV >2 days old. A stale input keeps 25% of its weight. */
    fun stalenessMultiplier(ageDays: Double, maxFreshDays: Double): Double =
        if (ageDays <= maxFreshDays) 1.0 else ModelConstants.STALE_WEIGHT_KEEP

    // --- Per-factor scorers (Swift port, shared by both layers) ---

    /** Sleep 7-9h scores best; short or very long sleep scores lower. */
    fun sleepScore(hours: Double): Double = when (hours) {
        in 7.0..9.0 -> 100.0
        in 6.0..<7.0, in 9.0..<10.0 -> 75.0
        in 5.0..<6.0 -> 50.0
        else -> 25.0
    }

    /** HRV vs the user's own baseline. */
    fun hrvScore(hrvMs: Double, baselineMs: Double): Double {
        if (baselineMs <= 0) return 25.0
        val ratio = hrvMs / baselineMs
        return when {
            ratio >= 0.95 -> 100.0
            ratio >= 0.85 -> 75.0
            ratio >= 0.70 -> 50.0
            else -> 25.0
        }
    }

    /** Resting HR vs baseline. Elevated RHR pulls down. */
    fun restingHRScore(rhrBpm: Int, baselineBpm: Int): Double {
        val delta = (rhrBpm - baselineBpm).toDouble()
        return when {
            delta <= 0 -> 100.0
            delta <= 3 -> 75.0
            delta <= 6 -> 50.0
            else -> 25.0
        }
    }

    /** Form / TSB. Fresh is good; deep negative form is a real signal. */
    fun formScore(tsb: Double): Double = when {
        tsb >= 5 -> 100.0
        tsb >= -10 -> 80.0
        tsb >= -20 -> 60.0
        tsb >= -30 -> 40.0
        else -> 20.0
    }

    /** Recent 48-72h load vs typical (3 days of typical load). */
    fun loadScore(recentLoad: Double, typicalDailyLoad: Double): Double {
        if (typicalDailyLoad <= 0) return 25.0
        val ratio = recentLoad / (typicalDailyLoad * 3.0)
        return when {
            ratio <= 1.0 -> 100.0
            ratio <= 1.3 -> 70.0
            ratio <= 1.6 -> 45.0
            else -> 20.0
        }
    }

    /** Check-in sliders averaged; soreness inverted (low soreness is good). */
    fun checkInScore(checkIn: ReadinessCheckIn): Double =
        (checkIn.sleep + checkIn.energy + (100 - checkIn.soreness) + checkIn.mood) / 4.0

    // --- Layer 1: Swift-port composite (iOS engine, exact) ---

    fun calculateSwift(input: ReadinessInput): ReadinessResult {
        val factors = mutableListOf<ReadinessFactor>()
        var weightedSum = 0.0
        var totalWeight = 0.0

        input.sleepHours?.let { sleep ->
            val freshness = stalenessMultiplier(input.sleepAgeDays, ModelConstants.SLEEP_MAX_FRESH_DAYS)
            val score = sleepScore(sleep)
            val weight = ModelConstants.SWIFT_W_SLEEP * freshness
            factors.add(ReadinessFactor("Sleep", sleep, ModelConstants.SWIFT_W_SLEEP, score * weight, freshness))
            weightedSum += score * weight
            totalWeight += weight
        }
        if (input.hrvMs != null && input.hrvBaselineMs != null && input.hrvBaselineMs > 0) {
            val freshness = stalenessMultiplier(input.hrvAgeDays, ModelConstants.HRV_MAX_FRESH_DAYS)
            val score = hrvScore(input.hrvMs, input.hrvBaselineMs)
            val weight = ModelConstants.SWIFT_W_HRV * freshness
            factors.add(ReadinessFactor("HRV", input.hrvMs, ModelConstants.SWIFT_W_HRV, score * weight, freshness))
            weightedSum += score * weight
            totalWeight += weight
        }
        if (input.restingHRBpm != null && input.restingHRBaselineBpm != null) {
            val score = restingHRScore(input.restingHRBpm, input.restingHRBaselineBpm)
            val weight = ModelConstants.SWIFT_W_RHR
            factors.add(ReadinessFactor("Resting HR", input.restingHRBpm.toDouble(), weight, score * weight, 1.0))
            weightedSum += score * weight
            totalWeight += weight
        }
        input.formTSB?.let { tsb ->
            val score = formScore(tsb)
            val weight = ModelConstants.SWIFT_W_FORM
            factors.add(ReadinessFactor("Form", tsb, weight, score * weight, 1.0))
            weightedSum += score * weight
            totalWeight += weight
        }
        if (input.recentLoad48to72h != null && input.typicalDailyLoad != null && input.typicalDailyLoad > 0) {
            val score = loadScore(input.recentLoad48to72h, input.typicalDailyLoad)
            val weight = ModelConstants.SWIFT_W_LOAD
            factors.add(ReadinessFactor("Recent load", input.recentLoad48to72h, weight, score * weight, 1.0))
            weightedSum += score * weight
            totalWeight += weight
        }
        input.checkIn?.let { checkIn ->
            val score = checkInScore(checkIn)
            val weight = ModelConstants.SWIFT_W_CHECKIN
            factors.add(ReadinessFactor("Check-in", score, weight, score * weight, 1.0))
            weightedSum += score * weight
            totalWeight += weight
        }

        if (totalWeight <= 0) return ReadinessResult(null, null, emptyList())
        val score = ((weightedSum / totalWeight).roundToInt()).coerceIn(1, 100)
        return ReadinessResult(score, ReadinessBand.bandForScore(score), factors)
    }

    // --- Layer 2: live v3 composite (snapshot Dec 1) ---

    /**
     * Live v3 composite. Factor set and weights from the Dec 1 snapshot:
     * sleep 22, sleepHist 8, hrv 20, rhr 10, load 20, recovery 10,
     * feel 10, stacking 10. "recovery" is the form/TSB scorer,
     * "feel" is the check-in scorer, "load" is the recent-load scorer,
     * "sleepHist" reuses the sleep scorer on the 7-day mean (heuristic —
     * see [ScienceVerdict]).
     */
    fun calculate(input: ReadinessInput): ReadinessResult {
        val factors = mutableListOf<ReadinessFactor>()
        var weightedSum = 0.0
        var totalWeight = 0.0

        fun add(name: String, value: Double?, score: Double, weight: Double, freshness: Double = 1.0) {
            val w = weight * freshness
            factors.add(ReadinessFactor(name, value, weight, score * w, freshness))
            weightedSum += score * w
            totalWeight += w
        }

        input.sleepHours?.let { sleep ->
            val freshness = stalenessMultiplier(input.sleepAgeDays, ModelConstants.SLEEP_MAX_FRESH_DAYS)
            add("Sleep", sleep, sleepScore(sleep), ModelConstants.W_SLEEP, freshness)
        }
        input.sleepHistoryHours?.let { hist ->
            add("Sleep history", hist, sleepScore(hist), ModelConstants.W_SLEEP_HISTORY)
        }
        if (input.hrvMs != null && input.hrvBaselineMs != null && input.hrvBaselineMs > 0) {
            val freshness = stalenessMultiplier(input.hrvAgeDays, ModelConstants.HRV_MAX_FRESH_DAYS)
            add("HRV", input.hrvMs, hrvScore(input.hrvMs, input.hrvBaselineMs), ModelConstants.W_HRV, freshness)
        }
        if (input.restingHRBpm != null && input.restingHRBaselineBpm != null) {
            add("Resting HR", input.restingHRBpm.toDouble(), restingHRScore(input.restingHRBpm, input.restingHRBaselineBpm), ModelConstants.W_RHR)
        }
        if (input.recentLoad48to72h != null && input.typicalDailyLoad != null && input.typicalDailyLoad > 0) {
            add("Load", input.recentLoad48to72h, loadScore(input.recentLoad48to72h, input.typicalDailyLoad), ModelConstants.W_LOAD)
        }
        input.formTSB?.let { tsb ->
            add("Recovery", tsb, formScore(tsb), ModelConstants.W_RECOVERY)
        }
        input.checkIn?.let { checkIn ->
            add("Feel", checkInScore(checkIn), checkInScore(checkIn), ModelConstants.W_FEEL)
        }
        input.stackingScore?.let { stacking ->
            add("Stacking", stacking, stacking, ModelConstants.W_STACKING)
        }

        if (totalWeight <= 0) return ReadinessResult(null, null, emptyList())
        val score = ((weightedSum / totalWeight).roundToInt()).coerceIn(1, 100)
        return ReadinessResult(score, ReadinessBand.bandForScore(score), factors)
    }

    // MARK: - Coach decision voice (web v56, Montis big three)
    //
    // EVERY decision branch is a single positive "You can…" statement.
    // Cade can never say should/must, and "can vs should" appears
    // nowhere on the Coach card. The recommendation is the output cap
    // of the band: score >= 95 Prime · 75–94 High -> go as planned ·
    // 50–74 Moderate -> keep (a hard day trims its top end) · 25–49 Low
    // -> ease · 1–24 Poor -> rest. Glucose is NEVER an input here.

    enum class Recommendation { GO, KEEP, EASE, REST }

    fun recommendationForScore(score: Int?): Recommendation = when {
        score == null -> Recommendation.KEEP
        score >= 75 -> Recommendation.GO
        score >= 50 -> Recommendation.KEEP
        score >= 25 -> Recommendation.EASE
        else -> Recommendation.REST
    }

    /** The one-line call, in Cade's "Here's what you can do" voice. */
    fun recommendationText(score: Int?, plannedHard: Boolean): String {
        if (score == null) return "You can log today as it comes — there isn't enough logged yet for a call."
        return when (recommendationForScore(score)) {
            Recommendation.GO -> if (plannedHard) "You can go as planned — today is a good day to add stress." else "You can go as planned."
            Recommendation.KEEP -> if (plannedHard) "You can ride today as planned, with the top end trimmed." else "You can go as planned."
            Recommendation.EASE -> if (plannedHard) "You can swap the hard work for easy today." else "You can keep it genuinely easy today."
            Recommendation.REST -> "You can rest today and let form come back."
        }
    }

    /** Adaptation-layer override of the call (two-input layer fired). */
    fun adaptationRecommendationText(level: String, triggeredBy: String): String = when (level) {
        "rest" -> if (triggeredBy == "load") "You can rest today — form and load say recovery is the work now."
        else "You can rest today — your recent quality work has felt close to maximal, and the plan can bend around a day off."
        "easier" -> if (triggeredBy == "load") "You can swap the hard work for easy endurance today — your form and load say an easier day lands better."
        else "You can swap the hard work for easy endurance today — your recent sessions have felt harder than the plan counted on."
        else -> "You can take it easy today — an easy endurance ride is on the table."
    }

    /** Easier/Harder readbacks after the user taps the dial. */
    fun easierReadback(): String = "You picked the easier version — that's on the plan now."
    fun harderReadback(): String = "You picked the harder version — that's on the plan now."
    fun keepReadback(): String = "You kept the plan as it is — that's on the plan now."

    /** Debug "Rule that fired" line, with live numbers. */
    fun ruleThatFired(formTsb: Double?, formFloor: Double, acwr: Double?, readinessBand: String?): String {
        val formText = if (formTsb != null) "form ${if (formTsb > 0) "+" else ""}${kotlin.math.round(formTsb).toInt()} vs floor ${formFloor.toInt()}" else "form unknown"
        val acwrText = if (acwr != null) "ACWR ${"%.2f".format(acwr)}" else "ACWR unknown"
        val bandText = readinessBand ?: "no readiness band"
        return "Rule that fired: $formText · $acwrText · readiness $bandText"
    }

    private fun Double.roundToInt(): Int = kotlin.math.round(this).toInt()
}
