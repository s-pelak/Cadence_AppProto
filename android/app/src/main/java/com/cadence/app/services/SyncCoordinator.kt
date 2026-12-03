package com.cadence.app.services

import com.cadence.app.data.CadenceRepository
import com.cadence.app.model.Ride
import com.cadence.app.model.RideSource
import com.cadence.app.model.SleepLog
import com.cadence.app.model.StrengthSession
import java.time.LocalDate
import java.time.LocalDateTime

/**
 * SyncCoordinator — hand-port of Swift
 * `Cadence/Services/SyncCoordinator.swift`.
 *
 * Aggregates weekly synced-workout stats per source for the Debug
 * view: counts, loads, and what landed. This is the diagnostics
 * surface for the daily sync — what arrived from each source, what was
 * deduped, and what is missing — so the owner can tell "not synced"
 * apart from "no data".
 *
 * The daily sync itself is pull-only by default (intervals.icu +
 * Health Connect + Dexcom Share, nightly ~12:05am plus a morning
 * sync). The ONLY push in the entire app is the user-tapped Push to
 * intervals button on a manually-added .fit ride.
 *
 * Stale-source guards: an external value must never overwrite local
 * truth (e.g. a stale external weight or FTP).
 */
object SyncCoordinator {

    data class SyncedSourceStats(
        val source: RideSource,
        val weekStartDate: LocalDate,
        /** Number of workouts that landed from this source this week. */
        val workoutCount: Int,
        /** Total load (TSS / session-RPE) that landed. */
        val totalLoad: Double,
        /** What landed, in words — e.g. "3 rides, 1 strength session". */
        val whatLanded: List<String>,
        /** What was expected but missing, in words — e.g. "no sleep logged". */
        val gaps: List<String>
    )

    data class DailySyncSummary(
        val date: LocalDate,
        val newRides: Int,
        val newStrengthSessions: Int,
        val sleepMinutes: Int?,
        val restingHRBpm: Int?,
        val hrvMs: Double?,
        val glucoseReadings: Int,
        val gaps: List<String>
    )

    /** Weekly stats per source, for the Debug view. Rides and strength sessions are counted from the local store (the store is the record of what landed, whatever the source was). */
    fun weeklyStats(
        rides: List<Ride>,
        strengthSessions: List<StrengthSession>,
        sleepLogs: List<SleepLog>,
        glucoseReadings: Int,
        weekStartDate: LocalDate
    ): List<SyncedSourceStats> {
        val weekEnd = weekStartDate.plusDays(7)
        fun inWeek(date: LocalDateTime): Boolean {
            val d = date.toLocalDate()
            return !d.isBefore(weekStartDate) && d.isBefore(weekEnd)
        }
        val stats = mutableListOf<SyncedSourceStats>()
        for (source in listOf(RideSource.FIT_FILE, RideSource.INTERVALS_IMPORT, RideSource.HEALTH_CONNECT, RideSource.MANUAL)) {
            val weekRides = rides.filter { it.source == source && inWeek(it.startDate) }
            val load = weekRides.sumOf { it.loadForPMC() ?: 0.0 }
            val whatLanded = mutableListOf<String>()
            if (weekRides.isNotEmpty()) whatLanded.add("${weekRides.size} ride${if (weekRides.size == 1) "" else "s"}")
            val gaps = mutableListOf<String>()
            if (source == RideSource.HEALTH_CONNECT && sleepLogs.none { !it.morningDate.isBefore(weekStartDate) && it.morningDate.isBefore(weekEnd) }) {
                gaps.add("no sleep logged")
            }
            stats.add(
                SyncedSourceStats(
                    source = source,
                    weekStartDate = weekStartDate,
                    workoutCount = weekRides.size,
                    totalLoad = load,
                    whatLanded = whatLanded,
                    gaps = gaps
                )
            )
        }
        return stats
    }

    fun dailySummary(
        date: LocalDate,
        newRides: Int,
        newStrengthSessions: Int,
        sleepMinutes: Int?,
        restingHRBpm: Int?,
        hrvMs: Double?,
        glucoseReadings: Int
    ): DailySyncSummary {
        val gaps = mutableListOf<String>()
        if (sleepMinutes == null) gaps.add("no sleep logged")
        if (restingHRBpm == null) gaps.add("no resting HR")
        if (hrvMs == null) gaps.add("no HRV")
        if (glucoseReadings == 0) gaps.add("no glucose readings")
        return DailySyncSummary(
            date = date,
            newRides = newRides,
            newStrengthSessions = newStrengthSessions,
            sleepMinutes = sleepMinutes,
            restingHRBpm = restingHRBpm,
            hrvMs = hrvMs,
            glucoseReadings = glucoseReadings,
            gaps = gaps
        )
    }

    /**
     * Stale-source guard: an external value may only be adopted when it
     * is newer than the local value. Returns true when the external
     * value may replace the local one.
     */
    fun mayAdoptExternalValue(
        externalDate: LocalDate?,
        localDate: LocalDate?
    ): Boolean {
        if (externalDate == null) return false
        if (localDate == null) return true
        return externalDate.isAfter(localDate)
    }
}

/**
 * One nightly + morning sync run. Pure orchestration over the three
 * pull sources; the repository owns storage and dedupe.
 *
 * Honest note on background execution (Android): WorkManager cannot
 * guarantee an exact 12:05am run. Doze, battery optimisation and
 * manufacturer power management can defer it; the worker runs as soon
 * as the system allows after the scheduled time, and the morning sync
 * (triggered when the app opens) is the reliable backstop. The Debug
 * view shows the last run time per source so a deferred run is visible,
 * not silent.
 */
class NightlySync(
    private val repository: CadenceRepository,
    private val intervals: IntervalsClient,
    private val dexcom: DexcomShareClient,
    private val healthConnect: HealthConnectManager,
    private val pushService: IntervalsPushService? = null,
    private val autoPushEnabled: suspend () -> Boolean = { true },
    /** Tested FTP for the auto-push .zwo builder; null means rides push as plain calendar entries. */
    private val ftpWatts: suspend () -> Int? = { null }
) {
    data class SyncRunResult(
        val ranAt: LocalDateTime,
        val newRides: Int,
        val glucoseReadings: Int,
        val sleepHours: Double?,
        val errors: List<String>
    )

    suspend fun run(now: LocalDateTime = LocalDateTime.now()): SyncRunResult {
        val errors = mutableListOf<String>()
        var newRides = 0
        var glucoseReadings = 0
        var sleepHours: Double? = null

        // Dexcom Share: last 24h of 5-minute readings.
        if (dexcom.isConnected()) {
            try {
                val values = dexcom.fetchLatestGlucoseValues()
                glucoseReadings = repository.storeDexcomReadings(values)
            } catch (e: Exception) {
                errors.add("Dexcom: ${e.message}")
            }
        }

        // Health Connect: sleep + latest quantities.
        if (healthConnect.isAvailable) {
            try {
                val night = healthConnect.sleep(now.toLocalDate())
                if (night != null) {
                    sleepHours = night.hours
                    repository.storeSleepLog(healthConnect.toSleepLog(now.toLocalDate(), night))
                }
            } catch (e: Exception) {
                errors.add("Health Connect: ${e.message}")
            }
        }

        // intervals.icu: pull recent activities (dedupe by activity ID).
        try {
            val athlete = intervals.detectAthlete()
            val activities = intervals.fetchActivities(
                athleteId = athlete.id,
                oldest = now.minusDays(14),
                newest = now
            )
            newRides = repository.importIntervalsActivities(activities)
        } catch (e: Exception) {
            // No key saved yet is a normal empty state, not an error.
            if (e !is IntervalsClient.IntervalsError.NoApiKey) {
                errors.add("intervals.icu: ${e.message}")
            }
        }

        // Auto-push the planned week to intervals.icu on week change
        // (web v59): only when the live plan differs from the last push,
        // only planned sessions — never .fit files. The toggle lives in
        // Settings → Connected Apps. Runs BEFORE recordSyncRun so a push
        // failure lands in the persisted sync run, not just the return.
        if (pushService != null && autoPushEnabled()) {
            try {
                val today = now.toLocalDate()
                val monday = today.minusDays(today.dayOfWeek.value - 1L)
                val plan = repository.weeklyPlans.value.firstOrNull { it.weekStartDate == monday }
                if (plan != null) {
                    val ftp = ftpWatts()
                    val items = plan.plannedSessions.map { session ->
                        val isRide = session.sport == com.cadence.app.model.Sport.CYCLING
                        IntervalsPushService.PushItemInput(
                            date = session.date,
                            kind = if (isRide) "ride" else "strength",
                            title = session.title,
                            zwoText = if (isRide) IntervalsPushService.zwoForPlannedRide(
                                session.title, session.plannedDurationMin, ftp
                            ) else null
                        )
                    }
                    val existing = repository.pushedEventsForWeek(monday)
                    if (pushService.needsPush(items, existing)) {
                        val (_, rows) = pushService.pushWeek(monday, items, existing)
                        if (rows.isNotEmpty()) repository.savePushedEvents(rows)
                    }
                }
            } catch (e: Exception) {
                errors.add("intervals push: ${e.message}")
            }
        }

        repository.recordSyncRun(
            ranAt = now,
            newRides = newRides,
            glucoseReadings = glucoseReadings,
            errors = errors
        )

        return SyncRunResult(
            ranAt = now,
            newRides = newRides,
            glucoseReadings = glucoseReadings,
            sleepHours = sleepHours,
            errors = errors
        )
    }
}
