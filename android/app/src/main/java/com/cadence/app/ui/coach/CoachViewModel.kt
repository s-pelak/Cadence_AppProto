package com.cadence.app.ui.coach

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.cadence.app.CadenceApplication
import com.cadence.app.engine.AdaptationEngine
import com.cadence.app.engine.FormCalculator
import com.cadence.app.engine.MuscleBudget
import com.cadence.app.engine.ReadinessCalculator
import com.cadence.app.engine.RpeProgressionEngine
import com.cadence.app.engine.StackingScorer
import com.cadence.app.engine.TodayAnalysis
import com.cadence.app.engine.WeekPlanner
import com.cadence.app.model.AdaptationRecord
import com.cadence.app.model.Ride
import com.cadence.app.model.TrainingPlanSettings
import com.cadence.app.services.CadeContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch
import java.time.LocalDate

/**
 * CoachViewModel — Coach is the main arbiter: it generates the plan,
 * one decision a day, one-line why, accept/undo on every change.
 *
 * All decisions come from the deterministic model engine. The LLM
 * (Cade stub) only writes prose. Glucose is NEVER a readiness input.
 */
class CoachViewModel(private val app: CadenceApplication) : ViewModel() {

    data class CoachState(
        val planSettings: TrainingPlanSettings = TrainingPlanSettings(),
        val readiness: ReadinessCalculator.ReadinessResult? = null,
        val form: FormCalculator.DailyForm? = null,
        val acwr: Double? = null,
        val decision: AdaptationEngine.DailyDecision? = null,
        val weekShape: WeekPlanner.WeekShape? = null,
        val phase: AdaptationEngine.PhaseTrajectory? = null,
        val todayParagraph: String? = null,
        val todaysSessionTitle: String? = null,
        val undoneDecisionIds: Set<String> = emptySet(),
        val ftpWatts: Int? = null,
        val wattsPerKg: Double? = null,
        /** Coach decision voice (web v56): single positive "You can…" statement. */
        val recommendationText: String = "You can log today as it comes — there isn't enough logged yet for a call.",
        /** Debug "Rule that fired" line, with live numbers. */
        val ruleThatFired: String = "",
        /** RPE derivative model state per cycling zone (web v57). */
        val chainStates: Map<RpeProgressionEngine.CycZone, RpeProgressionEngine.CycChainState> = emptyMap(),
        /** Plan-adaptation layer: two inputs side by side (web v57). */
        val progressionSignals: RpeProgressionEngine.ProgressionSignals? = null,
        /** A missing-RPE hold is asking for an RPE on the next ride in the zone. */
        val rpeAsk: Boolean = false,
        /** Weekly budget live string for Debug: "8 h × 55 → base 440 · × 1.1 (push 4) = 484 load". */
        val weeklyBudgetLive: String = "",
        /** Push-to-intervals status for the current week (web v59). */
        val pushNeedsPush: Boolean = false,
        val pushLastMessage: String? = null,
        /** Last Easier/Harder readback shown on the Coach card. */
        val dialReadback: String? = null
    )

    private val _state = MutableStateFlow(CoachState())
    val state: StateFlow<CoachState> = _state.asStateFlow()

    init {
        viewModelScope.launch {
            combine(
                app.preferences.planSettings,
                app.repository.rides,
                app.repository.sleepLogs,
                app.repository.glucose,
                app.repository.weeklyPlans,
                app.repository.raceEvents
            ) { settings, rides, sleepLogs, _, plans, events ->
                derive(settings, rides, sleepLogs, plans, events)
            }.collect { derived ->
                _state.value = derived
            }
        }
        viewModelScope.launch {
            val ftp = app.preferences.ftpWatts()
            _state.value = _state.value.copy(ftpWatts = ftp)
        }
    }

    private fun derive(
        settings: TrainingPlanSettings,
        rides: List<Ride>,
        sleepLogs: List<com.cadence.app.model.SleepLog>,
        plans: List<com.cadence.app.model.WeeklyPlan>,
        events: List<com.cadence.app.model.RaceEvent>
    ): CoachState {
        val today = LocalDate.now()
        val ftp = _state.value.ftpWatts

        // PMC over daily loads (TSS preferred, session-RPE fallback).
        val dailyLoads = rides
            .mapNotNull { ride -> ride.loadForPMC()?.let { ride.startDate.toLocalDate() to it } }
            .groupBy({ it.first }, { it.second })
            .mapValues { (_, loads) -> loads.sum() }
            .toList()
        val pmc = FormCalculator.performanceManager(dailyLoads)
        val form = pmc.lastOrNull()
        val loads = pmc.map { it.dailyLoad }
        val acwr = FormCalculator.acwr(loads)

        // Readiness inputs (glucose deliberately absent).
        val lastSleep = sleepLogs.maxByOrNull { it.morningDate }
        val sleepHours = lastSleep?.hours
        val sleepAgeDays = lastSleep?.let {
            java.time.temporal.ChronoUnit.DAYS.between(it.morningDate, today).toDouble()
        } ?: Double.POSITIVE_INFINITY
        val sleepHistory = sleepLogs
            .filter { !it.morningDate.isBefore(today.minusDays(7)) }
            .map { it.hours }.average().takeIf { !it.isNaN() }

        // Stacking: was yesterday hard?
        val yesterdayRides = rides.filter { it.startDate.toLocalDate() == today.minusDays(1) }
        val yesterdayHardRide = yesterdayRides.any { (it.loadTSS ?: 0.0) >= 80.0 }
        val stacking = StackingScorer.score(
            yesterdayHardRide = yesterdayHardRide,
            yesterdayHardLegs = false,
            yesterdayAnyHard = yesterdayRides.isNotEmpty(),
            todayHard = false,
            hardDaysBanked = 0
        )

        val readinessInput = ReadinessCalculator.ReadinessInput(
            sleepHours = sleepHours,
            sleepAgeDays = sleepAgeDays,
            sleepHistoryHours = sleepHistory,
            formTSB = form?.tsb,
            recentLoad48to72h = loads.takeLast(3).sum().takeIf { loads.isNotEmpty() },
            typicalDailyLoad = loads.takeLast(28).average().takeIf { loads.size >= 7 },
            stackingScore = stacking
        )
        val readiness = ReadinessCalculator.calculate(readinessInput)

        // Muscle budgets (last 7 days).
        val sessionsLast7Days = rides
            .filter { !it.startDate.toLocalDate().isBefore(today.minusDays(7)) }
            .mapNotNull { ride ->
                ride.loadForPMC()?.let {
                    MuscleBudget.SessionLoad(ride.sport, "", it)
                }
            }
        val budgets = MuscleBudget.budgets(
            sessionsLast7Days = sessionsLast7Days,
            selectedSports = settings.let {
                // Selected sports come from onboarding; default to cycling + strength.
                setOf(com.cadence.app.model.Sport.CYCLING, com.cadence.app.model.Sport.STRENGTH)
            },
            hoursPerWeek = settings.maxHoursPerWeek,
            experience = com.cadence.app.model.ExperienceLevel.INTERMEDIATE
        )
        val overBudget = MuscleBudget.groupsOverBudget(budgets).map { it.displayName }

        // Daily decision (one per day; caller enforces once-daily).
        val decision = AdaptationEngine.dailyDecision(
            inputs = AdaptationEngine.AdaptationInputs(
                readinessScore = readiness.score,
                readinessBand = readiness.band?.label,
                formTSB = form?.tsb,
                atl = form?.atl,
                ctl = form?.ctl,
                acwr = acwr,
                sleepHours = sleepHours,
                muscleGroupsOverBudget = overBudget
            ),
            aggressiveness = settings.aggressiveness,
            isBeginner = false
        )

        // Week shape + phase.
        val weekShape = WeekPlanner.planWeek(
            hoursPerWeek = settings.maxHoursPerWeek,
            push = settings.aggressiveness,
            rideDays = settings.rideDaysPerWeek,
            strengthDays = settings.strengthDaysPerWeek,
            restDays = settings.restDaysPerWeek
        )
        val nextARace = events
            .filter { it.priority == com.cadence.app.model.RacePriority.A && !it.date.isBefore(today) }
            .minByOrNull { it.date }
        val weeksUntilARace = nextARace?.let {
            java.time.temporal.ChronoUnit.WEEKS.between(today, it.date).toInt()
        }
        val phase = AdaptationEngine.phaseTrajectory(
            weeksUntilARace = weeksUntilARace,
            currentPhase = AdaptationEngine.TrainingPhase.BASE,
            weekInPhase = 1
        )

        val todaysPlan = plans
            .flatMap { it.plannedSessions }
            .firstOrNull { it.date == today }

        // Coach decision voice (web v56): one positive "You can…" call.
        val plannedHard = todaysPlan?.sessionKind?.contains("quality", ignoreCase = true) == true
        val recommendationText = ReadinessCalculator.recommendationText(readiness.score, plannedHard)
        val ruleThatFired = ReadinessCalculator.ruleThatFired(
            formTsb = form?.tsb,
            formFloor = com.cadence.app.engine.ModelConstants.formFloor(settings.aggressiveness),
            acwr = acwr,
            readinessBand = readiness.band?.label
        )

        // RPE derivative model (web v57) + two-input adaptation layer.
        val chainRides = rides.map { ride ->
            RpeProgressionEngine.ChainRide(
                performedDate = ride.startDate.toLocalDate().toString(),
                title = ride.title,
                durationMin = ride.durationSec / 60,
                rpe = ride.rpe,
                objVerdict = ride.objVerdict,
                chainZone = ride.chainZone?.let { runCatching { RpeProgressionEngine.CycZone.valueOf(it.uppercase()) }.getOrNull() },
                chainRung = ride.chainRung,
                chainSource = ride.chainSource
            )
        }
        val formFloor = com.cadence.app.engine.ModelConstants.formFloor(settings.aggressiveness)
        val gate = RpeProgressionEngine.chainFormGate(form?.tsb, formFloor, acwr)
        val chainStates = RpeProgressionEngine.cyclingChainState(chainRides, gate.formOk)
        val progressionSignals = RpeProgressionEngine.progressionSignalsFrom(
            chainStates,
            RpeProgressionEngine.LoadInput(
                form = form?.tsb, formFloor = formFloor, formBelow2d = false,
                acwr = acwr, acwrTrigger = com.cadence.app.engine.ModelConstants.ACWR_TRIGGER,
                readinessLow = readiness.band?.label == "Poor" || readiness.band?.label == "Low",
                stacking = yesterdayHardRide
            )
        )
        // The adaptation layer can override the band call with its own "You can…" line.
        val finalRecommendation = when (progressionSignals.level) {
            RpeProgressionEngine.ProgLevel.REST, RpeProgressionEngine.ProgLevel.EASIER ->
                ReadinessCalculator.adaptationRecommendationText(
                    progressionSignals.level.name.lowercase(), progressionSignals.triggeredBy
                )
            else -> recommendationText
        }

        return CoachState(
            planSettings = settings,
            readiness = readiness,
            form = form,
            acwr = acwr,
            decision = decision,
            weekShape = weekShape,
            phase = phase,
            todayParagraph = null, // set by logTodaySession() once a session is logged
            todaysSessionTitle = todaysPlan?.title,
            ftpWatts = ftp,
            wattsPerKg = null,
            recommendationText = finalRecommendation,
            ruleThatFired = ruleThatFired,
            chainStates = chainStates,
            progressionSignals = progressionSignals,
            rpeAsk = progressionSignals.rpeAsk,
            weeklyBudgetLive = com.cadence.app.engine.StrengthProgression.weeklyBudgetLiveString(
                settings.maxHoursPerWeek, settings.aggressiveness
            )
        )
    }

    /** Accept the daily decision: record it so it flows to Train and the files. */
    fun acceptDecision() {
        val decision = _state.value.decision ?: return
        viewModelScope.launch {
            app.repository.recordAdaptation(
                AdaptationRecord(
                    date = LocalDate.now(),
                    title = _state.value.todaysSessionTitle ?: "Today's session",
                    decision = decision.adaptation.label,
                    whyLine = decision.whyLine,
                    inputsSummary = "readiness ${decision.inputs.readinessScore ?: "—"}, " +
                        "form ${decision.inputs.formTSB?.toInt() ?: "—"}, " +
                        "ACWR ${decision.inputs.acwr?.let { "%.2f".format(it) } ?: "—"}"
                )
            )
        }
    }

    /** Undo the daily decision: mark the latest record undone. */
    fun undoDecision() {
        viewModelScope.launch {
            val latest = app.repository.adaptations.value
                .filter { it.date == LocalDate.now() }
                .maxByOrNull { it.date }
                ?: return@launch
            app.repository.recordAdaptation(latest.copy(undone = true))
            _state.value = _state.value.copy(
                undoneDecisionIds = _state.value.undoneDecisionIds + latest.id
            )
        }
    }

    /** Easier/Harder dial readbacks (web v56): the pick is named back, plainly. */
    fun applyDialReadback(dial: String) {
        _state.value = _state.value.copy(
            dialReadback = when (dial) {
                "easier" -> ReadinessCalculator.easierReadback()
                "harder" -> ReadinessCalculator.harderReadback()
                else -> ReadinessCalculator.keepReadback()
            }
        )
    }

    /**
     * Push the current planned week to intervals.icu (web v59).
     * Planned sessions only — never .fit files. Auto-push runs on week
     * change from the caller; this is the manual card action.
     */
    fun pushWeekToIntervals(monday: LocalDate) {
        viewModelScope.launch {
            val plan = app.repository.weeklyPlans.value.firstOrNull { it.weekStartDate == monday }
                ?: run {
                    _state.value = _state.value.copy(pushLastMessage = "No sessions are planned for that week yet — nothing to push.")
                    return@launch
                }
            val service = com.cadence.app.services.IntervalsPushService(app.credentialStore)
            val ftp = app.preferences.ftpWatts()
            val items = plan.plannedSessions.map { session ->
                val isRide = session.sport == com.cadence.app.model.Sport.CYCLING
                com.cadence.app.services.IntervalsPushService.PushItemInput(
                    date = session.date,
                    kind = if (isRide) "ride" else "strength",
                    title = session.title,
                    description = "",
                    // Structured .zwo from the session's chain rung when the
                    // title names one (and a tested FTP is on file); null
                    // otherwise — the ride pushes as a plain calendar entry.
                    zwoText = if (isRide) com.cadence.app.services.IntervalsPushService.zwoForPlannedRide(session.title, session.plannedDurationMin, ftp) else null,
                    strengthLines = emptyList()
                )
            }
            val existing = app.repository.pushedEventsForWeek(monday)
            val (result, rows) = service.pushWeek(monday, items, existing)
            if (rows.isNotEmpty()) app.repository.savePushedEvents(rows)
            _state.value = _state.value.copy(
                pushLastMessage = result.message,
                pushNeedsPush = false
            )
        }
    }

    /** Refresh the push status for a week: does the live plan differ from the last push? */
    fun refreshPushStatus(monday: LocalDate) {
        viewModelScope.launch {
            val plan = app.repository.weeklyPlans.value.firstOrNull { it.weekStartDate == monday } ?: return@launch
            val existing = app.repository.pushedEventsForWeek(monday)
            val items = plan.plannedSessions.map { session ->
                com.cadence.app.services.IntervalsPushService.PushItemInput(
                    date = session.date,
                    kind = if (session.sport == com.cadence.app.model.Sport.CYCLING) "ride" else "strength",
                    title = session.title
                )
            }
            val service = com.cadence.app.services.IntervalsPushService(app.credentialStore)
            _state.value = _state.value.copy(pushNeedsPush = service.needsPush(items, existing))
        }
    }

    /** Build the Today paragraph from a logged session (numbers stay behind the link). */
    fun todayParagraphFor(feel: TodayAnalysis.SessionFeel, completedAsPlanned: Boolean, wasQualityDay: Boolean): String =
        TodayAnalysis.compose(
            TodayAnalysis.TodayInput(feel, completedAsPlanned, wasQualityDay)
        )

    /** Ask Cade (stub LLM) about today's plan. */
    suspend fun askCade(message: String): String {
        val s = _state.value
        return app.cadeLanguageModel.reply(
            message,
            CadeContext(
                readinessScore = s.readiness?.score,
                readinessBand = s.readiness?.band?.label,
                formTSB = s.form?.tsb,
                todayDecision = s.decision?.adaptation?.label,
                todayWhyLine = s.decision?.whyLine
            )
        )
    }
}
