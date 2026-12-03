package com.cadence.app.ui.train

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.cadence.app.CadenceApplication
import com.cadence.app.engine.MuscleBudget
import com.cadence.app.model.ExerciseLibrary
import com.cadence.app.model.RideSource
import com.cadence.app.model.Sport
import com.cadence.app.model.StrengthSessionKind
import com.cadence.app.services.FitParser
import com.cadence.app.services.ZwoGenerator
import com.cadence.app.services.ZwoParser
import com.cadence.app.ui.components.CadenceCard
import com.cadence.app.ui.components.CadenceCardTitle
import com.cadence.app.ui.components.EmptyState
import com.cadence.app.ui.theme.CadenceLayout
import kotlinx.coroutines.launch
import java.time.LocalDateTime

/**
 * TrainScreen — the Train tab. One sub-tab visible at a time.
 * Sub-tabs: Cycling history (real filters), Strength logger (with an
 * always-resetting rest timer), Strength builder (dynamic, from the
 * 50-exercise library), .zwo library, .fit import, Muscle map,
 * Readiness check.
 *
 * Train mirrors Coach (previews, downloads, logging), with no
 * Regenerate or plan editing on Train; Train is also where manual
 * uploads, manual recordings, and user-built workouts live.
 */
@Composable
fun TrainScreen(app: CadenceApplication) {
    var subTab by remember { mutableStateOf("Cycling") }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val rides by app.repository.rides.collectAsState(initial = emptyList())
    val strengthSessions by app.repository.strengthSessions.collectAsState(initial = emptyList())
    var filter by remember { mutableStateOf<String?>(null) }
    var importMessage by remember { mutableStateOf<String?>(null) }
    var restTimerSeconds by remember { mutableIntStateOf(0) }
    var restTimerRunning by remember { mutableStateOf(false) }
    // Forensic detail: the selected ride's record-stream analysis.
    var selectedRideId by remember { mutableStateOf<String?>(null) }
    var selectedRideAnalysis by remember { mutableStateOf<com.cadence.app.engine.FitSessionAnalysis.SessionAnalysis?>(null) }
    var selectedRideInference by remember { mutableStateOf<com.cadence.app.engine.ChainInference.Inference?>(null) }
    var ftpWatts by remember { mutableStateOf<Int?>(null) }
    var progressionRecords by remember { mutableStateOf<List<com.cadence.app.data.ExerciseProgressionEntity>>(emptyList()) }
    androidx.compose.runtime.LaunchedEffect(Unit) {
        ftpWatts = app.preferences.ftpWatts()
        progressionRecords = app.repository.allProgressionRecords()
    }

    // The rest timer always resets when a new set starts, and ticks
    // once a second while running.
    androidx.compose.runtime.LaunchedEffect(restTimerRunning) {
        while (restTimerRunning) {
            kotlinx.coroutines.delay(1000)
            restTimerSeconds++
        }
    }

    // .fit import: pick a file, parse it, store the (possibly
    // timestamp-fixed) bytes, save the ride.
    val fitPicker = rememberLauncherForActivityResult(
        ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            try {
                val bytes = context.contentResolver.openInputStream(uri)?.readBytes()
                    ?: throw IllegalStateException("Could not read the file")
                val result = FitParser.parse(bytes)
                val fixedBytes = result.fixedData ?: bytes
                val path = app.repository.storeFitFile(fixedBytes, "ride-${System.currentTimeMillis()}.fit")
                // Power-inference chain matching (web v58): read what was
                // actually ridden from the .fit power stream — never the
                // title. FTP 233 W default when unset is never invented:
                // inference runs only with a tested FTP on file.
                var chainZone: String? = null
                var chainRung: Int? = null
                var chainSource: String? = null
                var chainNote = ""
                val ftp = ftpWatts
                if (ftp != null && ftp > 0) {
                    val power = result.samples.map { it.powerWatts ?: 0 }
                    if (power.any { it > 0 }) {
                        val inf = com.cadence.app.engine.ChainInference.inferChainFromPower(power, ftp)
                        chainZone = inf.zone?.key
                        chainRung = inf.rung.takeIf { it >= 0 }
                        chainSource = inf.source
                        chainNote = inf.note
                    }
                }
                val ride = com.cadence.app.model.Ride(
                    startDate = result.startDate ?: LocalDateTime.now(),
                    endDate = result.endDate,
                    title = "Imported ride",
                    sport = Sport.CYCLING,
                    durationSec = result.durationSec ?: 0,
                    distanceKm = result.totalDistanceKm,
                    avgPowerW = result.avgPowerWatts,
                    maxPowerW = result.maxPowerWatts,
                    normalizedPowerW = result.normalizedPowerWatts,
                    avgHRBpm = result.avgHeartRateBpm,
                    maxHRBpm = result.maxHeartRateBpm,
                    avgCadenceRpm = result.avgCadenceRpm,
                    source = RideSource.FIT_FILE,
                    timestampFixed = result.timestampFixed,
                    fitFilePath = path,
                    chainZone = chainZone, chainRung = chainRung,
                    chainSource = chainSource, chainNote = chainNote,
                    objVerdict = null
                )
                app.repository.saveRide(ride)
                importMessage = if (result.timestampFixed) {
                    "Imported — Zwift timestamp fix applied."
                } else {
                    "Imported ${result.samples.size} samples."
                }
            } catch (e: Exception) {
                importMessage = "Import failed: ${e.message}"
            }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(CadenceLayout.ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(CadenceLayout.CardSpacing)
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("Cycling", "Strength", "Builder", "Workouts", "Muscle map").forEach { tab ->
                TextButton(onClick = { subTab = tab }) {
                    Text(tab, fontWeight = if (subTab == tab) androidx.compose.ui.text.font.FontWeight.Bold else androidx.compose.ui.text.font.FontWeight.Normal)
                }
            }
        }

        when (subTab) {
            "Cycling" -> {
                CadenceCard {
                    CadenceCardTitle("Cycling history")
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TextButton(onClick = { filter = null }) { Text("All") }
                        TextButton(onClick = { filter = "fitFile" }) { Text(".fit only") }
                        TextButton(onClick = { filter = "intervalsImport" }) { Text("intervals.icu") }
                        TextButton(onClick = { filter = "manual" }) { Text("Manual") }
                    }
                    val shown = rides.filter { filter == null || it.source.rawValue == filter }
                    if (shown.isEmpty()) {
                        EmptyState("No rides yet. Import a .fit file or sync intervals.icu.")
                    } else {
                        shown.take(20).forEach { ride ->
                            Text("${ride.title} — ${ride.startDate.toLocalDate()} · ${ride.durationSec / 60} min")
                            ride.chainSource?.let { src ->
                                Text("Chain: $src${ride.chainZone?.let { " · $it" } ?: ""}${ride.chainRung?.let { " rung $it" } ?: ""}")
                                if (ride.chainNote.isNotEmpty()) Text(ride.chainNote)
                            }
                            if (ride.rpe == null) Text("No RPE logged — log one so the chain can move: only an RPE moves a rung up.")
                            TextButton(onClick = {
                                selectedRideId = if (selectedRideId == ride.id) null else ride.id
                                if (selectedRideId == ride.id) {
                                    scope.launch {
                                        val bytes = ride.fitFilePath?.let { app.repository.readFitFile(it) }
                                        if (bytes == null) {
                                            selectedRideAnalysis = null
                                            selectedRideInference = null
                                        } else {
                                            val parsed = runCatching { FitParser.parse(bytes) }.getOrNull()
                                            if (parsed != null) {
                                                val power = parsed.samples.map { it.powerWatts ?: 0 }
                                                val hr = parsed.samples.map { it.heartRateBpm ?: 0 }
                                                val cad = parsed.samples.map { it.cadenceRpm ?: 0 }
                                                val ftp = ftpWatts ?: 0
                                                selectedRideAnalysis = com.cadence.app.engine.FitSessionAnalysis.analyse(
                                                    power = power, hr = hr, cadence = cad,
                                                    ftp = ftp, durationMin = ride.durationSec / 60,
                                                    avgPowerForWork = ride.avgPowerW,
                                                    tss = ride.loadTSS
                                                )
                                                selectedRideInference = if (ftp > 0 && power.any { it > 0 }) {
                                                    com.cadence.app.engine.ChainInference.inferChainFromPower(power, ftp)
                                                } else null
                                            }
                                        }
                                    }
                                }
                            }) { Text(if (selectedRideId == ride.id) "Hide detail" else "Forensic detail") }
                            if (selectedRideId == ride.id) {
                                selectedRideAnalysis?.let { analysis ->
                                    Text("Mean-max: ${analysis.meanMax.joinToString(" · ") { "${it.durationSec}s ${it.watts ?: "—"}W" }}")
                                    if (analysis.decoupling.qualifies) {
                                        Text("Decoupling Pw:HR ${analysis.decoupling.firstPwHr} → ${analysis.decoupling.secondPwHr} (${analysis.decoupling.changePct}% change)")
                                    } else {
                                        Text(analysis.decoupling.reason)
                                    }
                                    Text("Efficiency factor (NP ÷ avg HR): ${analysis.efficiencyFactor ?: "—"}")
                                    Text("Work: ${analysis.workKj ?: "—"} kJ · TSS: ${analysis.tss ?: "—"} · NP: ${analysis.npW ?: "—"}W · avg HR: ${analysis.avgHr ?: "—"}")
                                } ?: Text("No stored .fit stream to analyse — power, HR and cadence come only from the stored file, never from aggregates.")
                                selectedRideInference?.let { inf ->
                                    Text("Chain signal: ${inf.source}${inf.zone?.let { " · ${it.key}" } ?: ""}${if (inf.rung >= 0) " · rung ${inf.rung}" else ""}")
                                    Text(inf.note)
                                    inf.verdict?.let { Text("Objective verdict: $it") }
                                }
                            }
                            if (ride.canPushToIntervals) {
                                OutlinedButton(onClick = {
                                    scope.launch {
                                        try {
                                            val athlete = app.intervalsClient.detectAthlete()
                                            val bytes = app.repository.readFitFile(ride.fitFilePath!!)
                                                ?: throw IllegalStateException("No .fit file stored")
                                            val id = app.intervalsClient.uploadFitFile(
                                                athlete.id, bytes, "${ride.title}.fit"
                                            )
                                            importMessage = "Synced to intervals.icu — activity $id"
                                        } catch (e: Exception) {
                                            importMessage = "Sync failed: ${e.message}"
                                        }
                                    }
                                }) { Text("Sync to intervals") }
                            }
                        }
                    }
                    Button(onClick = { fitPicker.launch("*/*") }) { Text("Import .fit file") }
                    importMessage?.let { Text(it) }
                }
            }
            "Strength" -> {
                CadenceCard {
                    CadenceCardTitle("Strength logger")
                    Text("Rest timer: ${restTimerSeconds}s — it always resets when you start a new set.")
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(onClick = {
                            restTimerSeconds = 0
                            restTimerRunning = true
                        }) { Text("Start rest") }
                        OutlinedButton(onClick = { restTimerRunning = false }) { Text("Stop") }
                    }
                    if (strengthSessions.isEmpty()) {
                        EmptyState("No strength sessions logged yet.")
                    } else {
                        strengthSessions.take(10).forEach { session ->
                            Text("${session.kind.rawValue} — ${session.date.toLocalDate()} · ${session.durationMin} min")
                            // Strength detail (web v56): the logged sets as
                            // logged, volume, RPE, and the record's
                            // direction/next. Load is cost-derived when the
                            // session has sets; loadEstimated only when
                            // RPE is missing AND there is no cost.
                            session.exercises.forEach { ex ->
                                Text("${ex.exerciseName}: ${ex.sets.joinToString(", ") { set -> "${set.actualReps ?: "—"} reps${set.weightKg?.let { " @ $it kg" } ?: ""}${set.rpe?.let { " RPE $it" } ?: ""}${if (!set.completed) " (incomplete)" else ""}" }}")
                                val record = progressionRecords.firstOrNull { it.exercise == ex.exerciseName }
                                record?.let {
                                    Text("Record: ${it.direction}${it.nextWeightKg?.let { w -> " → $w kg" } ?: ""}${it.nextExercise?.let { n -> " → $n" } ?: ""} · cost ${it.costKg ?: "—"} kg")
                                    if (it.note.isNotEmpty()) Text(it.note)
                                }
                            }
                            val cost = session.sessionCostKg(null)
                            Text("Volume: ${cost?.let { "$it kg" } ?: "—"} · load: ${session.loadForPMCWithCost(null).toInt()}${if (session.loadEstimated(null)) " (estimated — no RPE, no sets)" else ""}")
                            if (session.rpe == null) {
                                Text("No RPE logged — log it: only an RPE moves a rung up. Tap to backfill:")
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    (1..10).forEach { rpe ->
                                        TextButton(onClick = {
                                            scope.launch {
                                                app.repository.saveStrengthSession(session.copy(rpe = rpe))
                                                progressionRecords = app.repository.allProgressionRecords()
                                            }
                                        }) { Text("$rpe") }
                                    }
                                }
                            } else {
                                Text("RPE ${session.rpe}")
                            }
                        }
                    }
                }
            }
            "Builder" -> {
                CadenceCard {
                    CadenceCardTitle("Strength builder")
                    Text("Sessions are built each week from last week's gaps, the bike work, and your selected goals — a broad library, not a fixed rotation.")
                    val sessionA = ExerciseLibrary.buildSession(
                        kind = StrengthSessionKind.A_LEGS,
                        ownedKinds = emptySet(),
                        preset = com.cadence.app.model.EquipmentPreset.BODYWEIGHT_ONLY,
                        underTrainedFirst = listOf(
                            com.cadence.app.model.MuscleGroup.LEGS,
                            com.cadence.app.model.MuscleGroup.CORE
                        )
                    )
                    sessionA.forEach { Text("• ${it.name} (${it.muscleGroup.displayName})") }
                    val sessionB = ExerciseLibrary.buildSession(
                        kind = StrengthSessionKind.B_UPPER_CORE,
                        ownedKinds = emptySet(),
                        preset = com.cadence.app.model.EquipmentPreset.BODYWEIGHT_ONLY,
                        underTrainedFirst = listOf(
                            com.cadence.app.model.MuscleGroup.BACK_LATS,
                            com.cadence.app.model.MuscleGroup.CHEST
                        )
                    )
                    Text("Session B:")
                    sessionB.forEach { Text("• ${it.name} (${it.muscleGroup.displayName})") }
                }
            }
            "Workouts" -> {
                CadenceCard {
                    CadenceCardTitle(".zwo library")
                    val sample = ZwoGenerator.buildWeekWorkout(
                        name = "Endurance ride",
                        mainDurationSec = 3600,
                        mainPowerFraction = 0.70,
                        isQualityDay = false
                    )
                    Text("Sample: ${sample.fileName}")
                    Text("Parsed back: ${ZwoParser.parse(sample.xml)?.name ?: "—"}")
                    Text("Warmup ${ZwoGenerator.warmupDurationSec(false) / 60} min · Cooldown ${ZwoGenerator.cooldownDurationSec(false) / 60} min")
                }
            }
            "Muscle map" -> {
                CadenceCard {
                    CadenceCardTitle("Muscle map")
                    val budgets = MuscleBudget.budgets(
                        sessionsLast7Days = rides
                            .filter { !it.startDate.toLocalDate().isBefore(java.time.LocalDate.now().minusDays(7)) }
                            .mapNotNull { ride ->
                                ride.loadForPMC()?.let { MuscleBudget.SessionLoad(ride.sport, "", it) }
                            },
                        selectedSports = setOf(Sport.CYCLING, Sport.STRENGTH),
                        hoursPerWeek = 8.0,
                        experience = com.cadence.app.model.ExperienceLevel.INTERMEDIATE
                    )
                    budgets.forEach { budget ->
                        Text("${budget.group.displayName}: ${budget.usedLoad.toInt()} / ${budget.budgetLoad.toInt()} used")
                    }
                }
            }
        }
    }
}
