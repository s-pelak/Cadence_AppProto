package com.cadence.app.ui.settings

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
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.cadence.app.CadenceApplication
import com.cadence.app.debug.DebugGate
import com.cadence.app.ui.components.CadenceCard
import com.cadence.app.ui.components.CadenceCardTitle
import com.cadence.app.ui.theme.CadenceLayout
import kotlinx.coroutines.launch

/**
 * SettingsScreen — Settings as separate CARDS (like Coach), not
 * sub-tabs. Cards: About me, My plan (Plan Setup), Sports, Week /
 * Food / Glucose, Connected Apps (Dexcom + intervals.icu), Data.
 *
 * Debug is NOT listed here. It is owner-only and opens only via the
 * hidden version-row gesture (7 taps) — see [DebugGate].
 */
@Composable
fun SettingsScreen(
    app: CadenceApplication,
    onClose: () -> Unit,
    onOpenLearn: () -> Unit,
    onOpenDebug: () -> Unit
) {
    val scope = rememberCoroutineScope()
    val planSettings by app.preferences.planSettings.collectAsState(initial = com.cadence.app.model.TrainingPlanSettings())
    var ftpText by remember { mutableStateOf("") }
    var dexcomUser by remember { mutableStateOf("") }
    var dexcomPass by remember { mutableStateOf("") }
    var intervalsKey by remember { mutableStateOf("") }
    var connectMessage by remember { mutableStateOf<String?>(null) }
    var confirmErase by remember { mutableStateOf(false) }
    val versionTaps = remember { mutableStateListOf<Long>() }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(CadenceLayout.ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(CadenceLayout.CardSpacing)
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = onClose) { Text("Done") }
            TextButton(onClick = onOpenLearn) { Text("Learn") }
        }

        CadenceCard {
            CadenceCardTitle("About me")
            OutlinedTextField(
                value = ftpText,
                onValueChange = { ftpText = it },
                label = { Text("FTP (W) — tested") }
            )
            Button(onClick = {
                scope.launch {
                    app.preferences.setFtpWatts(ftpText.toIntOrNull())
                    connectMessage = "FTP saved."
                }
            }) { Text("Save FTP") }
            Text("FTP outlook uses a tested FTP only if it is less than 2 months old.")
            Text("Power-to-weight is always in W/kg, never W/lb.")
        }

        CadenceCard {
            CadenceCardTitle("My plan")
            Text("Rest ${planSettings.restDaysPerWeek} / Strength ${planSettings.strengthDaysPerWeek} / Ride ${planSettings.rideDaysPerWeek} days per week")
            Text("Hours ${planSettings.minHoursPerWeek.toInt()}–${planSettings.maxHoursPerWeek.toInt()} per week · Push ${planSettings.aggressiveness}/5")
            Text("Adaptation: ${planSettings.adaptationMode.name.lowercase()} (suggest = propose and wait for a tap)")
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = {
                    scope.launch {
                        app.preferences.updatePlanSettings(
                            planSettings.copy(aggressiveness = (planSettings.aggressiveness - 1).coerceIn(1, 5))
                        )
                    }
                }) { Text("Push −") }
                OutlinedButton(onClick = {
                    scope.launch {
                        app.preferences.updatePlanSettings(
                            planSettings.copy(aggressiveness = (planSettings.aggressiveness + 1).coerceIn(1, 5))
                        )
                    }
                }) { Text("Push +") }
            }
            Text("Changing these immediately affects Coach prescriptions, strength weight suggestions and exercise selection.")
        }

        CadenceCard {
            CadenceCardTitle("Sports")
            Text("Selected sports influence the model; a non-selected sport contributes zero.")
            Text("Cycling · Running · Swimming · Strength — toggle in Plan Setup.")
            Text("Discipline is a weighting, never a filter. General fitness is the default.")
        }

        CadenceCard {
            CadenceCardTitle("Connected Apps")
            Text("Dexcom Share — enter your login once; it is verified against Dexcom Share on save.")
            OutlinedTextField(
                value = dexcomUser,
                onValueChange = { dexcomUser = it },
                label = { Text("Dexcom username") }
            )
            OutlinedTextField(
                value = dexcomPass,
                onValueChange = { dexcomPass = it },
                label = { Text("Dexcom password") }
            )
            Button(onClick = {
                scope.launch {
                    try {
                        app.dexcomClient.storeCredentials(dexcomUser, dexcomPass)
                        val values = app.dexcomClient.fetchLatestGlucoseValues()
                        connectMessage = "Dexcom connected — ${values.size} readings pulled."
                    } catch (e: Exception) {
                        connectMessage = "Dexcom login failed: ${e.message}"
                    }
                }
            }) { Text("Connect Dexcom") }
            Text("intervals.icu — enter your API key once.")
            OutlinedTextField(
                value = intervalsKey,
                onValueChange = { intervalsKey = it },
                label = { Text("intervals.icu API key") }
            )
            Button(onClick = {
                scope.launch {
                    try {
                        app.intervalsClient.connect(intervalsKey)
                        val athlete = app.intervalsClient.detectAthlete()
                        connectMessage = "intervals.icu connected — athlete ${athlete.id}."
                    } catch (e: Exception) {
                        connectMessage = "intervals.icu failed: ${e.message}"
                    }
                }
            }) { Text("Connect intervals.icu") }
            Text("Paywall: not available in this build.")
            Text("Wahoo: not connected in this build.")
            Text("Push to intervals: the planned week pushes to intervals.icu automatically when the week changes (planned sessions only — never .fit files). Turn it off to push manually from the Coach tab only.")
            var autoPush by remember { mutableStateOf(true) }
            androidx.compose.runtime.LaunchedEffect(Unit) {
                autoPush = app.preferences.isAutoPushIntervalsEnabled()
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Auto-push planned week: ${if (autoPush) "on" else "off"}")
                OutlinedButton(onClick = {
                    scope.launch {
                        app.preferences.setAutoPushIntervals(!autoPush)
                        autoPush = !autoPush
                    }
                }) { Text(if (autoPush) "Turn off" else "Turn on") }
            }
            connectMessage?.let { Text(it) }
        }

        CadenceCard {
            CadenceCardTitle("Data")
            Text("Sync is pull-only, except the planned-week push to intervals.icu (auto-push on week change, toggle above; manual push from the Coach tab) and the user-tapped Sync to intervals button on a manually-added .fit ride. .fit files are never auto-pushed.")
            if (!confirmErase) {
                OutlinedButton(onClick = { confirmErase = true }) { Text("Erase all data") }
            } else {
                Text("This deletes everything, including meals. This cannot be undone.")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = {
                        scope.launch {
                            app.repository.eraseAllData()
                            confirmErase = false
                            connectMessage = "All data erased."
                        }
                    }) { Text("Erase everything") }
                    OutlinedButton(onClick = { confirmErase = false }) { Text("Cancel") }
                }
            }
        }

        // Version row — the ONLY way into Debug, and only after 7 taps.
        // There is no label, no button, and no menu item for it.
        TextButton(onClick = {
            val now = System.currentTimeMillis()
            versionTaps.add(now)
            if (DebugGate.shouldUnlock(versionTaps.toList(), now)) {
                scope.launch {
                    app.preferences.setDebugUnlocked(true)
                    onOpenDebug()
                }
            }
        }) { Text("Cadence 0.1.0") }
    }
}
