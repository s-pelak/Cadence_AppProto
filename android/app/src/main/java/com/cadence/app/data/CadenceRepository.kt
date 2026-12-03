package com.cadence.app.data

import android.content.Context
import androidx.room.Room
import com.cadence.app.model.AdaptationRecord
import com.cadence.app.model.BadgeCategory
import com.cadence.app.model.BadgeDefinition
import com.cadence.app.model.BadgeTier
import com.cadence.app.model.GlucoseReading
import com.cadence.app.model.GlucoseSource
import com.cadence.app.model.Meal
import com.cadence.app.model.PlannedSession
import com.cadence.app.model.RaceEvent
import com.cadence.app.model.Ride
import com.cadence.app.model.RideSource
import com.cadence.app.model.RideSyncStatus
import com.cadence.app.model.SleepLog
import com.cadence.app.model.Sport
import com.cadence.app.model.StrengthSession
import com.cadence.app.model.WeeklyPlan
import com.cadence.app.services.DexcomShareClient
import com.cadence.app.services.IntervalsClient
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.UUID

/**
 * CadenceRepository — the single owner of local data.
 *
 * - Maps between Room entities and the in-memory models.
 * - Dedupe: intervals.icu import dedupes by activity ID; Dexcom
 *   import dedupes by timestamp; re-import imports 0 new rides.
 * - Erase-all-data deletes EVERY table including meals (v3 spec §14).
 * - Awards are evaluated ONLY from logged activity (see [evaluateBadges]).
 *
 * .fit bytes live as files under internal storage (fitFiles/), referenced
 * by path from the ride row.
 */
class CadenceRepository(private val context: Context) {

    private val db: AppDatabase = Room.databaseBuilder(
        context, AppDatabase::class.java, "cadence.db"
    ).addMigrations(AppDatabase.MIGRATION_1_2).build()

    private val _rides = MutableStateFlow<List<Ride>>(emptyList())
    val rides: Flow<List<Ride>> = _rides.asStateFlow()
    private val _strengthSessions = MutableStateFlow<List<StrengthSession>>(emptyList())
    val strengthSessions: Flow<List<StrengthSession>> = _strengthSessions.asStateFlow()
    private val _meals = MutableStateFlow<List<Meal>>(emptyList())
    val meals: Flow<List<Meal>> = _meals.asStateFlow()
    private val _glucose = MutableStateFlow<List<GlucoseReading>>(emptyList())
    val glucose: Flow<List<GlucoseReading>> = _glucose.asStateFlow()
    private val _sleepLogs = MutableStateFlow<List<SleepLog>>(emptyList())
    val sleepLogs: Flow<List<SleepLog>> = _sleepLogs.asStateFlow()
    private val _raceEvents = MutableStateFlow<List<RaceEvent>>(emptyList())
    val raceEvents: Flow<List<RaceEvent>> = _raceEvents.asStateFlow()
    private val _weeklyPlans = MutableStateFlow<List<WeeklyPlan>>(emptyList())
    val weeklyPlans: Flow<List<WeeklyPlan>> = _weeklyPlans.asStateFlow()
    private val _badges = MutableStateFlow<List<BadgeDefinition>>(badgeDefinitions())
    val badges: Flow<List<BadgeDefinition>> = _badges.asStateFlow()
    private val _adaptations = MutableStateFlow<List<AdaptationRecord>>(emptyList())
    val adaptations: Flow<List<AdaptationRecord>> = _adaptations.asStateFlow()

    suspend fun refreshAll() {
        _rides.value = db.rideDao().all().map { it.toModel() }
        _strengthSessions.value = db.strengthDao().all().map { it.toModel() }
        _meals.value = db.mealDao().all().map { it.toModel() }
        _glucose.value = db.glucoseDao().all().map { it.toModel() }
        _sleepLogs.value = db.sleepDao().all().map { it.toModel() }
        _raceEvents.value = db.raceEventDao().all().map { it.toModel() }
        _weeklyPlans.value = db.weeklyPlanDao().all().map { it.toModel() }
        _badges.value = db.badgeDao().all().map { it.toModel() }
            .ifEmpty { badgeDefinitions() }
        _adaptations.value = db.adaptationDao().all().map { it.toModel() }
    }

    // --- Rides ---

    /**
     * Save a ride, applying the P0 cross-source dedupe FIRST: same date
     * + distance within 0.02 km (starts within 75 min when both carry
     * one) is the same real ride. The richest row is kept (.fit first,
     * then intervals with power/NP, then Apple Health) and the
     * incoming row's missing fields (start time first of all) fill the
     * keeper's gaps — never a second row for the same ride.
     */
    suspend fun saveRide(ride: Ride) {
        val existing = db.rideDao().all().map { it.toModel() }
        val dup = existing.firstOrNull {
            it.id != ride.id && com.cadence.app.engine.RideDedupe.isSameRide(it.identity(), ride.identity())
        }
        if (dup != null) {
            db.rideDao().upsert(mergeRideKeeper(dup, ride).toEntity())
        } else {
            db.rideDao().upsert(ride.toEntity())
        }
        refreshAll()
    }

    /** Richness rank for the P0 merge keeper: fit > intervals-with-power > intervals > apple-health > manual. */
    private fun rideRichness(ride: Ride): Int {
        val base = when (ride.source) {
            RideSource.FIT_FILE -> 100
            RideSource.INTERVALS_IMPORT -> if (ride.normalizedPowerW != null || ride.avgPowerW != null) 60 else 50
            RideSource.APPLE_HEALTH -> 30
            else -> 40
        }
        var score = base
        if (ride.fitFilePath != null) score += 10
        for (v in listOf(ride.avgPowerW, ride.normalizedPowerW, ride.avgHRBpm, ride.maxHRBpm, ride.rpe)) {
            if (v != null) score += 1
        }
        if (ride.distanceKm != null) score += 1
        return score
    }

    /** Merge a duplicate into the richer keeper, filling only the keeper's gaps (never overwriting values it already has). */
    private fun mergeRideKeeper(a: Ride, b: Ride): Ride {
        val (keeper, donor) = if (rideRichness(a) >= rideRichness(b)) a to b else b to a
        return keeper.copy(
            startDate = keeper.startDate,
            avgPowerW = keeper.avgPowerW ?: donor.avgPowerW,
            normalizedPowerW = keeper.normalizedPowerW ?: donor.normalizedPowerW,
            avgHRBpm = keeper.avgHRBpm ?: donor.avgHRBpm,
            maxHRBpm = keeper.maxHRBpm ?: donor.maxHRBpm,
            distanceKm = keeper.distanceKm ?: donor.distanceKm,
            rpe = keeper.rpe ?: donor.rpe,
            fitFilePath = keeper.fitFilePath ?: donor.fitFilePath,
            externalActivityId = keeper.externalActivityId ?: donor.externalActivityId,
            chainZone = keeper.chainZone ?: donor.chainZone,
            chainRung = keeper.chainRung ?: donor.chainRung,
            chainSource = keeper.chainSource ?: donor.chainSource,
            chainNote = keeper.chainNote.ifEmpty { donor.chainNote },
            objVerdict = keeper.objVerdict ?: donor.objVerdict
        )
    }

    /**
     * One-time P0 data repair (idempotent): merge duplicate ride rows
     * by the cross-source identity rule and expire coach overrides
     * that re-validation rejects. Returns (deleted ride ids, expired
     * override names) so the repair is fully auditable.
     */
    suspend fun runP0Repair(libraryNames: Set<String>): Pair<List<String>, List<String>> {
        val expired = revalidateCoachOverrides(libraryNames)
        val rows = db.rideDao().all().map { it.toModel() }
        val deleted = mutableListOf<String>()
        val byDate = rows.groupBy { it.startDate.toLocalDate().toString() }
        for (dayRows in byDate.values) {
            val clusters = mutableListOf<MutableList<Ride>>()
            val withDist = dayRows.filter { it.distanceKm != null }.sortedWith(compareBy<Ride> { it.distanceKm }.thenBy { it.id })
            for (r in withDist) {
                val last = clusters.lastOrNull()
                val tail = last?.lastOrNull()
                if (last != null && tail?.distanceKm != null &&
                    kotlin.math.abs(r.distanceKm!! - tail.distanceKm) <= com.cadence.app.engine.RideDedupe.DISTANCE_TOLERANCE_KM
                ) last.add(r) else clusters.add(mutableListOf(r))
            }
            val noDist = dayRows.filter { it.distanceKm == null }.groupBy { it.durationSec }
            for (arr in noDist.values) clusters.add(arr.toMutableList())
            for (cluster in clusters) {
                if (cluster.size < 2) continue
                val ordered = cluster.sortedWith(compareByDescending<Ride> { rideRichness(it) }.thenBy { it.id })
                val keeper = ordered.first()
                var merged = keeper
                for (donor in ordered.drop(1)) merged = mergeRideKeeper(merged, donor)
                db.rideDao().upsert(merged.toEntity())
                for (donor in ordered.drop(1)) {
                    db.rideDao().deleteById(donor.id)
                    deleted.add(donor.id)
                }
            }
        }
        if (deleted.isNotEmpty()) refreshAll()
        return deleted to expired
    }

    /**
     * Override re-validation (P0): reject overrides whose exercise is
     * not in the library, and canonicalise names to the library
     * spelling. Returns the names expired (deleted).
     */
    suspend fun revalidateCoachOverrides(libraryNames: Set<String>): List<String> {
        val rows = db.coachOverrideDao().all()
        val nowMs = System.currentTimeMillis()
        val expired = mutableListOf<String>()
        for (row in rows) {
            val canonical = libraryNames.firstOrNull { it.equals(row.exercise, ignoreCase = true) }
            val stale = row.expiresAtEpochMs != null && row.expiresAtEpochMs <= nowMs
            if (canonical == null || stale) {
                db.coachOverrideDao().delete(row.exercise)
                expired.add(row.exercise)
            } else if (canonical != row.exercise) {
                db.coachOverrideDao().delete(row.exercise)
                db.coachOverrideDao().upsert(row.copy(exercise = canonical))
            }
        }
        return expired.sorted()
    }

    /** Live, unexpired override weight for an exercise at plan time, or null. Overrides never write into the progression record. */
    suspend fun liveOverrideKg(exercise: String): Double? {
        val row = db.coachOverrideDao().byExercise(exercise) ?: return null
        val nowMs = System.currentTimeMillis()
        if (row.expiresAtEpochMs != null && row.expiresAtEpochMs <= nowMs) return null
        return row.weightKg
    }

    suspend fun saveCoachOverride(exercise: String, weightKg: Double, expiresAtEpochMs: Long? = null) {
        db.coachOverrideDao().upsert(CoachOverrideEntity(exercise, weightKg, expiresAtEpochMs))
    }

    /** Store a .fit file's bytes under internal storage; returns the stored path. */
    fun storeFitFile(bytes: ByteArray, fileName: String): String {
        val dir = File(context.filesDir, "fitFiles").apply { mkdirs() }
        val file = File(dir, fileName)
        file.writeBytes(bytes)
        return file.absolutePath
    }

    fun readFitFile(path: String): ByteArray? =
        runCatching { File(path).readBytes() }.getOrNull()

    /**
     * Import intervals.icu activities, deduping by activity ID.
     * Returns the number of NEW rides imported (0 on re-import).
     */
    suspend fun importIntervalsActivities(
        activities: List<IntervalsClient.IntervalsActivitySummary>
    ): Int {
        var imported = 0
        for (activity in activities) {
            if (activity.id.isEmpty()) continue
            if (db.rideDao().byExternalId(activity.id) != null) continue
            val ride = Ride(
                externalActivityId = activity.id,
                startDate = activity.startDate ?: LocalDateTime.now(),
                title = activity.name ?: "Ride",
                sport = when (activity.type?.lowercase()) {
                    "run" -> Sport.RUNNING
                    "swim" -> Sport.SWIMMING
                    else -> Sport.CYCLING
                },
                durationSec = activity.movingTimeSec ?: 0,
                distanceKm = activity.distanceM?.div(1000.0),
                avgPowerW = activity.averagePowerW,
                maxPowerW = activity.maxPowerW,
                normalizedPowerW = activity.normalizedPowerW,
                avgHRBpm = activity.averageHrBpm,
                maxHRBpm = activity.maxHrBpm,
                avgCadenceRpm = activity.averageCadenceRpm,
                loadTSS = activity.load,
                rpe = activity.perceivedExertion,
                source = RideSource.INTERVALS_IMPORT,
                syncStatus = RideSyncStatus.SYNCED
            )
            // Cross-source dedupe (P0): the same real ride already logged
            // from a .fit file or Apple Health is skipped, never duplicated.
            val alreadyLogged = db.rideDao().all().map { it.toModel() }.any { existing ->
                com.cadence.app.engine.RideDedupe.isSameRide(existing.identity(), ride.identity())
            }
            if (alreadyLogged) continue
            db.rideDao().upsert(ride.toEntity())
            imported++
        }
        if (imported > 0) refreshAll()
        return imported
    }

    // --- Dexcom / glucose ---

    /** Store Dexcom Share readings, deduping by timestamp. Returns the number of NEW readings stored. */
    suspend fun storeDexcomReadings(values: List<DexcomShareClient.DexcomGlucoseValue>): Int {
        val existing = db.glucoseDao().all().map { it.timestampEpochMs }.toSet()
        val zone = ZoneId.systemDefault()
        val fresh = values.filter { value ->
            val ms = value.timestamp.atZone(zone).toInstant().toEpochMilli()
            ms !in existing
        }
        if (fresh.isEmpty()) return 0
        db.glucoseDao().upsertAll(fresh.map { value ->
            GlucoseReadingEntity(
                id = UUID.randomUUID().toString(),
                timestampEpochMs = value.timestamp.atZone(zone).toInstant().toEpochMilli(),
                valueMgDl = value.valueMgDl,
                context = "cgm",
                source = GlucoseSource.DEXCOM_SHARE.rawValue,
                granularity = "5-minute",
                trend = value.trend
            )
        })
        refreshAll()
        return fresh.size
    }

    suspend fun storeSleepLog(log: SleepLog) {
        db.sleepDao().upsert(log.toEntity())
        refreshAll()
    }

    // --- Meals / strength / events / plans ---

    suspend fun saveMeal(meal: Meal) {
        db.mealDao().upsert(meal.toEntity())
        refreshAll()
    }

    suspend fun saveStrengthSession(session: StrengthSession) {
        db.strengthDao().upsert(session.toEntity())
        // RPE persistence end-to-end: the session RPE (and per-set RPEs
        // in exercisesJson) is stored in the same upsert as the sets, so
        // it survives reload and crash-restore; the logger prompts for
        // it and backfills it onto sessions saved without one.
        recomputeProgressionForSession(session)
        refreshAll()
        evaluateBadges()
    }

    /**
     * Recompute the per-exercise progression records for every exercise
     * in this session, from logged history ALONE (overrideKg = null,
     * non-light). The record is the planning source of truth; a live
     * override applies at plan time only, never here.
     */
    suspend fun recomputeProgressionForSession(
        session: StrengthSession,
        rackKg: List<Double> = emptyList(),
        bodyKg: Double? = null,
        library: (String) -> com.cadence.app.engine.StrengthProgression.LibExercise? =
            { name -> com.cadence.app.engine.StrengthLibraryData.libExerciseFor(name) }
    ) {
        val allSessions = db.strengthDao().all().map { it.toModel() }
        for (exercise in session.exercises) {
            val name = exercise.exerciseName
            val sets = allSessions.flatMap { s ->
                s.exercises.filter { it.exerciseName == name }.flatMap { ex ->
                    ex.sets.map { set ->
                        com.cadence.app.engine.StrengthProgression.LoggedSetInput(
                            sessionId = s.id, date = s.date.toLocalDate().toString(),
                            sessionRpe = s.rpe, weightKg = set.weightKg,
                            bodyweight = set.weightKg == null,
                            reps = set.actualReps, seconds = null,
                            perSide = false, completed = set.completed
                        )
                    }
                }
            }
            val lib = library(name)
            val record = com.cadence.app.engine.StrengthProgression.deriveProgressionRecord(
                exercise = name, lib = lib, sets = sets, rack = rackKg, bodyKg = bodyKg
            )
            if (record == null) {
                db.exerciseProgressionDao().delete(name)
            } else {
                val (lo, hi) = if (lib != null) com.cadence.app.engine.StrengthProgression.targetRange(lib) else (null to null)
                db.exerciseProgressionDao().upsert(
                    ExerciseProgressionEntity(
                        exercise = name, lastSessionId = record.lastSessionId,
                        lastDate = record.lastDate, lastTopWeightKg = record.lastTopWeightKg,
                        lastBestReps = record.lastBestReps, lastBestSeconds = record.lastBestSeconds,
                        lastSetsLogged = record.lastSetsLogged, lastSetsCompleted = record.lastSetsCompleted,
                        lastSessionRpe = record.lastSessionRpe,
                        bestWeightKg = record.bestWeightKg,
                        bestRepsAtBestWeight = record.bestRepsAtBestWeight,
                        targetLo = lo, targetHi = hi, targetLabel = lib?.target ?: "",
                        vsTarget = record.vsTarget, nextWeightKg = record.nextWeightKg,
                        nextReps = record.nextReps, nextSets = record.nextSets,
                        direction = record.direction, note = record.note,
                        nextExercise = record.nextExercise, prevOwned = record.prevOwned,
                        costKg = record.costKg, updatedAtEpochMs = System.currentTimeMillis()
                    )
                )
            }
        }
    }

    /** All progression records, for the Coach / Debug views. */
    suspend fun allProgressionRecords(): List<ExerciseProgressionEntity> =
        db.exerciseProgressionDao().all()

    // --- Intervals push tracking ---

    suspend fun pushedEventsForWeek(monday: LocalDate): List<IntervalsPushedEventEntity> =
        db.intervalsPushedEventDao().forWeek(monday.toEpochDay())

    suspend fun savePushedEvents(events: List<IntervalsPushedEventEntity>) {
        db.intervalsPushedEventDao().upsertAll(events)
    }

    suspend fun deletePushedEventsForWeek(monday: LocalDate) {
        db.intervalsPushedEventDao().deleteWeek(monday.toEpochDay())
    }

    suspend fun saveRaceEvent(event: RaceEvent) {
        db.raceEventDao().upsert(event.toEntity())
        refreshAll()
    }

    suspend fun deleteRaceEvent(id: String) {
        db.raceEventDao().delete(id)
        refreshAll()
    }

    suspend fun saveWeeklyPlan(plan: WeeklyPlan) {
        db.weeklyPlanDao().upsert(plan.toEntity())
        refreshAll()
    }

    suspend fun recordAdaptation(record: AdaptationRecord) {
        db.adaptationDao().upsert(record.toEntity())
        refreshAll()
    }

    suspend fun recordSyncRun(ranAt: LocalDateTime, newRides: Int, glucoseReadings: Int, errors: List<String>) {
        db.syncRunDao().insert(
            SyncRunEntity(
                id = UUID.randomUUID().toString(),
                ranAtEpochMs = ranAt.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli(),
                newRides = newRides,
                glucoseReadings = glucoseReadings,
                errorsJson = errors.joinToString("|")
            )
        )
    }

    suspend fun recentSyncRuns(): List<SyncRunEntity> = db.syncRunDao().recent()

    /**
     * Erase ALL data. Deletes EVERY table including meals (v3 spec §14:
     * a wipe that missed the meals table was flagged in the reference
     * build). Also removes stored .fit files. Badge definitions are
     * re-seeded with earned dates cleared.
     */
    suspend fun eraseAllData() {
        db.rideDao().deleteAll()
        db.strengthDao().deleteAll()
        db.mealDao().deleteAll()
        db.glucoseDao().deleteAll()
        db.sleepDao().deleteAll()
        db.weighInDao().deleteAll()
        db.raceEventDao().deleteAll()
        db.weeklyPlanDao().deleteAll()
        db.badgeDao().deleteAll()
        db.adaptationDao().deleteAll()
        db.syncRunDao().deleteAll()
        db.exerciseProgressionDao().deleteAll()
        db.intervalsPushedEventDao().deleteAll()
        db.coachOverrideDao().deleteAll()
        File(context.filesDir, "fitFiles").deleteRecursively()
        db.badgeDao().upsertAll(badgeDefinitions().map { it.toEntity() })
        refreshAll()
    }

    // --- Badges: earned ONLY from logged activity ---

    /**
     * Evaluate badge thresholds against logged activity. A badge is
     * marked earned only when a logged record meets it. Entering an
     * FTP in onboarding earns ZERO awards; a wiped app shows ZERO
     * earned awards.
     */
    suspend fun evaluateBadges() {
        val rides = _rides.value
        val strength = _strengthSessions.value
        val totalKm = rides.sumOf { it.distanceKm ?: 0.0 }
        val rideCount = rides.size
        val strengthCount = strength.size
        val longestRideKm = rides.maxOfOrNull { it.distanceKm ?: 0.0 } ?: 0.0
        val earnedNow = mutableSetOf<String>()
        fun earnIf(name: String, condition: Boolean) {
            if (condition) earnedNow.add(name)
        }
        earnIf("First ride", rideCount >= 1)
        earnIf("Ten rides", rideCount >= 10)
        earnIf("Fifty rides", rideCount >= 50)
        earnIf("Century km", totalKm >= 100.0)
        earnIf("500 km", totalKm >= 500.0)
        earnIf("1000 km", totalKm >= 1000.0)
        earnIf("Longest ride 50 km", longestRideKm >= 50.0)
        earnIf("Longest ride 100 km", longestRideKm >= 100.0)
        earnIf("First strength session", strengthCount >= 1)
        earnIf("Ten strength sessions", strengthCount >= 10)
        earnIf("Fifty strength sessions", strengthCount >= 50)
        val today = LocalDate.now()
        for (badge in _badges.value) {
            if (badge.name in earnedNow && badge.earnedDate == null) {
                db.badgeDao().markEarned(badge.id, today.toEpochDay())
            }
        }
        refreshAll()
    }

    companion object {
        /** Badge definitions (30). Secret achievements stay masked until earned. Earned dates are always null at seed. */
        fun badgeDefinitions(): List<BadgeDefinition> {
            fun badge(name: String, category: BadgeCategory, tier: BadgeTier, value: Double, unit: String, secret: Boolean = false) =
                BadgeDefinition(name = name, category = category, tier = tier, thresholdValue = value, thresholdUnit = unit, isSecret = secret)
            return listOf(
                badge("First ride", BadgeCategory.CYCLING, BadgeTier.BRONZE, 1.0, "rides"),
                badge("Ten rides", BadgeCategory.CYCLING, BadgeTier.BRONZE, 10.0, "rides"),
                badge("Fifty rides", BadgeCategory.CYCLING, BadgeTier.SILVER, 50.0, "rides"),
                badge("Hundred rides", BadgeCategory.CYCLING, BadgeTier.GOLD, 100.0, "rides"),
                badge("Century km", BadgeCategory.CYCLING, BadgeTier.BRONZE, 100.0, "km"),
                badge("500 km", BadgeCategory.CYCLING, BadgeTier.SILVER, 500.0, "km"),
                badge("1000 km", BadgeCategory.CYCLING, BadgeTier.GOLD, 1000.0, "km"),
                badge("5000 km", BadgeCategory.CYCLING, BadgeTier.PLATINUM, 5000.0, "km"),
                badge("Longest ride 50 km", BadgeCategory.CYCLING, BadgeTier.BRONZE, 50.0, "km"),
                badge("Longest ride 100 km", BadgeCategory.CYCLING, BadgeTier.SILVER, 100.0, "km"),
                badge("Longest ride 160 km", BadgeCategory.CYCLING, BadgeTier.GOLD, 160.0, "km"),
                badge("First strength session", BadgeCategory.STRENGTH, BadgeTier.BRONZE, 1.0, "sessions"),
                badge("Ten strength sessions", BadgeCategory.STRENGTH, BadgeTier.BRONZE, 10.0, "sessions"),
                badge("Fifty strength sessions", BadgeCategory.STRENGTH, BadgeTier.SILVER, 50.0, "sessions"),
                badge("Hundred strength sessions", BadgeCategory.STRENGTH, BadgeTier.GOLD, 100.0, "sessions"),
                badge("Seven-day streak", BadgeCategory.CONSISTENCY, BadgeTier.BRONZE, 7.0, "days"),
                badge("Thirty-day streak", BadgeCategory.CONSISTENCY, BadgeTier.SILVER, 30.0, "days"),
                badge("Ninety-day streak", BadgeCategory.CONSISTENCY, BadgeTier.GOLD, 90.0, "days"),
                badge("Four-week plan complete", BadgeCategory.CONSISTENCY, BadgeTier.SILVER, 4.0, "weeks"),
                badge("Twelve-week plan complete", BadgeCategory.CONSISTENCY, BadgeTier.GOLD, 12.0, "weeks"),
                badge("First rest day taken", BadgeCategory.RECOVERY, BadgeTier.BRONZE, 1.0, "days"),
                badge("Recovery week complete", BadgeCategory.RECOVERY, BadgeTier.SILVER, 1.0, "weeks"),
                badge("First race finished", BadgeCategory.RACING, BadgeTier.BRONZE, 1.0, "races"),
                badge("Five races finished", BadgeCategory.RACING, BadgeTier.SILVER, 5.0, "races"),
                badge("A-race finished", BadgeCategory.RACING, BadgeTier.GOLD, 1.0, "races"),
                badge("Night owl", BadgeCategory.CYCLING, BadgeTier.BRONZE, 1.0, "rides", secret = true),
                badge("Early bird", BadgeCategory.CYCLING, BadgeTier.BRONZE, 1.0, "rides", secret = true),
                badge("Rain rider", BadgeCategory.CYCLING, BadgeTier.SILVER, 1.0, "rides", secret = true),
                badge("Power milestone 200 W", BadgeCategory.POWER, BadgeTier.BRONZE, 200.0, "W"),
                badge("Power milestone 300 W", BadgeCategory.POWER, BadgeTier.SILVER, 300.0, "W")
            )
        }
    }
}

// --- Entity <-> model mapping ---

/**
 * SessionJson — JSON codec for nested lists stored in a single Room
 * column (exercises with their sets, planned sessions). Uses org.json
 * (no extra dependency); nulls are preserved so a logged set's
 * target-vs-actual reps survive a round trip.
 */
private object SessionJson {
    fun encodeExercises(exercises: List<com.cadence.app.model.SessionExercise>): String {
        val array = org.json.JSONArray()
        for (exercise in exercises) {
            val obj = org.json.JSONObject()
            obj.put("id", exercise.id)
            obj.put("exerciseName", exercise.exerciseName)
            val sets = org.json.JSONArray()
            for (set in exercise.sets) {
                val setObj = org.json.JSONObject()
                setObj.put("id", set.id)
                if (set.targetReps != null) setObj.put("targetReps", set.targetReps) else setObj.put("targetReps", org.json.JSONObject.NULL)
                if (set.actualReps != null) setObj.put("actualReps", set.actualReps) else setObj.put("actualReps", org.json.JSONObject.NULL)
                if (set.weightKg != null) setObj.put("weightKg", set.weightKg) else setObj.put("weightKg", org.json.JSONObject.NULL)
                if (set.rpe != null) setObj.put("rpe", set.rpe) else setObj.put("rpe", org.json.JSONObject.NULL)
                setObj.put("completed", set.completed)
                sets.put(setObj)
            }
            obj.put("sets", sets)
            array.put(obj)
        }
        return array.toString()
    }

    fun decodeExercises(json: String): List<com.cadence.app.model.SessionExercise> {
        if (json.isBlank()) return emptyList()
        return runCatching {
            val array = org.json.JSONArray(json)
            (0 until array.length()).map { i ->
                val obj = array.getJSONObject(i)
                val setsArray = obj.optJSONArray("sets") ?: org.json.JSONArray()
                val sets = (0 until setsArray.length()).map { j ->
                    val setObj = setsArray.getJSONObject(j)
                    com.cadence.app.model.SetEntry(
                        id = setObj.optString("id"),
                        targetReps = if (setObj.isNull("targetReps")) null else setObj.optInt("targetReps"),
                        actualReps = if (setObj.isNull("actualReps")) null else setObj.optInt("actualReps"),
                        weightKg = if (setObj.isNull("weightKg")) null else setObj.optDouble("weightKg"),
                        rpe = if (setObj.isNull("rpe")) null else setObj.optInt("rpe"),
                        completed = setObj.optBoolean("completed", false)
                    )
                }
                com.cadence.app.model.SessionExercise(
                    id = obj.optString("id"),
                    exerciseName = obj.optString("exerciseName"),
                    sets = sets
                )
            }
        }.getOrDefault(emptyList())
    }

    fun encodePlannedSessions(sessions: List<PlannedSession>): String {
        val array = org.json.JSONArray()
        for (session in sessions) {
            val obj = org.json.JSONObject()
            obj.put("id", session.id)
            obj.put("date", session.date.toString())
            obj.put("title", session.title)
            obj.put("sport", session.sport.rawValue)
            obj.put("sessionKind", session.sessionKind)
            obj.put("plannedDurationMin", session.plannedDurationMin)
            if (session.plannedNPWatts != null) obj.put("plannedNPWatts", session.plannedNPWatts) else obj.put("plannedNPWatts", org.json.JSONObject.NULL)
            if (session.plannedSets != null) obj.put("plannedSets", session.plannedSets) else obj.put("plannedSets", org.json.JSONObject.NULL)
            obj.put("status", session.status.name)
            obj.put("override", session.override.name)
            if (session.actualLoad != null) obj.put("actualLoad", session.actualLoad) else obj.put("actualLoad", org.json.JSONObject.NULL)
            if (session.loggedRecordId != null) obj.put("loggedRecordId", session.loggedRecordId) else obj.put("loggedRecordId", org.json.JSONObject.NULL)
            array.put(obj)
        }
        return array.toString()
    }

    fun decodePlannedSessions(json: String): List<PlannedSession> {
        if (json.isBlank()) return emptyList()
        return runCatching {
            val array = org.json.JSONArray(json)
            (0 until array.length()).map { i ->
                val obj = array.getJSONObject(i)
                PlannedSession(
                    id = obj.optString("id"),
                    date = java.time.LocalDate.parse(obj.optString("date")),
                    title = obj.optString("title"),
                    sport = com.cadence.app.model.Sport.entries.firstOrNull { it.rawValue == obj.optString("sport") }
                        ?: com.cadence.app.model.Sport.CYCLING,
                    sessionKind = obj.optString("sessionKind"),
                    plannedDurationMin = obj.optInt("plannedDurationMin"),
                    plannedNPWatts = if (obj.isNull("plannedNPWatts")) null else obj.optInt("plannedNPWatts"),
                    plannedSets = if (obj.isNull("plannedSets")) null else obj.optInt("plannedSets"),
                    status = runCatching { com.cadence.app.model.PlannedSessionStatus.valueOf(obj.optString("status")) }
                        .getOrDefault(com.cadence.app.model.PlannedSessionStatus.PLANNED),
                    override = runCatching { com.cadence.app.model.SessionOverride.valueOf(obj.optString("override")) }
                        .getOrDefault(com.cadence.app.model.SessionOverride.NONE),
                    actualLoad = if (obj.isNull("actualLoad")) null else obj.optDouble("actualLoad"),
                    loggedRecordId = if (obj.isNull("loggedRecordId")) null else obj.optString("loggedRecordId")
                )
            }
        }.getOrDefault(emptyList())
    }
}

private fun LocalDateTime.toEpochMs(): Long =
    atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

private fun epochMsToLocalDateTime(ms: Long): LocalDateTime =
    LocalDateTime.ofInstant(Instant.ofEpochMilli(ms), ZoneId.systemDefault())

private fun Ride.toEntity() = RideEntity(
    id = id, externalActivityId = externalActivityId,
    startEpochMs = startDate.toEpochMs(),
    endEpochMs = endDate?.toEpochMs(), title = title, sport = sport.rawValue,
    durationSec = durationSec, elapsedSec = elapsedSec, distanceKm = distanceKm,
    avgPowerW = avgPowerW, maxPowerW = maxPowerW, normalizedPowerW = normalizedPowerW,
    avgHRBpm = avgHRBpm, maxHRBpm = maxHRBpm, avgCadenceRpm = avgCadenceRpm,
    loadTSS = loadTSS, rpe = rpe, readinessNote = readinessNote,
    source = source.rawValue, syncStatus = syncStatus.rawValue,
    timestampFixed = timestampFixed, fitFilePath = fitFilePath,
    chainZone = chainZone, chainRung = chainRung, chainSource = chainSource,
    chainNote = chainNote, objVerdict = objVerdict
)

private fun RideEntity.toModel() = Ride(
    id = id, externalActivityId = externalActivityId,
    startDate = epochMsToLocalDateTime(startEpochMs),
    endDate = endEpochMs?.let { epochMsToLocalDateTime(it) },
    title = title, sport = Sport.entries.firstOrNull { it.rawValue == sport } ?: Sport.CYCLING,
    durationSec = durationSec, elapsedSec = elapsedSec, distanceKm = distanceKm,
    avgPowerW = avgPowerW, maxPowerW = maxPowerW, normalizedPowerW = normalizedPowerW,
    avgHRBpm = avgHRBpm, maxHRBpm = maxHRBpm, avgCadenceRpm = avgCadenceRpm,
    loadTSS = loadTSS, rpe = rpe, readinessNote = readinessNote,
    source = RideSource.entries.firstOrNull { it.rawValue == source } ?: RideSource.MANUAL,
    syncStatus = RideSyncStatus.entries.firstOrNull { it.rawValue == syncStatus } ?: RideSyncStatus.NOT_SYNCED,
    timestampFixed = timestampFixed, fitFilePath = fitFilePath,
    chainZone = chainZone, chainRung = chainRung, chainSource = chainSource,
    chainNote = chainNote, objVerdict = objVerdict
)

private fun StrengthSession.toEntity() = StrengthSessionEntity(
    id = id, dateEpochMs = date.toEpochMs(), kind = kind.rawValue,
    durationMin = durationMin, rpe = rpe,
    exercisesJson = SessionJson.encodeExercises(exercises),
    notes = notes
)

private fun StrengthSessionEntity.toModel() = StrengthSession(
    id = id, date = epochMsToLocalDateTime(dateEpochMs),
    kind = com.cadence.app.model.StrengthSessionKind.entries.firstOrNull { it.rawValue == kind }
        ?: com.cadence.app.model.StrengthSessionKind.CUSTOM,
    durationMin = durationMin, rpe = rpe,
    exercises = SessionJson.decodeExercises(exercisesJson),
    notes = notes
)

private fun Meal.toEntity() = MealEntity(
    id = id, dateEpochDay = date.toEpochDay(), type = type.rawValue, title = title,
    carbsGrams = carbsGrams, proteinGrams = proteinGrams, fatGrams = fatGrams,
    calories = calories, insulinUnits = insulinUnits, notes = notes
)

private fun MealEntity.toModel() = Meal(
    id = id, date = LocalDate.ofEpochDay(dateEpochDay),
    type = com.cadence.app.model.MealType.entries.firstOrNull { it.rawValue == type }
        ?: com.cadence.app.model.MealType.LUNCH,
    title = title, carbsGrams = carbsGrams, proteinGrams = proteinGrams,
    fatGrams = fatGrams, calories = calories, insulinUnits = insulinUnits, notes = notes
)

private fun GlucoseReading.toEntity() = GlucoseReadingEntity(
    id = id, timestampEpochMs = timestamp.toEpochMs(), valueMgDl = valueMgDl,
    context = context.rawValue, source = source.rawValue,
    granularity = granularity.rawValue, trend = trend
)

private fun GlucoseReadingEntity.toModel() = GlucoseReading(
    id = id, timestamp = epochMsToLocalDateTime(timestampEpochMs), valueMgDl = valueMgDl,
    context = com.cadence.app.model.GlucoseContext.entries.firstOrNull { it.rawValue == context }
        ?: com.cadence.app.model.GlucoseContext.CGM,
    source = com.cadence.app.model.GlucoseSource.entries.firstOrNull { it.rawValue == source }
        ?: com.cadence.app.model.GlucoseSource.DEXCOM_SHARE,
    granularity = com.cadence.app.model.GlucoseGranularity.entries.firstOrNull { it.rawValue == granularity }
        ?: com.cadence.app.model.GlucoseGranularity.FIVE_MINUTE,
    trend = trend
)

private fun SleepLog.toEntity() = SleepLogEntity(
    id = id, morningEpochDay = morningDate.toEpochDay(), hours = hours,
    restfulness = restfulness?.rawValue, source = source.rawValue
)

private fun SleepLogEntity.toModel() = SleepLog(
    id = id, morningDate = LocalDate.ofEpochDay(morningEpochDay), hours = hours,
    restfulness = com.cadence.app.model.RestfulnessLabel.entries.firstOrNull { it.rawValue == restfulness },
    source = com.cadence.app.model.SleepSource.entries.firstOrNull { it.rawValue == source }
        ?: com.cadence.app.model.SleepSource.HEALTH_CONNECT
)

private fun RaceEvent.toEntity() = RaceEventEntity(
    id = id, name = name, dateEpochDay = date.toEpochDay(),
    priority = priority.rawValue, type = type.rawValue,
    distanceMiles = distanceMiles, notes = notes
)

private fun RaceEventEntity.toModel() = RaceEvent(
    id = id, name = name, date = LocalDate.ofEpochDay(dateEpochDay),
    priority = com.cadence.app.model.RacePriority.entries.firstOrNull { it.rawValue == priority }
        ?: com.cadence.app.model.RacePriority.C,
    type = com.cadence.app.model.RaceType.entries.firstOrNull { it.rawValue == type }
        ?: com.cadence.app.model.RaceType.GRAVEL,
    distanceMiles = distanceMiles, notes = notes
)

private fun WeeklyPlan.toEntity() = WeeklyPlanEntity(
    id = id, weekStartEpochDay = weekStartDate.toEpochDay(),
    timeAvailableHours = timeAvailableHours,
    strengthDecision = strengthDecision?.name, cyclingDecision = cyclingDecision?.name,
    macroTweaksJson = macroTweaksJson,
    zwoFileNames = zwoFileNames.joinToString("|"), phaseLabel = phaseLabel,
    plannedSessionsJson = SessionJson.encodePlannedSessions(plannedSessions)
)

private fun WeeklyPlanEntity.toModel() = WeeklyPlan(
    id = id, weekStartDate = LocalDate.ofEpochDay(weekStartEpochDay),
    timeAvailableHours = timeAvailableHours,
    strengthDecision = strengthDecision?.let { runCatching { com.cadence.app.model.WeeklyStrengthDecision.valueOf(it) }.getOrNull() },
    cyclingDecision = cyclingDecision?.let { runCatching { com.cadence.app.model.WeeklyCyclingDecision.valueOf(it) }.getOrNull() },
    macroTweaksJson = macroTweaksJson,
    zwoFileNames = zwoFileNames.split("|").filter { it.isNotEmpty() },
    phaseLabel = phaseLabel, plannedSessions = SessionJson.decodePlannedSessions(plannedSessionsJson)
)

private fun BadgeDefinition.toEntity() = BadgeEntity(
    id = id, name = name, category = category.name, tier = tier.name,
    thresholdValue = thresholdValue, thresholdUnit = thresholdUnit,
    isSecret = isSecret, earnedEpochDay = earnedDate?.toEpochDay()
)

private fun BadgeEntity.toModel() = BadgeDefinition(
    id = id, name = name,
    category = BadgeCategory.valueOf(category), tier = BadgeTier.valueOf(tier),
    thresholdValue = thresholdValue, thresholdUnit = thresholdUnit,
    isSecret = isSecret,
    earnedDate = earnedEpochDay?.let { LocalDate.ofEpochDay(it) }
)

private fun AdaptationRecord.toEntity() = AdaptationRecordEntity(
    id = id, dateEpochDay = date.toEpochDay(), title = title,
    decision = decision, whyLine = whyLine, inputsSummary = inputsSummary, undone = undone
)

private fun AdaptationRecordEntity.toModel() = AdaptationRecord(
    id = id, date = LocalDate.ofEpochDay(dateEpochDay), title = title,
    decision = decision, whyLine = whyLine, inputsSummary = inputsSummary, undone = undone
)
