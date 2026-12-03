package com.cadence.app.engine

/**
 * ModelConstants — every shipped default for the coaching model in one
 * place, so Debug (tuning) and the spreadsheet export read the same
 * values. Hand-ported from the Swift engine
 * (Cadence/Engine/*.swift) and the live v3 model snapshot.
 *
 * Where the Swift engine and the live v3 snapshot differ, both are kept
 * and labelled: the Swift value is the iOS port, the snapshot value is
 * the live web model. The snapshot wins for the shipped Android
 * behaviour where the task's live snapshot states it.
 */
object ModelConstants {

    // --- Banister PMC (FormCalculator) ---
    /** CTL time constant, days. */
    const val CTL_TAU_DAYS = 42.0
    /** ATL time constant, days. */
    const val ATL_TAU_DAYS = 7.0
    /** kCTL = 1 - exp(-1/42). */
    val K_CTL: Double = 1.0 - kotlin.math.exp(-1.0 / CTL_TAU_DAYS) // 0.024
    /** kATL = 1 - exp(-1/7). */
    val K_ATL: Double = 1.0 - kotlin.math.exp(-1.0 / ATL_TAU_DAYS) // 0.133

    // --- Readiness: live v3 composite weights (snapshot, Dec 1) ---
    // score = sum(factorScore * weight) / sum(weight) over factors present.
    const val W_SLEEP = 22.0
    const val W_SLEEP_HISTORY = 8.0
    const val W_HRV = 20.0
    const val W_RHR = 10.0
    const val W_LOAD = 20.0
    const val W_RECOVERY = 10.0
    const val W_FEEL = 10.0
    const val W_STACKING = 10.0

    // --- Readiness: Swift-port factor weights (iOS engine) ---
    // Kept for the per-factor scorers; the shipped composite uses the
    // v3 weights above.
    const val SWIFT_W_SLEEP = 0.30
    const val SWIFT_W_HRV = 0.25
    const val SWIFT_W_RHR = 0.15
    const val SWIFT_W_FORM = 0.15
    const val SWIFT_W_LOAD = 0.15
    const val SWIFT_W_CHECKIN = 0.10

    // --- Staleness (Swift port) ---
    const val SLEEP_MAX_FRESH_DAYS = 3.0
    const val HRV_MAX_FRESH_DAYS = 2.0
    /** A stale input keeps this much of its weight. */
    const val STALE_WEIGHT_KEEP = 0.25

    // --- ACWR (Gabbett) ---
    const val ACWR_SWEET_LOW = 0.8
    const val ACWR_SWEET_HIGH = 1.3
    const val ACWR_TRIGGER = 1.3

    // --- Form floor by push level (aggressiveness 1-5) ---
    val FORM_FLOOR_BY_PUSH: Map<Int, Double> = mapOf(
        1 to -10.0, 2 to -15.0, 3 to -20.0, 4 to -25.0, 5 to -30.0
    )

    // --- Weekly load swing caps by push level: (down, up) ---
    val WEEKLY_SWING_CAPS_BY_PUSH: Map<Int, Pair<Double, Double>> = mapOf(
        1 to (0.05 to 0.08),
        2 to (0.08 to 0.12),
        3 to (0.10 to 0.15),
        4 to (0.12 to 0.18),
        5 to (0.15 to 0.20)
    )

    // --- Daily step size by push level (fraction of session target) ---
    val DAILY_STEP_BY_PUSH: Map<Int, Double> = mapOf(
        1 to 0.05, 2 to 0.08, 3 to 0.10, 4 to 0.12, 5 to 0.15
    )

    // --- Weekly budget: max(160, hours/week * 55) * push multiplier ---
    const val WEEKLY_BUDGET_BASE = 160.0
    const val WEEKLY_BUDGET_PER_HOUR = 55.0
    val WEEKLY_BUDGET_PUSH_MULTIPLIER: Map<Int, Double> = mapOf(
        1 to 0.8, 2 to 0.9, 3 to 1.0, 4 to 1.1, 5 to 1.2
    )

    // --- Muscle weekly-budget splits (snapshot; sums to 1.27 by design) ---
    const val SPLIT_LEGS = 0.50
    const val SPLIT_CORE = 0.25
    const val SPLIT_ARMS_SHOULDERS = 0.22
    const val SPLIT_BACK_LATS = 0.18
    const val SPLIT_CHEST = 0.12

    // --- Week shape: quality factor by push level ---
    val QUALITY_FACTOR_BY_PUSH: Map<Int, Double> = mapOf(
        1 to 0.14, 2 to 0.16, 3 to 0.18, 4 to 0.20, 5 to 0.22
    )
    const val QUALITY_MIN_MIN = 60
    const val QUALITY_MAX_MIN = 105
    const val LONG_RIDE_MIN_MIN = 90
    const val LONG_RIDE_MAX_MIN = 300
    const val LONG_RIDE_FRACTION = 0.35
    const val STRENGTH_SESSION_MIN = 45

    // --- Capability: ratio bands (snapshot, 1-5 scale) ---
    // ratio >= 1.05 -> 5, >= 1.00 -> 4, >= 0.95 -> 3, >= 0.88 -> 2, else 1.
    const val CAP_L5_RATIO = 1.05
    const val CAP_L4_RATIO = 1.00
    const val CAP_L3_RATIO = 0.95
    const val CAP_L2_RATIO = 0.88

    // --- Capability tracker (Swift port, 1-10 scale) ---
    const val CAP_MIN_LEVEL = 1
    const val CAP_MAX_LEVEL = 10
    const val CAP_DECAY_GRACE_DAYS = 14
    const val CAP_DECAY_BLOCK_DAYS = 14

    // --- Cost divisor (web v53): session load = total cost ÷ divisor. ---
    /** Calibrated on a real anchor, not picked: the Dec 2, 2026 legs session's logged cost is 3,721 kg, and the RPE×duration estimate for that same session — 47 min, no RPE — is 47 × 0.95 ≈ 45 load. 3721 ÷ 45 ≈ 82.7 kg of cost per load unit. Tunable in Debug → Model tuning. */
    const val STRENGTH_COST_DIVISOR_DEFAULT = 82.7
    const val STRENGTH_COST_ANCHOR_KG = 3721.0
    const val STRENGTH_COST_ANCHOR_LOAD = 45.0

    // --- RPE derivative model (web v57): the ONE progression engine. ---
    /** Owned bar for cycling chains: two sessions at RPE <= 5 in the same rung. */
    const val CYCLING_OWNED_RPE_MAX = 5
    const val CYCLING_OWNED_SESSIONS = 2
    /** Form gate on all up moves: TSB >= floor AND ACWR <= 1.3. Decreases never blocked. */
    const val CHAIN_FORM_GATE_ACWR = 1.3
    /** Small-dose eccentric cap: 2 sets x 3 reps until the strict version is owned. */
    const val SMALL_DOSE_MAX_SETS = 2
    const val SMALL_DOSE_MAX_REPS = 3

    // --- Defaults shipped with the app (empty app; user sets these) ---
    const val DEFAULT_FTP_WATTS = 0 // 0 = unset; never invent an FTP
    const val DEFAULT_PUSH_LEVEL = 3
    const val DEFAULT_GOAL_WEEKLY_HOURS = 8.0
    const val DEFAULT_RIDE_DAYS = 3
    const val DEFAULT_STRENGTH_DAYS = 2
    const val DEFAULT_REST_DAYS = 1

    /** Clamp a push/aggressiveness level to 1..5. */
    fun clampPush(push: Int): Int = push.coerceIn(1, 5)

    fun formFloor(push: Int): Double =
        FORM_FLOOR_BY_PUSH[clampPush(push)] ?: -20.0
}
