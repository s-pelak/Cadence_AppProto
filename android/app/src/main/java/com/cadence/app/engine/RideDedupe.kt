package com.cadence.app.engine

/**
 * RideDedupe — port of the web app's P0 cross-source ride identity
 * (fitness-tracker-v3 `server/src/actions.ts`: isSameRide,
 * findRideDuplicate, runP0DataRepair).
 *
 * ONE dedupe rule every import path checks before inserting, so a
 * re-import can never recreate a duplicate the merge removed. One real
 * ride = one row, and the sources disagree about almost everything
 * else: intervals rows historically carried no start time, Apple Health
 * shells report a longer duration than the real file, so neither
 * date+start-time nor date+duration can identify a ride across sources.
 * Distance can: every source measures the same road, and the copies
 * agree to within a rounding step.
 *
 * Rule: same performedDate AND distance within 0.02 km (a rounding
 * tolerance), AND, when BOTH rows carry a start time, starts within 75
 * minutes (two genuinely different rides of the same distance on one
 * day start hours apart; the same ride's copies never do).
 *
 * Merge (P0 repair): rows are grouped by performedDate + distance (plus
 * same-duration grouping for the rare distance-less copies); the
 * richest row is kept (.fit first, then intervals rows carrying
 * power/NP, then Apple Health), its missing fields (start time first
 * of all) are filled from the copies, and the duplicate rows are
 * deleted. Distinct rides sharing a date but differing in distance are
 * NEVER merged.
 */
object RideDedupe {

    const val DISTANCE_TOLERANCE_KM = 0.02
    const val START_TIME_TOLERANCE_MIN = 75

    data class RideIdentity(
        val performedDate: String, // YYYY-MM-DD
        val distanceKm: Double?,
        val startTime: String? // "HH:MM"
    )

    fun startMinutes(t: String?): Int? {
        if (t == null) return null
        val parts = t.split(":")
        if (parts.size < 2) return null
        val h = parts[0].toIntOrNull() ?: return null
        val m = parts[1].toIntOrNull() ?: return null
        return h * 60 + m
    }

    fun isSameRide(a: RideIdentity, b: RideIdentity): Boolean {
        if (a.performedDate != b.performedDate) return false
        if (a.distanceKm == null || b.distanceKm == null) return false
        if (kotlin.math.abs(a.distanceKm - b.distanceKm) > DISTANCE_TOLERANCE_KM) return false
        val sa = startMinutes(a.startTime)
        val sb = startMinutes(b.startTime)
        if (sa != null && sb != null && kotlin.math.abs(sa - sb) > START_TIME_TOLERANCE_MIN) return false
        return true
    }

    fun findDuplicate(rows: List<RideIdentity>, candidate: RideIdentity): RideIdentity? =
        rows.firstOrNull { isSameRide(it, candidate) }

    /** Richness score for the P0 merge keeper: .fit 100, intervals with power/NP 60 (else 50), Apple Health 30, manual 40; +10 for a stored .fit, +1 per populated field. */
    fun richness(
        source: String, // "fit" | "intervals" | "apple-health" | "manual"
        hasFitFile: Boolean,
        populatedFields: Int
    ): Int {
        var score = when (source) {
            "fit" -> 100
            "intervals" -> 50 // caller adds +10 when power/NP present
            "apple-health" -> 30
            else -> 40
        }
        if (hasFitFile) score += 10
        return score + populatedFields
    }

    /** Intervals richness with the power/NP bonus applied. */
    fun intervalsRichness(hasPowerOrNp: Boolean, hasFitFile: Boolean, populatedFields: Int): Int {
        var score = if (hasPowerOrNp) 60 else 50
        if (hasFitFile) score += 10
        return score + populatedFields
    }
}
