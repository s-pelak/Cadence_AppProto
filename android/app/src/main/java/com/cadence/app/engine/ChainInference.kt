package com.cadence.app.engine

import kotlin.math.pow
import kotlin.math.sqrt

/**
 * ChainInference — port of the web app's power-inference chain matching
 * (fitness-tracker-v3 `server/src/actions.ts`: inferChainFromPower,
 * persistRideChainInference, CHAIN_BANDS, and the planned-block
 * objective verdict in getFitSessionAnalysis).
 *
 * Chain matching judges what the athlete ACTUALLY rode, read from the
 * stored .fit power stream — not the ride's title and not the workout
 * planned for that date (a nice-day outdoor ride must never be read as
 * the indoor session it replaced). The stream is scanned for SUSTAINED
 * BLOCKS inside disjoint detection bands just inside the chain bands;
 * a block is a run of smoothed power in one band, dips of a few seconds
 * merged, long enough to be work rather than a surge. VO2max
 * additionally requires a real session shape — long reps, or regular
 * short reps with short recoveries — so an MTB ride's irregular hard
 * bursts can't fake a 30/30 session. The zone with the most block time
 * wins, and the demonstrated rung is the highest rung whose rep count
 * and rep length the blocks actually cover — at or below the
 * demonstrated effort, never above.
 *
 * Unstructured (MTB / free ride: spiky power, high variability, lots of
 * coasting, no sustained blocks) is a full stop, not a weak signal: the
 * ride counts for load/fatigue only, feeds NO chain, and never counts
 * as a miss or a failed session for a planned workout it replaced — the
 * owed quality work moves to the next quality slot instead (see
 * [owedQualityNote]).
 *
 * The no-RPE objective signal comes from the blocks themselves: blocks
 * ridden steadily to the end read "on-target" (a demonstration and a
 * HOLD — completion proves capability, not ease); a clear fade or a
 * cut-short final rep reads "struggled" (also a hold). Inference never
 * says "bailed": a session so broken up that its blocks can't be read
 * is unstructured, not a failure.
 */
object ChainInference {

    data class Inference(
        val source: String, // "power" | "unstructured"
        val zone: RpeProgressionEngine.CycZone?,
        val rung: Int, // -1 = no rung demonstrated
        val verdict: String?, // "on-target" | "struggled" | null
        val note: String
    )

    private data class Band(val zone: RpeProgressionEngine.CycZone, val lo: Double, val hi: Double, val minBlockSec: Int, val minTotalSec: Int)

    private val CHAIN_BANDS = listOf(
        Band(RpeProgressionEngine.CycZone.VO2MAX, 1.05, 1.35, 15, 120),
        Band(RpeProgressionEngine.CycZone.THRESHOLD, 0.945, 1.05, 240, 480),
        Band(RpeProgressionEngine.CycZone.SWEETSPOT, 0.875, 0.945, 240, 480),
        Band(RpeProgressionEngine.CycZone.TEMPO, 0.755, 0.875, 240, 480)
    )

    private data class Block(val start: Int, val len: Int, val mean: Double)

    fun inferChainFromPower(power: List<Int>, ftp: Int): Inference {
        val n = power.size
        fun un(note: String) = Inference("unstructured", null, -1, null, note)
        if (ftp <= 0 || n == 0) return un("no readable power stream — no chain signal")
        if (n < 600) return un("record stream is $n s — too short to read sustained blocks from, so no chain signal")
        // Spikes over 2000 W are meter noise; cap them before smoothing.
        val clean = power.map { if (it > 2000) 2000 else it }
        val prefix = DoubleArray(n + 1)
        for (i in 0 until n) prefix[i + 1] = prefix[i] + clean[i]
        // 5 s rolling mean: tolerates ERG wobble and brief dropouts while keeping 30 s VO2 reps readable.
        val sm = DoubleArray(n)
        for (i in 0 until n) {
            val a = maxOf(0, i - 4)
            sm[i] = (prefix[i + 1] - prefix[a]) / (i + 1 - a)
        }
        val avg = prefix[n] / n
        var np: Double? = null
        if (n >= 30) {
            var sum4 = 0.0; var windows = 0
            for (i in 0..n - 30) {
                val m = (prefix[i + 30] - prefix[i]) / 30
                sum4 += m.pow(4); windows += 1
            }
            if (windows > 0 && avg > 0) np = (sum4 / windows).pow(0.25)
        }
        val vi = if (np != null && avg > 0) Math.round(np / avg * 100) / 100.0 else null
        val coastFrac = clean.count { it <= 0 }.toDouble() / n

        fun blocksOf(lo: Double, hi: Double, minLen: Int): List<Block> {
            val runs = mutableListOf<Pair<Int, Int>>()
            var start = -1
            for (i in 0..n) {
                val inBand = i < n && sm[i] >= lo * ftp && sm[i] < hi * ftp
                if (inBand && start < 0) start = i
                if (!inBand && start >= 0) { runs.add(start to i); start = -1 }
            }
            val merged = mutableListOf<Pair<Int, Int>>()
            for (r in runs) {
                val last = merged.lastOrNull()
                if (last != null && r.first - last.second <= 5) merged[merged.lastIndex] = last.first to r.second
                else merged.add(r)
            }
            return merged.filter { it.second - it.first >= minLen }.map { (s, e) ->
                var sum = 0.0
                for (i in s until e) sum += clean[i]
                Block(s, e - s, sum / (e - s))
            }
        }

        var best: Triple<RpeProgressionEngine.CycZone, List<Block>, Int>? = null
        for (b in CHAIN_BANDS) {
            var blocks = blocksOf(b.lo, b.hi, b.minBlockSec)
            if (b.zone == RpeProgressionEngine.CycZone.VO2MAX) {
                val long = blocks.filter { it.len >= 120 }
                val longTotal = long.sumOf { it.len }
                if (long.size >= 3 && longTotal >= 360) {
                    blocks = long
                } else {
                    val short = blocks.filter { it.len <= 150 }
                    var regular = false
                    if (short.size >= 8) {
                        val lens = short.map { it.len }.sorted()
                        val mean = lens.average()
                        val sd = sqrt(lens.sumOf { (it - mean) * (it - mean) } / lens.size)
                        val gaps = (1 until short.size).map { short[it].start - (short[it - 1].start + short[it - 1].len) }
                        val medGap = gaps.sorted()[gaps.size / 2]
                        regular = mean > 0 && sd / mean <= 0.5 && medGap <= 150
                    }
                    blocks = if (regular) short else emptyList()
                }
            }
            val total = blocks.sumOf { it.len }
            if (total < b.minTotalSec) continue
            if (best == null || total > best.third) best = Triple(b.zone, blocks, total)
        }

        if (best == null) {
            // Steady endurance: most of the ride in the endurance band, low variability, little coasting.
            val inBand = clean.count { it >= 0.5 * ftp && it <= 0.78 * ftp }.toDouble() / n
            if (inBand >= 0.55 && vi != null && vi <= 1.08 && coastFrac <= 0.25) {
                val durMin = Math.round(n / 60.0)
                val rung = RpeProgressionEngine.enduranceRungForDuration(durMin)
                return Inference("power", RpeProgressionEngine.CycZone.ENDURANCE, rung, null,
                    "steady endurance read from the power stream — ${Math.round(inBand * 100)}% of the ride in the endurance band, variability index $vi; demonstrates by duration ($durMin min)")
            }
            var longest = 0; var cur = 0
            for (i in 0 until n) {
                if (sm[i] >= 0.755 * ftp) { cur += 1; if (cur > longest) longest = cur } else cur = 0
            }
            val bits = mutableListOf("no sustained blocks in any zone (longest effort over 76% FTP ≈ $longest s)")
            if (vi != null) bits.add("variability index $vi")
            bits.add("${Math.round(coastFrac * 100)}% of the ride coasting")
            return un("${bits.joinToString(" · ")} — the power doesn't follow a category, so no chain signal; the ride counts for load and fatigue only")
        }

        val (zone, blocks, _) = best
        val chain = RpeProgressionEngine.CYCLING_CHAINS[zone]!!
        var rung = -1
        for (i in chain.rungs.indices) {
            val rd = chain.rungs[i]
            if (rd.reps == null || rd.repSec == null) continue
            // A block counts toward a rung's rep length at 95% for long reps; short VO2 reps lose edges to smoothing, so 75%.
            val need = rd.repSec * if (rd.repSec >= 120) 0.95 else 0.75
            if (blocks.count { it.len >= need } >= rd.reps) rung = i
        }
        var verdict: String? = null
        val bs = blocks
        if (bs.size >= 2) {
            val first = bs[0]; val last = bs[bs.size - 1]
            val lens = bs.map { it.len }.sorted()
            val med = lens[lens.size / 2]
            verdict = if (last.mean < first.mean * 0.92 || last.len < med * 0.6) "struggled" else "on-target"
        } else if (bs.size == 1) {
            val b = bs[0]
            val half = b.len / 2
            var s1 = 0.0; var s2 = 0.0
            for (i in b.start until b.start + half) s1 += clean[i]
            for (i in b.start + half until b.start + b.len) s2 += clean[i]
            val m1 = if (half > 0) s1 / half else 0.0
            val m2 = if (b.len - half > 0) s2 / (b.len - half) else 0.0
            verdict = if (m1 > 0 && m2 < m1 * 0.9) "struggled" else "on-target"
        }
        val lensSorted = bs.map { it.len }.sorted()
        val medLen = lensSorted[lensSorted.size / 2]
        val meanPct = Math.round(bs.sumOf { it.mean } / maxOf(1, bs.size) / ftp * 100)
        val shape = "${bs.size} sustained block${if (bs.size == 1) "" else "s"} of ~${maxOf(1, Math.round(medLen / 60.0 * 10) / 10.0)} min at ~$meanPct% FTP"
        return Inference(
            source = "power", zone = zone, rung = rung, verdict = verdict,
            note = if (rung >= 0) "$shape — ${chain.zoneLabel} structure read from the power stream; demonstrates ${chain.rungs[rung].label}"
            else "$shape — ${chain.zoneLabel} structure read from the power stream, below the ${chain.rungs[0].label} entry rung, so no rung is demonstrated"
        )
    }

    /**
     * Objective verdict from planned-block comparison (getFitSessionAnalysis):
     * work blocks are planned blocks targeting >= 76% FTP.
     * ON TARGET: every work block ridden, mean actual within ~5% of mean target, no turn-down.
     * STRUGGLED: target turned down mid-ride (first half >= 95%, later < 90%), or under target throughout, or a minority of work blocks missed.
     * BAILED: most work blocks missed / ride cut short. A turned-down ride is NEVER read as completed.
     * Only for a ride with no logged RPE whose title matches a chain rung.
     */
    data class PlannedBlock(val label: String, val targetW: Int, val actualW: Int?)

    fun objectiveVerdictFromBlocks(blocks: List<PlannedBlock>, ftp: Int): String? {
        val work = blocks.filter { it.targetW >= Math.round(0.76 * ftp) }
        if (work.isEmpty()) return null
        val done = work.filter { it.actualW != null }
        if (done.isEmpty() || done.size <= work.size / 2) return "bailed"
        if (done.size < work.size) return "struggled"
        val meanT = work.sumOf { it.targetW }.toDouble() / work.size
        val meanA = work.sumOf { it.actualW ?: 0 }.toDouble() / work.size
        val ratio = if (meanT > 0) meanA / meanT else 0.0
        val half = work.size / 2
        val first = work.subList(0, if (half == 0) 1 else half)
        val second = work.subList(if (half == 0) 1 else half, work.size)
        fun segRatio(arr: List<PlannedBlock>): Double {
            val t = arr.sumOf { it.targetW }.toDouble()
            val a = arr.sumOf { it.actualW ?: 0 }.toDouble()
            return if (t > 0) a / t else 0.0
        }
        val turnedDown = second.isNotEmpty() && segRatio(first) >= 0.95 && segRatio(second) < 0.9
        return if (turnedDown || ratio < 0.95) "struggled" else "on-target"
    }

    /**
     * Missed quality work stays owed: the NEXT quality ride adapts to
     * cover it (same-week slot or slight extension if form/budget
     * allow), never by stacking two hard days.
     */
    fun owedQualityNote(zoneLabel: String, rungLabel: String): String =
        "That $zoneLabel work ($rungLabel) is still owed — the next quality ride covers it in its own slot, not by stacking a second hard day onto this week."
}
