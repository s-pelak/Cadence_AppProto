package com.cadence.app.services

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId

/**
 * DexcomShareClient — hand-port of Swift
 * `Cadence/Services/DexcomShareClient.swift`.
 *
 * Dexcom Share API (unofficial, same endpoints as iOS):
 * - POST General/LoginPublisherAccountById {accountName, password,
 *   applicationId} -> sessionId (quoted string)
 * - POST Publisher/ReadPublisherLatestGlucoseValues
 *   {sessionId, minutes, maxCount} -> [{WT: "/Date(ms)/", Value, Trend}]
 *
 * The login is entered ONCE in the app's Dexcom card and verified
 * against Dexcom Share on save. Credentials live in
 * [SecureCredentialStore] (EncryptedSharedPreferences) — NEVER read
 * from any secure vault / credential store, NEVER in code. Glucose
 * from Share is 5-minute readings for the last 24h only; the app
 * polls and stores them locally.
 *
 * The Dexcom applicationId below is the same public Share client id
 * the iOS app uses (d89443d2-327c-4a6f-89e5-496bbb0317db). It is a
 * client identifier, not a user credential.
 */
class DexcomShareClient(
    private val credentialStore: SecureCredentialStore,
    private val http: OkHttpClient = OkHttpClient()
) {
    companion object {
        const val BASE_URL = "https://share2.dexcom.com/ShareWebServices/Services/"
        const val APPLICATION_ID = "d89443d2-327c-4a6f-89e5-496bbb0317db"
        const val SERVICE = "com.cadence.dexcom-share"
        const val ACCOUNT_USERNAME = "username"
        const val ACCOUNT_PASSWORD = "password"
    }

    sealed class DexcomError(message: String) : Exception(message) {
        class LoginFailed(val statusCode: Int) : DexcomError("Dexcom Share login failed ($statusCode)")
        class FetchFailed(val statusCode: Int) : DexcomError("Dexcom Share fetch failed ($statusCode)")
        class DecodingFailed : DexcomError("Could not read the Dexcom Share response")
        class NoCredentials : DexcomError("No Dexcom Share login saved — enter it in the Dexcom card")
    }

    data class DexcomGlucoseValue(
        val timestamp: LocalDateTime,
        val valueMgDl: Double,
        val trend: String?
    )

    /** Save the login the user entered in the Dexcom card. Verifying it against Dexcom Share is the caller's job (call [fetchLatestGlucoseValues] right after save). */
    fun storeCredentials(username: String, password: String) {
        credentialStore.save(SERVICE, ACCOUNT_USERNAME, username)
        credentialStore.save(SERVICE, ACCOUNT_PASSWORD, password)
    }

    fun disconnect() {
        credentialStore.delete(SERVICE, ACCOUNT_USERNAME)
        credentialStore.delete(SERVICE, ACCOUNT_PASSWORD)
    }

    fun isConnected(): Boolean =
        credentialStore.has(SERVICE, ACCOUNT_USERNAME) &&
            credentialStore.has(SERVICE, ACCOUNT_PASSWORD)

    /** Last 24h of 5-minute readings (max 288). */
    suspend fun fetchLatestGlucoseValues(): List<DexcomGlucoseValue> {
        val username = credentialStore.read(SERVICE, ACCOUNT_USERNAME)
            ?: throw DexcomError.NoCredentials()
        val password = credentialStore.read(SERVICE, ACCOUNT_PASSWORD)
            ?: throw DexcomError.NoCredentials()
        val sessionId = login(username, password)
        return readLatest(sessionId, minutes = 1440, maxCount = 288)
    }

    private suspend fun login(username: String, password: String): String =
        withContext(Dispatchers.IO) {
            val body = JSONObject().apply {
                put("accountName", username)
                put("password", password)
                put("applicationId", APPLICATION_ID)
            }
            val request = Request.Builder()
                .url(BASE_URL + "General/LoginPublisherAccountById")
                .header("Content-Type", "application/json")
                .header("Accept", "application/json")
                .post(body.toString().toRequestBody("application/json".toMediaType()))
                .build()
            http.newCall(request).execute().use { response ->
                if (response.code !in 200..299) throw DexcomError.LoginFailed(response.code)
                val sessionId = response.body?.string().orEmpty()
                    .trim().trim('"', ' ', '\n')
                if (sessionId.isEmpty()) throw DexcomError.DecodingFailed()
                sessionId
            }
        }

    private suspend fun readLatest(sessionId: String, minutes: Int, maxCount: Int): List<DexcomGlucoseValue> =
        withContext(Dispatchers.IO) {
            val body = JSONObject().apply {
                put("sessionId", sessionId)
                put("minutes", minutes)
                put("maxCount", maxCount)
            }
            val request = Request.Builder()
                .url(BASE_URL + "Publisher/ReadPublisherLatestGlucoseValues")
                .header("Content-Type", "application/json")
                .header("Accept", "application/json")
                .post(body.toString().toRequestBody("application/json".toMediaType()))
                .build()
            http.newCall(request).execute().use { response ->
                if (response.code !in 200..299) throw DexcomError.FetchFailed(response.code)
                val raw = response.body?.string() ?: throw DexcomError.DecodingFailed()
                val entries = JSONArray(raw)
                val values = mutableListOf<DexcomGlucoseValue>()
                for (i in 0 until entries.length()) {
                    val entry = entries.getJSONObject(i)
                    // "/Date(1735689600000)/" -> milliseconds since epoch.
                    val digits = entry.optString("WT").filter { it.isDigit() }
                    val millis = digits.toDoubleOrNull() ?: continue
                    values.add(
                        DexcomGlucoseValue(
                            timestamp = LocalDateTime.ofInstant(
                                Instant.ofEpochMilli(millis.toLong()), ZoneId.systemDefault()
                            ),
                            valueMgDl = entry.optDouble("Value"),
                            trend = entry.optString("Trend").takeIf { it.isNotEmpty() }
                        )
                    )
                }
                values.sortedBy { it.timestamp }
            }
        }
}
