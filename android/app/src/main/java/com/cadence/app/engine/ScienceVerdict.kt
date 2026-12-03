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
            ScienceVerdict.FLAGGED,
            "FLAGGED — the specific scores are the model's own judgement calls; no published grounding for these values."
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
            "Weekly budget", "budget = max(160, hours*55) * push multiplier {1: 0.8 · 2: 0.9 · 3: 1.0 · 4: 1.1 · 5: 1.2}",
            ScienceVerdict.FLAGGED,
            "FLAGGED — 55 load per hour, the 160 floor and the push multipliers are the model's own calibration; no published source."
        ),
        ModelTermVerdict(
            "Readiness band edges", "score ≥ 95 Prime · 75–94 High → go as planned · 50–74 Moderate → keep (a hard day trims its top end) · 25–49 Low → ease · 1–24 Poor → rest",
            ScienceVerdict.HEURISTIC,
            "Transparent heuristic: the band edges and call mapping are the model's own — flagged as a judgement call, not settled science."
        ),
        ModelTermVerdict(
            "Capability L1–L5 (42-day window)", "level(zone) from best mean-max power in the last 42 d ÷ (FTP × zone fraction): Endurance 60 min × 0.65 · Tempo 20 min × 0.80 · Sweet spot 20 min × 0.90 · Threshold 20 min × 1.00 · VO2max 5 min × 1.15 · ratio ≥ 1.05 → L5 · ≥ 1.00 → L4 · ≥ 0.95 → L3 · ≥ 0.88 → L2 · else L1",
            ScienceVerdict.PRACTICE,
            "TrainerRoad-style progression levels, adapted; the ratio bands are practice, not physiology."
        ),
        ModelTermVerdict(
            "Session sub-budget & per-exercise cost", "sub-budget = weekly budget × session planned load ÷ week planned load · session load = Σ per-exercise cost ÷ divisor, where cost = sets × reps × weight (per-side doubled)",
            ScienceVerdict.FLAGGED,
            "FLAGGED — single-anchor calibration (3721 kg ÷ 45 load = 82.7), tunable in Debug → Model tuning; not a validated constant."
        ),
        ModelTermVerdict(
            "Strength progression (reps-vs-target)", "Finish every set at the top of the rep range with RPE ≤ 7 → loads step up one rack increment next time · RPE 9–10 or missed reps → step down · never to failure — 1–2 reps in reserve",
            ScienceVerdict.ESTABLISHED,
            "Helms / Zourdos RPE-RIR autoregulation research."
        ),
        ModelTermVerdict(
            "Interval-chain graduation — the RPE derivative model", "Prescribe only at/below the demonstrated level · replay the rung's RPE sequence (level, slope, inflection): ≤2 once → up · two ≤5 → up · 7→5 %FTP +2 · 7→≤4 up at default −2 · 6↔7 bounce → hold · 5→7 %FTP −2 · 5→8+ down at default +2 · two 8s hold · three straight 8s %FTP −4 or down at the floor · ≥9 down at once · first ≤3 after a drop keeps the rung, %FTP up (anti-yo-yo) · %FTP past a band bound converts to a rung move · rung changes reset %FTP to the rung default · up moves pass the form gate (TSB ≥ floor, ACWR ≤ 1.3), decreases never blocked · completed on target with no RPE = hold · turned-down = hold, bailed = down · strength: reps-vs-target primary, RPE secondary, topping a rung graduates only on the SECOND straight owned session",
            ScienceVerdict.PRACTICE,
            "The athlete's settled RPE table (Dec 3) + the ladder injury guardrail."
        ),
        ModelTermVerdict(
            "Plan adaptation — two inputs (RPE + load/fatigue)", "2 straight RPE 8s in a quality chain → the next quality session adapts to easier · 3 straight 8s, or an 8 at rung 1 with %FTP at the zone floor → a rest day is suggested · INDEPENDENTLY, load/fatigue fires the same layer: form below its floor, ACWR over the trigger, readiness Poor/Low, or hard-day stacking → easier; form below the floor 2 days running, or below the floor with ACWR also over → rest · either input firing is enough; both at the same level = both inputs agree",
            ScienceVerdict.PRACTICE,
            "Athlete-approved layer (Dec 3) over the RPE table + the Banister load model — the RPE leg catches what TSS cannot: identical load, rising cost."
        ),
        ModelTermVerdict(
            "Quality-factor table", "quality minutes = clamp(round5(pool × quality factor), 60, 105), factor by push {1: 0.14 · 2: 0.16 · 3: 0.18 · 4: 0.20 · 5: 0.22}",
            ScienceVerdict.FLAGGED,
            "FLAGGED — periodisation practice for the shape overall; the quality-factor table itself is the model's own — a judgement call."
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
