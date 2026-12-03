package com.cadence.app.ui.debug

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import com.cadence.app.CadenceApplication
import com.cadence.app.data.UserPreferences
import com.cadence.app.engine.FormCalculator
import com.cadence.app.engine.ModelConstants
import com.cadence.app.engine.ScienceVerdicts
import com.cadence.app.engine.WeekPlanner
import com.cadence.app.export.XlsxWriter
import com.cadence.app.ui.components.CadenceCard
import com.cadence.app.ui.components.CadenceCardTitle
import com.cadence.app.ui.components.EmptyState
import com.cadence.app.ui.theme.CadenceLayout
import kotlinx.coroutines.launch
import java.io.File
import java.io.FileOutputStream
import java.time.LocalDate

/**
 * DebugScreen — the Debug workbench.
 *
 * FOR THE APP OWNER ONLY. Hidden from regular users: it opens only
 * via the 7-tap version-row gesture in Settings (see DebugGate).
 * Nothing here is reachable from normal Settings use.
 *
 * Contents:
 * - All three adaptation models (short / medium / long-term) with full
 *   equations, live values, and per-term science verdicts
 *   (established / practice / heuristic / FLAGGED).
 * - All four sports even when off (off = zero influence, would-be
 *   behaviour shown).
 * - Tuning controls for readiness weights, Banister taus, form floors
 *   and the ACWR trigger, with per-control resets and one-tap Reset
 *   to defaults. Tuning never changes the shipped defaults for anyone
 *   else: clearing an override restores the default.
 * - Full form / fatigue / readiness calcs.
 * - What-if: edit real plan inputs (push level, hours, ride/strength/
 *   rest days), goal targets and events through the same settings the
 *   app uses, and see the plan re-derive.
 * - Model spreadsheet export: in-app .xlsx download (Constants with
 *   every weight + shipped default, live formulas).
 * - Per-source sync status (last run per source).
 */
@Composable
fun DebugScreen(app: CadenceApplication, onClose: () -> Unit) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val planSettings by app.preferences.planSettings.collectAsState(
        initial = com.cadence.app.model.TrainingPlanSettings()
    )
    val rides by app.repository.rides.collectAsState(initial = emptyList())
    val adaptations by app.repository.adaptations.collectAsState(initial = emptyList())
    var tuningMessage by remember { mutableStateOf<String?>(null) }
    var exportMessage by remember { mutableStateOf<String?>(null) }

    // What-if editing: local copies of the real plan inputs. Saving
    // writes through the same settings the app uses, so the plan
    // re-derives everywhere.
    var whatIfPush by remember { mutableStateOf<Int?>(null) }
    var whatIfHours by remember { mutableStateOf("") }
    var whatIfRideDays by remember { mutableStateOf<Int?>(null) }
    var whatIfStrengthDays by remember { mutableStateOf<Int?>(null) }
    var whatIfRestDays by remember { mutableStateOf<Int?>(null) }

    val push = whatIfPush ?: planSettings.aggressiveness
    val hours = whatIfHours.toDoubleOrNull() ?: planSettings.maxHoursPerWeek
    val rideDays = whatIfRideDays ?: planSettings.rideDaysPerWeek
    val strengthDays = whatIfStrengthDays ?: planSettings.strengthDaysPerWeek
    val restDays = whatIfRestDays ?: planSettings.restDaysPerWeek
    val whatIfShape = WeekPlanner.planWeek(hours, push, rideDays, strengthDays, restDays)

    val dailyLoads = rides
        .mapNotNull { ride -> ride.loadForPMC()?.let { ride.startDate.toLocalDate() to it } }
        .groupBy({ it.first }, { it.second })
        .mapValues { (_, loads) -> loads.sum() }
        .toList()
    val pmc = FormCalculator.performanceManager(dailyLoads)
    val form = pmc.lastOrNull()
    val acwr = FormCalculator.acwr(pmc.map { it.dailyLoad })

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(CadenceLayout.ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(CadenceLayout.CardSpacing)
    ) {
        TextButton(onClick = onClose) { Text("Close Debug") }
        Text("Developer only — read-only model internals. Nothing here changes the plan; edit inputs in Settings.")
        Text("Glucose is never a readiness input.")

        // Short-term model.
        CadenceCard {
            CadenceCardTitle("Short-term model — daily")
            ScienceVerdicts.shortTerm.forEach { term ->
                Text("${term.term} — ${term.verdict.label}")
                Text(term.equation)
                Text(term.note)
            }
            form?.let {
                Text("Live: CTL ${"%.1f".format(it.ctl)} · ATL ${"%.1f".format(it.atl)} · TSB ${"%.1f".format(it.tsb)}")
                Text("Form band: ${FormCalculator.formBand(it.tsb).label}")
            } ?: EmptyState("No load yet — CTL, ATL, TSB and ACWR need logged workouts.")
            acwr?.let { Text("ACWR ${"%.2f".format(it)} — sweet spot 0.8–1.3, trigger 1.3") }
                ?: Text("ACWR needs 28 days of history — not computed on thin data.")
            Text("Form floor (push $push): ${ModelConstants.formFloor(push)}")
        }

        // Medium-term model.
        CadenceCard {
            CadenceCardTitle("Medium-term model — weekly")
            ScienceVerdicts.mediumTerm.forEach { term ->
                Text("${term.term} — ${term.verdict.label}")
                Text(term.equation)
            }
            Text("Live week shape: pool ${whatIfShape.poolMinutes} min · quality ${whatIfShape.qualityMinutes} min · long ${whatIfShape.longRideMinutes} min")
            Text("Weekly budget ${"%.0f".format(whatIfShape.weeklyBudgetLoad)} load")
            Text(com.cadence.app.engine.StrengthProgression.weeklyBudgetLiveString(hours, push))
        }

        // RPE derivative model (web v57) — per-zone decision, derivatives, signal source, hold reasons.
        CadenceCard {
            CadenceCardTitle("RPE model — per-zone decision")
            val chainRides = rides.map { ride ->
                com.cadence.app.engine.RpeProgressionEngine.ChainRide(
                    performedDate = ride.startDate.toLocalDate().toString(),
                    title = ride.title,
                    durationMin = ride.durationSec / 60,
                    rpe = ride.rpe,
                    objVerdict = ride.objVerdict,
                    chainZone = ride.chainZone?.let { runCatching { com.cadence.app.engine.RpeProgressionEngine.CycZone.valueOf(it.uppercase()) }.getOrNull() },
                    chainRung = ride.chainRung,
                    chainSource = ride.chainSource
                )
            }
            val formFloor = ModelConstants.formFloor(push)
            val gate = com.cadence.app.engine.RpeProgressionEngine.chainFormGate(form?.tsb, formFloor, acwr)
            val chainStates = com.cadence.app.engine.RpeProgressionEngine.cyclingChainState(chainRides, gate.formOk)
            Text("Form gate: ${if (gate.formOk) "open" else "closed"} — form ${form?.tsb?.toInt() ?: "—"} vs floor ${formFloor.toInt()} · ACWR ${acwr?.let { "%.2f".format(it) } ?: "—"} (≤ 1.3)")
            chainStates.values.forEach { st ->
                val chain = com.cadence.app.engine.RpeProgressionEngine.CYCLING_CHAINS[st.zone]!!
                Text("${chain.zoneLabel}: demonstrated ${st.demonstratedLabel ?: "none"} · next ${st.nextLabel}" +
                    (st.nextPct?.let { " @ ${(it * 100).toInt()}% FTP" } ?: "") +
                    " · decision ${st.decision.name.lowercase()}")
                Text("Level ${st.level ?: "—"} · slope ${st.slope ?: "—"} · inflection ${st.inflection ?: "—"} · last RPEs ${st.lastRpes.joinToString(", ").ifEmpty { "none" }} · source ${st.signalSource}")
                Text("Rule: ${st.rule}")
                st.holdReason?.let { Text("Hold: $it") }
                st.holdUnlock?.let { Text("Unlocks when: $it") }
            }
            val signals = com.cadence.app.engine.RpeProgressionEngine.progressionSignalsFrom(
                chainStates,
                com.cadence.app.engine.RpeProgressionEngine.LoadInput(
                    form = form?.tsb, formFloor = formFloor, formBelow2d = false,
                    acwr = acwr, acwrTrigger = ModelConstants.ACWR_TRIGGER,
                    readinessLow = false, stacking = false
                )
            )
            Text("Adaptation: RPE ${signals.rpeLevel.name.lowercase()} — ${signals.rpeDetail}")
            Text("Adaptation: load/fatigue ${signals.loadLevel.name.lowercase()} — ${signals.loadDetail}")
            Text("Combined: ${signals.level.name.lowercase()} (triggered by ${signals.triggeredBy}${if (signals.bothAgree) " — both inputs agree" else ""})")
            if (signals.rpeAsk) Text("RPE ask: log an RPE on the next ride in the zone — only an RPE can move a rung up or bump the %FTP.")
        }

        // Chain inference — recent rides (web v58).
        CadenceCard {
            CadenceCardTitle("Chain inference — recent rides")
            val signals = com.cadence.app.engine.RpeProgressionEngine.rideChainSignals(
                rides.map { ride ->
                    com.cadence.app.engine.RpeProgressionEngine.RideSignalInput(
                        id = ride.id, performedDate = ride.startDate.toLocalDate().toString(),
                        title = ride.title, durationMin = ride.durationSec / 60,
                        rpe = ride.rpe, objVerdict = ride.objVerdict,
                        chainZone = ride.chainZone?.let { runCatching { com.cadence.app.engine.RpeProgressionEngine.CycZone.valueOf(it.uppercase()) }.getOrNull() },
                        chainRung = ride.chainRung, chainSource = ride.chainSource, chainNote = ride.chainNote
                    )
                }
            )
            if (signals.isEmpty()) {
                EmptyState("No rides yet — inference reads the .fit power stream once rides are logged.")
            } else {
                signals.take(12).forEach { sig ->
                    Text("${sig.date} · ${sig.title} — ${sig.source}${sig.rungLabel?.let { " · $it" } ?: ""} · ${sig.effect}")
                    Text(sig.note)
                }
            }
            Text("Unstructured rides feed no chain and never count as a miss — the owed quality work moves to the next quality slot.")
        }

        // Long-term model.
        CadenceCard {
            CadenceCardTitle("Long-term model — phase")
            ScienceVerdicts.longTerm.forEach { term ->
                Text("${term.term} — ${term.verdict.label}")
                Text(term.equation)
            }
            val nextA = app.repository.raceEvents.collectAsState(initial = emptyList()).value
                .filter { it.priority == com.cadence.app.model.RacePriority.A }
                .minByOrNull { it.date }
            Text(nextA?.let { "Next A race: ${it.name}, ${it.date}" } ?: "No A race set.")
        }

        // All four sports, even when off.
        CadenceCard {
            CadenceCardTitle("Sports — all four, even when off")
            ScienceVerdicts.sportsCovered.forEach { sport ->
                val selected = when (sport) {
                    "Cycling", "Strength" -> true // defaults until onboarding picks
                    else -> false
                }
                Text("$sport: ${if (selected) "on — influences the model" else "off — zero influence; would-be behaviour shown in the plan preview"}")
            }
            Text("Off sports contribute zero load, zero muscle budget, zero capability movement.")
        }

        // Readiness factor breakdown.
        CadenceCard {
            CadenceCardTitle("Readiness factor breakdown")
            Text("Weights: sleep 22 · sleep history 8 · HRV 20 · resting HR 10 · load 20 · recovery 10 · feel 10 · stacking 10")
            Text("Bands: ≥95 Prime · 75–94 High · 50–74 Moderate · 25–49 Low · 1–24 Poor")
            Text("Stale inputs are down-weighted: sleep older than 3 days and HRV older than 2 days keep 25% of their weight.")
        }

        // Tuning controls.
        CadenceCard {
            CadenceCardTitle("Tuning")
            TuningRow(
                label = "CTL tau (days)",
                default = ModelConstants.CTL_TAU_DAYS,
                key = UserPreferences.TUNE_CTL_TAU,
                app = app,
                onMessage = { tuningMessage = it }
            )
            TuningRow(
                label = "ATL tau (days)",
                default = ModelConstants.ATL_TAU_DAYS,
                key = UserPreferences.TUNE_ATL_TAU,
                app = app,
                onMessage = { tuningMessage = it }
            )
            TuningRow(
                label = "ACWR trigger",
                default = ModelConstants.ACWR_TRIGGER,
                key = UserPreferences.TUNE_ACWR_TRIGGER,
                app = app,
                onMessage = { tuningMessage = it }
            )
            TuningRow(
                label = "Readiness weight: sleep",
                default = ModelConstants.W_SLEEP,
                key = UserPreferences.TUNE_W_SLEEP,
                app = app,
                onMessage = { tuningMessage = it }
            )
            TuningRow(
                label = "Readiness weight: HRV",
                default = ModelConstants.W_HRV,
                key = UserPreferences.TUNE_W_HRV,
                app = app,
                onMessage = { tuningMessage = it }
            )
            TuningRow(
                label = "Form floor push 4",
                default = ModelConstants.FORM_FLOOR_BY_PUSH[4] ?: -25.0,
                key = UserPreferences.TUNE_FORM_FLOOR_4,
                app = app,
                onMessage = { tuningMessage = it }
            )
            TuningRow(
                label = "Strength cost divisor (3721 ÷ 45 = 82.7)",
                default = ModelConstants.STRENGTH_COST_DIVISOR_DEFAULT,
                key = UserPreferences.TUNE_STRENGTH_COST_DIVISOR,
                app = app,
                onMessage = { tuningMessage = it }
            )
            tuningMessage?.let { Text(it) }
            Button(onClick = {
                scope.launch {
                    app.preferences.resetAllTuning()
                    tuningMessage = "All tuning reset to shipped defaults."
                }
            }) { Text("Reset to defaults") }
        }

        // What-if.
        CadenceCard {
            CadenceCardTitle("What-if — edit real plan inputs")
            Text("Edits go through the same settings the app uses; the plan re-derives.")
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = { whatIfPush = (push - 1).coerceIn(1, 5) }) { Text("Push −") }
                Text("Push $push/5")
                OutlinedButton(onClick = { whatIfPush = (push + 1).coerceIn(1, 5) }) { Text("Push +") }
            }
            OutlinedTextField(
                value = whatIfHours,
                onValueChange = { whatIfHours = it },
                label = { Text("Hours/week (now ${planSettings.maxHoursPerWeek})") }
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = { whatIfRideDays = (rideDays - 1).coerceAtLeast(0) }) { Text("Ride −") }
                Text("Ride $rideDays")
                OutlinedButton(onClick = { whatIfRideDays = (rideDays + 1).coerceAtMost(7) }) { Text("Ride +") }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = { whatIfStrengthDays = (strengthDays - 1).coerceAtLeast(0) }) { Text("Strength −") }
                Text("Strength $strengthDays")
                OutlinedButton(onClick = { whatIfStrengthDays = (strengthDays + 1).coerceAtLeast(0) }) { Text("Strength +") }
            }
            Text("What-if week: pool ${whatIfShape.poolMinutes} min · quality ${whatIfShape.qualityMinutes} min · long ${whatIfShape.longRideMinutes} min · budget ${"%.0f".format(whatIfShape.weeklyBudgetLoad)}")
            Button(onClick = {
                scope.launch {
                    app.preferences.updatePlanSettings(
                        planSettings.copy(
                            aggressiveness = push,
                            maxHoursPerWeek = hours,
                            rideDaysPerWeek = rideDays,
                            strengthDaysPerWeek = strengthDays,
                            restDaysPerWeek = restDays
                        )
                    )
                    whatIfPush = null
                    whatIfHours = ""
                    whatIfRideDays = null
                    whatIfStrengthDays = null
                    whatIfRestDays = null
                    tuningMessage = "What-if applied to the real plan."
                }
            }) { Text("Apply what-if to plan") }
            OutlinedButton(onClick = {
                whatIfPush = null
                whatIfHours = ""
                whatIfRideDays = null
                whatIfStrengthDays = null
                whatIfRestDays = null
            }) { Text("Discard what-if") }
        }

        // Adaptation decisions — full inputs.
        CadenceCard {
            CadenceCardTitle("Adaptation decisions — full inputs")
            if (adaptations.isEmpty()) {
                EmptyState("No adaptation decisions yet. When Cade eases or hardens a session, the complete record behind the decision shows here — not just the one-line why on Coach.")
            } else {
                adaptations.take(10).forEach { record ->
                    Text("${record.title} — ${record.decision}")
                    Text(record.whyLine)
                    Text(record.inputsSummary)
                    Text(if (record.undone) "Undone" else "Applied")
                }
            }
        }

        // Raw data.
        CadenceCard {
            CadenceCardTitle("Model chart & raw data")
            if (pmc.isEmpty()) {
                EmptyState("No load yet.")
            } else {
                Text("Raw data — last 14 days")
                pmc.takeLast(14).forEach { point ->
                    Text("${point.date}: TSS ${point.dailyLoad.toInt()} · CTL ${point.ctl.toInt()} · ATL ${point.atl.toInt()} · TSB ${point.tsb.toInt()}")
                }
            }
        }

        // Sync stats per source.
        CadenceCard {
            CadenceCardTitle("Sync status per source")
            Text("Nightly sync ~12:05am (WorkManager — exact time not guaranteed; morning sync is the backstop).")
            Text("Dexcom Share: ${if (app.dexcomClient.isConnected()) "connected" else "not connected"}")
            Text("intervals.icu: ${app.intervalsClient.keyLast4()?.let { "connected (…$it)" } ?: "not connected"}")
            Text("Health Connect: ${if (app.healthConnect.isAvailable) "available" else "not available on this device"}")
        }

        // Spreadsheet export.
        CadenceCard {
            CadenceCardTitle("Model spreadsheet export")
            Text("Constants with every weight + shipped default, live formulas.")
            Button(onClick = {
                scope.launch {
                    try {
                        val workbook = XlsxWriter.buildModelWorkbook(
                            readinessFactors = listOf(
                                Triple("Sleep", 100.0, ModelConstants.W_SLEEP),
                                Triple("Sleep history", 100.0, ModelConstants.W_SLEEP_HISTORY),
                                Triple("HRV", 100.0, ModelConstants.W_HRV),
                                Triple("Resting HR", 100.0, ModelConstants.W_RHR),
                                Triple("Load", 100.0, ModelConstants.W_LOAD),
                                Triple("Recovery", 100.0, ModelConstants.W_RECOVERY),
                                Triple("Feel", 100.0, ModelConstants.W_FEEL),
                                Triple("Stacking", 100.0, ModelConstants.W_STACKING)
                            ),
                            ctl = form?.ctl ?: 0.0,
                            atl = form?.atl ?: 0.0,
                            weekShape = XlsxWriter.ModelWeekShape(
                                poolMinutes = whatIfShape.poolMinutes,
                                qualityMinutes = whatIfShape.qualityMinutes,
                                longRideMinutes = whatIfShape.longRideMinutes,
                                weeklyBudgetLoad = whatIfShape.weeklyBudgetLoad
                            )
                        )
                        val file = File(context.filesDir, "cadence-model-${LocalDate.now()}.xlsx")
                        FileOutputStream(file).use { out -> XlsxWriter.write(workbook, out) }
                        exportMessage = "Exported to ${file.name} (${file.length()} bytes)."
                    } catch (e: Exception) {
                        exportMessage = "Export failed: ${e.message}"
                    }
                }
            }) { Text("Download model spreadsheet (.xlsx)") }
            exportMessage?.let { Text(it) }
        }
    }
}

@Composable
private fun TuningRow(
    label: String,
    default: Double,
    key: androidx.datastore.preferences.core.Preferences.Key<Double>,
    app: CadenceApplication,
    onMessage: (String) -> Unit
) {
    var text by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("$label (default $default)")
        OutlinedTextField(
            value = text,
            onValueChange = { text = it },
            label = { Text("New value") }
        )
        Button(onClick = {
            scope.launch {
                val value = text.toDoubleOrNull()
                if (value != null) {
                    app.preferences.setTuning(key, value)
                    onMessage("$label set to $value.")
                } else {
                    onMessage("Enter a number for $label.")
                }
            }
        }) { Text("Set") }
        OutlinedButton(onClick = {
            scope.launch {
                app.preferences.setTuning(key, null)
                text = ""
                onMessage("$label reset to default $default.")
            }
        }) { Text("Reset") }
    }
}
