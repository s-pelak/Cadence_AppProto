package com.cadence.app.engine

import kotlin.math.roundToInt

/**
 * ZoneCalculator — hand-port of Swift `Cadence/Engine/ZoneCalculator.swift`.
 *
 * Power zones scale proportionally from FTP, using the reference
 * percentages recorded in the spec (Z1 <55%, Z2 56-75%, Tempo 76-90%,
 * Sweet spot 88-94%, Threshold 91-105%, VO2max 106-120%), rounded to
 * whole watts. The overlaps are intentional and preserved exactly as
 * recorded (sweet spot sits inside tempo / threshold) — do not "tidy"
 * them into non-overlapping bands.
 *
 * HR zones anchor to threshold HR (Coggan % of LTHR), not % of max.
 */
object ZoneCalculator {

    data class PowerZone(
        val name: String,
        val lowerPercentFTP: Double,
        val upperPercentFTP: Double?,
        val lowerWatts: Int,
        val upperWatts: Int?
    ) {
        val label: String
            get() = if (upperWatts != null) "$name: $lowerWatts-$upperWatts W" else "$name: ${lowerWatts}+ W"
    }

    /** Reference %FTP bands, in order. Upper bound null = open-ended. */
    val powerZoneDefinitions: List<Triple<String, Double, Double?>> = listOf(
        Triple("Z1 Recovery", 0.0, 55.0),
        Triple("Z2 Endurance", 56.0, 75.0),
        Triple("Tempo", 76.0, 90.0),
        Triple("Sweet spot", 88.0, 94.0),
        Triple("Threshold", 91.0, 105.0),
        Triple("VO2max", 106.0, 120.0)
    )

    /** Zones for any FTP, scaled proportionally and rounded to whole watts. */
    fun powerZones(ftpWatts: Int): List<PowerZone> =
        powerZoneDefinitions.map { (name, lower, upper) ->
            PowerZone(
                name = name,
                lowerPercentFTP = lower,
                upperPercentFTP = upper,
                lowerWatts = (ftpWatts * lower / 100.0).roundToInt(),
                upperWatts = upper?.let { (ftpWatts * it / 100.0).roundToInt() }
            )
        }

    /** W/kg = FTP / body weight (kg). The standard unit is W/kg, never W/lb. */
    fun wattsPerKg(ftpWatts: Int, bodyWeightKg: Double): Double? {
        if (bodyWeightKg <= 0) return null
        return ftpWatts / bodyWeightKg
    }

    /**
     * Which power zone a wattage falls in. Sweet spot / threshold
     * overlap is resolved in favour of the narrower (more specific)
     * band that contains the value.
     */
    fun zoneForWatts(watts: Int, ftpWatts: Int): PowerZone? {
        val zones = powerZones(ftpWatts)
        val containing = zones.filter { zone ->
            watts >= zone.lowerWatts && (zone.upperWatts?.let { watts <= it } ?: true)
        }
        return containing.minByOrNull { zone ->
            (zone.upperWatts ?: Int.MAX_VALUE) - zone.lowerWatts
        }
    }

    // MARK: - Progression chains per zone (web v55/v57)
    //
    // The chain for a zone is the ordered rungs the RPE derivative
    // model walks (see RpeProgressionEngine.CYCLING_CHAINS): sweet spot
    // seed 2×8 @ 90% (band 88–94%), threshold 2×6 @ 100%, VO2max entry
    // 30/30s @ 118% (band 106–120%), tempo 2×10 @ 80%, endurance by
    // duration. Entry rungs are genuinely doable — no chain contains a
    // 10-minute VO2max rep at any rung.

    /** The chain (ordered rungs) for a zone, or null for zones with no chain. */
    fun chainForZone(zone: RpeProgressionEngine.CycZone): RpeProgressionEngine.CycChain? =
        RpeProgressionEngine.CYCLING_CHAINS[zone]

    /** Watts for a %FTP value at the given FTP (e.g. 90% of 233 W = 210 W). */
    fun wattsAtPctFtp(pctFtp: Double, ftpWatts: Int): Int = (pctFtp * ftpWatts).roundToInt()

    /** The %FTP band (lo..hi, as fractions) for a zone, or null for endurance (duration-based). */
    fun chainBand(zone: RpeProgressionEngine.CycZone): Pair<Double, Double>? {
        val chain = RpeProgressionEngine.CYCLING_CHAINS[zone] ?: return null
        val lo = chain.bandLo ?: return null
        val hi = chain.bandHi ?: return null
        return lo to hi
    }

    data class HeartRateZone(
        val name: String,
        val lowerPercentLTHR: Double,
        val upperPercentLTHR: Double?,
        val lowerBpm: Int,
        val upperBpm: Int?
    )

    val hrZoneDefinitions: List<Triple<String, Double, Double?>> = listOf(
        Triple("Z1 Recovery", 0.0, 81.0),
        Triple("Z2 Endurance", 81.0, 89.0),
        Triple("Z3 Tempo", 90.0, 93.0),
        Triple("Z4 Threshold", 94.0, 99.0),
        Triple("Z5a", 100.0, 102.0),
        Triple("Z5b", 103.0, 105.0),
        Triple("Z5c", 106.0, null)
    )

    /** HR zones from LTHR. LTHR is editable in Settings and always labelled "estimated" unless the user has tested it. */
    fun heartRateZones(lthrBpm: Int): List<HeartRateZone> =
        hrZoneDefinitions.map { (name, lower, upper) ->
            HeartRateZone(
                name = name,
                lowerPercentLTHR = lower,
                upperPercentLTHR = upper,
                lowerBpm = (lthrBpm * lower / 100.0).roundToInt(),
                upperBpm = upper?.let { (lthrBpm * it / 100.0).roundToInt() }
            )
        }
}
