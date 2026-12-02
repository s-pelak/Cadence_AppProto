package com.cadence.app.engine

/**
 * ScienceVerdict — the per-term science verdicts shown in Debug and
 * Learn's science check (v3 spec). Every model term carries one:
 *
 * - ESTABLISHED: peer-reviewed, widely replicated (e.g. Banister PMC,
 *   Coggan zones, Gabbett ACWR sweet spot).
 * - PRACTICE: standard coaching practice with weaker direct evidence.
 * - HEURISTIC: the app's own stated rule of thumb, shown as such.
 * - FLAGGED: the term is questionable and needs review — shown
 *   prominently in Debug so it is never silently trusted.
 *
 * Nothing here invents a citation. Verdicts describe the strength of
 * the basis, not a paper.
 */
enum class ScienceVerdict(val label: String) {
    ESTABLISHED("Established"),
    PRACTICE("Practice"),
    HEURISTIC("Heuristic"),
    FLAGGED("Flagged")
}

object ScienceVerdicts {

    data class ModelTermVerdict(
        val term: String,
        val equation: String,
        val verdict: ScienceVerdict,
        val note: String
    )

    /** Short-term (daily) model terms. */
    val shortTerm: List<ModelTermVerdict> = listOf(
        ModelTermVerdict(
            "Banister CTL", "CTL += (load - CTL) * (1 - exp(-1/42))",
            ScienceVerdict.ESTABLISHED,
            "42-day exponentially weighted load; Banister impulse-response model."
        ),
        ModelTermVerdict(
            "Banister ATL", "ATL += (load - ATL) * (1 - exp(-1/7))",
            ScienceVerdict.ESTABLISHED,
            "7-day exponentially weighted load; Banister impulse-response model."
        ),
        ModelTermVerdict(
            "Form (TSB)", "TSB = CTL_yesterday - ATL_yesterday",
            ScienceVerdict.ESTABLISHED,
            "Coggan Performance Manager; form in TSS points, never %."
        ),
        ModelTermVerdict(
            "TSS", "TSS = (sec * NP * IF) / (FTP * 3600) * 100, IF = NP / FTP",
            ScienceVerdict.ESTABLISHED,
            "Coggan Training Stress Score for power-based rides."
        ),
        ModelTermVerdict(
            "Session-RPE load", "load = RPE * minutes",
            ScienceVerdict.ESTABLISHED,
            "Foster session-RPE; used for sessions without power, including all strength."
        ),
        ModelTermVerdict(
            "ACWR", "ACWR = mean daily load 7d / mean daily load 28d; sweet spot 0.8-1.3",
            ScienceVerdict.ESTABLISHED,
            "Gabbett acute:chronic workload ratio."
        ),
        ModelTermVerdict(
            "Readiness composite", "score = sum(factor * weight) / sum(weight)",
            ScienceVerdict.PRACTICE,
            "Weighted composite; weights are the app's stated choice, shown in Debug."
        ),
        ModelTermVerdict(
            "Stacking score", "hard ride + hard today -> 30 (65 if easy); hard legs + hard ride -> 35 (70 if easy); any hard day -> 55; two hard days banked -> cap 20",
            ScienceVerdict.HEURISTIC,
            "The app's own stacking guard; not measured physiology."
        ),
        ModelTermVerdict(
            "Form floor by push", "push 1: -10, 2: -15, 3: -20, 4: -25, 5: -30",
            ScienceVerdict.HEURISTIC,
            "Guardrail depth by aggressiveness; never overrides physiology."
        )
    )

    /** Medium-term (weekly) model terms. */
    val mediumTerm: List<ModelTermVerdict> = listOf(
        ModelTermVerdict(
            "Weekly pool", "pool = max(hours*60 - 45*strength days, 45*ride days)",
            ScienceVerdict.HEURISTIC,
            "Ride minutes available after strength is accounted for."
        ),
        ModelTermVerdict(
            "Quality minutes", "quality = clamp(round5(pool * factor), 60, 105)",
            ScienceVerdict.PRACTICE,
            "One quality session per week; factor rises with push level."
        ),
        ModelTermVerdict(
            "Long ride", "long = clamp(round5(pool * 0.35), 90, 300)",
            ScienceVerdict.PRACTICE,
            "Long ride is about a third of the week's ride pool."
        ),
        ModelTermVerdict(
            "Weekly budget", "budget = max(160, hours*55) * push multiplier",
            ScienceVerdict.HEURISTIC,
            "Load allowance for the week; splits sum to 1.27 by design (overlapping shares)."
        ),
        ModelTermVerdict(
            "Capability levels", "ratio >= 1.05 -> L5, >= 1.00 -> L4, >= 0.95 -> L3, >= 0.88 -> L2, else L1",
            ScienceVerdict.PRACTICE,
            "Per-zone levels from completed workouts; decay after 14+ days without a session."
        ),
        ModelTermVerdict(
            "Muscle budget", "budget = 100 * hours factor * experience factor * group share",
            ScienceVerdict.HEURISTIC,
            "Stacking guard across sports; fractions are stated heuristics."
        ),
        ModelTermVerdict(
            "Strength progression", "top of range at RPE <=7 -> step up one rack increment; RPE 9-10 or missed reps -> step down",
            ScienceVerdict.PRACTICE,
            "RPE/RIR autoregulation; never to failure, 1-2 reps in reserve."
        )
    )

    /** Long-term (phase) model terms. */
    val longTerm: List<ModelTermVerdict> = listOf(
        ModelTermVerdict(
            "Mesocycle", "4-week mesocycles: 3 load weeks + 1 recovery week",
            ScienceVerdict.ESTABLISHED,
            "Standard periodisation structure."
        ),
        ModelTermVerdict(
            "A-race taper", "taper when race falls in [Monday, Monday+13d]",
            ScienceVerdict.PRACTICE,
            "Taper window before the A race."
        ),
        ModelTermVerdict(
            "Post-A-race recovery", "week after an A race is recovery",
            ScienceVerdict.PRACTICE,
            "Recovery week follows the peak event."
        ),
        ModelTermVerdict(
            "B race", "short taper only",
            ScienceVerdict.PRACTICE,
            "B races get a short taper, no peak."
        ),
        ModelTermVerdict(
            "C race", "no change",
            ScienceVerdict.PRACTICE,
            "C races are fun / training races; the plan does not change."
        ),
        ModelTermVerdict(
            "Phase trajectory", "base -> build -> peak by weeks until A race",
            ScienceVerdict.PRACTICE,
            "Specificity ramps as the A race nears."
        )
    )

    /** All four sports, even when off — off means zero influence, with the would-be behaviour shown. */
    val sportsCovered: List<String> = listOf("Cycling", "Running", "Swimming", "Strength")
}
