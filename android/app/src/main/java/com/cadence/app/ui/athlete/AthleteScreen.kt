package com.cadence.app.ui.athlete

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.cadence.app.CadenceApplication
import com.cadence.app.ui.components.CadenceCard
import com.cadence.app.ui.components.CadenceCardTitle
import com.cadence.app.ui.components.EmptyState
import com.cadence.app.ui.components.HeroNumber
import com.cadence.app.ui.theme.CadenceLayout

/**
 * AthleteScreen — the Athlete tab. Sub-tabs (one visible at a time):
 * Cycling progress, Strength progress, Power Skills, Awards,
 * Sleep & recovery, Activity history.
 *
 * Cycling progression and strength progression are separate — never
 * mixed, never repeated. Awards come ONLY from logged activity.
 * Power Skills wording is "Better than X% of riders your age" —
 * never the p-word ranking term.
 */
@Composable
fun AthleteScreen(app: CadenceApplication) {
    var subTab by remember { mutableStateOf("Cycling") }
    val rides by app.repository.rides.collectAsState(initial = emptyList())
    val strengthSessions by app.repository.strengthSessions.collectAsState(initial = emptyList())
    val badges by app.repository.badges.collectAsState(initial = emptyList())
    val sleepLogs by app.repository.sleepLogs.collectAsState(initial = emptyList())

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(CadenceLayout.ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(CadenceLayout.CardSpacing)
    ) {
        androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("Cycling", "Strength", "Power Skills", "Awards", "Sleep", "Activity history").forEach { tab ->
                TextButton(onClick = { subTab = tab }) { Text(tab) }
            }
        }

        when (subTab) {
            "Cycling" -> {
                CadenceCard {
                    CadenceCardTitle("Cycling progress")
                    if (rides.isEmpty()) {
                        EmptyState("No rides logged yet — progress shows here once you ride.")
                    } else {
                        val totalKm = rides.sumOf { it.distanceKm ?: 0.0 }
                        HeroNumber(value = "%.0f".format(totalKm), unit = "km total")
                        val best5min = rides.mapNotNull { it.normalizedPowerW }.maxOrNull()
                        Text("Best normalised power: ${best5min?.let { "$it W" } ?: "—"}")
                        Text("${rides.size} rides logged")
                    }
                }
                CadenceCard {
                    CadenceCardTitle("Power overview")
                    Text("FTP, 5-min / 20-min power, estimated FTP and critical power live here once rides with power are logged.")
                    EmptyState("No power data yet.")
                }
            }
            "Strength" -> {
                CadenceCard {
                    CadenceCardTitle("Strength progress")
                    if (strengthSessions.isEmpty()) {
                        EmptyState("No strength sessions logged yet.")
                    } else {
                        Text("${strengthSessions.size} sessions logged")
                        Text("Progression is RPE-based: finish at the top of the range at RPE 7 or less and the weight steps up one rack increment.")
                    }
                }
                CadenceCard {
                    CadenceCardTitle("Per-exercise progression")
                    Text("Each record is derived from logged history alone — a coach override never writes into it.")
                    if (strengthSessions.isEmpty()) {
                        EmptyState("No records yet — log a strength session and the record builds itself.")
                    } else {
                        val seen = strengthSessions.flatMap { it.exercises.map { ex -> ex.exerciseName } }.distinct()
                        seen.forEach { name ->
                            Text("• $name — see the Train tab logger for this exercise's direction, next weight and cost.")
                        }
                    }
                }
            }
            "Power Skills" -> {
                CadenceCard {
                    CadenceCardTitle("Power Skills")
                    Text("Better than riders your age — ranked by power curve, never by a made-up rank.")
                    EmptyState("Power Skills need rides with power before they can be ranked.")
                }
            }
            "Awards" -> {
                CadenceCard {
                    CadenceCardTitle("Awards")
                    val earned = badges.filter { it.earnedDate != null }
                    Text("${earned.size} of ${badges.size} earned")
                    if (earned.isEmpty()) {
                        EmptyState("No awards earned yet — awards come only from logged activity.")
                    } else {
                        earned.forEach { badge ->
                            Text("• ${badge.name} (${badge.tier.name.lowercase()})")
                        }
                    }
                    val secret = badges.filter { it.isSecret && it.earnedDate == null }
                    if (secret.isNotEmpty()) {
                        Text("${secret.size} secret achievements still hidden.")
                    }
                }
            }
            "Sleep" -> {
                CadenceCard {
                    CadenceCardTitle("Sleep & recovery")
                    if (sleepLogs.isEmpty()) {
                        EmptyState("No sleep logged yet.")
                    } else {
                        val avg = sleepLogs.map { it.hours }.average()
                        HeroNumber(value = "%.1f".format(avg), unit = "h avg sleep")
                        sleepLogs.take(7).forEach { log ->
                            Text("${log.morningDate}: ${"%.1f".format(log.hours)} h")
                        }
                    }
                }
            }
            "Activity history" -> {
                CadenceCard {
                    CadenceCardTitle("Activity history")
                    if (rides.isEmpty() && strengthSessions.isEmpty()) {
                        EmptyState("Nothing logged yet.")
                    } else {
                        rides.take(20).forEach { ride ->
                            Text("${ride.title} — ${ride.startDate.toLocalDate()} · ${ride.durationSec / 60} min · ${ride.distanceKm?.let { "%.1f km".format(it) } ?: "—"}")
                            Text("Load ${ride.loadTSS?.toInt() ?: ride.loadForPMC()?.toInt() ?: "—"}${ride.rpe?.let { " · RPE $it" } ?: " · no RPE"}")
                            ride.chainSource?.let { src ->
                                Text("Chain: $src${ride.chainZone?.let { " · $it" } ?: ""}${ride.chainRung?.let { " rung $it" } ?: ""}")
                                if (ride.chainNote.isNotEmpty()) Text(ride.chainNote)
                            }
                            // Forensic detail comes from the stored .fit
                            // record stream — open it from the Train tab's
                            // Cycling history, which re-parses the file and
                            // shows mean-max powers, Pw:HR decoupling,
                            // efficiency factor, work and TSS.
                            Text("Forensic detail (mean-max, decoupling, efficiency factor, work, TSS) is on the Train tab — Cycling history — for rides with a stored .fit file.")
                        }
                        strengthSessions.take(10).forEach { session ->
                            Text("${session.kind.rawValue} — ${session.date.toLocalDate()} · ${session.durationMin} min")
                            session.exercises.forEach { ex ->
                                Text("${ex.exerciseName}: ${ex.sets.joinToString(", ") { set -> "${set.actualReps ?: "—"} reps${set.weightKg?.let { " @ $it kg" } ?: ""}${if (!set.completed) " (incomplete)" else ""}" }}")
                            }
                            Text("Volume: ${session.sessionCostKg(null)?.let { "$it kg" } ?: "—"} · RPE ${session.rpe ?: "not logged"}")
                        }
                    }
                }
            }
        }
    }
}
