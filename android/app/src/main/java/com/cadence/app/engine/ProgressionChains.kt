package com.cadence.app.engine

/**
 * ProgressionChains — port of the web app's strength ladders
 * (fitness-tracker-v3 `server/src/actions.ts`: CHAIN_OF, NEXT_RUNG,
 * SMALL_DOSE, chainOf, seedLevelsFor, ladderAllows, historyOwned,
 * historyTopped, demonstratedLevels).
 *
 * The ladder gate is the injury-prevention rule: prescribe only at or
 * below the demonstrated rung. A chain with no logged history opens
 * only at its experience-seeded entry rung (new = bottom, experienced
 * = middle, elite = one below the top); the first logged sessions
 * override the seed through the ordinary own/miss rules. Graduation
 * to the next rung waits for TWO topped sessions in a row at RPE <= 7
 * (the repeatability gate — see [StrengthProgression]).
 *
 * Small-dose eccentrics (Negative pull-up, Negative dip, Nordic curl
 * eccentric) are capped at 2 sets x 3 reps until the strict version is
 * owned (>= 3 strict reps, >= 3 sets, all completed, most recent
 * session). A logged harder variation IS the demonstrated level
 * (modification memory).
 *
 * Exercises not in CHAIN_OF fall back to a solo chain ("solo:<name>",
 * rung 0) — always plannable at their own level, never a rung above.
 */
object ProgressionChains {

    data class ChainRung(val chain: String, val rung: Int)

    /** Experience tier: new / some (amateur-intermediate) / experienced / elite. */
    enum class ExperienceTier { NEW, SOME, EXPERIENCED, ELITE }

    fun expTierOf(raw: String?): ExperienceTier {
        val v = (raw ?: "").lowercase()
        return when (v) {
            "experienced" -> ExperienceTier.EXPERIENCED
            "elite", "pro", "advanced" -> ExperienceTier.ELITE
            "some", "amateur", "intermediate" -> ExperienceTier.SOME
            else -> ExperienceTier.NEW
        }
    }

    val CHAIN_OF: Map<String, ChainRung> = mapOf(
    "Wall push-up" to ChainRung("push-h", 0),
    "Band chest press" to ChainRung("push-h", 0),
    "Incline push-up" to ChainRung("push-h", 1),
    "Knee push-up" to ChainRung("push-h", 2),
    "Push-up" to ChainRung("push-h", 3),
    "Med ball chest pass" to ChainRung("push-h", 3),
    "Feet-elevated push-up" to ChainRung("push-h", 4),
    "Feet-on-box push-up" to ChainRung("push-h", 4),
    "Suspension push-up" to ChainRung("push-h", 4),
    "Kettlebell floor press" to ChainRung("push-h", 4),
    "Dumbbell floor press" to ChainRung("push-h", 4),
    "Cable chest press" to ChainRung("push-h", 4),
    "Machine chest press" to ChainRung("push-h", 4),
    "Ring push-up" to ChainRung("push-h", 4),
    "Diamond push-up" to ChainRung("push-h", 4),
    "Barbell floor press" to ChainRung("push-h", 5),
    "Archer push-up" to ChainRung("push-h", 6),
    "Pseudo-planche push-up" to ChainRung("push-h", 5),
    "One-arm push-up" to ChainRung("push-h", 7),
    "Vest push-up" to ChainRung("push-h", 8),
    "Bench press" to ChainRung("push-h", 9),
    "Band shoulder press" to ChainRung("press-v", 0),
    "Pike push-up" to ChainRung("press-v", 1),
    "Kettlebell press" to ChainRung("press-v", 2),
    "One-arm dumbbell press" to ChainRung("press-v", 2),
    "Kettlebell push press" to ChainRung("press-v", 2),
    "Landmine press" to ChainRung("press-v", 2),
    "Kettlebell clean and press" to ChainRung("press-v", 3),
    "Barbell overhead press" to ChainRung("press-v", 3),
    "Machine shoulder press" to ChainRung("press-v", 3),
    "Dead hang" to ChainRung("pull-v", 0),
    "Scap pull" to ChainRung("pull-v", 1),
    "Arch hang" to ChainRung("pull-v", 2),
    "Band lat pulldown" to ChainRung("pull-v", 2),
    "Cable lat pulldown" to ChainRung("pull-v", 2),
    "Machine lat pulldown" to ChainRung("pull-v", 2),
    "Band-assisted pull-up" to ChainRung("pull-v", 3),
    "Jackknife pull-up" to ChainRung("pull-v", 3),
    "Negative pull-up" to ChainRung("pull-v", 4),
    "Pull-up" to ChainRung("pull-v", 5),
    "Chin-up" to ChainRung("pull-v", 5),
    "Vest pull-up" to ChainRung("pull-v", 6),
    "Vertical row" to ChainRung("row", 0),
    "Superman pull" to ChainRung("core-ext", 1),
    "Suspension row" to ChainRung("row", 1),
    "Band row" to ChainRung("row", 1),
    "Incline row" to ChainRung("row", 1),
    "Ring row" to ChainRung("row", 1),
    "Horizontal row" to ChainRung("row", 2),
    "Wide row" to ChainRung("row", 2),
    "One-arm KB row" to ChainRung("row", 3),
    "One-arm dumbbell row" to ChainRung("row", 3),
    "Kettlebell high pull" to ChainRung("row", 3),
    "Landmine row" to ChainRung("row", 3),
    "Prone bench Y raise" to ChainRung("row", 3),
    "Barbell row" to ChainRung("row", 4),
    "Seated cable row" to ChainRung("row", 4),
    "Cable row" to ChainRung("row", 4),
    "Machine seated row" to ChainRung("row", 4),
    "Archer row" to ChainRung("row", 5),
    "Support hold" to ChainRung("dip", 0),
    "Bench dip" to ChainRung("dip", 1),
    "Box dip" to ChainRung("dip", 1),
    "Negative dip" to ChainRung("dip", 2),
    "Dip" to ChainRung("dip", 3),
    "Ring dip" to ChainRung("dip", 3),
    "Vest dip" to ChainRung("dip", 4),
    "Assisted squat" to ChainRung("squat", 0),
    "Suspension squat" to ChainRung("squat", 0),
    "Bodyweight squat" to ChainRung("squat", 1),
    "Band squat" to ChainRung("squat", 1),
    "Goblet squat" to ChainRung("squat", 2),
    "Vest squat" to ChainRung("squat", 2),
    "Wall ball" to ChainRung("squat", 2),
    "Sandbag squat" to ChainRung("squat", 2),
    "Dumbbell goblet squat" to ChainRung("squat", 3),
    "Landmine squat" to ChainRung("squat", 3),
    "Barbell front squat" to ChainRung("squat", 3),
    "Pendlay row" to ChainRung("row", 4),
    "Barbell push press" to ChainRung("press-v", 3),
    "Leg press" to ChainRung("squat", 3),
    "Barbell back squat" to ChainRung("squat", 4),
    "Split squat" to ChainRung("squat-single", 0),
    "Reverse lunge" to ChainRung("squat-single", 0),
    "Step-up" to ChainRung("squat-single", 1),
    "Bench step-up" to ChainRung("squat-single", 1),
    "Box step-up" to ChainRung("squat-single", 1),
    "Vest lunge" to ChainRung("squat-single", 1),
    "Bulgarian split squat" to ChainRung("squat-single", 2),
    "Dumbbell split squat" to ChainRung("squat-single", 2),
    "Cossack squat" to ChainRung("squat-single", 2),
    "Single-leg box squat" to ChainRung("squat-single", 3),
    "Shrimp squat" to ChainRung("squat-single", 3),
    "Pistol squat" to ChainRung("squat-single", 4),
    "Glute bridge" to ChainRung("hinge", 0),
    "Bodyweight Romanian deadlift" to ChainRung("hinge", 0),
    "Single-leg glute bridge" to ChainRung("hinge", 1),
    "Bench hip thrust" to ChainRung("hinge", 1),
    "Band good morning" to ChainRung("hinge", 1),
    "Kettlebell deadlift" to ChainRung("hinge", 2),
    "Single-leg RDL" to ChainRung("hinge", 2),
    "Suspension hamstring curl" to ChainRung("hinge", 2),
    "Lying leg curl" to ChainRung("hinge", 2),
    "Sandbag deadlift" to ChainRung("hinge", 2),
    "Cable glute kickback" to ChainRung("hinge", 2),
    "Kettlebell Romanian deadlift" to ChainRung("hinge", 3),
    "Dumbbell Romanian deadlift" to ChainRung("hinge", 3),
    "Med ball Romanian deadlift" to ChainRung("hinge", 3),
    "Barbell hip thrust" to ChainRung("hinge", 3),
    "Kettlebell swing" to ChainRung("hinge", 3),
    "Deadlift" to ChainRung("hinge", 4),
    "Trap bar deadlift" to ChainRung("hinge", 4),
    "Nordic curl eccentric" to ChainRung("hinge", 5),
    "Nordic curl" to ChainRung("hinge", 6),
    "Dead bug" to ChainRung("core-ae", 0),
    "Dumbbell dead bug" to ChainRung("core-ae", 0),
    "Plank" to ChainRung("core-ae", 1),
    "Box plank" to ChainRung("core-ae", 1),
    "Side plank" to ChainRung("core-ae", 2),
    "Copenhagen plank" to ChainRung("core-ae", 2),
    "Vest plank" to ChainRung("core-ae", 2),
    "Hollow hold" to ChainRung("core-ae", 2),
    "Bench leg raise" to ChainRung("core-ae", 3),
    "Hanging knee raise" to ChainRung("core-ae", 3),
    "Kettlebell Turkish get-up" to ChainRung("core-ae", 3),
    "Suspension fallout" to ChainRung("core-ae", 4),
    "Ring rollout" to ChainRung("core-ae", 4),
    "Barbell rollout" to ChainRung("core-ae", 5),
    "Pallof press" to ChainRung("core-ar", 0),
    "Cable Pallof press" to ChainRung("core-ar", 0),
    "Cable woodchop" to ChainRung("core-ar", 1),
    "Med ball Russian twist" to ChainRung("core-ar", 1),
    "Bird dog" to ChainRung("core-ext", 0),
    "Reverse hyperextension" to ChainRung("core-ext", 1),
    "Farmer carry" to ChainRung("carry", 0),
    "Dumbbell carry" to ChainRung("carry", 0),
    "Sandbag carry" to ChainRung("carry", 0),
    "Suitcase carry" to ChainRung("carry", 1),
    "Trap bar carry" to ChainRung("carry", 1),
    "Vest walk" to ChainRung("carry", 2),    )

    /** Canonical graduation: when an unweighted exercise tops its range, the plan moves to THIS exercise instead of just adding reps. */
    val NEXT_RUNG: Map<String, String> = mapOf(
    "Wall push-up" to "Incline push-up",
    "Incline push-up" to "Knee push-up",
    "Knee push-up" to "Push-up",
    "Push-up" to "Diamond push-up",
    "Diamond push-up" to "Pseudo-planche push-up",
    "Pseudo-planche push-up" to "Archer push-up",
    "Archer push-up" to "One-arm push-up",
    "Dead hang" to "Scap pull",
    "Scap pull" to "Band lat pulldown",
    "Band lat pulldown" to "Band-assisted pull-up",
    "Band-assisted pull-up" to "Negative pull-up",
    "Negative pull-up" to "Pull-up",
    "Pull-up" to "Vest pull-up",
    "Vertical row" to "Suspension row",
    "Suspension row" to "Horizontal row",
    "Horizontal row" to "One-arm KB row",
    "Support hold" to "Bench dip",
    "Bench dip" to "Negative dip",
    "Negative dip" to "Dip",
    "Dip" to "Vest dip",
    "Assisted squat" to "Bodyweight squat",
    "Bodyweight squat" to "Goblet squat",
    "Split squat" to "Step-up",
    "Step-up" to "Bulgarian split squat",
    "Bulgarian split squat" to "Shrimp squat",
    "Glute bridge" to "Single-leg glute bridge",
    "Single-leg glute bridge" to "Band good morning",
    "Band good morning" to "Kettlebell deadlift",
    "Dead bug" to "Plank",
    "Plank" to "Hollow hold",
    "Hollow hold" to "Suspension fallout",
    "Suspension fallout" to "Barbell rollout",
    "Pallof press" to "Cable woodchop",
    "Farmer carry" to "Suitcase carry",
    "Suitcase carry" to "Vest walk",
    "Band shoulder press" to "Pike push-up",
    "Pike push-up" to "Kettlebell press",
    "Nordic curl eccentric" to "Nordic curl",    )

    /** High-DOMS eccentric work: small doses until the strict version is owned. */
    val SMALL_DOSE: Set<String> = setOf("Negative pull-up", "Negative dip", "Nordic curl eccentric")
    const val SMALL_DOSE_MAX_SETS = 2
    const val SMALL_DOSE_MAX_REPS = 3

    /** Human chain labels for Debug / Learn. */
    val CHAIN_LABELS: Map<String, String> = mapOf(
        "push-h" to "Horizontal push", "press-v" to "Vertical press",
        "pull-v" to "Vertical pull", "row" to "Row",
        "dip" to "Dip", "squat" to "Squat",
        "squat-single" to "Single-leg squat", "hinge" to "Hinge",
        "core-ae" to "Core (anti-extension)", "core-ar" to "Core (anti-rotation)",
        "core-ext" to "Core (extension)", "carry" to "Carry"
    )

    fun chainOf(name: String): ChainRung =
        CHAIN_OF[name] ?: ChainRung("solo:$name", 0)

    fun chainLabel(chain: String): String = CHAIN_LABELS[chain] ?: chain

    fun chainMinRung(chain: String): Int {
        var m = Int.MAX_VALUE
        for (v in CHAIN_OF.values) if (v.chain == chain && v.rung < m) m = v.rung
        return if (m == Int.MAX_VALUE) 0 else m
    }

    /** Experience-seeded entry rung per chain: new = bottom, experienced = middle, elite = one below the top. */
    fun seedRungForChain(chain: String, tier: ExperienceTier): Int {
        val rungs = CHAIN_OF.values.filter { it.chain == chain }.map { it.rung }.toSortedSet()
        if (rungs.isEmpty()) return 0
        val lo = rungs.first(); val hi = rungs.last()
        return when (tier) {
            ExperienceTier.ELITE -> maxOf(lo, hi - 1)
            ExperienceTier.EXPERIENCED -> rungs.elementAt((rungs.size - 1) / 2)
            else -> lo
        }
    }

    fun seedLevelsFor(tier: ExperienceTier): Map<String, Int> {
        val chains = CHAIN_OF.values.map { it.chain }.toSet()
        return chains.associateWith { seedRungForChain(it, tier) }
    }

    /**
     * Demonstrated level per chain from history: the highest rung with
     * a logged performance. A chain absent from the result has NO
     * demonstrated level — its entry rung is the only rung the planner
     * may open as new.
     */
    fun demonstratedLevels(historyNames: Set<String>): Map<String, Int> {
        val out = mutableMapOf<String, Int>()
        for (name in historyNames) {
            val c = chainOf(name)
            val cur = out[c.chain]
            if (cur == null || c.rung > cur) out[c.chain] = c.rung
        }
        return out
    }

    /**
     * The ladder gate. An exercise the athlete has never logged may be
     * planned ONLY when its chain has no history and it sits at the
     * chain's entry rung, or its rung is at or below the chain's
     * demonstrated level, or it is exactly one rung up AND a logged
     * exercise at the demonstrated rung is owned two sessions in a row,
     * or it is small-dose eccentric work and the chain is demonstrated
     * at rung 1 or above. An exercise WITH history is always plannable.
     *
     * @param hasHistory whether this exact exercise has been logged
     * @param demonstratedRung the chain's demonstrated rung, or null
     * @param seedRung the experience-seeded entry rung for the chain
     * @param graduated true when a logged exercise at the demonstrated rung is owned two sessions in a row
     */
    fun ladderAllows(
        exerciseName: String,
        hasHistory: Boolean,
        demonstratedRung: Int?,
        seedRung: Int?,
        graduated: Boolean
    ): Boolean {
        if (hasHistory) return true
        val c = chainOf(exerciseName)
        val lvl = demonstratedRung ?: seedRung
        if (lvl == null) return c.rung <= chainMinRung(c.chain)
        if (demonstratedRung == null) return c.rung <= lvl
        if (c.rung <= lvl) return true
        if (SMALL_DOSE.contains(exerciseName) && lvl >= 1) return true
        if (c.rung == lvl + 1 && graduated) return true
        return false
    }

    /** Rung owned: top of the range on every set, session RPE <= 7 (unrated never owns — see StrengthProgression.historyOwned). */
    fun strictVersionOf(smallDoseName: String): String? = when (smallDoseName) {
        "Negative pull-up" -> "Pull-up"
        "Negative dip" -> "Dip"
        "Nordic curl eccentric" -> "Nordic curl eccentric"
        else -> null
    }
}
