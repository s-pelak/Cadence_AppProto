package com.cadence.app.ui.learn

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.cadence.app.services.LearnContent
import com.cadence.app.ui.components.CadenceCard
import com.cadence.app.ui.components.CadenceCardTitle
import com.cadence.app.ui.theme.CadenceLayout

/**
 * LearnScreen — Learn. Explanations live in TWO places only: Coach
 * and Learn. Learn is the glossary + how-to manual for fitness:
 * why it is done, how, what terms mean — plus the science check
 * (every model term with its verdict and equation).
 *
 * Insulin content is general educational info only — never personal
 * dosing advice.
 */
@Composable
fun LearnScreen(onClose: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(CadenceLayout.ScreenPadding),
        verticalArrangement = Arrangement.spacedBy(CadenceLayout.CardSpacing)
    ) {
        TextButton(onClick = onClose) { Text("Close") }
        CadenceCardTitle("Learn")
        LearnContent.articles.forEach { article ->
            CadenceCard {
                CadenceCardTitle(article.title)
                Text(article.body)
            }
        }
        CadenceCard {
            CadenceCardTitle("Science check")
            Text("Every model term, its equation, and its verdict: established, practice, heuristic, or flagged.")
            Text("Audit trail (Debug): sub-budget / cost divisor (3721 kg ÷ 45 load = 82.7, single-anchor, flagged), chain graduation (prescribe only at/below the demonstrated level; two owned sessions to graduate), and the weekly budget live string — \"8 h × 55 → base 440 · × 1.1 (push 4) = 484 load\".")
            LearnContent.scienceCheckTerms().forEach { (term, equation, verdict) ->
                Text("$term — $verdict")
                Text(equation)
            }
        }
    }
}
