package com.cadence.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.IconButton
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.lifecycleScope
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import com.cadence.app.ui.athlete.AthleteScreen
import com.cadence.app.ui.calendar.CalendarScreen
import com.cadence.app.ui.coach.CoachScreen
import com.cadence.app.ui.debug.DebugScreen
import com.cadence.app.ui.fuel.FuelScreen
import com.cadence.app.ui.learn.LearnScreen
import com.cadence.app.ui.onboarding.OnboardingScreen
import com.cadence.app.ui.settings.SettingsScreen
import com.cadence.app.ui.theme.CadenceTheme
import com.cadence.app.ui.train.TrainScreen
import kotlinx.coroutines.launch

/**
 * MainActivity — five tabs in the locked order: Fuel, Train, Coach
 * (home), Calendar, Athlete. Settings via the profile badge. Coach is
 * the main arbiter: it generates the plan, one decision a day, one-line
 * why, accept/undo on every change.
 *
 * Explanations live in TWO places only: Coach and Learn. Other screens
 * show labels, numbers and one-line takeaways.
 */
class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = application as CadenceApplication
        lifecycleScope.launch { app.repository.refreshAll() }
        // Morning sync: the reliable backstop for the nightly WorkManager run.
        lifecycleScope.launch {
            runCatching { app.nightlySync.run() }
        }
        setContent {
            CadenceTheme {
                CadenceNavHost(app)
            }
        }
    }
}

enum class Tab(val route: String, val label: String) {
    FUEL("fuel", "Fuel"),
    TRAIN("train", "Train"),
    COACH("coach", "Coach"),
    CALENDAR("calendar", "Calendar"),
    ATHLETE("athlete", "Athlete")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CadenceNavHost(app: CadenceApplication) {
    val navController = rememberNavController()
    var currentTab by remember { mutableStateOf(Tab.COACH) }
    var showOnboarding by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var showLearn by remember { mutableStateOf(false) }
    var showDebug by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    // Fresh install: onboarding appears on first launch.
    LaunchedEffect(Unit) {
        if (!app.preferences.isOnboardingDone()) showOnboarding = true
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Cadence") },
                actions = {
                    // Profile badge -> Settings.
                    IconButton(onClick = { showSettings = true }) {
                        Text("Profile")
                    }
                }
            )
        },
        bottomBar = {
            NavigationBar {
                Tab.entries.forEach { tab ->
                    NavigationBarItem(
                        selected = currentTab == tab,
                        onClick = {
                            currentTab = tab
                            navController.navigate(tab.route) {
                                popUpTo(navController.graph.startDestinationId)
                                launchSingleTop = true
                            }
                        },
                        icon = { Text(tab.label.take(1)) },
                        label = { Text(tab.label) }
                    )
                }
            }
        }
    ) { padding ->
        NavHost(
            navController = navController,
            startDestination = Tab.COACH.route,
            modifier = Modifier.padding(padding)
        ) {
            composable(Tab.COACH.route) {
                CoachScreen(
                    app = app,
                    onOpenLearn = { showLearn = true },
                    onOpenSettings = { showSettings = true }
                )
            }
            composable(Tab.TRAIN.route) { TrainScreen(app = app) }
            composable(Tab.FUEL.route) { FuelScreen(app = app) }
            composable(Tab.CALENDAR.route) { CalendarScreen(app = app) }
            composable(Tab.ATHLETE.route) { AthleteScreen(app = app) }
        }
        if (showOnboarding) {
            OnboardingScreen(app = app, onDone = {
                scope.launch { app.preferences.setOnboardingDone(true) }
                showOnboarding = false
            })
        }
        if (showSettings) {
            SettingsScreen(
                app = app,
                onClose = { showSettings = false },
                onOpenLearn = { showLearn = true },
                onOpenDebug = { showDebug = true }
            )
        }
        if (showLearn) {
            LearnScreen(onClose = { showLearn = false })
        }
        if (showDebug) {
            // Debug is owner-only; the gate is enforced before this
            // screen can open (see DebugGate).
            DebugScreen(app = app, onClose = { showDebug = false })
        }
    }
}
