package com.cadence.app.services

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.cadence.app.CadenceApplication
import java.time.LocalDateTime
import java.util.concurrent.TimeUnit

/**
 * NightlySyncWorker — the ~12:05am sync (Dexcom + Health Connect +
 * intervals.icu pull) plus the morning sync, via WorkManager.
 *
 * Honest note on background execution: WorkManager cannot guarantee
 * an exact 12:05am run. Doze, battery optimisation and manufacturer
 * power management can defer it; the worker runs as soon as the system
 * allows after the scheduled time. The morning sync — triggered when
 * the app opens — is the reliable backstop, and Debug shows the last
 * run time per source so a deferred run is visible, not silent.
 * A unique periodic work name keeps exactly one schedule alive.
 */
class NightlySyncWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        val app = applicationContext as CadenceApplication
        return try {
            app.nightlySync.run(now = LocalDateTime.now())
            Result.success()
        } catch (e: Exception) {
            // Retry once on transient failure; persistent failures are
            // recorded by the sync itself and shown in Debug.
            if (runAttemptCount < 2) Result.retry() else Result.failure()
        }
    }

    companion object {
        const val UNIQUE_WORK_NAME = "cadence-nightly-sync"
        /** Approximate nightly window: WorkManager flexes within the day; exact 12:05am is not guaranteed — see the note above. */
        const val REPEAT_HOURS = 24L

        fun schedule(context: Context) {
            val request = PeriodicWorkRequestBuilder<NightlySyncWorker>(
                REPEAT_HOURS, TimeUnit.HOURS
            ).build()
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                UNIQUE_WORK_NAME,
                ExistingPeriodicWorkPolicy.KEEP,
                request
            )
        }
    }
}
