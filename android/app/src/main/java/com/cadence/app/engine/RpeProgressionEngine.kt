package com.cadence.app.engine

import kotlin.math.roundToInt

/**
 * RpeProgressionEngine — port of the web app's ONE RPE derivative
 * model (fitness-tracker-v3 `server/src/actions.ts`:
 * CYCLING_CHAINS, cycSeedRung, cyclingChainState, progressionSignalsFrom,
 * chainFormGate, CYCLING_OWNED_*).
 *
 * Per chain, the model reads the RPE sequence logged AT the demonstrated
 * rung and judges it the way a coach reads a trend, not a single number:
 *   LEVEL      — where the latest RPE sits.
 *   SLOPE      — latest minus previous RPE in the same rung.
 *   INFLECTION — the change in slope (needs three rides in the rung).
 *
 * The discrete table (last two rides in the SAME RUNG, power on target;
 * anything not covered = HOLD):
 *   RPE <=2 once            -> up a rung immediately.
 *   two rides <=5           -> up a rung (owned — the repeatability bar).
 *   7 -> 5                  -> hold the rung, %FTP +2.
 *   7 -> <=4                -> up a rung; %FTP = new rung default -2.
 *   bouncing 6 <-> 7        -> hold.
 *   5 -> 7                  -> hold the rung, %FTP -2.
 *   5 -> 8+                 -> down a rung; %FTP = new default +2.
 *   two 8s                  -> hold the rung.
 *   three straight 8s       -> %FTP -4, rung held — or down a rung when
 *                              the -4 crosses the zone floor (bound rule).
 *   RPE >=9 once            -> down a rung immediately.
 *   anti-yo-yo              -> first ride after a rung drop at RPE <=3
 *                              keeps the rung and raises %FTP.
 *
 * Every rung change resets %FTP to the new rung's default (sweet spot
 * 90%); %FTP steps are +/-2 (-4 for three 8s), always inside the zone
 * band. BOUND RULE: a %FTP move past a band bound converts to a rung
 * move instead (past the ceiling -> up a rung, past the floor -> down
 * a rung, %FTP resets). The ceiling-side conversion is an upward move,
 * so the form gate applies; the floor-side conversion is a decrease,
 * never blocked. FORM GATE: every upward move needs TSB at/above the
 * push-level floor AND ACWR <= 1.3. Decreases are never blocked.
 *
 * MISSING RPE (corrected rule): completed on target proves CAPABILITY,
 * not ease — an objective "on-target" verdict is a demonstration and a
 * HOLD, never owned, never a step up; only an RPE can move a rung up or
 * bump the %. "Struggled" holds; "bailed" steps down.
 *
 * The state is computed by REPLAY: the rung's signal sequence is walked
 * in date order, each ride applying the table to a running (rung offset,
 * %FTP) state, so accumulated % moves and bound conversions fall out of
 * the sequence itself.
 *
 * The old cycling owned rule (RPE <= 7 -> step up) is SUPERSEDED by
 * this table and must not be reintroduced anywhere.
 */
object RpeProgressionEngine {

    // --- Owned bar (repeatability): two sessions at RPE <= 5. ---
    const val OWNED_RPE_MIN = 0
    const val OWNED_RPE_MAX = 5
    const val OWNED_SESSIONS_REQUIRED = 2
    const val BUMP_PCT_POINTS = 2 // %FTP steps are +/-2 points (-4 for three 8s)

    enum class CycZone(val key: String) { SWEETSPOT("sweetspot"), THRESHOLD("threshold"), VO2MAX("vo2max"), TEMPO("tempo"), ENDURANCE("endurance") }

    data class CycRung(
        val label: String,
        val defaultPct: Double?, // fraction of FTP, e.g. 0.90; null for endurance
        val reps: Int? = null,
        val repSec: Int? = null,
        val durMin: Int? = null
    )

    data class CycChain(
        val zone: CycZone,
        val zoneLabel: String,
        val pctLabel: String,
        val bandLo: Double?,
        val bandHi: Double?,
        val rungs: List<CycRung>
    )

    /** The per-zone chains, anchored to the tested FTP. Entry rungs are genuinely doable: VO2max entry is short 30/30s intervals, never long reps. */
    val CYCLING_CHAINS: Map<CycZone, CycChain> = mapOf(
        CycZone.SWEETSPOT to CycChain(
            CycZone.SWEETSPOT, "Sweet spot", "88–94% FTP", 0.88, 0.94,
            listOf(
                CycRung("Sweet spot 2×8", 0.90, 2, 480), CycRung("Sweet spot 2×10", 0.90, 2, 600),
                CycRung("Sweet spot 3×8", 0.90, 3, 480), CycRung("Sweet spot 2×12", 0.90, 2, 720),
                CycRung("Sweet spot 3×10", 0.90, 3, 600), CycRung("Sweet spot 2×15", 0.90, 2, 900),
                CycRung("Sweet spot 3×12", 0.90, 3, 720)
            )
        ),
        CycZone.THRESHOLD to CycChain(
            CycZone.THRESHOLD, "Threshold", "95–105% FTP", 0.95, 1.05,
            listOf(
                CycRung("Threshold 2×6", 1.00, 2, 360), CycRung("Threshold 2×8", 1.00, 2, 480),
                CycRung("Threshold 3×8", 1.00, 3, 480), CycRung("Threshold 2×10", 1.00, 2, 600),
                CycRung("Threshold 3×10", 1.00, 3, 600), CycRung("Threshold 2×12", 1.00, 2, 720),
                CycRung("Threshold 2×15", 1.00, 2, 900), CycRung("Threshold 3×12", 1.00, 3, 720),
                CycRung("Threshold 2×20", 1.00, 2, 1200)
            )
        ),
        CycZone.VO2MAX to CycChain(
            CycZone.VO2MAX, "VO2max", "106–120% FTP", 1.05, 1.20,
            listOf(
                CycRung("VO2 30/30s", 1.18, 16, 30), CycRung("VO2max 10×1", 1.12, 10, 60),
                CycRung("VO2max 6×2", 1.12, 6, 120), CycRung("VO2max 5×3", 1.12, 5, 180),
                CycRung("VO2max 4×4", 1.10, 4, 240), CycRung("VO2max 4×8", 1.05, 4, 480)
            )
        ),
        CycZone.TEMPO to CycChain(
            CycZone.TEMPO, "Tempo", "76–90% FTP", 0.76, 0.90,
            listOf(
                CycRung("Tempo 2×10", 0.80, 2, 600), CycRung("Tempo 2×12", 0.80, 2, 720),
                CycRung("Tempo 3×10", 0.80, 3, 600), CycRung("Tempo 2×15", 0.80, 2, 900),
                CycRung("Tempo 3×12", 0.80, 3, 720), CycRung("Tempo 2×20", 0.80, 2, 1200)
            )
        ),
        CycZone.ENDURANCE to CycChain(
            CycZone.ENDURANCE, "Endurance", "55–75% FTP", null, null,
            listOf(
                CycRung("Z2 endurance 45", null, durMin = 45), CycRung("Z2 endurance 60", null, durMin = 60),
                CycRung("Z2 endurance 75", null, durMin = 75), CycRung("Z2 endurance 90", null, durMin = 90),
                CycRung("Z2 endurance 105", null, durMin = 105), CycRung("Z2 endurance 120", null, durMin = 120)
            )
        )
    )

    /** Experience seed for a cycling chain: new = rung 0, experienced = middle, elite = one below the top. */
    fun cycSeedRung(zone: CycZone, tier: ProgressionChains.ExperienceTier): Int {
        val n = CYCLING_CHAINS[zone]!!.rungs.size
        return when (tier) {
            ProgressionChains.ExperienceTier.ELITE -> maxOf(0, n - 2)
            ProgressionChains.ExperienceTier.EXPERIENCED -> (n - 1) / 2
            else -> 0
        }
    }

    /** The endurance rung a duration demonstrates (legacy endurance rule). */
    fun enduranceRungForDuration(durationMin: Int): Int {
        var idx = -1
        val rungs = CYCLING_CHAINS[CycZone.ENDURANCE]!!.rungs
        for (i in rungs.indices) if ((rungs[i].durMin ?: 0) <= durationMin) idx = i
        return idx
    }

    /** Which rung a ride title demonstrates, per zone. The FALLBACK match — only for rides whose power stream was never analysed. */
    fun rungForRideTitle(zone: CycZone, title: String): Int {
        val t = title.replace(Regex("^[A-Z][a-z]{2} · "), "")
        val rungs = CYCLING_CHAINS[zone]!!.rungs
        for (i in rungs.indices) if (rungs[i].label == t) return i
        return -1
    }

    fun zoneOfSpecName(name: String): CycZone? {
        val t = name.replace(Regex("^[A-Z][a-z]{2} · "), "")
        return when {
            Regex("^Sweet spot \\d+×\\d+$").matches(t) -> CycZone.SWEETSPOT
            Regex("^Threshold \\d+×\\d+$").matches(t) -> CycZone.THRESHOLD
            Regex("^VO2max \\d+×[\\d.]+$").matches(t) || t == "VO2 30/30s" -> CycZone.VO2MAX
            Regex("^Tempo \\d+×\\d+$").matches(t) -> CycZone.TEMPO
            Regex("^Z2 endurance \\d+$").matches(t) || t == "Endurance + cadence drills" -> CycZone.ENDURANCE
            else -> null
        }
    }

    // --- Signals ---

    sealed interface ChainSignal {
        data class Rpe(val v: Int) : ChainSignal
        data class Objective(val v: String) : ChainSignal // "on-target" | "struggled" | "bailed"
    }

    /** One ride as the chain state sees it. Chain fields come from power inference when analysed, else the title fallback. */
    data class ChainRide(
        val performedDate: String, // YYYY-MM-DD
        val title: String,
        val durationMin: Int,
        val rpe: Int?,
        val objVerdict: String?, // "on-target" | "struggled" | "bailed"
        val chainZone: CycZone?,
        val chainRung: Int?,
        val chainSource: String? // "power" | "unstructured" | null (never analysed)
    )

    enum class CycDecision { UP, BUMP, HOLD, DOWN, SEED }
    enum class HoldCode { MISSING_RPE, FORM_GATE, TABLE, STUCK }

    data class CycChainState(
        val zone: CycZone,
        val demonstratedRung: Int,
        val demonstratedLabel: String?,
        val owned: Boolean,
        val ownedSessions: Int,
        val lastRpes: List<Int>,
        val lastSignals: List<String>,
        val signalSource: String, // "rpe" | "objective" | "mixed" | "none"
        val trend: String?,
        val decision: CycDecision,
        val pctAdj: Double,
        val nextPct: Double?,
        val level: Int?,
        val slope: Int?,
        val inflection: Int?,
        val currentPct: Double?,
        val sessionsAtRung: Int,
        val consecutiveEights: Int,
        val atFloor: Boolean,
        val rule: String,
        val holdReason: String?,
        val holdUnlock: String?,
        val holdCode: HoldCode?,
        val nextRung: Int,
        val nextLabel: String,
        val seedRung: Int,
        val seedLabel: String,
        val formOk: Boolean
    )

    private data class ReplayOut(
        val rungDelta: Int, val pct: Double?, val decision: CycDecision,
        val rule: String, val eights: Int,
        val lastSnap: Pair<Int, Double?>?, val lastStepUpward: Boolean
    )

    /**
     * Full chain state for every zone, by replaying each zone's signal
     * sequence in date order. [formOk] is the chain form gate: TSB at/above
     * the push-level floor AND ACWR <= 1.3.
     */
    fun cyclingChainState(
        rides: List<ChainRide>,
        formOk: Boolean,
        seeds: Map<CycZone, Int> = emptyMap()
    ): Map<CycZone, CycChainState> {
        val out = mutableMapOf<CycZone, CycChainState>()
        for (zone in CycZone.values()) {
            val chain = CYCLING_CHAINS[zone]!!
            val bandLo = chain.bandLo; val bandHi = chain.bandHi
            val rungOf: (ChainRide) -> Int = { r ->
                if (r.chainSource == "unstructured") -1
                else if (r.chainSource == "power" && r.chainZone != null) {
                    when {
                        zone == r.chainZone -> r.chainRung ?: -1
                        zone == CycZone.ENDURANCE -> enduranceRungForDuration(r.durationMin)
                        else -> -1
                    }
                } else if (zone == CycZone.ENDURANCE) enduranceRungForDuration(r.durationMin)
                else rungForRideTitle(zone, r.title)
            }
            val sigOf: (ChainRide) -> ChainSignal? = { r ->
                if (r.rpe != null) ChainSignal.Rpe(r.rpe)
                else if (r.objVerdict == "on-target" || r.objVerdict == "struggled" || r.objVerdict == "bailed") {
                    // An objective verdict speaks only in its own zone — never in another zone the ride demonstrates alongside it.
                    val verdictZone = zoneOfSpecName(r.title) ?: if (r.chainSource == "power") r.chainZone else null
                    if (verdictZone != zone) null else ChainSignal.Objective(r.objVerdict)
                } else null
            }
            val clampRung = { i: Int -> i.coerceIn(0, chain.rungs.size - 1) }
            val defPct = { i: Int -> chain.rungs[clampRung(i)].defaultPct }
            val seedRung = minOf(seeds[zone] ?: 0, chain.rungs.size - 1)

            var best = -1
            val byRung = mutableMapOf<Int, MutableList<Pair<ChainRide, ChainSignal>>>()
            val countsByRung = mutableMapOf<Int, Int>()
            for (r in rides) {
                val idx = rungOf(r)
                if (idx < 0) continue
                if (idx > best) best = idx
                countsByRung[idx] = (countsByRung[idx] ?: 0) + 1
                val sg = sigOf(r) ?: continue
                byRung.getOrPut(idx) { mutableListOf() }.add(r to sg)
            }
            for (arr in byRung.values) arr.sortBy { it.first.performedDate }
            var cur = best
            var curLatest = ""
            for ((idx, arr) in byRung) {
                val lastD = arr.lastOrNull()?.first?.performedDate ?: ""
                if (arr.isNotEmpty() && lastD >= curLatest) { curLatest = lastD; cur = idx }
            }

            fun replay(base: Int, entries: List<Pair<ChainRide, ChainSignal>>, seedPrevDown: Boolean): ReplayOut {
                var rungDelta = 0
                var pct: Double? = defPct(base)
                var decision = CycDecision.HOLD
                var rule = "hold — no signals logged at this rung yet"
                var prevRpe: Int? = null
                var eights = 0
                var prevWasDown = seedPrevDown
                var lastSnap: Pair<Int, Double?>? = null
                var lastStepUpward = false
                for ((_, sig) in entries) {
                    val snap = rungDelta to pct
                    var step = CycDecision.HOLD
                    var stepRule = "hold — not covered by the table"
                    if (sig is ChainSignal.Objective) {
                        eights = 0
                        if (sig.v == "bailed") {
                            rungDelta -= 1; pct = defPct(base + rungDelta); step = CycDecision.DOWN
                            stepRule = "objective fallback: bailed (failed intervals / cut short) → down a rung"
                            prevWasDown = true
                        } else {
                            stepRule = if (sig.v == "on-target")
                                "objective fallback: completed on target with no RPE → hold — completion proves capability, not ease; only an RPE can move a rung up"
                            else "objective fallback: turned the target down / struggled → hold"
                            prevWasDown = false
                        }
                    } else if (sig is ChainSignal.Rpe) {
                        val v = sig.v; val prev = prevRpe
                        eights = if (v == 8) eights + 1 else 0
                        // A %FTP move inside the band, or a rung conversion when it would cross a bound.
                        fun applyPct(deltaPts: Int): String {
                            val cur = pct ?: return "ok"
                            if (bandLo == null || bandHi == null) return "ok"
                            val cand = Math.round((cur + deltaPts / 100.0) * 1000) / 1000.0
                            if (cand > bandHi + 1e-9) { rungDelta += 1; pct = defPct(base + rungDelta); return "up-converted" }
                            if (cand < bandLo - 1e-9) { rungDelta -= 1; pct = defPct(base + rungDelta); return "down-converted" }
                            pct = cand; return "ok"
                        }
                        when {
                            prevWasDown && v <= 3 -> {
                                val r = if (pct == null) "ok" else applyPct(2)
                                step = if (r == "up-converted") CycDecision.UP else if (pct == null) CycDecision.HOLD else CycDecision.BUMP
                                stepRule = "anti-yo-yo: first ride after a rung drop at RPE ≤3 — the rung is kept and %FTP rises instead of bouncing back up"
                                prevWasDown = false
                            }
                            v >= 9 || (v >= 8 && prev == 5) -> {
                                rungDelta -= 1
                                val d = defPct(base + rungDelta)
                                pct = if (d == null) null else if (prev == 5 && bandHi != null) minOf(bandHi, Math.round((d + 0.02) * 1000) / 1000.0) else d
                                step = CycDecision.DOWN
                                stepRule = if (v >= 9) "RPE ≥9 once → down a rung immediately"
                                else "5 → 8+ (slope +3 or steeper, level high) → down a rung, %FTP resets to the new rung's default +2"
                                prevWasDown = true
                            }
                            v <= 2 -> {
                                rungDelta += 1; pct = defPct(base + rungDelta); step = CycDecision.UP
                                stepRule = "RPE ≤2 once → up a rung immediately"; prevWasDown = false
                            }
                            eights >= 3 -> {
                                if (pct != null && bandLo != null && pct <= bandLo + 1e-9) {
                                    rungDelta -= 1; pct = defPct(base + rungDelta); step = CycDecision.DOWN
                                    stepRule = "three straight 8s with %FTP already at the zone floor → down a rung"; prevWasDown = true
                                } else {
                                    val r = if (pct == null) "ok" else applyPct(-4)
                                    step = if (r == "down-converted") CycDecision.DOWN else CycDecision.HOLD
                                    stepRule = if (r == "down-converted")
                                        "three straight 8s: %FTP −4 would cross the zone floor → down a rung instead (bound rule)"
                                    else "three straight 8s → %FTP −4, rung held"
                                    prevWasDown = r == "down-converted"
                                }
                            }
                            prev != null && prev == 7 && v <= 4 -> {
                                rungDelta += 1
                                val d = defPct(base + rungDelta)
                                pct = if (d == null || bandLo == null) d else maxOf(bandLo, Math.round((d - 0.02) * 1000) / 1000.0)
                                step = CycDecision.UP
                                stepRule = "7 → ≤4 (steep falling slope, level now low) → up a rung, %FTP resets to the new rung's default −2"; prevWasDown = false
                            }
                            prev != null && prev <= 5 && v <= 5 -> {
                                rungDelta += 1; pct = defPct(base + rungDelta); step = CycDecision.UP
                                stepRule = "two rides ≤5 in the same rung → up a rung (owned: the repeatability bar)"; prevWasDown = false
                            }
                            prev == 7 && v == 5 -> {
                                val r = if (pct == null) "ok" else applyPct(2)
                                step = if (r == "up-converted") CycDecision.UP else if (pct == null) CycDecision.HOLD else CycDecision.BUMP
                                stepRule = if (r == "up-converted") "7 → 5: %FTP +2 would cross the zone ceiling → up a rung instead (bound rule)"
                                else "7 → 5 (slope −2) → hold the rung, %FTP +2"; prevWasDown = false
                            }
                            prev == 5 && v == 7 -> {
                                val r = if (pct == null) "ok" else applyPct(-2)
                                step = if (r == "down-converted") CycDecision.DOWN else CycDecision.HOLD
                                stepRule = if (r == "down-converted") "5 → 7: %FTP −2 would cross the zone floor → down a rung instead (bound rule)"
                                else "5 → 7 (slope +2) → hold the rung, %FTP −2"; prevWasDown = r == "down-converted"
                            }
                            prev != null && ((prev == 6 && v == 7) || (prev == 7 && v == 6)) -> {
                                stepRule = "bouncing 6 ↔ 7 (slope oscillating around hard) → hold"; prevWasDown = false
                            }
                            prev == 8 && v == 8 -> {
                                stepRule = "two 8s → hold the rung — a third straight 8 moves the %FTP, and the plan-adaptation layer answers persistent 8s with an easier session or rest"; prevWasDown = false
                            }
                            prev == 7 && v == 7 -> {
                                stepRule = "7 flat (slope 0, level hard) → hold"; prevWasDown = false
                            }
                            else -> { stepRule = "not covered by the table → hold"; prevWasDown = false }
                        }
                        prevRpe = v
                    }
                    decision = step; rule = stepRule; lastSnap = snap
                    lastStepUpward = step == CycDecision.UP || step == CycDecision.BUMP
                }
                return ReplayOut(rungDelta, pct, decision, rule, eights, lastSnap, lastStepUpward)
            }

            val sigEntries = byRung[cur] ?: emptyList()
            var seedPrevDown = false
            if (cur + 1 <= best) {
                val above = byRung[cur + 1] ?: emptyList()
                val curFirst = sigEntries.firstOrNull()?.first?.performedDate ?: "9999"
                val aboveLast = above.lastOrNull()?.first?.performedDate ?: ""
                if (above.isNotEmpty() && aboveLast < curFirst) seedPrevDown = replay(cur + 1, above, false).decision == CycDecision.DOWN
            }
            val rep = if (best < 0) null else replay(cur, sigEntries, seedPrevDown)
            var rungDelta = rep?.rungDelta ?: 0
            var pct: Double? = rep?.pct
            var decision = if (best < 0) CycDecision.SEED else rep!!.decision
            var rule = if (best < 0) "no demonstrated rung yet — the experience seed serves the entry rung" else rep!!.rule
            val eights = rep?.eights ?: 0
            val lastTwoSigs = sigEntries.takeLast(2).map { it.second }
            val lastSignals = lastTwoSigs.map { if (it is ChainSignal.Rpe) "rpe:${it.v}" else "objective:${(it as ChainSignal.Objective).v}" }
            val signalSource = when {
                lastTwoSigs.isEmpty() -> "none"
                lastTwoSigs.all { it is ChainSignal.Rpe } -> "rpe"
                lastTwoSigs.all { it is ChainSignal.Objective } -> "objective"
                else -> "mixed"
            }
            val rpeSeq = sigEntries.filter { it.second is ChainSignal.Rpe }.map { (it.second as ChainSignal.Rpe).v }
            val lastRpes = rpeSeq.takeLast(3)
            val level = rpeSeq.lastOrNull()
            val slope = if (rpeSeq.size >= 2) rpeSeq[rpeSeq.size - 1] - rpeSeq[rpeSeq.size - 2] else null
            val inflection = if (rpeSeq.size >= 3) (rpeSeq[rpeSeq.size - 1] - rpeSeq[rpeSeq.size - 2]) - (rpeSeq[rpeSeq.size - 2] - rpeSeq[rpeSeq.size - 3]) else null
            val trend = when { slope == null -> null; slope < 0 -> "falling"; slope > 0 -> "rising"; else -> "flat" }
            val ownedSessions = rpeSeq.count { it <= OWNED_RPE_MAX }
            val owned = rpeSeq.size >= 2 && rpeSeq.takeLast(2).all { it <= OWNED_RPE_MAX }
            val sessionsAtRung = countsByRung[cur] ?: 0

            // The form gate governs the FINAL upward move: when closed, the last step is rewound. Decreases are never blocked.
            var gated = false
            if (rep != null && rep.lastStepUpward && !formOk && rep.lastSnap != null) {
                rungDelta = rep.lastSnap.first; pct = rep.lastSnap.second
                decision = CycDecision.HOLD; gated = true
                rule = "form gate closed — the move the RPE table earned is held: $rule"
            }
            val nextRung = if (best < 0) seedRung else clampRung(cur + rungDelta)
            val nextDef = defPct(nextRung)
            val nextPct = if (best < 0) nextDef else pct?.let { Math.round(it * 100) / 100.0 }
            val pctAdj = if (nextPct != null && nextDef != null) Math.round((nextPct - nextDef) * 100) / 100.0 else 0.0
            val currentPct = if (best < 0) null else if (rungDelta == 0) nextPct else defPct(cur)
            val atFloor = bandLo != null && nextPct != null && nextPct <= bandLo + 1e-9

            var holdReason: String? = null
            var holdUnlock: String? = null
            var holdCode: HoldCode? = null
            if (best >= 0 && decision == CycDecision.HOLD) {
                val latestSig = sigEntries.lastOrNull()?.second
                when {
                    gated -> {
                        holdCode = HoldCode.FORM_GATE
                        holdReason = "form is below the push floor or ACWR is over 1.3, so upward moves wait"
                        holdUnlock = "an easier week brings form back to the floor — the earned move lands then, no new evidence needed"
                    }
                    sigEntries.isEmpty() || (latestSig != null && latestSig is ChainSignal.Objective) -> {
                        holdCode = HoldCode.MISSING_RPE
                        holdReason = if (sigEntries.isEmpty()) "rides at this rung carry no RPE yet — completion alone cannot move a rung"
                        else "the latest ride at this rung was completed on target with no RPE logged"
                        holdUnlock = "log an RPE on the next ride in this zone — only an RPE can move the rung up or bump the %FTP"
                    }
                    sessionsAtRung >= 3 -> {
                        holdCode = HoldCode.STUCK
                        holdReason = "$sessionsAtRung sessions at this rung with no move — the recent RPE pattern (${rpeSeq.takeLast(3).joinToString(", ").ifEmpty { "no RPE" }}) is one the table holds on"
                        holdUnlock = if (level != null && level >= 8)
                            "the plan-adaptation layer answers persistent 8s with an easier session or a rest day; the rung itself moves when a ride lands under 8"
                        else "a ride at RPE 5 or under starts the move up; a ride at 8+ starts the move down"
                    }
                    else -> {
                        holdCode = HoldCode.TABLE
                        holdReason = rule
                        holdUnlock = "the next ride in this zone re-reads the table with its RPE"
                    }
                }
            }

            // Anti-stuck smallest safe move: 3+ sessions at a rung with no move, low non-rising trend, gate open -> %FTP +2.
            if (best >= 0 && decision == CycDecision.HOLD && holdCode == HoldCode.STUCK && formOk && level != null && level <= 6 && (slope ?: 0) <= 0 && pct != null && bandLo != null && bandHi != null) {
                val cand = Math.round((pct + 0.02) * 100) / 100.0
                if (cand <= bandHi + 1e-9) {
                    out[zone] = CycChainState(
                        zone = zone, demonstratedRung = best, demonstratedLabel = chain.rungs[best].label,
                        owned = owned, ownedSessions = ownedSessions, lastRpes = lastRpes, lastSignals = lastSignals,
                        signalSource = signalSource, trend = trend, decision = CycDecision.BUMP, pctAdj = 0.02,
                        nextPct = cand, level = level, slope = slope, inflection = inflection, currentPct = cand,
                        sessionsAtRung = sessionsAtRung, consecutiveEights = eights,
                        atFloor = cand <= bandLo + 1e-9, rule = "$rule · anti-stuck: no move in $sessionsAtRung sessions on a low, non-rising trend — smallest safe move, %FTP +2",
                        holdReason = null, holdUnlock = null, holdCode = null,
                        nextRung = cur, nextLabel = chain.rungs[cur].label,
                        seedRung = seedRung, seedLabel = chain.rungs[seedRung].label, formOk = formOk
                    )
                    continue
                }
            }
            out[zone] = CycChainState(
                zone = zone, demonstratedRung = best,
                demonstratedLabel = if (best >= 0) chain.rungs[best].label else null,
                owned = owned, ownedSessions = ownedSessions, lastRpes = lastRpes, lastSignals = lastSignals,
                signalSource = signalSource, trend = trend, decision = decision, pctAdj = pctAdj,
                nextPct = nextPct, level = level, slope = slope, inflection = inflection, currentPct = currentPct,
                sessionsAtRung = sessionsAtRung, consecutiveEights = eights, atFloor = atFloor,
                rule = rule, holdReason = holdReason, holdUnlock = holdUnlock, holdCode = holdCode,
                nextRung = nextRung, nextLabel = chain.rungs[nextRung].label,
                seedRung = seedRung, seedLabel = chain.rungs[seedRung].label, formOk = formOk
            )
        }
        return out
    }

    /** The fatigue gate for chain advancement: form (TSB) at/above the push-level floor AND ACWR <= 1.3. */
    fun chainFormGate(formTsb: Double?, formFloor: Double, acwr: Double?): FormGate {
        val formOk = formTsb != null && formTsb >= formFloor && (acwr == null || acwr <= ModelConstants.ACWR_TRIGGER)
        return FormGate(formOk = formOk, form = formTsb, acwr = acwr)
    }

    data class FormGate(val formOk: Boolean, val form: Double?, val acwr: Double?)

    // --- Plan-adaptation layer: two inputs, side by side ---

    enum class ProgLevel { NONE, EASIER, REST }

    data class ProgressionSignals(
        val rpeLevel: ProgLevel,
        val rpeDetail: String,
        val rpeConsecutiveEights: Int,
        val rpeZoneLabel: String?,
        val loadLevel: ProgLevel,
        val loadDetail: String,
        val loadReasons: List<String>,
        val level: ProgLevel,
        val triggeredBy: String, // "rpe" | "load" | "both" | "none"
        val bothAgree: Boolean,
        val rpeAsk: Boolean
    )

    data class LoadInput(
        val form: Double?, val formFloor: Double, val formBelow2d: Boolean,
        val acwr: Double?, val acwrTrigger: Double,
        val readinessLow: Boolean, val stacking: Boolean
    )

    /**
     * Two inputs, either firing is enough; both at the same level = both
     * agree. RPE: 2+ straight 8s -> easier; 3+ straight 8s, or an 8 at
     * the bottom of a ladder (rung 1 with %FTP at the zone floor) -> rest.
     * Load: any one reason -> easier; form below the floor 2 days running,
     * or below the floor with ACWR also over -> rest.
     */
    fun progressionSignalsFrom(states: Map<CycZone, CycChainState>, loadIn: LoadInput): ProgressionSignals {
        var rpeLevel = ProgLevel.NONE
        var rpeDetail = "steady — no persistent high RPE in any chain"
        var rpeEights = 0
        var rpeZone: String? = null
        var rpeAsk = false
        for (zone in CycZone.values()) {
            if (zone == CycZone.ENDURANCE) continue
            val st = states[zone] ?: continue
            if (st.holdCode == HoldCode.MISSING_RPE && st.decision == CycDecision.HOLD) rpeAsk = true
            if (st.demonstratedRung < 0) continue
            val label = CYCLING_CHAINS[zone]!!.zoneLabel
            if (st.consecutiveEights > rpeEights) { rpeEights = st.consecutiveEights; rpeZone = label }
            when {
                st.consecutiveEights >= 3 -> {
                    rpeLevel = ProgLevel.REST
                    rpeDetail = "${st.consecutiveEights} straight RPE 8s in $label — the chain is at its limit"
                    rpeZone = label
                }
                st.level == 8 && st.nextRung == 0 && st.atFloor -> {
                    rpeLevel = ProgLevel.REST
                    rpeDetail = "an RPE 8 at the bottom of the $label ladder (rung 1, %FTP at the zone floor) — nowhere left to ease within the chain"
                    rpeZone = label
                }
                st.consecutiveEights == 2 && rpeLevel == ProgLevel.NONE -> {
                    rpeLevel = ProgLevel.EASIER
                    rpeDetail = "2 straight RPE 8s in $label"
                    rpeZone = label
                }
            }
        }
        if (rpeLevel == ProgLevel.NONE && rpeEights == 1 && rpeZone != null)
            rpeDetail = "one RPE 8 in $rpeZone — one more in a row adapts the next quality session"
        val reasons = mutableListOf<String>()
        val formBelow = loadIn.form != null && loadIn.form < loadIn.formFloor
        if (formBelow) reasons.add("form ${loadIn.form!!.roundToInt()} below the floor (${loadIn.formFloor.roundToInt()})")
        if (loadIn.acwr != null && loadIn.acwr > loadIn.acwrTrigger) reasons.add("ACWR ${loadIn.acwr} over the ${loadIn.acwrTrigger} trigger")
        if (loadIn.readinessLow) reasons.add("readiness checks Poor/Low on recent mornings")
        if (loadIn.stacking) reasons.add("hard days stacking back-to-back")
        val loadLevel = when {
            loadIn.formBelow2d || (formBelow && loadIn.acwr != null && loadIn.acwr > loadIn.acwrTrigger) -> ProgLevel.REST
            reasons.isNotEmpty() -> ProgLevel.EASIER
            else -> ProgLevel.NONE
        }
        val loadDetail = if (reasons.isNotEmpty()) reasons.joinToString(" · ") else "steady — form, ACWR and readiness inside their lines"
        val rank = mapOf(ProgLevel.NONE to 0, ProgLevel.EASIER to 1, ProgLevel.REST to 2)
        val level = if ((rank[rpeLevel] ?: 0) >= (rank[loadLevel] ?: 0)) rpeLevel else loadLevel
        val triggeredBy = when {
            level == ProgLevel.NONE -> "none"
            rpeLevel == level && loadLevel == level -> "both"
            rpeLevel == level -> "rpe"
            else -> "load"
        }
        return ProgressionSignals(
            rpeLevel = rpeLevel, rpeDetail = rpeDetail, rpeConsecutiveEights = rpeEights,
            rpeZoneLabel = rpeZone, loadLevel = loadLevel, loadDetail = loadDetail,
            loadReasons = reasons, level = level, triggeredBy = triggeredBy,
            bothAgree = triggeredBy == "both", rpeAsk = rpeAsk
        )
    }

    /** Per-ride chain signals, for Debug: zone/rung demonstrated, source, effect, and the reason when unstructured. */
    data class RideChainSignal(
        val rideId: String, val date: String, val title: String,
        val source: String, // "power" | "title" | "unstructured" | "none"
        val zone: CycZone?, val zoneLabel: String?,
        val rung: Int, val rungLabel: String?,
        val effect: String, // "fed" | "held" | "no-signal"
        val note: String
    )

    data class RideSignalInput(
        val id: String, val performedDate: String, val title: String, val durationMin: Int,
        val rpe: Int?, val objVerdict: String?,
        val chainZone: CycZone?, val chainRung: Int?, val chainSource: String?, val chainNote: String?
    )

    fun rideChainSignals(rides: List<RideSignalInput>, limit: Int = 24): List<RideChainSignal> {
        val sorted = rides.sortedWith(compareByDescending<RideSignalInput> { it.performedDate }.thenByDescending { it.id }).take(limit)
        return sorted.map { r ->
            val base = Triple(r.id, r.performedDate, r.title)
            if (r.chainSource == "unstructured") {
                return@map RideChainSignal(base.first, base.second, base.third, "unstructured", null, null, -1, null, "no-signal",
                    r.chainNote ?: "unstructured — no chain signal; counts for load and fatigue only")
            }
            var zone: CycZone? = null; var rung = -1; var source = "none"
            if (r.chainSource == "power" && r.chainZone != null) {
                zone = r.chainZone; rung = r.chainRung ?: -1; source = "power"
            } else {
                for (z in listOf(CycZone.SWEETSPOT, CycZone.THRESHOLD, CycZone.VO2MAX, CycZone.TEMPO)) {
                    val idx = rungForRideTitle(z, r.title)
                    if (idx >= 0) { zone = z; rung = idx; source = "title"; break }
                }
                if (zone == null && r.durationMin >= 45) { zone = CycZone.ENDURANCE; rung = enduranceRungForDuration(r.durationMin) }
            }
            val chain = zone?.let { CYCLING_CHAINS[it] }
            val rungLabel = if (chain != null && rung >= 0) chain.rungs[rung].label else null
            var effect = "no-signal"; var note = r.chainNote ?: ""
            if (zone != null && rung >= 0) {
                if (r.rpe != null) {
                    effect = "fed"
                    if (note.isEmpty()) note = "RPE ${r.rpe} logged at $rungLabel — feeds the RPE decision table for ${chain!!.zoneLabel}"
                } else if (r.objVerdict == "on-target" || r.objVerdict == "struggled" || r.objVerdict == "bailed") {
                    effect = if (r.objVerdict == "bailed") "fed" else "held"
                    if (note.isEmpty()) note = "objective verdict \"${r.objVerdict}\" at $rungLabel — a demonstration; ${if (r.objVerdict == "bailed") "a bail steps the chain down" else "completion holds the rung, only an RPE can move it"}"
                } else if (note.isEmpty()) {
                    note = "demonstrates $rungLabel but carries no RPE and no objective verdict — no signal"
                }
            } else if (zone != null) {
                if (note.isEmpty()) note = "${chain!!.zoneLabel} structure below the entry rung — no rung demonstrated, no signal"
            } else if (note.isEmpty()) {
                note = if (r.chainSource == "power") "power analyzed — no category found" else "no chain match — the title names no rung and the power stream has not been analyzed"
            }
            RideChainSignal(r.id, r.performedDate, r.title, source, zone, chain?.zoneLabel, rung, rungLabel, effect, note)
        }
    }
}
