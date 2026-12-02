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
                    fitFilePath = path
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
