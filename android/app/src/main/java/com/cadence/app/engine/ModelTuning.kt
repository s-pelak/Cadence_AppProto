package com.cadence.app.engine

/**
 * ModelTuning — hand-port of Swift `Cadence/Engine/ModelTuning.swift`.
 *
 * The owner's tuning overrides for the coaching model (Settings →
 * Debug workbench). Stores only the fields the owner changed; everything
 * else falls back to the shipped defaults below. Every model consumer
 * reads through the effective values, so an override recomputes
 * readiness, form and adaptation decisions everywhere at once.
 * Reset = clear the override (all) or one field of it (per-control);
 * after a reset nothing is marked changed because nothing is stored.
 *
 * The shipped defaults are the web app's effective constants, verified
 * against the live model: readiness weights sleep 22 / sleepHist 8 /
 * hrv 20 / rhr 10 / load 20 / recovery 10 / feel 10 / stacking 10;
 * Banister τCTL 42 d, τATL 7 d; ACWR trigger 1.3; form floors
 * {1: −10, 2: −15, 3: −20, 4: −25, 5: −30}.
 *
 * This is a developer tool in Debug only — the shipped defaults stay
 * the defaults for everyone else. Debug itself is hidden from regular
 * users (see DebugGate: it only appears after the hidden unlock
 * gesture).
 *
 * On Android the overrides persist in DataStore via
 * [com.cadence.app.data.UserPreferences] tuning keys (one key per
 * field); this class is the pure value object those keys fill.
 */
data class ModelTuning(
    // Stored overrides (null = shipped default).
    val ctlTauDays: Double? = null,
    val atlTauDays: Double? = null,
    val acwrTrigger: Double? = null,
    /** Cost divisor override (web v53): session load = total cost ÷ divisor. Default 82.7 (3721 ÷ 45). */
    val strengthCostDivisor: Double? = null,
    val readinessWeights: Map<String, Double>? = null,
    val formFloors: Map<String, Double>? = null
) {
    companion object {
        // Shipped defaults (the live web model's effective constants).
        val defaultReadinessWeights: Map<String, Double> = mapOf(
            "sleep" to 22.0, "sleepHist" to 8.0, "hrv" to 20.0, "rhr" to 10.0,
            "load" to 20.0, "recovery" to 10.0, "feel" to 10.0, "stacking" to 10.0
        )
        const val defaultCtlTauDays: Double = 42.0
        const val defaultAtlTauDays: Double = 7.0
        const val defaultAcwrTrigger: Double = 1.3
        /** Strength cost divisor default: 3721 kg ÷ 45 load ≈ 82.7 (single-anchor calibration, Dec 2 legs session). */
        const val defaultStrengthCostDivisor: Double = 82.7
        val defaultFormFloors: Map<Int, Double> = mapOf(
            1 to -10.0, 2 to -15.0, 3 to -20.0, 4 to -25.0, 5 to -30.0
        )
        /** Weekly load-budget push multipliers, push 1-5. */
        val pushMultipliers: List<Double> = listOf(0.8, 0.9, 1.0, 1.1, 1.2)
        /** Week-shape quality factors, push 1-5. */
        val qualityFactors: List<Double> = listOf(0.14, 0.16, 0.18, 0.20, 0.22)
        /** Muscle-group budget splits. Sums to 1.27 by design — groups overlap, so the split is not a partition. */
        val muscleSplits: Map<String, Double> = mapOf(
            "legs" to 0.50, "core" to 0.25, "armsShoulders" to 0.22,
            "backLats" to 0.18, "chest" to 0.12
        )

        fun pushMultiplier(push: Int): Double =
            pushMultipliers[push.coerceIn(1, 5) - 1]

        fun qualityFactor(push: Int): Double =
            qualityFactors[push.coerceIn(1, 5) - 1]

        fun formFloor(push: Int): Double =
            defaultFormFloors[push.coerceIn(1, 5)] ?: -20.0
    }

    // Effective values (override or shipped default).
    val effectiveCtlTauDays: Double get() = ctlTauDays ?: defaultCtlTauDays
    val effectiveAtlTauDays: Double get() = atlTauDays ?: defaultAtlTauDays
    val effectiveAcwrTrigger: Double get() = acwrTrigger ?: defaultAcwrTrigger
    val effectiveStrengthCostDivisor: Double get() = strengthCostDivisor ?: defaultStrengthCostDivisor

    fun effectiveReadinessWeight(key: String): Double =
        readinessWeights?.get(key) ?: defaultReadinessWeights[key] ?: 0.0

    val effectiveReadinessWeights: Map<String, Double>
        get() {
            val out = defaultReadinessWeights.toMutableMap()
            readinessWeights?.let { out.putAll(it) }
            return out
        }

    fun effectiveFormFloor(push: Int): Double {
        val stored = formFloors?.get(push.toString())
        if (stored != null) return stored
        return formFloor(push)
    }

    val overriddenKeys: List<String>
        get() {
            val keys = mutableListOf<String>()
            if (ctlTauDays != null) keys.add("ctlTau")
            if (atlTauDays != null) keys.add("atlTau")
            if (acwrTrigger != null) keys.add("acwrTrigger")
            if (strengthCostDivisor != null) keys.add("strengthCostDivisor")
            for (key in (readinessWeights ?: emptyMap()).keys.sorted()) {
                keys.add("readinessWeights.$key")
            }
            for (key in (formFloors ?: emptyMap()).keys.sorted()) {
                keys.add("formFloors.$key")
            }
            return keys
        }

    val hasOverrides: Boolean get() = overriddenKeys.isNotEmpty()

    /** Per-control reset: clears one override field. */
    fun reset(key: String): ModelTuning = when (key) {
        "ctlTau" -> copy(ctlTauDays = null)
        "atlTau" -> copy(atlTauDays = null)
        "acwrTrigger" -> copy(acwrTrigger = null)
        "strengthCostDivisor" -> copy(strengthCostDivisor = null)
        else -> when {
            key.startsWith("readinessWeights.") -> {
                val field = key.removePrefix("readinessWeights.")
                val remaining = (readinessWeights ?: emptyMap()) - field
                copy(readinessWeights = remaining.ifEmpty { null })
            }
            key.startsWith("formFloors.") -> {
                val field = key.removePrefix("formFloors.")
                val remaining = (formFloors ?: emptyMap()) - field
                copy(formFloors = remaining.ifEmpty { null })
            }
            else -> this
        }
    }

    /** Reset all: clears every override. */
    fun resetAll(): ModelTuning = ModelTuning()
}
