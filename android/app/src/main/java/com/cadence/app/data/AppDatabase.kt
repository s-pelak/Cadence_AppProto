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
    val fitFilePath: String?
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

@Dao
interface RideDao {
    @Query("SELECT * FROM rides ORDER BY startEpochMs DESC")
    suspend fun all(): List<RideEntity>
    @Query("SELECT * FROM rides WHERE externalActivityId = :externalId LIMIT 1")
    suspend fun byExternalId(externalId: String): RideEntity?
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(ride: RideEntity)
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

@Database(
    entities = [
        RideEntity::class, StrengthSessionEntity::class, MealEntity::class,
        GlucoseReadingEntity::class, SleepLogEntity::class, WeighInEntity::class,
        RaceEventEntity::class, WeeklyPlanEntity::class, BadgeEntity::class,
        AdaptationRecordEntity::class, SyncRunEntity::class
    ],
    version = 1,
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
}
