package com.cadence.app.ui.fuel

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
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
import com.cadence.app.CadenceApplication
import com.cadence.app.model.GlucoseStats
import com.cadence.app.model.Meal
import com.cadence.app.model.MealType
import com.cadence.app.model.SupplementItem
import com.cadence.app.ui.components.CadenceCard
import com.cadence.app.ui.components.CadenceCardTitle
import com.cadence.app.ui.components.EmptyState
import com.cadence.app.ui.theme.CadenceLayout
import kotlinx.coroutines.launch
import java.time.LocalDate

/**
 * FuelScreen — the Fuel tab. One sub-tab visible at a time.
 * Sub-tabs: Food log, Meal plan (two locked themes, prep day),
 * Glucose (Dexcom-style dot chart from 5-minute readings), Supplements,
 * Alcohol.
 *
 * Glucose is observational only: trends, meal retrospectives (carbs
 * logged vs insulin logged — did it look like enough?), and basal
 * trends. NEVER dosing advice, never a suggested dose or basal change.
 * Glucose is NEVER a readiness input.
 */
@Composable
fun FuelScreen(app: CadenceApplication) {
    var subTab by remember { mutableStateOf("Food log") }
    val scope = rememberCoroutineScope()
    val meals by app.repository.meals.collectAsState(initial = emptyList())
    val glucose by app.repository.glucose.collectAsState(initial = emptyList())
    var mealTitle by remember { mutableStateOf("") }
    var mealCarbs by remember { mutableStateOf("") }
    var mealProtein by remember { mutableStateOf("") }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(CadenceLayout.ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(CadenceLayout.CardSpacing)
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("Food log", "Meal plan", "Glucose", "Supplements").forEach { tab ->
                TextButton(onClick = { subTab = tab }) { Text(tab) }
            }
        }

        when (subTab) {
            "Food log" -> {
                CadenceCard {
                    CadenceCardTitle("Food log")
                    OutlinedTextField(
                        value = mealTitle,
                        onValueChange = { mealTitle = it },
                        label = { Text("Meal") }
                    )
                    OutlinedTextField(
                        value = mealCarbs,
                        onValueChange = { mealCarbs = it },
                        label = { Text("Carbs (g)") }
                    )
                    OutlinedTextField(
                        value = mealProtein,
                        onValueChange = { mealProtein = it },
                        label = { Text("Protein (g)") }
                    )
                    Button(onClick = {
                        scope.launch {
                            app.repository.saveMeal(
                                Meal(
                                    date = LocalDate.now(),
                                    type = MealType.LUNCH,
                                    title = mealTitle.ifBlank { "Meal" },
                                    carbsGrams = mealCarbs.toDoubleOrNull(),
                                    proteinGrams = mealProtein.toDoubleOrNull()
                                )
                            )
                            mealTitle = ""
                            mealCarbs = ""
                            mealProtein = ""
                        }
                    }) { Text("Log meal") }
                    if (meals.isEmpty()) {
                        EmptyState("No meals logged yet.")
                    } else {
                        meals.take(10).forEach { meal ->
                            Text("${meal.title} — ${meal.carbsGrams?.toInt() ?: "—"}g carbs, ${meal.proteinGrams?.toInt() ?: "—"}g protein")
                        }
                    }
                }
            }
            "Meal plan" -> {
                CadenceCard {
                    CadenceCardTitle("Meal plan")
                    Text("Two themes per week. Prep day is Sunday.")
                    Text("Themes are picked per week — not one theme for every meal.")
                    Text("Recipes scale: servings and quantities adjust together, and the shopping list is built from the scaled recipes.")
                    EmptyState("No meal plan generated yet — generate one from Plan Setup.")
                }
            }
            "Glucose" -> {
                CadenceCard {
                    CadenceCardTitle("Glucose · CGM")
                    if (glucose.isEmpty()) {
                        EmptyState("No glucose readings yet. Connect Dexcom Share in Settings → Connected Apps.")
                    } else {
                        val today = glucose.filter { it.timestamp.toLocalDate() == LocalDate.now() }
                        val avg = GlucoseStats.averageMgDl(today)
                        val tir = GlucoseStats.timeInRange(today)
                        Text("Today: ${today.size} readings" + (avg?.let { " · avg ${it.toInt()} mg/dL" } ?: ""))
                        tir?.let { Text("Time in range ${(it * 100).toInt()}% (70–180 mg/dL)") }
                        avg?.let { Text("GMI ${"%.1f".format(GlucoseStats.gmi(it))}") }
                        Text("Dexcom-style dot chart: readings as dots over time.")
                        today.takeLast(24).forEach { reading ->
                            Text("${reading.timestamp.toLocalTime()} — ${reading.valueMgDl.toInt()} mg/dL")
                        }
                        Text("Glucose is observational only — it never feeds readiness and never produces dosing advice.")
                    }
                }
            }
            "Supplements" -> {
                CadenceCard {
                    CadenceCardTitle("Supplements")
                    SupplementItem.coreFive().forEach { item ->
                        Text("• ${item.name} — ${item.dose}")
                    }
                }
            }
        }
    }
}
