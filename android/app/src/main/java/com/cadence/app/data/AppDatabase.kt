package com.cadence.app.data

import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.RoomDatabase
import androidx.room.TypeConverter
import androidx.room.TypeConverters

/**
 * AppDatabase — Room persistence, mirroring the SwiftData models in
 * `Cadence/Models/*.swift` field for field.
 *
 * The app ships EMPTY: every table starts empty. Everything syncs only
 * after the user signs in on their own device. Erase-all-data must
 * delete EVERY table including meals (see the v3 spec §14 — a wipe
 * that missed the meals table was flagged in the reference build).
 *
 * .fit file bytes are stored as files in internal storage (referenced
 * by path), not in the database — they are large and do not belong in
 * the main store file.
 */

class Converters {
    @TypeConverter fun fromStringList(value: String?): List<String> =
        value?.split("|")?.filter { it.isNotEmpty() } ?: emptyList()
    @TypeConverter fun toStringList(list: List<String>): String = list.joinToString("|")
}

@Entity(tableName = "rides")
data class RideEntity(
    @PrimaryKey val id: String,
    val externalActivityId: String?,
    val startEpochMs: Long,
    val endEpochMs: Long?,
    val title: String,
    val sport: String,
    val durationSec: Int,
    val elapsedSec: Int?,
    val distanceKm: Double?,
    val avgPowerW: Int?,
    val maxPowerW: Int?,
    val normalizedPowerW: Int?,
    val avgHRBpm: Int?,
    val maxHRBpm: Int?,
    val avgCadenceRpm: Int?,
    val loadTSS: Double?,
    val rpe: Int?,
    val readinessNote: String?,
    val source: String,
    val syncStatus: String,
    val timestampFixed: Boolean,
    val fitFilePath: String?,
    /** Power-inference chain match (web v58, migration 0033): zone/rung demonstrated by the .fit power stream, never the title. */
    val chainZone: String? = null,
    val chainRung: Int? = null,
    /** "power" | "unstructured" | null (never analysed). */
    val chainSource: String? = null,
    val chainNote: String = "",
    /** Objective verdict for the missing-RPE fallback: "on-target" | "struggled" | "bailed" (web v58, migration 0031). */
    val objVerdict: String? = null
)

@Entity(tableName = "strength_sessions")
data class StrengthSessionEntity(
    @PrimaryKey val id: String,
    val dateEpochMs: Long,
    val kind: String,
    val durationMin: Int,
    val rpe: Int?,
    /** JSON-encoded list of SessionExercise. */
    val exercisesJson: String,
    val notes: String?
)

@Entity(tableName = "meals")
data class MealEntity(
    @PrimaryKey val id: String,
    val dateEpochDay: Long,
    val type: String,
    val title: String,
    val carbsGrams: Double?,
    val proteinGrams: Double?,
    val fatGrams: Double?,
    val calories: Int?,
    val insulinUnits: Double?,
    val notes: String?
)

@Entity(tableName = "glucose_readings")
data class GlucoseReadingEntity(
    @PrimaryKey val id: String,
    val timestampEpochMs: Long,
    val valueMgDl: Double,
    val context: String,
    val source: String,
    val granularity: String,
    val trend: String?
)

@Entity(tableName = "sleep_logs")
data class SleepLogEntity(
    @PrimaryKey val id: String,
    val morningEpochDay: Long,
    val hours: Double,
    val restfulness: String?,
    val source: String
)

@Entity(tableName = "weigh_ins")
data class WeighInEntity(
    @PrimaryKey val id: String,
    val dateEpochDay: Long,
    val weightKg: Double,
    val source: String
)

@Entity(tableName = "race_events")
data class RaceEventEntity(
    @PrimaryKey val id: String,
    val name: String,
    val dateEpochDay: Long,
    val priority: String,
    val type: String,
    val distanceMiles: Double?,
    val notes: String?
)

@Entity(tableName = "weekly_plans")
data class WeeklyPlanEntity(
    @PrimaryKey val id: String,
    val weekStartEpochDay: Long,
    val timeAvailableHours: Double?,
    val strengthDecision: String?,
    val cyclingDecision: String?,
    val macroTweaksJson: String?,
    val zwoFileNames: String,
    val phaseLabel: String?,
    /** JSON-encoded list of PlannedSession. */
    val plannedSessionsJson: String
)

@Entity(tableName = "badges")
data class BadgeEntity(
    @PrimaryKey val id: String,
    val name: String,
    val category: String,
    val tier: String,
    val thresholdValue: Double,
    val thresholdUnit: String,
    val isSecret: Boolean,
    /** Null until earned from logged activity. Never set by onboarding. */
    val earnedEpochDay: Long?
)

@Entity(tableName = "adaptation_records")
data class AdaptationRecordEntity(
    @PrimaryKey val id: String,
    val dateEpochDay: Long,
    val title: String,
    val decision: String,
    val whyLine: String,
    val inputsSummary: String,
    val undone: Boolean
)

@Entity(tableName = "sync_runs")
data class SyncRunEntity(
    @PrimaryKey val id: String,
    val ranAtEpochMs: Long,
    val newRides: Int,
    val glucoseReadings: Int,
    val errorsJson: String
)

/**
 * Per-exercise progression record (web v53, migration 0029–0032).
 * Derived from logged history ALONE — a coach override is never baked
 * into the record. One row per exercise (unique index on exercise).
 */
@Entity(
    tableName = "exercise_progression",
    indices = [androidx.room.Index(value = ["exercise"], unique = true)]
)
data class ExerciseProgressionEntity(
    @PrimaryKey val exercise: String,
    val lastSessionId: String?,
    val lastDate: String?,
    val lastTopWeightKg: Double?,
    val lastBestReps: Int?,
    val lastBestSeconds: Int?,
    val lastSetsLogged: Int = 0,
    val lastSetsCompleted: Int = 0,
    val lastSessionRpe: Int?,
    val bestWeightKg: Double?,
    val bestRepsAtBestWeight: Int?,
    val targetLo: Int?,
    val targetHi: Int?,
    val targetLabel: String = "",
    /** "below" | "at" | "above". */
    val vsTarget: String?,
    val nextWeightKg: Double?,
    val nextReps: Int?,
    val nextSets: Int?,
    /** "up" | "down" | "hold" | "new". */
    val direction: String = "new",
    val note: String = "",
    /** Next rung exercise after graduation (migration 0030). Null when the load/reps dial applies. */
    val nextExercise: String? = null,
    /** Whether the session before last topped the range at RPE <= 7 (repeatability gate, migration 0032). */
    val prevOwned: Boolean?,
    /** Prescription cost in kg (sets × reps × weight, per-side doubled). */
    val costKg: Double?,
    val updatedAtEpochMs: Long
)

/** Tracked intervals.icu push of one planned session (web v59, migration 0034). Upsert by external_id. */
@Entity(
    tableName = "intervals_pushed_events",
    indices = [androidx.room.Index(value = ["externalId"], unique = true)]
)
data class IntervalsPushedEventEntity(
    @PrimaryKey val id: String,
    val mondayEpochDay: Long,
    val plannedDateEpochDay: Long,
    /** "ride" | "strength". */
    val kind: String,
    val title: String,
    val externalId: String,
    val intervalsEventId: String?,
    val contentHash: String = "",
    val status: String = "pushed",
    val error: String = "",
    val lastPushedAtEpochMs: Long?
)

/** Coach override (plan-time only): a live, unexpired override pins the planned weight; it never writes into the progression record. */
@Entity(tableName = "coach_overrides")
data class CoachOverrideEntity(
    @PrimaryKey val exercise: String,
    val weightKg: Double,
    /** Epoch ms; null = no expiry. Expired overrides are re-validated away (P0). */
    val expiresAtEpochMs: Long?
)

@Dao
interface RideDao {
    @Query("SELECT * FROM rides ORDER BY startEpochMs DESC")
    suspend fun all(): List<RideEntity>
    @Query("SELECT * FROM rides WHERE externalActivityId = :externalId LIMIT 1")
    suspend fun byExternalId(externalId: String): RideEntity?
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(ride: RideEntity)
    @Query("DELETE FROM rides WHERE id = :id")
    suspend fun deleteById(id: String)
    @Query("DELETE FROM rides")
    suspend fun deleteAll()
}

@Dao
interface StrengthDao {
    @Query("SELECT * FROM strength_sessions ORDER BY dateEpochMs DESC")
    suspend fun all(): List<StrengthSessionEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(session: StrengthSessionEntity)
    @Query("DELETE FROM strength_sessions")
    suspend fun deleteAll()
}

@Dao
interface MealDao {
    @Query("SELECT * FROM meals ORDER BY dateEpochDay DESC")
    suspend fun all(): List<MealEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(meal: MealEntity)
    @Query("DELETE FROM meals")
    suspend fun deleteAll()
}

@Dao
interface GlucoseDao {
    @Query("SELECT * FROM glucose_readings ORDER BY timestampEpochMs DESC")
    suspend fun all(): List<GlucoseReadingEntity>
    @Query("SELECT * FROM glucose_readings WHERE timestampEpochMs >= :fromMs ORDER BY timestampEpochMs ASC")
    suspend fun since(fromMs: Long): List<GlucoseReadingEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertAll(readings: List<GlucoseReadingEntity>)
    @Query("DELETE FROM glucose_readings")
    suspend fun deleteAll()
}

@Dao
interface SleepDao {
    @Query("SELECT * FROM sleep_logs ORDER BY morningEpochDay DESC")
    suspend fun all(): List<SleepLogEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(log: SleepLogEntity)
    @Query("DELETE FROM sleep_logs")
    suspend fun deleteAll()
}

@Dao
interface WeighInDao {
    @Query("SELECT * FROM weigh_ins ORDER BY dateEpochDay DESC")
    suspend fun all(): List<WeighInEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(weighIn: WeighInEntity)
    @Query("DELETE FROM weigh_ins")
    suspend fun deleteAll()
}

@Dao
interface RaceEventDao {
    @Query("SELECT * FROM race_events ORDER BY dateEpochDay ASC")
    suspend fun all(): List<RaceEventEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(event: RaceEventEntity)
    @Query("DELETE FROM race_events WHERE id = :id")
    suspend fun delete(id: String)
    @Query("DELETE FROM race_events")
    suspend fun deleteAll()
}

@Dao
interface WeeklyPlanDao {
    @Query("SELECT * FROM weekly_plans ORDER BY weekStartEpochDay DESC")
    suspend fun all(): List<WeeklyPlanEntity>
    @Query("SELECT * FROM weekly_plans WHERE weekStartEpochDay = :weekStartEpochDay LIMIT 1")
    suspend fun forWeek(weekStartEpochDay: Long): WeeklyPlanEntity?
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(plan: WeeklyPlanEntity)
    @Query("DELETE FROM weekly_plans")
    suspend fun deleteAll()
}

@Dao
interface BadgeDao {
    @Query("SELECT * FROM badges ORDER BY name ASC")
    suspend fun all(): List<BadgeEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertAll(badges: List<BadgeEntity>)
    @Query("UPDATE badges SET earnedEpochDay = :earnedEpochDay WHERE id = :id")
    suspend fun markEarned(id: String, earnedEpochDay: Long)
    @Query("DELETE FROM badges")
    suspend fun deleteAll()
}

@Dao
interface AdaptationDao {
    @Query("SELECT * FROM adaptation_records ORDER BY dateEpochDay DESC")
    suspend fun all(): List<AdaptationRecordEntity>
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(record: AdaptationRecordEntity)
    @Query("DELETE FROM adaptation_records")
    suspend fun deleteAll()
}

@Dao
interface SyncRunDao {
    @Query("SELECT * FROM sync_runs ORDER BY ranAtEpochMs DESC LIMIT 20")
    suspend fun recent(): List<SyncRunEntity>
    @Insert
    suspend fun insert(run: SyncRunEntity)
    @Query("DELETE FROM sync_runs")
    suspend fun deleteAll()
}

@Dao
interface ExerciseProgressionDao {
    @Query("SELECT * FROM exercise_progression ORDER BY exercise ASC")
    suspend fun all(): List<ExerciseProgressionEntity>
    @Query("SELECT * FROM exercise_progression WHERE exercise = :exercise LIMIT 1")
    suspend fun byExercise(exercise: String): ExerciseProgressionEntity?
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(record: ExerciseProgressionEntity)
    @Query("DELETE FROM exercise_progression WHERE exercise = :exercise")
    suspend fun delete(exercise: String)
    @Query("DELETE FROM exercise_progression")
    suspend fun deleteAll()
}

@Dao
interface IntervalsPushedEventDao {
    @Query("SELECT * FROM intervals_pushed_events WHERE mondayEpochDay = :mondayEpochDay ORDER BY plannedDateEpochDay ASC")
    suspend fun forWeek(mondayEpochDay: Long): List<IntervalsPushedEventEntity>
    @Query("SELECT * FROM intervals_pushed_events WHERE externalId = :externalId LIMIT 1")
    suspend fun byExternalId(externalId: String): IntervalsPushedEventEntity?
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(event: IntervalsPushedEventEntity)
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertAll(events: List<IntervalsPushedEventEntity>)
    @Query("DELETE FROM intervals_pushed_events WHERE id = :id")
    suspend fun delete(id: String)
    @Query("DELETE FROM intervals_pushed_events WHERE mondayEpochDay = :mondayEpochDay")
    suspend fun deleteWeek(mondayEpochDay: Long)
    @Query("DELETE FROM intervals_pushed_events")
    suspend fun deleteAll()
}

@Dao
interface CoachOverrideDao {
    @Query("SELECT * FROM coach_overrides")
    suspend fun all(): List<CoachOverrideEntity>
    @Query("SELECT * FROM coach_overrides WHERE exercise = :exercise LIMIT 1")
    suspend fun byExercise(exercise: String): CoachOverrideEntity?
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(override: CoachOverrideEntity)
    @Query("DELETE FROM coach_overrides WHERE exercise = :exercise")
    suspend fun delete(exercise: String)
    @Query("DELETE FROM coach_overrides")
    suspend fun deleteAll()
}

@Database(
    entities = [
        RideEntity::class, StrengthSessionEntity::class, MealEntity::class,
        GlucoseReadingEntity::class, SleepLogEntity::class, WeighInEntity::class,
        RaceEventEntity::class, WeeklyPlanEntity::class, BadgeEntity::class,
        AdaptationRecordEntity::class, SyncRunEntity::class,
        ExerciseProgressionEntity::class, IntervalsPushedEventEntity::class,
        CoachOverrideEntity::class
    ],
    version = 2,
    exportSchema = true
)
@TypeConverters(Converters::class)
abstract class AppDatabase : RoomDatabase() {
    abstract fun rideDao(): RideDao
    abstract fun strengthDao(): StrengthDao
    abstract fun mealDao(): MealDao
    abstract fun glucoseDao(): GlucoseDao
    abstract fun sleepDao(): SleepDao
    abstract fun weighInDao(): WeighInDao
    abstract fun raceEventDao(): RaceEventDao
    abstract fun weeklyPlanDao(): WeeklyPlanDao
    abstract fun badgeDao(): BadgeDao
    abstract fun adaptationDao(): AdaptationDao
    abstract fun syncRunDao(): SyncRunDao
    abstract fun exerciseProgressionDao(): ExerciseProgressionDao
    abstract fun intervalsPushedEventDao(): IntervalsPushedEventDao
    abstract fun coachOverrideDao(): CoachOverrideDao

    companion object {
        /**
         * Migration 1 → 2 (web migrations 0029–0034): exercise_progression
         * record, intervals_pushed_events tracking, coach_overrides, and
         * the ride chain-inference columns (chain_zone / chain_rung /
         * chain_source / chain_note) plus obj_verdict.
         */
        val MIGRATION_1_2: androidx.room.migration.Migration =
            object : androidx.room.migration.Migration(1, 2) {
                override fun migrate(db: androidx.sqlite.db.SupportSQLiteDatabase) {
                    db.execSQL(
                        "CREATE TABLE IF NOT EXISTS `exercise_progression` (" +
                            "`exercise` TEXT NOT NULL, `lastSessionId` TEXT, `lastDate` TEXT, " +
                            "`lastTopWeightKg` REAL, `lastBestReps` INTEGER, `lastBestSeconds` INTEGER, " +
                            "`lastSetsLogged` INTEGER NOT NULL DEFAULT 0, `lastSetsCompleted` INTEGER NOT NULL DEFAULT 0, " +
                            "`lastSessionRpe` INTEGER, `bestWeightKg` REAL, `bestRepsAtBestWeight` INTEGER, " +
                            "`targetLo` INTEGER, `targetHi` INTEGER, `targetLabel` TEXT NOT NULL DEFAULT '', " +
                            "`vsTarget` TEXT, `nextWeightKg` REAL, `nextReps` INTEGER, `nextSets` INTEGER, " +
                            "`direction` TEXT NOT NULL DEFAULT 'new', `note` TEXT NOT NULL DEFAULT '', " +
                            "`nextExercise` TEXT, `prevOwned` INTEGER, `costKg` REAL, " +
                            "`updatedAtEpochMs` INTEGER NOT NULL, PRIMARY KEY(`exercise`))"
                    )
                    db.execSQL("CREATE UNIQUE INDEX IF NOT EXISTS `index_exercise_progression_exercise` ON `exercise_progression` (`exercise`)")
                    db.execSQL(
                        "CREATE TABLE IF NOT EXISTS `intervals_pushed_events` (" +
                            "`id` TEXT NOT NULL, `mondayEpochDay` INTEGER NOT NULL, `plannedDateEpochDay` INTEGER NOT NULL, " +
                            "`kind` TEXT NOT NULL, `title` TEXT NOT NULL, `externalId` TEXT NOT NULL, " +
                            "`intervalsEventId` TEXT, `contentHash` TEXT NOT NULL DEFAULT '', " +
                            "`status` TEXT NOT NULL DEFAULT 'pushed', `error` TEXT NOT NULL DEFAULT '', " +
                            "`lastPushedAtEpochMs` INTEGER, PRIMARY KEY(`id`))"
                    )
                    db.execSQL("CREATE UNIQUE INDEX IF NOT EXISTS `index_intervals_pushed_events_externalId` ON `intervals_pushed_events` (`externalId`)")
                    db.execSQL(
                        "CREATE TABLE IF NOT EXISTS `coach_overrides` (" +
                            "`exercise` TEXT NOT NULL, `weightKg` REAL NOT NULL, " +
                            "`expiresAtEpochMs` INTEGER, PRIMARY KEY(`exercise`))"
                    )
                    db.execSQL("ALTER TABLE `rides` ADD COLUMN `chainZone` TEXT")
                    db.execSQL("ALTER TABLE `rides` ADD COLUMN `chainRung` INTEGER")
                    db.execSQL("ALTER TABLE `rides` ADD COLUMN `chainSource` TEXT")
                    db.execSQL("ALTER TABLE `rides` ADD COLUMN `chainNote` TEXT NOT NULL DEFAULT ''")
                    db.execSQL("ALTER TABLE `rides` ADD COLUMN `objVerdict` TEXT")
                }
            }
    }
}
