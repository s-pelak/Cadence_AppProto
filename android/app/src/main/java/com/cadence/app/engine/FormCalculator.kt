package com.cadence.app.engine

import java.time.LocalDate
import kotlin.math.exp
import kotlin.math.sqrt

/**
 * FormCalculator — hand-port of Swift `Cadence/Engine/FormCalculator.swift`.
 *
 * Coggan Performance Manager (PMC) + Foster session-RPE load model.
 *
 *   CTL_today = CTL_yesterday + (TSS_today - CTL_yesterday) * (1 - exp(-1/42))
 *   ATL_today = ATL_yesterday + (TSS_today - ATL_yesterday) * (1 - exp(-1/7))
 *   TSB (form) = CTL_yesterday - ATL_yesterday, in TSS points, never %.
 *
 * TSS for a ride with power: TSS = (durationSec * NP * IF) / (FTP * 3600) * 100,
 * where IF = NP / FTP. Rides without power get load from session-RPE
 * (Foster): load = RPE * minutes. Strength load is the same session-RPE
 * estimate — TSS is not perfectly comparable across sports, and that
 * conversion is stated wherever the number is shown.
 */
object FormCalculator {

    val ctlTimeConstantDays: Double = ModelConstants.CTL_TAU_DAYS
    val atlTimeConstantDays: Double = ModelConstants.ATL_TAU_DAYS

    val ctlLambda: Double get() = 1.0 - exp(-1.0 / ctlTimeConstantDays)
    val atlLambda: Double get() = 1.0 - exp(-1.0 / atlTimeConstantDays)

    /** Training Stress Score from a power-based ride. Null when any input is missing/invalid — never a fabricated load. */
    fun tss(durationSec: Double, normalizedPowerW: Double, ftpWatts: Double): Double? {
        if (durationSec <= 0 || normalizedPowerW <= 0 || ftpWatts <= 0) return null
        val intensityFactor = normalizedPowerW / ftpWatts
        return (durationSec * normalizedPowerW * intensityFactor) / (ftpWatts * 3600.0) * 100.0
    }

    /** Foster session-RPE load: RPE * duration in minutes. */
    fun sessionRPELoad(rpe: Int, minutes: Double): Double =
        maxOf(0.0, rpe.toDouble()) * maxOf(0.0, minutes)

    data class DailyForm(
        val date: LocalDate,
        val ctl: Double,
        val atl: Double,
        val tsb: Double,
        val dailyLoad: Double
    )

    /**
     * Runs the PMC over a chronologically sorted series of daily loads.
     * Days with no training contribute 0 load (the decay still applies).
     * The series is filled day-by-day between the first and last dates
     * so gaps decay honestly instead of being skipped.
     */
    fun performanceManager(dailyLoads: List<Pair<LocalDate, Double>>): List<DailyForm> {
        if (dailyLoads.isEmpty()) return emptyList()
        val sorted = dailyLoads.sortedBy { it.first }
        val loadByDay = sorted.groupBy({ it.first }, { it.second })
            .mapValues { (_, loads) -> loads.sum() }
        var results = mutableListOf<DailyForm>()
        var ctl = 0.0
        var atl = 0.0
        var day = sorted.first().first
        val endDay = sorted.last().first
        while (!day.isAfter(endDay)) {
            val load = loadByDay[day] ?: 0.0
            // TSB uses yesterday's CTL/ATL (form is the balance going
            // into the day, not after today's load).
            val tsb = ctl - atl
            results.add(DailyForm(date = day, ctl = ctl, atl = atl, tsb = tsb, dailyLoad = load))
            ctl += (load - ctl) * ctlLambda
            atl += (load - atl) * atlLambda
            day = day.plusDays(1)
        }
        return results
    }

    /**
     * Monotony = mean daily load over 7 days / SD of daily load over
     * 7 days. Null when the SD is 0 or there are no loads.
     */
    fun monotony(dailyLoads: List<Double>): Double? {
        if (dailyLoads.isEmpty()) return null
        val mean = dailyLoads.sum() / dailyLoads.size
        val variance = dailyLoads.sumOf { (it - mean) * (it - mean) } / dailyLoads.size
        val sd = sqrt(variance)
        if (sd <= 0.0) return null
        return mean / sd
    }

    /** Strain = total weekly load * monotony. */
    fun strain(weeklyLoad: Double, monotony: Double?): Double? =
        monotony?.let { weeklyLoad * it }

    /**
     * ACWR = acute workload (last 7 days) / chronic workload (rolling
     * average of the last 28 days). Gabbett's sweet spot is 0.8-1.3.
     */
    fun acwr(acute7DayLoad: Double, chronic28DayAverageDailyLoad: Double): Double? {
        if (chronic28DayAverageDailyLoad <= 0) return null
        return (acute7DayLoad / 7.0) / chronic28DayAverageDailyLoad
    }

    /** ACWR from a full daily-load series. Null until 28 days of history exist — do not compute it on thin data. */
    fun acwr(dailyLoads: List<Double>): Double? {
        if (dailyLoads.size < 28) return null
        val acute = dailyLoads.takeLast(7).sum() / 7.0
        val chronic = dailyLoads.takeLast(28).sum() / 28.0
        if (chronic <= 0) return null
        return acute / chronic
    }

    enum class FormBand(val label: String) {
        RECHARGING("Recharging / detraining"),
        FRESH("Fresh / optimal"),
        MAINTAINING("Maintaining / transition"),
        OPTIMAL_TRAINING("Optimal training"),
        OVERLOADING("Overloading")
    }

    /**
     * Form bands: +30 or more recharging/detraining; +5 to +29
     * fresh/optimal; -10 to +4 maintaining/transition; -11 to -29
     * optimal training; -30 or lower overloading.
     */
    fun formBand(tsb: Double): FormBand = when {
        tsb >= 30 -> FormBand.RECHARGING
        tsb >= 5 -> FormBand.FRESH
        tsb >= -10 -> FormBand.MAINTAINING
        tsb > -29 -> FormBand.OPTIMAL_TRAINING
        else -> FormBand.OVERLOADING
    }

    /**
     * Outlier filtering (global rule): remove outliers from ALL
     * trendlines and ranges before every chart/range/average/trend.
     * Uses the 10th-90th band instead of raw min-max.
     */
    fun trimmedBand(values: List<Double>): Pair<Double, Double>? {
        if (values.size < 5) return null
        val sorted = values.sorted()
        val lowIndex = ((sorted.size - 1) * 0.10).toInt()
        val highIndex = ((sorted.size - 1) * 0.90).toInt()
        return sorted[lowIndex] to sorted[highIndex]
    }
}
