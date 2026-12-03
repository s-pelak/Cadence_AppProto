package com.cadence.app.engine

import kotlin.math.pow
import kotlin.math.roundToInt

/**
 * FitSessionAnalysis — port of the web app's forensic session analysis
 * (fitness-tracker-v3 `server/src/actions.ts`: getFitSessionAnalysis,
 * computeHrDrift).
 *
 * All numbers come from the ride's own stored .fit record stream —
 * never from Health Connect or intervals.icu aggregates, which
 * understated a real ride's HR badly (avg 141 vs the file's 160, max
 * 163 vs 182). A ride with no stored .fit says so plainly.
 *
 * - Mean-max powers: rolling means over the stream with meter spikes
 *   (> 2000 W) removed; a duration the stream is too short for is null.
 * - Decoupling (Pw:HR): ONLY under the app's steady method — the same
 *   banding as computeHrDrift (reference power = this ride's NP;
 *   seconds within ±12 W of NP, HR 100–215 sane, power ≤ 1600;
 *   ≥ 45 matched seconds in EACH half; stream ≥ 600 s). Pw:HR per half
 *   = average power ÷ average HR over the matched seconds. Anything
 *   less and it says plainly what was missing instead of forcing a
 *   number — the detail shows "not steady enough" with the reason.
 * - Efficiency factor: NP ÷ average HR.
 * - Work kJ and TSS computed exactly as the ride detail computes them.
 * - HR drift (computeHrDrift): split records in half by time, average
 *   HR over seconds within ±12 W of the reference power in each half;
 *   nulls when either half has under 45 matched seconds.
 */
object FitSessionAnalysis {

    val MEAN_MAX_DURATIONS_SEC = listOf(5, 60, 300, 600, 1200, 3600)

    data class MeanMax(val durationSec: Int, val watts: Int?)

    data class Decoupling(
        val qualifies: Boolean,
        val firstPwHr: Double?,
        val secondPwHr: Double?,
        val changePct: Double?,
        val reason: String
    )

    data class SessionAnalysis(
        val avgPowerW: Int?,
        val npW: Int?,
        val npPctFtp: Int?,
        val avgHr: Int?,
        val maxHr: Int?,
        val avgCadence: Int?,
        val maxCadence: Int?,
        val powerZonesSec: List<Int>,
        val coastSec: Int,
        val meanMax: List<MeanMax>,
        val decoupling: Decoupling,
        val efficiencyFactor: Double?,
        val workKj: Int?,
        val tss: Int?,
        val durationMin: Int
    )

    /** Normalised power the standard way: 30 s rolling means, fourth-power mean, fourth root. Null when the stream is under 30 s. */
    fun normalizedPower(power: List<Int>): Int? {
        val n = power.size
        if (n < 30) return null
        val prefix = DoubleArray(n + 1)
        for (i in 0 until n) prefix[i + 1] = prefix[i] + power[i]
        var sum4 = 0.0; var windows = 0
        for (i in 0..n - 30) {
            val m = (prefix[i + 30] - prefix[i]) / 30
            sum4 += m.pow(4); windows += 1
        }
        if (windows == 0) return null
        return (sum4 / windows).pow(0.25).roundToInt()
    }

    fun meanMaxPowers(power: List<Int>): List<MeanMax> {
        val hasPower = power.any { it > 0 }
        val clean = power.filter { it <= 2000 }
        return MEAN_MAX_DURATIONS_SEC.map { d ->
            if (!hasPower || clean.size < d) return@map MeanMax(d, null)
            val prefix = DoubleArray(clean.size + 1)
            for (i in clean.indices) prefix[i + 1] = prefix[i] + clean[i]
            var best = 0.0
            for (i in 0..clean.size - d) {
                val m = (prefix[i + d] - prefix[i]) / d
                if (m > best) best = m
            }
            MeanMax(d, if (best > 0) best.roundToInt() else null)
        }
    }

    /** HR drift at a fixed reference power: first/second half HR over seconds within ±12 W of ref power. HR 100–215, power ≤ 1600, ≥ 45 matched s per half, stream ≥ 600 s. */
    data class HrDrift(val firstHr: Int?, val secondHr: Int?, val driftBpm: Int?, val matchedSec: Int, val message: String)

    fun hrDrift(power: List<Int>, hr: List<Int>, refPowerW: Int): HrDrift {
        val n = power.size
        if (n < 600) return HrDrift(null, null, null, 0, "Ride too short in the file to split into halves.")
        val half = n / 2
        fun avgNear(from: Int, to: Int): Pair<Int?, Int> {
            var sum = 0; var count = 0
            for (i in from until to) {
                val p = power.getOrElse(i) { 0 }
                val h = hr.getOrElse(i) { 0 }
                if (h in 100..215 && p <= 1600 && kotlin.math.abs(p - refPowerW) <= 12) { sum += h; count += 1 }
            }
            return (if (count >= 45) (sum / count) else null) to count
        }
        val (first, c1) = avgNear(0, half)
        val (second, c2) = avgNear(half, n)
        if (first == null || second == null) {
            return HrDrift(null, null, null, c1 + c2, "Not enough time spent near the reference power in both halves of this ride.")
        }
        return HrDrift(first, second, second - first, c1 + c2, "")
    }

    fun decoupling(power: List<Int>, hr: List<Int>, npW: Int?): Decoupling {
        val n = power.size
        val notSteady = { reason: String -> Decoupling(false, null, null, null, reason) }
        if (npW == null) return notSteady("Not steady enough for a decoupling read — no normalised power from the record stream.")
        if (n < 600) return notSteady("Not steady enough for a decoupling read — the record stream is $n s; the steady method needs at least 600 s.")
        val half = n / 2
        fun pwHrNear(from: Int, to: Int): Pair<Double?, Int> {
            var pSum = 0; var hSum = 0; var count = 0
            for (i in from until to) {
                val p = power.getOrElse(i) { 0 }
                val h = hr.getOrElse(i) { 0 }
                if (h in 100..215 && p <= 1600 && kotlin.math.abs(p - npW) <= 12) { pSum += p; hSum += h; count += 1 }
            }
            val pwHr = if (count >= 45) Math.round((pSum.toDouble() / count) / (hSum.toDouble() / count) * 100) / 100.0 else null
            return pwHr to count
        }
        val (first, c1) = pwHrNear(0, half)
        val (second, c2) = pwHrNear(half, n)
        if (first != null && second != null) {
            val change = if (first > 0) Math.round((second - first) / first * 1000) / 10.0 else null
            return Decoupling(true, first, second, change, "")
        }
        val missing = when {
            first == null && second == null -> "only $c1 matched seconds in the first half and $c2 in the second (45 needed in each, within ±12 W of NP $npW W)"
            first == null -> "only $c1 matched seconds in the first half (45 needed, within ±12 W of NP $npW W)"
            else -> "only $c2 matched seconds in the second half (45 needed, within ±12 W of NP $npW W)"
        }
        return notSteady("Not steady enough for a decoupling read — $missing.")
    }

    /**
     * Full forensic analysis of one ride from its record stream.
     * [power], [hr], [cadence] are per-second samples; [ftp] the tested
     * FTP; [durationMin] and [avgPowerForWork] from the stored row for
     * work kJ; [tss] the ride's TSS as computed by the ride detail.
     */
    fun analyse(
        power: List<Int>, hr: List<Int>, cadence: List<Int>,
        ftp: Int, durationMin: Int, avgPowerForWork: Int?, tss: Double?
    ): SessionAnalysis {
        val n = power.size
        val hasPower = power.any { it > 0 }
        val avgPowerW = if (hasPower) (power.sum().toDouble() / n).roundToInt() else null
        val npW = if (hasPower) normalizedPower(power) else null
        val saneHr = hr.filter { it in 40..215 }
        val avgHr = if (saneHr.isNotEmpty()) (saneHr.sum().toDouble() / saneHr.size).roundToInt() else null
        val maxHr = saneHr.maxOrNull()
        val cad = cadence.filter { it in 1..220 }
        val avgCadence = if (cad.isNotEmpty()) (cad.sum().toDouble() / cad.size).roundToInt() else null
        val maxCadence = cad.maxOrNull()
        val pwFrac = listOf(0.55, 0.75, 0.9, 1.05, 1.2, 1.5)
        val zones = MutableList(7) { 0 }
        var coastSec = 0
        if (hasPower && ftp > 0) {
            for (p in power) {
                if (p > 2000) continue
                if (p <= 0) { coastSec += 1; continue }
                val zi = pwFrac.count { p.toDouble() / ftp >= it }
                zones[zi] = zones[zi] + 1
            }
        }
        val efficiencyFactor = if (npW != null && avgHr != null && avgHr > 0) Math.round(npW.toDouble() / avgHr * 100) / 100.0 else null
        val workKj = avgPowerForWork?.let { Math.round(it * durationMin * 60 / 1000.0).toInt() }
        return SessionAnalysis(
            avgPowerW = avgPowerW, npW = npW,
            npPctFtp = if (npW != null && ftp > 0) Math.round(npW.toDouble() / ftp * 100) else null,
            avgHr = avgHr, maxHr = maxHr, avgCadence = avgCadence, maxCadence = maxCadence,
            powerZonesSec = zones, coastSec = coastSec,
            meanMax = meanMaxPowers(power),
            decoupling = decoupling(power, hr, npW),
            efficiencyFactor = efficiencyFactor,
            workKj = workKj, tss = tss?.roundToInt(), durationMin = durationMin
        )
    }
}
