package com.cadence.app.ui.onboarding

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import com.cadence.app.CadenceApplication
import com.cadence.app.model.GoalKind
import com.cadence.app.model.Sport
import com.cadence.app.ui.components.CadenceCard
import com.cadence.app.ui.components.CadenceCardTitle
import com.cadence.app.ui.components.LogoBars
import com.cadence.app.ui.theme.CadenceLayout
import kotlinx.coroutines.launch

/**
 * OnboardingScreen — the feature-picker flow.
 *
 * Steps: Welcome (Cade introduces himself) → About you → Sports &
 * goals (feature picker: pick the sports and goals the app should
 * track) → Fuel & equipment → Start date & review.
 *
 * Nothing here earns awards and nothing here invents data: entering an
 * FTP earns zero awards, and the app starts empty until the user
 * connects a source or logs a workout.
 */
@Composable
fun OnboardingScreen(app: CadenceApplication, onDone: () -> Unit) {
    var step by remember { mutableStateOf(0) }
    val scope = rememberCoroutineScope()
    val selectedSports = remember { mutableStateOf(setOf(Sport.CYCLING, Sport.STRENGTH)) }
    val selectedGoals = remember { mutableStateOf(setOf(GoalKind.GENERAL_FITNESS)) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(CadenceLayout.ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(CadenceLayout.CardSpacing)
    ) {
        LogoBars()
        when (step) {
            0 -> {
                CadenceCard {
                    CadenceCardTitle("Welcome to Cadence")
                    Text("I'm Cade, your coach. Training, fueling, and coaching — all in one place and at your pace.")
                    Text("Find your Cadence.")
                }
            }
            1 -> {
                CadenceCard {
                    CadenceCardTitle("About you")
                    Text("Your experience, units and body weight set the starting point — never a rank, never a made-up number.")
                    Text("Units: imperial by default; metric is in Settings.")
                }
            }
            2 -> {
                CadenceCard {
                    CadenceCardTitle("Sports & goals")
                    Text("Pick the sports Cade should plan for. Only selected sports influence the model.")
                    Sport.entries.forEach { sport ->
                        val selected = sport in selectedSports.value
                        TextButton(onClick = {
                            selectedSports.value = if (selected) {
                                selectedSports.value - sport
                            } else {
                                selectedSports.value + sport
                            }
                        }) {
                            Text((if (selected) "✓ " else "○ ") + sport.name.lowercase().replaceFirstChar { it.uppercase() })
                        }
                    }
                    GoalKind.entries.forEach { goal ->
                        val selected = goal in selectedGoals.value
                        TextButton(onClick = {
                            selectedGoals.value = if (selected) {
                                selectedGoals.value - goal
                            } else {
                                selectedGoals.value + goal
                            }
                        }) {
                            Text((if (selected) "✓ " else "○ ") + goal.rawValue)
                        }
                    }
                }
            }
            3 -> {
                CadenceCard {
                    CadenceCardTitle("Fuel & equipment")
                    Text("Pick your equipment preset — bodyweight only, basics, full gym, or custom. Suggested weights always snap to weights you actually own.")
                    Text("Food: the app estimates carbs to help you decide — never dosing advice.")
                }
            }
            else -> {
                CadenceCard {
                    CadenceCardTitle("Start date & review")
                    Text("Your plan starts Monday. You can change everything later in Settings → My plan.")
                    Text("Sports: ${selectedSports.value.joinToString { it.name.lowercase() }}")
                    Text("Goals: ${selectedGoals.value.joinToString { it.rawValue }}")
                }
            }
        }
        if (step < 4) {
            Button(onClick = { step++ }) { Text("Continue") }
        } else {
            Button(onClick = {
                scope.launch {
                    val current = app.preferences.planSettingsNow()
                    app.preferences.updatePlanSettings(
                        current.copy(
                            rankedGoals = selectedGoals.value.map { it.rawValue }
                        )
                    )
                }
                onDone()
            }) { Text("Start training") }
        }
        if (step > 0) {
            OutlinedButton(onClick = { step-- }) { Text("Back") }
        }
    }
}
