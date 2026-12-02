package com.cadence.app.ui.coach

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import com.cadence.app.CadenceApplication
import com.cadence.app.engine.ReadinessCalculator
import com.cadence.app.ui.components.CadenceCard
import com.cadence.app.ui.components.CadenceCardTitle
import com.cadence.app.ui.components.EmptyState
import com.cadence.app.ui.components.HeroNumber
import com.cadence.app.ui.components.Pill
import com.cadence.app.ui.theme.CadenceColors
import com.cadence.app.ui.theme.CadenceLayout

/**
 * CoachScreen — the Coach tab (home). Coach is the main arbiter:
 * generates the plan, one decision a day, one-line why, accept/undo
 * on every change.
 *
 * Layout (locked): merged Today card, swipeable week card (one card
 * visible at a time: last-week review / this week / next-week preview),
 * readiness bar in equal fifths, recommendation cards, adaptations.
 * Explanations live here and in Learn only.
 */
@Composable
fun CoachScreen(
    app: CadenceApplication,
    onOpenLearn: () -> Unit,
    onOpenSettings: () -> Unit
) {
    val viewModel: CoachViewModel = viewModel(
        factory = viewModelFactory { initializer { CoachViewModel(app) } }
    )
    val state by viewModel.state.collectAsState()
    var weekPage by remember { mutableStateOf(1) } // 0 = last week, 1 = this week, 2 = next week
    var showAskCade by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(CadenceLayout.ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(CadenceLayout.CardSpacing)
    ) {
        // Merged Today card.
        CadenceCard {
            CadenceCardTitle("Today")
            state.todaysSessionTitle?.let { Text(it) } ?: EmptyState("No session planned for today yet.")
            state.readiness?.let { readiness ->
                readiness.score?.let { score ->
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        HeroNumber(value = score.toString(), unit = readiness.band?.label ?: "")
                    }
                    ReadinessBar(score = score)
                } ?: EmptyState("Not enough data yet")
            } ?: EmptyState("Not enough data yet")
            state.decision?.let { decision ->
                Text(decision.whyLine)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = { viewModel.acceptDecision() }) { Text("Accept") }
                    OutlinedButton(onClick = { viewModel.undoDecision() }) { Text("Undo") }
                }
            }
            state.todayParagraph?.let { paragraph ->
                Text(paragraph)
                TextButton(onClick = { /* open training log */ }) {
                    Text("Full numbers in the training log")
                }
            }
        }

        // Swipeable week card: one card visible at a time.
        CadenceCard {
            CadenceCardTitle(
                when (weekPage) {
                    0 -> "Last week"
                    2 -> "Next week"
                    else -> "This week"
                }
            )
            state.weekShape?.let { shape ->
                Text("Pool ${shape.poolMinutes} min · Quality ${shape.qualityMinutes} min · Long ${shape.longRideMinutes} min")
                Text("Weekly budget ${shape.weeklyBudgetLoad.toInt()} load")
            } ?: EmptyState("Plan not generated yet.")
            state.phase?.let { Text(it.label) }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TextButton(onClick = { weekPage = 0 }) { Text("Last week") }
                TextButton(onClick = { weekPage = 1 }) { Text("This week") }
                TextButton(onClick = { weekPage = 2 }) { Text("Next week") }
            }
        }

        // Form / CTL / ATL.
        CadenceCard {
            CadenceCardTitle("Form")
            state.form?.let { form ->
                Text("CTL ${form.ctl.toInt()} · ATL ${form.atl.toInt()} · TSB ${form.tsb.toInt()}")
                state.acwr?.let { Text("ACWR ${"%.2f".format(it)} (sweet spot 0.8–1.3)") }
            } ?: EmptyState("No load yet — CTL, ATL, TSB and ACWR need logged workouts.")
        }

        // Ask Cade bubble.
        CadenceCard {
            CadenceCardTitle("Ask Cade")
            Text("Cade is your coach. Ask about today's plan, your readiness, or your form.")
            Button(onClick = { showAskCade = !showAskCade }) {
                Text(if (showAskCade) "Hide chat" else "Chat with Cade")
            }
            if (showAskCade) {
                Text("Chat is on-device in this build (stub). Coaching decisions still come from the model engine.")
            }
        }

        // Learn link (explanations live in Coach + Learn only).
        TextButton(onClick = onOpenLearn) { Text("Learn — why it works") }
    }
}

/** Readiness bar: solid band colour, never a gradient; labels in equal fifths. */
@Composable
fun ReadinessBar(score: Int) {
    val band = ReadinessCalculator.ReadinessBand.bandForScore(score)
    val color = when (band) {
        ReadinessCalculator.ReadinessBand.POOR -> CadenceColors.ReadinessPoor
        ReadinessCalculator.ReadinessBand.LOW -> CadenceColors.ReadinessLow
        ReadinessCalculator.ReadinessBand.MODERATE -> CadenceColors.ReadinessModerate
        ReadinessCalculator.ReadinessBand.HIGH -> CadenceColors.ReadinessHigh
        ReadinessCalculator.ReadinessBand.PRIME -> CadenceColors.ReadinessPrime
    }
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        listOf("Poor 1–24", "Low 25–49", "Moderate 50–74", "High 75–94", "Prime 95–100").forEachIndexed { i, label ->
            val active = when (i) {
                0 -> band == ReadinessCalculator.ReadinessBand.POOR
                1 -> band == ReadinessCalculator.ReadinessBand.LOW
                2 -> band == ReadinessCalculator.ReadinessBand.MODERATE
                3 -> band == ReadinessCalculator.ReadinessBand.HIGH
                else -> band == ReadinessCalculator.ReadinessBand.PRIME
            }
            Pill(text = label, color = if (active) color else Color.Gray)
        }
    }
    Text(
        text = "$score · ${band.label}",
        style = MaterialTheme.typography.bodyLarge
    )
}
