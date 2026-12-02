package com.cadence.app.services

import android.content.Context
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.records.BloodGlucoseRecord
import androidx.health.connect.client.records.ExerciseSessionRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.HeartRateVariabilityRmssdRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import com.cadence.app.model.GlucoseGranularity
import com.cadence.app.model.GlucoseReading
import com.cadence.app.model.GlucoseSource
import com.cadence.app.model.SleepLog
import com.cadence.app.model.SleepSource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * HealthConnectManager — Android equivalent of Swift
 * `Cadence/Services/HealthKitManager.swift`.
 *
 * Health Connect is Android's HealthKit equivalent: sleep, HR/HRV,
 * weight, workouts, glucose. Permissions are requested in-app; every
 * read is pull-only and the user can revoke any type at any time in
 * Health Connect settings.
 *
 * Glucose flow status mirrors iOS: the app reports whether glucose is
 * flowing, stale, or absent — it never invents a reading.
 */
class HealthConnectManager(private val context: Context) {

    enum class GlucoseFlowStatus { FLOWING, STALE, ABSENT }

    data class NightSleep(
        val hours: Double,
        val bedtime: LocalDateTime?,
        val wakeTime: LocalDateTime?
    )

    data class LatestQuantities(
        val restingHRBpm: Int?,
        val hrvMs: Double?,
        val weightKg: Double?
    )

    private val client: HealthConnectClient? by lazy {
        runCatching { HealthConnectClient.getOrCreate(context) }.getOrNull()
    }

    val isAvailable: Boolean get() = client != null

    /** All record types the app reads. Used for the permission request. */
    val readPermissions: Set<String> = setOf(
        "android.permission.health.READ_SLEEP",
        "android.permission.health.READ_HEART_RATE",
        "android.permission.health.READ_HEART_RATE_VARIABILITY",
        "android.permission.health.READ_WEIGHT",
        "android.permission.health.READ_BLOOD_GLUCOSE",
        "android.permission.health.READ_EXERCISE"
    )

    suspend fun bloodGlucoseSamples(
        from: LocalDateTime,
        to: LocalDateTime
    ): List<GlucoseReading> = withContext(Dispatchers.IO) {
        val c = client ?: return@withContext emptyList()
        val request = ReadRecordsRequest(
            BloodGlucoseRecord::class,
            timeRangeFilter = TimeRangeFilter.between(from.toInstant(), to.toInstant())
        )
        c.readRecords(request).records.map { record ->
            GlucoseReading(
                timestamp = LocalDateTime.ofInstant(record.time, ZoneId.systemDefault()),
                // Health Connect stores glucose in mmol/L; convert to mg/dL.
                valueMgDl = record.level.inMillimolesPerLiter * 18.0182,
                source = GlucoseSource.HEALTH_CONNECT,
                granularity = GlucoseGranularity.FIVE_MINUTE
            )
        }
    }

    /** Glucose flow status from the last reading's age. */
    fun glucoseStatus(lastReading: LocalDateTime?, now: LocalDateTime = LocalDateTime.now()): GlucoseFlowStatus {
        if (lastReading == null) return GlucoseFlowStatus.ABSENT
        val ageMinutes = java.time.Duration.between(lastReading, now).toMinutes()
        return when {
            ageMinutes <= 30 -> GlucoseFlowStatus.FLOWING
            ageMinutes <= 24 * 60 -> GlucoseFlowStatus.STALE
            else -> GlucoseFlowStatus.ABSENT
        }
    }

    /** Last night's sleep for a given morning date. */
    suspend fun sleep(forMorningDate: LocalDate): NightSleep? = withContext(Dispatchers.IO) {
        val c = client ?: return@withContext null
        val start = forMorningDate.minusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant()
        val end = forMorningDate.plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant()
        val request = ReadRecordsRequest(
            SleepSessionRecord::class,
            timeRangeFilter = TimeRangeFilter.between(start, end)
        )
        val sessions = c.readRecords(request).records
        val night = sessions
            .filter { it.endTime.isAfter(start) }
            .maxByOrNull { java.time.Duration.between(it.startTime, it.endTime) }
            ?: return@withContext null
        val hours = java.time.Duration.between(night.startTime, night.endTime).toMinutes() / 60.0
        NightSleep(
            hours = hours,
            bedtime = LocalDateTime.ofInstant(night.startTime, ZoneId.systemDefault()),
            wakeTime = LocalDateTime.ofInstant(night.endTime, ZoneId.systemDefault())
        )
    }

    /** Latest resting HR (from HR samples), HRV RMSSD and weight. */
    suspend fun latestQuantities(): LatestQuantities = withContext(Dispatchers.IO) {
        val c = client ?: return@withContext LatestQuantities(null, null, null)
        val now = Instant.now()
        val weekAgo = now.minusSeconds(7 * 24 * 3600)
        val hrRecords = c.readRecords(
            ReadRecordsRequest(
                HeartRateRecord::class,
                timeRangeFilter = TimeRangeFilter.between(weekAgo, now)
            )
        ).records
        val restingHr = hrRecords.flatMap { it.samples }
            .minByOrNull { it.beatsPerMinute }?.beatsPerMinute?.toInt()
        val hrvRecords = c.readRecords(
            ReadRecordsRequest(
                HeartRateVariabilityRmssdRecord::class,
                timeRangeFilter = TimeRangeFilter.between(weekAgo, now)
            )
        ).records
        val hrv = hrvRecords.maxByOrNull { it.time }?.heartRateVariabilityMillis
        val weightRecords = c.readRecords(
            ReadRecordsRequest(
                WeightRecord::class,
                timeRangeFilter = TimeRangeFilter.between(weekAgo, now)
            )
        ).records
        val weight = weightRecords.maxByOrNull { it.time }?.weight?.inKilograms
        LatestQuantities(restingHr, hrv, weight)
    }

    /** Workouts from Health Connect in a window (type, start, end, duration). */
    suspend fun workouts(
        from: LocalDateTime,
        to: LocalDateTime
    ): List<ExerciseSessionRecord> = withContext(Dispatchers.IO) {
        val c = client ?: return@withContext emptyList()
        val request = ReadRecordsRequest(
            ExerciseSessionRecord::class,
            timeRangeFilter = TimeRangeFilter.between(from.toInstant(), to.toInstant())
        )
        c.readRecords(request).records
    }

    private fun LocalDateTime.toInstant(): Instant =
        ZonedDateTime.of(this, ZoneId.systemDefault()).toInstant()

    /** Convert a night's sleep into the app's SleepLog. */
    fun toSleepLog(morningDate: LocalDate, night: NightSleep): SleepLog =
        SleepLog(
            morningDate = morningDate,
            hours = night.hours,
            source = SleepSource.HEALTH_CONNECT
        )
}
