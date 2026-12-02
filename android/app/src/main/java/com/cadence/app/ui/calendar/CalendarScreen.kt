package com.cadence.app.ui.calendar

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
import com.cadence.app.model.RaceEvent
import com.cadence.app.model.RacePriority
import com.cadence.app.model.RaceType
import com.cadence.app.ui.components.CadenceCard
import com.cadence.app.ui.components.CadenceCardTitle
import com.cadence.app.ui.components.EmptyState
import com.cadence.app.ui.theme.CadenceLayout
import kotlinx.coroutines.launch
import java.time.LocalDate

/**
 * CalendarScreen — the Calendar tab. Month view, training view
 * (planned vs done), and race events (add / remove — the Debug what-if
 * editor edits events through the same settings the app uses).
 */
@Composable
fun CalendarScreen(app: CadenceApplication) {
    var subTab by remember { mutableStateOf("Month") }
    val scope = rememberCoroutineScope()
    val events by app.repository.raceEvents.collectAsState(initial = emptyList())
    val plans by app.repository.weeklyPlans.collectAsState(initial = emptyList())
    var eventName by remember { mutableStateOf("") }
    var eventDate by remember { mutableStateOf("") }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(CadenceLayout.ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(CadenceLayout.CardSpacing)
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("Month", "Training", "Events").forEach { tab ->
                TextButton(onClick = { subTab = tab }) { Text(tab) }
            }
        }

        when (subTab) {
            "Month" -> {
                CadenceCard {
                    CadenceCardTitle("This month")
                    val today = LocalDate.now()
                    Text("${today.month} ${today.year}")
                    if (plans.isEmpty()) {
                        EmptyState("No planned sessions this month yet.")
                    } else {
                        plans.flatMap { it.plannedSessions }
                            .filter { it.date.month == today.month }
                            .sortedBy { it.date }
                            .take(20)
                            .forEach { session ->
                                Text("${session.date} — ${session.title} (${session.status.name.lowercase()})")
                            }
                    }
                }
            }
            "Training" -> {
                CadenceCard {
                    CadenceCardTitle("Training view")
                    Text("Planned vs done, week by week.")
                    if (plans.isEmpty()) {
                        EmptyState("No weeks planned yet.")
                    } else {
                        plans.take(4).forEach { plan ->
                            val done = plan.plannedSessions.count { it.status.name == "DONE" }
                            Text("Week of ${plan.weekStartDate}: $done / ${plan.plannedSessions.size} done${plan.phaseLabel?.let { " · $it" } ?: ""}")
                        }
                    }
                }
            }
            "Events" -> {
                CadenceCard {
                    CadenceCardTitle("Race events")
                    Text("A = peak (taper + recovery week after). B = short taper only. C = no change.")
                    if (events.isEmpty()) {
                        EmptyState("No race events yet.")
                    } else {
                        events.forEach { event ->
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Text("${event.name} — ${event.date} · ${event.priority.rawValue}")
                                TextButton(onClick = {
                                    scope.launch { app.repository.deleteRaceEvent(event.id) }
                                }) { Text("Remove") }
                            }
                        }
                    }
                    OutlinedTextField(
                        value = eventName,
                        onValueChange = { eventName = it },
                        label = { Text("Event name") }
                    )
                    OutlinedTextField(
                        value = eventDate,
                        onValueChange = { eventDate = it },
                        label = { Text("Date (YYYY-MM-DD)") }
                    )
                    Button(onClick = {
                        val date = runCatching { LocalDate.parse(eventDate) }.getOrNull()
                        if (eventName.isNotBlank() && date != null) {
                            scope.launch {
                                app.repository.saveRaceEvent(
                                    RaceEvent(
                                        name = eventName,
                                        date = date,
                                        priority = RacePriority.C,
                                        type = RaceType.GRAVEL
                                    )
                                )
                                eventName = ""
                                eventDate = ""
                            }
                        }
                    }) { Text("Add event") }
                }
            }
        }
    }
}
