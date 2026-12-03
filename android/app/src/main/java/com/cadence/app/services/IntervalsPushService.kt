package com.cadence.app.services

import com.cadence.app.data.IntervalsPushedEventEntity
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import org.json.JSONObject
import java.time.LocalDate
import java.util.Base64

/**
 * IntervalsPushService — port of the web app's push-to-intervals
 * (fitness-tracker-v3 `server/src/actions.ts`: buildPushItems,
 * performIntervalsPush, pushHashOf, pushSlugOf, pushCleanTitle).
 *
 * Planned sessions (NOT .fit files — that push stays the per-ride,
 * manual-only rule) are posted to intervals.icu as calendar events so
 * intervals syncs them onward to the Wahoo ELEMNT and to Zwift (rolling
 * 7-day window on devices). Cycling rides carry their structured .zwo
 * content; strength sessions are plain calendar entries (name +
 * exercise list in the description — intervals has no sets/reps
 * structure). Upsert is by deterministic external_id
 * (`ftv3-<date>-<kind>-<slug>`) via the bulk endpoint with
 * upsert=true&updatePlanApplied=true, tracked in
 * intervals_pushed_events, so re-pushing the same week updates in place
 * and never duplicates — a plan change re-pushes as an update.
 *
 * Bulk upsert first; if the bulk call fails, fall back to one POST per
 * event so a single bad event can't block the rest, and every failure
 * is reported per event — never a silent success.
 *
 * NEVER pushes .fit files. NEVER pushes the Nov 1 Zwift .fit.
 */
class IntervalsPushService(
    private val credentialStore: SecureCredentialStore,
    private val http: OkHttpClient = OkHttpClient()
) {
    /** The event endpoints live in [IntervalsClient]; this service owns the week-building, hashing and tracking around them. */
    private val intervals = IntervalsClient(credentialStore, http)
    companion object {
        const val BASE_URL = "https://intervals.icu/api/v1/"
        const val NOT_CONNECTED_MSG = "intervals.icu isn't connected — add your API key in Connected Apps first."

        /** Deterministic external_id, exactly as the web app builds it. */
        fun externalId(date: LocalDate, kind: String, title: String): String =
            "ftv3-$date-$kind-${slugOf(title)}"

        fun slugOf(title: String): String =
            title.lowercase()
                .replace(Regex("^(mon|tue|wed|thu|fri|sat|sun)\\s*·\\s*"), "")
                .replace(Regex("[^a-z0-9]+"), "-")
                .trim('-')
                .take(48)
                .ifEmpty { "session" }

        fun cleanTitle(title: String): String =
            title.replace(Regex("^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)\\s*·\\s*"), "").trim().ifEmpty { title }

        /** The web app's FNV-style content hash (pushHashOf). */
        fun pushHashOf(text: String): String {
            var h1 = 0xdeadbeef.toInt()
            var h2 = 0x41c6ce57.toInt()
            for (ch in text) {
                val c = ch.code
                h1 = (h1 xor c) * 2654435761.toInt()
                h2 = (h2 xor c) * 1597334677.toInt()
            }
            h1 = (h1 xor (h1 ushr 16)) * 2246822507.toInt() xor (h2 xor (h2 ushr 13)) * 3266489909.toInt()
            h2 = (h2 xor (h2 ushr 16)) * 2246822507.toInt() xor (h1 xor (h1 ushr 13)) * 3266489909.toInt()
            val s1 = (h2.toLong() and 0xFFFFFFFFL).toString(16).padStart(8, '0')
            val s2 = (h1.toLong() and 0xFFFFFFFFL).toString(16).padStart(8, '0')
            return s1 + s2
        }

        /**
         * Build structured .zwo content for a planned cycling session whose
         * title names a chain rung (e.g. "Sweet spot 2×10", "VO2 30/30s") —
         * warmup, the rung's intervals at its default %FTP, cooldown.
         * Endurance titles build a steady-state .zwo at 65% FTP for the
         * rung duration. Returns null when the title names no rung or no
         * tested FTP is on file: the ride then pushes as a plain calendar
         * entry, never with invented structure.
         */
        fun zwoForPlannedRide(title: String, durationMin: Int, ftpWatts: Int?): String? {
            if (ftpWatts == null || ftpWatts <= 0) return null
            val zone = com.cadence.app.engine.RpeProgressionEngine.zoneOfSpecName(title) ?: return null
            val chain = com.cadence.app.engine.RpeProgressionEngine.CYCLING_CHAINS[zone] ?: return null
            val rungIdx = if (zone == com.cadence.app.engine.RpeProgressionEngine.CycZone.ENDURANCE)
                com.cadence.app.engine.RpeProgressionEngine.enduranceRungForDuration(durationMin)
            else
                com.cadence.app.engine.RpeProgressionEngine.rungForRideTitle(zone, title)
            if (rungIdx < 0) return null
            val rung = chain.rungs[rungIdx]
            val isQuality = zone != com.cadence.app.engine.RpeProgressionEngine.CycZone.ENDURANCE
            val segments = mutableListOf<ZwoGenerator.ZwoSegment>()
            segments.add(ZwoGenerator.ZwoSegment(ZwoGenerator.SegmentKind.WARMUP, ZwoGenerator.warmupDurationSec(isQuality), powerLow = 0.45, powerHigh = 0.65))
            if (zone == com.cadence.app.engine.RpeProgressionEngine.CycZone.ENDURANCE) {
                segments.add(ZwoGenerator.ZwoSegment(ZwoGenerator.SegmentKind.STEADY_STATE, (rung.durMin ?: durationMin) * 60, power = 0.65))
            } else {
                val reps = rung.reps ?: 1
                val repSec = rung.repSec ?: 300
                segments.add(
                    ZwoGenerator.ZwoSegment(
                        ZwoGenerator.SegmentKind.INTERVALS,
                        reps * (repSec + 300), repeat = reps,
                        onDurationSec = repSec, offDurationSec = 300,
                        onPower = rung.defaultPct ?: 0.90, offPower = 0.55
                    )
                )
            }
            segments.add(ZwoGenerator.ZwoSegment(ZwoGenerator.SegmentKind.COOLDOWN, ZwoGenerator.cooldownDurationSec(isQuality), powerLow = 0.65, powerHigh = 0.40))
            val workout = ZwoGenerator.ZwoWorkout(
                name = title,
                description = "Cadence planned session — ${chain.zoneLabel} ${rung.label}",
                segments = segments
            )
            return ZwoGenerator.build(workout).xml
        }
    }

    data class PushItemInput(
        val date: LocalDate,
        val kind: String, // "ride" | "strength"
        val title: String,
        val description: String = "",
        val zwoText: String? = null, // cycling only
        val strengthLines: List<String> = emptyList() // strength only
    )

    data class PushEventResult(
        val date: LocalDate, val kind: String, val name: String,
        val intervalsEventId: String?, val externalId: String,
        val status: String, val error: String
    )

    data class PushResult(
        val ok: Boolean, val monday: LocalDate, val message: String,
        val created: Int, val updated: Int, val unchanged: Int, val failed: Int,
        val events: List<PushEventResult>
    )

    private fun authHeader(): String {
        val key = credentialStore.read(IntervalsClient.SERVICE, IntervalsClient.ACCOUNT)
            ?: throw IntervalsClient.IntervalsError.NoApiKey()
        val encoded = Base64.getEncoder().encodeToString("API_KEY:$key".toByteArray(Charsets.UTF_8))
        return "Basic $encoded"
    }

    private fun athleteId(): Int {
        // Athlete 0 = key owner; the stored athlete id is read from the
        // same credential store entry the pull sync uses when present.
        return credentialStore.read(IntervalsClient.SERVICE, "athleteId")?.toIntOrNull() ?: 0
    }

    /** Build the intervals event payloads for one planned week. */
    fun buildPayloads(monday: LocalDate, items: List<PushItemInput>): List<JSONObject> =
        items.map { item ->
            val clean = cleanTitle(item.title)
            val externalId = externalId(item.date, item.kind, item.title)
            val payload = JSONObject()
            payload.put("external_id", externalId)
            payload.put("category", "WORKOUT")
            payload.put("start_date_local", "${item.date}T00:00:00")
            payload.put("end_date_local", "${item.date}T00:00:00")
            payload.put("name", clean)
            if (item.kind == "ride") {
                payload.put("description", item.description)
                payload.put("type", if (item.zwoText != null) "VirtualRide" else "Ride")
                if (item.zwoText != null) {
                    payload.put("indoor", true)
                    payload.put("file_contents", item.zwoText)
                }
            } else {
                val lines = (item.strengthLines + listOfNotNull(item.description.takeIf { it.isNotEmpty() }))
                payload.put("description", lines.joinToString("\n"))
                payload.put("type", "WeightTraining")
            }
            payload
        }

    fun contentHash(payload: JSONObject): String = pushHashOf(payload.toString())

    /**
     * Push one planned week. [existing] are the tracked rows for this
     * Monday (from intervals_pushed_events); returns the result plus the
     * rows to upsert back into the table — the caller persists them.
     */
    suspend fun pushWeek(
        monday: LocalDate,
        items: List<PushItemInput>,
        existing: List<IntervalsPushedEventEntity>
    ): Pair<PushResult, List<IntervalsPushedEventEntity>> = withContext(Dispatchers.IO) {
        try {
            authHeader() // connectivity check: throws NoApiKey when intervals isn't connected
        } catch (e: IntervalsClient.IntervalsError.NoApiKey) {
            return@withContext PushResult(false, monday, NOT_CONNECTED_MSG, 0, 0, 0, 0, emptyList()) to emptyList()
        }
        if (items.isEmpty()) {
            return@withContext PushResult(false, monday, "No sessions are planned for that week yet — nothing to push.", 0, 0, 0, 0, emptyList()) to emptyList()
        }
        val athlete = athleteId()
        val payloads = buildPayloads(monday, items)
        val existingByExt = existing.associateBy { it.externalId }
        val returnedByExt = mutableMapOf<String, String>()
        val errorByExt = mutableMapOf<String, String>()
        var bulkOk = false
        try {
            returnedByExt.putAll(intervals.postEventsBulk(athlete, payloads))
            bulkOk = true
        } catch (e: IntervalsClient.IntervalsError.RequestFailed) {
            for (p in payloads) errorByExt[p.optString("external_id")] = "intervals bulk push failed (HTTP ${e.statusCode})"
        } catch (_: Exception) {
            for (p in payloads) errorByExt[p.optString("external_id")] = "Couldn't reach intervals.icu — the push will need a retry."
        }
        if (!bulkOk) {
            for (p in payloads) {
                val ext = p.optString("external_id")
                try {
                    val id = intervals.postEvent(athlete, p)
                    errorByExt.remove(ext)
                    if (!id.isNullOrEmpty()) returnedByExt[ext] = id
                } catch (e: IntervalsClient.IntervalsError.RequestFailed) {
                    errorByExt[ext] = "intervals push failed (HTTP ${e.statusCode})"
                } catch (_: Exception) {
                    errorByExt[ext] = "Couldn't reach intervals.icu — the push will need a retry."
                }
            }
        }
        var created = 0; var updated = 0; var unchanged = 0; var failed = 0
        val events = mutableListOf<PushEventResult>()
        val rowsOut = mutableListOf<IntervalsPushedEventEntity>()
        val nowMs = System.currentTimeMillis()
        for ((item, payload) in items.zip(payloads)) {
            val ext = payload.optString("external_id")
            val clean = cleanTitle(item.title)
            val err = errorByExt[ext]
            val prev = existingByExt[ext]
            if (err != null) {
                failed += 1
                events.add(PushEventResult(item.date, item.kind, clean, prev?.intervalsEventId, ext, "failed", err))
                continue
            }
            val intervalsId = returnedByExt[ext] ?: prev?.intervalsEventId
            val hash = contentHash(payload)
            val status: String
            when {
                prev == null -> { created += 1; status = "pushed" }
                prev.contentHash != hash -> { updated += 1; status = "updated" }
                else -> { unchanged += 1; status = "pushed" }
            }
            events.add(PushEventResult(item.date, item.kind, clean, intervalsId, ext, if (prev != null && prev.contentHash != hash) "updated" else "pushed", ""))
            rowsOut.add(
                IntervalsPushedEventEntity(
                    id = prev?.id ?: "push-$ext",
                    mondayEpochDay = monday.toEpochDay(),
                    plannedDateEpochDay = item.date.toEpochDay(),
                    kind = item.kind, title = clean, externalId = ext,
                    intervalsEventId = intervalsId, contentHash = hash,
                    status = status, error = "", lastPushedAtEpochMs = nowMs
                )
            )
        }
        val summary = when {
            failed > 0 -> "Pushed ${created + updated + unchanged} of ${items.size} sessions for the week of $monday — $failed failed. Check the list below and push again to retry the failed ones."
            created > 0 && updated == 0 && unchanged == 0 -> "Pushed $created new session${if (created == 1) "" else "s"} to intervals.icu for the week of $monday. intervals will sync the rides on to Zwift and your Wahoo in its rolling 7-day window."
            updated > 0 -> "Updated $updated session${if (updated == 1) "" else "s"} on intervals.icu for the week of $monday${if (created > 0) " and pushed $created new" else ""}${if (unchanged > 0) " — $unchanged unchanged" else ""}. No duplicates were created."
            else -> "That week is already on intervals.icu — $unchanged session${if (unchanged == 1) "" else "s"} unchanged, no duplicates created."
        }
        PushResult(failed == 0, monday, summary, created, updated, unchanged, failed, events) to rowsOut
    }

    /** Read back the week's events from intervals.icu, for verification. Never invents events. */
    suspend fun readWeekEvents(monday: LocalDate): Pair<Boolean, List<JSONObject>> = withContext(Dispatchers.IO) {
        return@withContext try {
            true to intervals.readWeekEvents(athleteId(), monday)
        } catch (_: IntervalsClient.IntervalsError.NoApiKey) {
            false to emptyList()
        } catch (_: Exception) {
            false to emptyList()
        }
    }

    /** Delete one pushed event from intervals.icu by its intervals event id. Only events this app pushed are ever deleted. */
    suspend fun deletePushedEvent(intervalsEventId: String): Boolean = withContext(Dispatchers.IO) {
        return@withContext try {
            intervals.deleteEvent(athleteId(), intervalsEventId)
        } catch (_: Exception) {
            false
        }
    }

    /** True when the week's live plan differs from the last push (a session is missing or its content changed). */
    fun needsPush(items: List<PushItemInput>, existing: List<IntervalsPushedEventEntity>): Boolean {
        if (items.isEmpty()) return false
        val byExt = existing.associateBy { it.externalId }
        if (items.size != existing.size) return true
        val payloads = buildPayloads(items.first().date.let { it.minusDays(it.dayOfWeek.value - 1L) }, items)
        return payloads.any { p ->
            val ext = p.optString("external_id")
            val prev = byExt[ext]
            prev == null || prev.contentHash != contentHash(p)
        }
    }
}
