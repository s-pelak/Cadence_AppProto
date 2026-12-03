package com.cadence.app.services

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Base64

/**
 * IntervalsClient — hand-port of Swift `Cadence/Services/IntervalsClient.swift`.
 *
 * intervals.icu API over HTTP Basic auth with "API_KEY:<key>" as the
 * username and the API key as the password. The key is entered ONCE in
 * the app's Connected Apps card and stored in EncryptedSharedPreferences
 * via [SecureCredentialStore] — never in code, never in a vault lookup.
 *
 * Sync is PULL-only by default. The ONLY push in the entire app is the
 * user-tapped "Sync to intervals" button on a manually-added .fit ride,
 * AFTER the Zwift timestamp check/fix step. Never called automatically.
 */
class IntervalsClient(
    private val credentialStore: SecureCredentialStore,
    private val http: OkHttpClient = OkHttpClient()
) {
    companion object {
        const val BASE_URL = "https://intervals.icu/api/v1/"
        const val SERVICE = "com.cadence.intervals"
        const val ACCOUNT = "apiKey"
    }

    sealed class IntervalsError(message: String) : Exception(message) {
        class Unauthorized : IntervalsError("intervals.icu rejected the API key")
        class RequestFailed(val statusCode: Int) : IntervalsError("intervals.icu request failed ($statusCode)")
        class DecodingFailed : IntervalsError("Could not read the intervals.icu response")
        class UploadFailed(val statusCode: Int) : IntervalsError("intervals.icu upload failed ($statusCode)")
        class NoApiKey : IntervalsError("No intervals.icu API key saved")
    }

    data class IntervalsAthlete(val id: Int, val name: String?)

    data class IntervalsActivitySummary(
        val id: String,
        val startDate: LocalDateTime?,
        val name: String?,
        val type: String?,
        val distanceM: Double?,
        val movingTimeSec: Int?,
        val averagePowerW: Int?,
        val maxPowerW: Int?,
        val normalizedPowerW: Int?,
        val averageHrBpm: Int?,
        val maxHrBpm: Int?,
        val averageCadenceRpm: Int?,
        val load: Double?,
        val perceivedExertion: Int?
    )

    /** Save the API key the user entered in Connected Apps. */
    fun connect(apiKey: String) {
        credentialStore.save(SERVICE, ACCOUNT, apiKey)
    }

    fun disconnect() {
        credentialStore.delete(SERVICE, ACCOUNT)
    }

    /** Last 4 characters of the saved key, for the "connected as …" label. Never the full key. */
    fun keyLast4(): String? =
        credentialStore.read(SERVICE, ACCOUNT)?.takeLast(4)

    private fun apiKey(): String =
        credentialStore.read(SERVICE, ACCOUNT) ?: throw IntervalsError.NoApiKey()

    private fun authorizedRequest(path: String): Request {
        val key = apiKey()
        val credentials = "API_KEY:$key"
        val encoded = Base64.getEncoder().encodeToString(credentials.toByteArray(Charsets.UTF_8))
        return Request.Builder()
            .url(BASE_URL + path)
            .header("Authorization", "Basic $encoded")
            .build()
    }

    /** Detects the athlete ID from the key: athlete 0 = key owner. */
    suspend fun detectAthlete(): IntervalsAthlete = withContext(Dispatchers.IO) {
        val request = authorizedRequest("athlete/0")
        http.newCall(request).execute().use { response ->
            when (response.code) {
                200 -> Unit
                401, 403 -> throw IntervalsError.Unauthorized()
                else -> throw IntervalsError.RequestFailed(response.code)
            }
            val body = response.body?.string() ?: throw IntervalsError.DecodingFailed()
            val json = JSONObject(body)
            IntervalsAthlete(
                id = json.optInt("id"),
                name = json.optString("name").takeIf { it.isNotEmpty() }
            )
        }
    }

    /** Fetches recent activities for the connected athlete. Dedupe by activity ID on import; re-import imports 0 new rides. */
    suspend fun fetchActivities(
        athleteId: Int,
        oldest: LocalDateTime,
        newest: LocalDateTime
    ): List<IntervalsActivitySummary> = withContext(Dispatchers.IO) {
        val formatter = DateTimeFormatter.ISO_OFFSET_DATE_TIME
        val oldestStr = oldest.atZone(java.time.ZoneId.systemDefault()).format(formatter)
        val newestStr = newest.atZone(java.time.ZoneId.systemDefault()).format(formatter)
        val path = "athlete/$athleteId/activities?oldest=$oldestStr&newest=$newestStr"
        val request = authorizedRequest(path)
        http.newCall(request).execute().use { response ->
            when (response.code) {
                200 -> Unit
                401, 403 -> throw IntervalsError.Unauthorized()
                else -> throw IntervalsError.RequestFailed(response.code)
            }
            val body = response.body?.string() ?: throw IntervalsError.DecodingFailed()
            val array = JSONArray(body)
            (0 until array.length()).map { i ->
                val json = array.getJSONObject(i)
                IntervalsActivitySummary(
                    id = json.optString("id"),
                    startDate = json.optString("start_date_local").takeIf { it.isNotEmpty() }
                        ?.let { runCatching { LocalDateTime.parse(it, DateTimeFormatter.ISO_LOCAL_DATE_TIME) }.getOrNull() },
                    name = json.optString("name").takeIf { it.isNotEmpty() },
                    type = json.optString("type").takeIf { it.isNotEmpty() },
                    distanceM = json.optDouble("distance").takeIf { !it.isNaN() },
                    movingTimeSec = json.optInt("moving_time").takeIf { it != 0 },
                    averagePowerW = json.optInt("average_watts").takeIf { it != 0 },
                    maxPowerW = json.optInt("max_watts").takeIf { it != 0 },
                    normalizedPowerW = json.optInt("weighted_average_watts").takeIf { it != 0 },
                    averageHrBpm = json.optInt("average_heartrate").takeIf { it != 0 },
                    maxHrBpm = json.optInt("max_heartrate").takeIf { it != 0 },
                    averageCadenceRpm = json.optInt("average_cadence").takeIf { it != 0 },
                    load = json.optDouble("icu_training_load").takeIf { !it.isNaN() },
                    perceivedExertion = json.optInt("perceived_exertion").takeIf { it != 0 }
                )
            }
        }
    }

    /**
     * Uploads one .fit file to intervals.icu. Call ONLY from the
     * user-tapped "Sync to intervals" button on a manually-added .fit
     * ride, AFTER the Zwift timestamp check/fix step. Returns the
     * resulting activity ID so the app can confirm back to the user.
     * Never called automatically.
     */
    suspend fun uploadFitFile(athleteId: Int, fitData: ByteArray, fileName: String): String =
        withContext(Dispatchers.IO) {
            val key = apiKey()
            val credentials = "API_KEY:$key"
            val encoded = Base64.getEncoder().encodeToString(credentials.toByteArray(Charsets.UTF_8))
            val url = "${BASE_URL}athlete/$athleteId/activities?name=" +
                java.net.URLEncoder.encode(fileName, "UTF-8")
            val request = Request.Builder()
                .url(url)
                .header("Authorization", "Basic $encoded")
                .header("Content-Type", "application/octet-stream")
                .post(fitData.toRequestBody("application/octet-stream".toMediaType()))
                .build()
            http.newCall(request).execute().use { response ->
                if (response.code !in 200..299) throw IntervalsError.UploadFailed(response.code)
                val body = response.body?.string().orEmpty()
                val id = runCatching { JSONObject(body).optString("id") }.getOrNull()
                    ?.takeIf { it.isNotEmpty() }
                    ?: body.trim().takeIf { it.isNotEmpty() }
                    ?: throw IntervalsError.DecodingFailed()
                id
            }
        }

    // MARK: - Planned-week push (web v59)
    //
    // Planned sessions ONLY — never .fit files. Bulk upsert first
    // (?upsert=true&updatePlanApplied=true); the push service falls back
    // to one POST per event when the bulk call fails.

    /** Bulk upsert of planned events. Returns external_id -> intervals event id for the events the server echoed back. */
    suspend fun postEventsBulk(athleteId: Int, payloads: List<JSONObject>): Map<String, String> =
        withContext(Dispatchers.IO) {
            val key = apiKey()
            val encoded = Base64.getEncoder().encodeToString("API_KEY:$key".toByteArray(Charsets.UTF_8))
            val request = Request.Builder()
                .url("${BASE_URL}athlete/$athleteId/events/bulk?upsert=true&updatePlanApplied=true")
                .header("Authorization", "Basic $encoded")
                .header("Content-Type", "application/json")
                .header("Accept", "application/json")
                .post(JSONArray(payloads).toString().toRequestBody("application/json".toMediaType()))
                .build()
            http.newCall(request).execute().use { response ->
                if (!response.isSuccessful) throw IntervalsError.RequestFailed(response.code)
                val out = mutableMapOf<String, String>()
                runCatching {
                    val arr = JSONArray(response.body?.string().orEmpty())
                    for (i in 0 until arr.length()) {
                        val ev = arr.getJSONObject(i)
                        val ext = ev.optString("external_id")
                        val id = ev.optString("id")
                        if (ext.isNotEmpty() && id.isNotEmpty()) out[ext] = id
                    }
                }
                out
            }
        }

    /** Single-event upsert. Returns the intervals event id when the server echoes one. */
    suspend fun postEvent(athleteId: Int, payload: JSONObject): String? =
        withContext(Dispatchers.IO) {
            val key = apiKey()
            val encoded = Base64.getEncoder().encodeToString("API_KEY:$key".toByteArray(Charsets.UTF_8))
            val request = Request.Builder()
                .url("${BASE_URL}athlete/$athleteId/events?upsert=true&updatePlanApplied=true")
                .header("Authorization", "Basic $encoded")
                .header("Content-Type", "application/json")
                .header("Accept", "application/json")
                .post(payload.toString().toRequestBody("application/json".toMediaType()))
                .build()
            http.newCall(request).execute().use { response ->
                if (!response.isSuccessful) throw IntervalsError.RequestFailed(response.code)
                runCatching { JSONObject(response.body?.string().orEmpty()).optString("id") }.getOrNull()
                    ?.takeIf { it.isNotEmpty() }
            }
        }

    /** Read back the week's calendar events, for verification. Never invents events. */
    suspend fun readWeekEvents(athleteId: Int, monday: java.time.LocalDate): List<JSONObject> =
        withContext(Dispatchers.IO) {
            val request = authorizedRequest(
                "athlete/$athleteId/events?oldest=$monday&newest=${monday.plusDays(6)}"
            )
            http.newCall(request).execute().use { response ->
                if (!response.isSuccessful) throw IntervalsError.RequestFailed(response.code)
                val arr = JSONArray(response.body?.string().orEmpty())
                (0 until arr.length()).map { arr.getJSONObject(it) }
            }
        }

    /** Delete one pushed event by its intervals event id. Only events this app pushed are ever deleted. */
    suspend fun deleteEvent(athleteId: Int, intervalsEventId: String): Boolean =
        withContext(Dispatchers.IO) {
            val key = apiKey()
            val encoded = Base64.getEncoder().encodeToString("API_KEY:$key".toByteArray(Charsets.UTF_8))
            val request = Request.Builder()
                .url("${BASE_URL}athlete/$athleteId/events/$intervalsEventId")
                .header("Authorization", "Basic $encoded")
                .delete()
                .build()
            runCatching { http.newCall(request).execute().use { it.isSuccessful } }.getOrDefault(false)
        }
}
