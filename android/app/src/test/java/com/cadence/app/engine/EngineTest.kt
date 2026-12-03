package com.cadence.app.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

/**
 * Engine unit tests — pure Kotlin, no Android dependencies.
 * These mirror the live v3 snapshot values (Dec 1) so a regression
 * against the snapshot fails loudly here first.
 */
class EngineTest {

    // --- FormCalculator ---

    @Test fun `kCTL and kATL match the snapshot`() {
        assertEquals(0.024, ModelConstants.K_CTL, 0.001)
        assertEquals(0.133, ModelConstants.K_ATL, 0.001)
    }

    @Test fun `TSS formula`() {
        // 1 hour at NP 200 W with FTP 250 W: IF = 0.8, TSS = 64.0
        val tss = FormCalculator.tss(3600.0, 200.0, 250.0)
        assertEquals(64.0, tss ?: 0.0, 0.5)
    }

    @Test fun `TSS returns null on invalid input — never a fabricated load`() {
        assertNull(FormCalculator.tss(0.0, 200.0, 250.0))
        assertNull(FormCalculator.tss(3600.0, 0.0, 250.0))
        assertNull(FormCalculator.tss(3600.0, 200.0, 0.0))
    }

    @Test fun `session-RPE load`() {
        assertEquals(420.0, FormCalculator.sessionRPELoad(7, 60.0), 0.001)
    }

    @Test fun `PMC decays to zero load days honestly`() {
        val loads = listOf(
            LocalDate.of(2026, 11, 1) to 100.0,
            LocalDate.of(2026, 11, 2) to 0.0
        )
        val pmc = FormCalculator.performanceManager(loads)
        assertEquals(2, pmc.size)
        // Day 1 TSB uses yesterday's CTL/ATL (both 0).
        assertEquals(0.0, pmc[0].tsb, 0.001)
        // Day 2 CTL has risen from day 1's load.
        assertTrue(pmc[1].ctl > 0.0)
        assertTrue(pmc[1].atl > pmc[1].ctl) // ATL reacts faster
    }

    @Test fun `ACWR needs 28 days`() {
        assertNull(FormCalculator.acwr(List(27) { 50.0 }))
        val acwr = FormCalculator.acwr(List(28) { 50.0 })
        assertEquals(1.0, acwr ?: 0.0, 0.001)
    }

    @Test fun `form bands`() {
        assertEquals(FormCalculator.FormBand.RECHARGING, FormCalculator.formBand(30.0))
        assertEquals(FormCalculator.FormBand.FRESH, FormCalculator.formBand(12.0))
        assertEquals(FormCalculator.FormBand.MAINTAINING, FormCalculator.formBand(0.0))
        assertEquals(FormCalculator.FormBand.OPTIMAL_TRAINING, FormCalculator.formBand(-20.0))
        assertEquals(FormCalculator.FormBand.OVERLOADING, FormCalculator.formBand(-30.0))
    }

    // --- ReadinessCalculator ---

    @Test fun `empty readiness is an honest empty state, never a score`() {
        val result = ReadinessCalculator.calculate(ReadinessCalculator.ReadinessInput())
        assertNull(result.score)
        assertTrue(result.isEmptyState)
    }

    @Test fun `readiness bands`() {
        assertEquals(ReadinessCalculator.ReadinessBand.PRIME, ReadinessCalculator.ReadinessBand.bandForScore(95))
        assertEquals(ReadinessCalculator.ReadinessBand.HIGH, ReadinessCalculator.ReadinessBand.bandForScore(75))
        assertEquals(ReadinessCalculator.ReadinessBand.MODERATE, ReadinessCalculator.ReadinessBand.bandForScore(50))
        assertEquals(ReadinessCalculator.ReadinessBand.LOW, ReadinessCalculator.ReadinessBand.bandForScore(25))
        assertEquals(ReadinessCalculator.ReadinessBand.POOR, ReadinessCalculator.ReadinessBand.bandForScore(1))
    }

    @Test fun `v3 composite weights sum over present factors only`() {
        val input = ReadinessCalculator.ReadinessInput(
            sleepHours = 8.0, sleepAgeDays = 0.0,
            hrvMs = 50.0, hrvBaselineMs = 50.0, hrvAgeDays = 0.0,
            restingHRBpm = 55, restingHRBaselineBpm = 56,
            formTSB = 10.0,
            recentLoad48to72h = 100.0, typicalDailyLoad = 50.0,
            stackingScore = 100.0
        )
        val result = ReadinessCalculator.calculate(input)
        // Every factor scores 100 except load (100/150 = 0.67 -> 100) — score is 100.
        assertEquals(100, result.score)
    }

    @Test fun `stale sleep keeps a quarter of its weight`() {
        assertEquals(0.25, ReadinessCalculator.stalenessMultiplier(4.0, 3.0), 0.001)
        assertEquals(1.0, ReadinessCalculator.stalenessMultiplier(2.0, 3.0), 0.001)
    }

    // --- ZoneCalculator ---

    @Test fun `power zones scale from FTP 200`() {
        val zones = ZoneCalculator.powerZones(200)
        // Z2 Endurance 56-75% of 200 = 112-150 W.
        val z2 = zones.first { it.name == "Z2 Endurance" }
        assertEquals(112, z2.lowerWatts)
        assertEquals(150, z2.upperWatts)
    }

    @Test fun `watts per kg, never per lb`() {
        // 200 W at 75.0 kg = 2.67 W/kg.
        assertEquals(2.67, ZoneCalculator.wattsPerKg(200, 75.0) ?: 0.0, 0.01)
        assertNull(ZoneCalculator.wattsPerKg(200, 0.0))
    }

    @Test fun `sweet spot wins the overlap`() {
        val zone = ZoneCalculator.zoneForWatts(180, 200)
        assertEquals("Sweet spot", zone?.name)
    }

    // --- AdaptationEngine ---

    @Test fun `form floor by push`() {
        assertEquals(-10.0, AdaptationEngine.formFloor(1), 0.001)
        assertEquals(-25.0, AdaptationEngine.formFloor(4), 0.001)
        assertEquals(-30.0, AdaptationEngine.formFloor(5), 0.001)
    }

    @Test fun `ACWR above 1_3 eases first`() {
        val decision = AdaptationEngine.dailyDecision(
            AdaptationEngine.AdaptationInputs(acwr = 1.5, readinessBand = "High", readinessScore = 85),
            aggressiveness = 3, isBeginner = false
        )
        assertEquals(AdaptationEngine.DailyAdaptation.EASE, decision.adaptation)
    }

    @Test fun `poor readiness eases regardless`() {
        val decision = AdaptationEngine.dailyDecision(
            AdaptationEngine.AdaptationInputs(readinessBand = "Poor", readinessScore = 20),
            aggressiveness = 3, isBeginner = false
        )
        assertEquals(AdaptationEngine.DailyAdaptation.EASE, decision.adaptation)
    }

    @Test fun `high readiness plus low ACWR plus completed last session hardens`() {
        val decision = AdaptationEngine.dailyDecision(
            AdaptationEngine.AdaptationInputs(
                readinessBand = "High", readinessScore = 85,
                acwr = 0.5, lastSessionCompleted = true
            ),
            aggressiveness = 4, isBeginner = false
        )
        assertEquals(AdaptationEngine.DailyAdaptation.HARDEN, decision.adaptation)
    }

    @Test fun `capped weekly load respects swing caps`() {
        // Push 3: down 10% / up 15%. Proposed 200 on last week 100 -> capped at 115.
        assertEquals(115.0, AdaptationEngine.cappedWeeklyLoad(200.0, 100.0, 3), 0.001)
        // Proposed 50 on last week 100 -> capped at 90.
        assertEquals(90.0, AdaptationEngine.cappedWeeklyLoad(50.0, 100.0, 3), 0.001)
    }

    // --- WeekPlanner (live snapshot check) ---

    @Test fun `week shape formulas`() {
        val shape = WeekPlanner.planWeek(
            hoursPerWeek = 6.0, push = 3,
            rideDays = 3, strengthDays = 2, restDays = 1
        )
        assertEquals(270, shape.poolMinutes)
        assertEquals(60, shape.qualityMinutes) // round5(270*0.18)=50, clamped to 60
        assertEquals(95, shape.longRideMinutes)
        assertEquals(330.0, shape.weeklyBudgetLoad, 0.001)
    }

    // --- StackingScorer ---

    @Test fun `stacking scores match the snapshot`() {
        assertEquals(30.0, StackingScorer.score(true, false, true, true, 0), 0.001)
        assertEquals(65.0, StackingScorer.score(true, false, true, false, 0), 0.001)
        assertEquals(35.0, StackingScorer.score(false, true, true, true, 0), 0.001)
        assertEquals(70.0, StackingScorer.score(false, true, true, false, 0), 0.001)
        assertEquals(55.0, StackingScorer.score(false, false, true, true, 0), 0.001)
        assertEquals(20.0, StackingScorer.score(false, false, false, false, 2), 0.001)
    }

    // --- CapabilityTracker ---

    @Test fun `capability ratio bands match the snapshot`() {
        assertEquals(5, CapabilityTracker.levelFromRatio(1.05))
        assertEquals(4, CapabilityTracker.levelFromRatio(1.00))
        assertEquals(3, CapabilityTracker.levelFromRatio(0.95))
        assertEquals(2, CapabilityTracker.levelFromRatio(0.88))
        assertEquals(1, CapabilityTracker.levelFromRatio(0.50))
    }

    @Test fun `capability decays after 14 days`() {
        val (level, decayed) = CapabilityTracker.decayedLevel(
            5, LocalDate.of(2026, 11, 1), LocalDate.of(2026, 11, 30)
        )
        assertTrue(decayed)
        assertTrue(level < 5)
    }

    @Test fun `first completed session establishes level 1 or 2, nothing assumed`() {
        // Corrected rule (web v57): completion with no RPE HOLDS at level 1 —
        // completion proves capability, not ease; only an RPE moves a rung up.
        assertEquals(1, CapabilityTracker.levelAfterSession(null, true, null))
        assertEquals(2, CapabilityTracker.levelAfterSession(null, true, 5))
        assertEquals(1, CapabilityTracker.levelAfterSession(null, false, null))
    }

    // --- StrengthProgression ---

    @Test fun `top of range at RPE 7 or less steps up one rack increment`() {
        val step = StrengthProgression.nextStep(
            StrengthProgression.SessionOutcome(
                setRPEs = listOf(6, 7, 7), allSetsAtTopOfRange = true, missedRepsOrIncomplete = false
            ),
            currentWeightKg = 14.0,
            ownedWeightsKg = listOf(8.0, 12.0, 14.0, 16.0),
            consecutiveHardSessions = 0, isRecoveryWeek = false
        )
        assertEquals(StrengthProgression.NextStep.StepUp(16.0), step)
    }

    @Test fun `RPE 9 steps down`() {
        val step = StrengthProgression.nextStep(
            StrengthProgression.SessionOutcome(
                setRPEs = listOf(9), allSetsAtTopOfRange = false, missedRepsOrIncomplete = false
            ),
            currentWeightKg = 14.0,
            ownedWeightsKg = listOf(8.0, 12.0, 14.0, 16.0),
            consecutiveHardSessions = 0, isRecoveryWeek = false
        )
        assertEquals(StrengthProgression.NextStep.StepDown(12.0), step)
    }

    @Test fun `snap to rack never suggests a weight not owned`() {
        assertEquals(14.0, StrengthProgression.snapToRack(15.0, listOf(8.0, 12.0, 14.0)), 0.001)
        assertEquals(8.0, StrengthProgression.snapToRack(4.0, listOf(8.0, 12.0)), 0.001)
        assertNull(StrengthProgression.snapToRack(10.0, emptyList()))
    }

    @Test fun `three month gap resets progression`() {
        assertTrue(
            StrengthProgression.shouldResetProgression(
                LocalDate.of(2026, 8, 1), LocalDate.of(2026, 12, 1)
            )
        )
    }

    // --- TodayAnalysis: no numbers, ever ---

    @Test fun `today paragraph contains no digits`() {
        val paragraph = TodayAnalysis.compose(
            TodayAnalysis.TodayInput(
                TodayAnalysis.SessionFeel.STEADY_THROUGHOUT,
                completedAsPlanned = true, wasQualityDay = false
            )
        )
        assertTrue(paragraph.none { it.isDigit() })
        assertTrue(paragraph.split(". ").size >= 2)
    }

    // --- MuscleBudget ---

    @Test fun `muscle writes match the snapshot`() {
        val fractions = MuscleBudget.loadFractions(com.cadence.app.model.Sport.CYCLING, "")
        assertEquals(0.7, fractions[com.cadence.app.model.MuscleGroup.LEGS] ?: 0.0, 0.001)
        assertEquals(0.2, fractions[com.cadence.app.model.MuscleGroup.CORE] ?: 0.0, 0.001)
        assertEquals(0.1, fractions[com.cadence.app.model.MuscleGroup.ARMS_SHOULDERS] ?: 0.0, 0.001)
    }

    // --- RPE derivative model (web v57): the ONE engine ---

    private fun sweetSpotRide(date: String, rpe: Int?, verdict: String? = null) =
        RpeProgressionEngine.ChainRide(
            performedDate = date, title = "Sweet spot 2×10", durationMin = 47,
            rpe = rpe, objVerdict = verdict,
            chainZone = RpeProgressionEngine.CycZone.SWEETSPOT, chainRung = 1,
            chainSource = "power"
        )

    @Test fun `RPE table - two rides at 5 or under move up a rung`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 5), sweetSpotRide("2026-12-03", 4)), formOk = true
        )
        val st = states[RpeProgressionEngine.CycZone.SWEETSPOT]!!
        assertEquals(RpeProgressionEngine.CycDecision.UP, st.decision)
        assertEquals(2, st.nextRung)
        assertEquals(0.90, st.nextPct ?: 0.0, 0.001)
    }

    @Test fun `RPE table - RPE 2 once moves up immediately`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 2)), formOk = true
        )
        assertEquals(RpeProgressionEngine.CycDecision.UP, states[RpeProgressionEngine.CycZone.SWEETSPOT]!!.decision)
    }

    @Test fun `RPE table - 7 falling to 4 moves up at default minus 2`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 7), sweetSpotRide("2026-12-03", 4)), formOk = true
        )
        val st = states[RpeProgressionEngine.CycZone.SWEETSPOT]!!
        assertEquals(RpeProgressionEngine.CycDecision.UP, st.decision)
        assertEquals(0.88, st.nextPct ?: 0.0, 0.001)
    }

    @Test fun `RPE table - 7 to 5 holds the rung and bumps FTP plus 2`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 7), sweetSpotRide("2026-12-03", 5)), formOk = true
        )
        val st = states[RpeProgressionEngine.CycZone.SWEETSPOT]!!
        assertEquals(RpeProgressionEngine.CycDecision.BUMP, st.decision)
        assertEquals(0.92, st.nextPct ?: 0.0, 0.001)
    }

    @Test fun `RPE table - 5 to 7 holds the rung and drops FTP 2`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 5), sweetSpotRide("2026-12-03", 7)), formOk = true
        )
        val st = states[RpeProgressionEngine.CycZone.SWEETSPOT]!!
        assertEquals(RpeProgressionEngine.CycDecision.HOLD, st.decision)
        assertEquals(0.88, st.nextPct ?: 0.0, 0.001)
    }

    @Test fun `RPE table - 5 to 8 drops a rung at default plus 2`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 5), sweetSpotRide("2026-12-03", 8)), formOk = true
        )
        val st = states[RpeProgressionEngine.CycZone.SWEETSPOT]!!
        assertEquals(RpeProgressionEngine.CycDecision.DOWN, st.decision)
        assertEquals(0, st.nextRung)
        assertEquals(0.92, st.nextPct ?: 0.0, 0.001)
    }

    @Test fun `RPE table - RPE 9 once drops a rung immediately`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 9)), formOk = true
        )
        assertEquals(RpeProgressionEngine.CycDecision.DOWN, states[RpeProgressionEngine.CycZone.SWEETSPOT]!!.decision)
    }

    @Test fun `RPE table - two 8s hold, three 8s move`() {
        val two = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 8), sweetSpotRide("2026-12-03", 8)), formOk = true
        )
        assertEquals(RpeProgressionEngine.CycDecision.HOLD, two[RpeProgressionEngine.CycZone.SWEETSPOT]!!.decision)
        assertEquals(2, two[RpeProgressionEngine.CycZone.SWEETSPOT]!!.consecutiveEights)
        val three = RpeProgressionEngine.cyclingChainState(
            listOf(
                sweetSpotRide("2026-12-01", 8), sweetSpotRide("2026-12-03", 8),
                sweetSpotRide("2026-12-05", 8)
            ), formOk = true
        )
        // 90% - 4 = 86% crosses the 88% floor -> bound rule converts to a rung down.
        val st = three[RpeProgressionEngine.CycZone.SWEETSPOT]!!
        assertEquals(RpeProgressionEngine.CycDecision.DOWN, st.decision)
        assertEquals(0, st.nextRung)
    }

    @Test fun `RPE table - bouncing 6 and 7 holds`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 6), sweetSpotRide("2026-12-03", 7)), formOk = true
        )
        assertEquals(RpeProgressionEngine.CycDecision.HOLD, states[RpeProgressionEngine.CycZone.SWEETSPOT]!!.decision)
    }

    @Test fun `RPE table - anti-yo-yo keeps the rung after a drop`() {
        // Drop from rung 2 (RPE 9 at 3x8), then an easy ride at rung 1.
        val drop = RpeProgressionEngine.ChainRide(
            performedDate = "2026-12-01", title = "Sweet spot 3×8", durationMin = 50,
            rpe = 9, objVerdict = null,
            chainZone = RpeProgressionEngine.CycZone.SWEETSPOT, chainRung = 2, chainSource = "power"
        )
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(drop, sweetSpotRide("2026-12-03", 3)), formOk = true
        )
        val st = states[RpeProgressionEngine.CycZone.SWEETSPOT]!!
        assertEquals(RpeProgressionEngine.CycDecision.BUMP, st.decision)
        assertEquals(1, st.nextRung)
    }

    @Test fun `form gate blocks upward moves, never decreases`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 7), sweetSpotRide("2026-12-03", 4)), formOk = false
        )
        val st = states[RpeProgressionEngine.CycZone.SWEETSPOT]!!
        assertEquals(RpeProgressionEngine.CycDecision.HOLD, st.decision)
        assertEquals(RpeProgressionEngine.HoldCode.FORM_GATE, st.holdCode)
        val down = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 9)), formOk = false
        )
        assertEquals(RpeProgressionEngine.CycDecision.DOWN, down[RpeProgressionEngine.CycZone.SWEETSPOT]!!.decision)
    }

    @Test fun `missing RPE - Dec 1 ride completed on target holds at its demonstrated level, never seed`() {
        // The Dec 1 ride: Sweet spot 2x10, on target, no RPE, titled "Zwift ride".
        val dec1 = RpeProgressionEngine.ChainRide(
            performedDate = "2026-12-01", title = "Zwift ride", durationMin = 47,
            rpe = null, objVerdict = "on-target",
            chainZone = RpeProgressionEngine.CycZone.SWEETSPOT, chainRung = 1, chainSource = "power"
        )
        val states = RpeProgressionEngine.cyclingChainState(listOf(dec1), formOk = true)
        val st = states[RpeProgressionEngine.CycZone.SWEETSPOT]!!
        assertEquals(1, st.demonstratedRung)
        assertEquals("Sweet spot 2×10", st.demonstratedLabel)
        assertEquals(RpeProgressionEngine.CycDecision.HOLD, st.decision)
        assertEquals(RpeProgressionEngine.HoldCode.MISSING_RPE, st.holdCode)
        assertTrue(st.holdUnlock?.contains("log an RPE") == true)
    }

    @Test fun `missing RPE - bailed steps down`() {
        val states = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", null, "bailed")), formOk = true
        )
        assertEquals(RpeProgressionEngine.CycDecision.DOWN, states[RpeProgressionEngine.CycZone.SWEETSPOT]!!.decision)
    }

    @Test fun `adaptation layer - two straight 8s ease, three rest`() {
        val two = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 8), sweetSpotRide("2026-12-03", 8)), formOk = true
        )
        val sig2 = RpeProgressionEngine.progressionSignalsFrom(
            two, RpeProgressionEngine.LoadInput(null, -20.0, false, null, 1.3, false, false)
        )
        assertEquals(RpeProgressionEngine.ProgLevel.EASIER, sig2.level)
        assertEquals("rpe", sig2.triggeredBy)
        val three = RpeProgressionEngine.cyclingChainState(
            listOf(
                sweetSpotRide("2026-12-01", 8), sweetSpotRide("2026-12-03", 8),
                sweetSpotRide("2026-12-05", 8)
            ), formOk = true
        )
        val sig3 = RpeProgressionEngine.progressionSignalsFrom(
            three, RpeProgressionEngine.LoadInput(null, -20.0, false, null, 1.3, false, false)
        )
        assertEquals(RpeProgressionEngine.ProgLevel.REST, sig3.level)
    }

    @Test fun `adaptation layer - both inputs agreeing is named`() {
        val two = RpeProgressionEngine.cyclingChainState(
            listOf(sweetSpotRide("2026-12-01", 8), sweetSpotRide("2026-12-03", 8)), formOk = true
        )
        val sig = RpeProgressionEngine.progressionSignalsFrom(
            two, RpeProgressionEngine.LoadInput(-25.0, -20.0, false, null, 1.3, false, false)
        )
        assertTrue(sig.bothAgree)
        assertEquals("both", sig.triggeredBy)
    }

    // --- Per-exercise progression (web v53) ---

    @Test fun `cost divisor 82_7 calibrates the Dec 2 anchor`() {
        assertEquals(82.7, ModelConstants.STRENGTH_COST_DIVISOR_DEFAULT, 0.001)
        assertEquals(45.0, StrengthProgression.strengthLoadFromCost(3721.0, 82.7), 0.5)
        assertEquals(45.0, FormCalculator.strengthLoadFromCost(3721.0), 0.5)
    }

    @Test fun `Dec 9 prescriptions - Goblet squat down 24 to 22, Bulgarian and KB deadlift up 14 to 16`() {
        val rack = listOf(8.0, 12.0, 14.0, 16.0, 18.0, 20.0, 22.0, 24.0)
        val goblet = StrengthProgression.LibExercise("Goblet squat", "kettlebell", 10, null, 3, "8–10", false, true)
        val missed = StrengthProgression.ExerciseHistory(
            date = "2026-12-02", sessionRpe = 7, topWeightKg = 24.0,
            setsLogged = 3, setsCompleted = 2, bestReps = 10, bestSeconds = null
        )
        assertEquals(22.0, StrengthProgression.progressionCore(goblet, missed, rack, null, false).weightKg ?: 0.0, 0.001)
        val bulgarian = StrengthProgression.LibExercise("Bulgarian split squat", "kettlebell", 10, null, 3, "8–10", true, true)
        val topped = StrengthProgression.ExerciseHistory(
            date = "2026-12-02", sessionRpe = 7, topWeightKg = 14.0,
            setsLogged = 3, setsCompleted = 3, bestReps = 10, bestSeconds = null
        )
        assertEquals(16.0, StrengthProgression.progressionCore(bulgarian, topped, rack, null, false).weightKg ?: 0.0, 0.001)
        val kbdl = StrengthProgression.LibExercise("Kettlebell deadlift", "kettlebell", 10, null, 3, "8–10", false, true)
        assertEquals(16.0, StrengthProgression.progressionCore(kbdl, topped, rack, null, false).weightKg ?: 0.0, 0.001)
    }

    @Test fun `session sub-budgets split the weekly budget by planned-load share`() {
        // 8 h/week, push 4 -> 484 load.
        val budget = WeekPlanner.weeklyBudgetLoad(8.0, 4)
        assertEquals(484.0, budget, 0.001)
        val subs = StrengthProgression.subBudgets(budget, mapOf("Wed legs" to 45.0, "Fri upper" to 45.0))
        assertEquals(242.0, subs["Wed legs"] ?: 0.0, 0.001)
        assertEquals(242.0, subs["Fri upper"] ?: 0.0, 0.001)
        assertTrue(StrengthProgression.weeklyBudgetLiveString(8.0, 4).contains("484"))
    }

    @Test fun `loadEstimated is true only when RPE is missing AND there is no cost`() {
        assertTrue(FormCalculator.loadEstimated(null, null))
        assertTrue(!FormCalculator.loadEstimated(3721.0, null))
        assertTrue(!FormCalculator.loadEstimated(null, 7))
        assertTrue(!FormCalculator.loadEstimated(3721.0, 7))
    }

    @Test fun `one volume function - cost and volume are the same computation`() {
        val sets = listOf(
            FormCalculator.VolumeSet(24.0, false, 10, null, false, true),
            FormCalculator.VolumeSet(24.0, false, 10, null, false, true),
            FormCalculator.VolumeSet(24.0, false, 10, null, false, true)
        )
        assertEquals(720.0, FormCalculator.volumeKgOf(sets, null) ?: 0.0, 0.001)
        val perSide = listOf(FormCalculator.VolumeSet(16.0, false, 10, null, true, true))
        assertEquals(320.0, FormCalculator.volumeKgOf(perSide, null) ?: 0.0, 0.001)
        assertNull(FormCalculator.volumeKgOf(emptyList(), null))
    }

    @Test fun `small-dose eccentrics cap at 2x3 until the strict version is owned`() {
        val neg = StrengthProgression.LibExercise("Negative pull-up", "bodyweight", 5, null, 3, "3–5", false, false)
        val hist = StrengthProgression.ExerciseHistory(
            date = "2026-12-02", sessionRpe = 6, topWeightKg = null,
            setsLogged = 3, setsCompleted = 3, bestReps = 5, bestSeconds = null
        )
        val out = StrengthProgression.progressionFromHistory(neg, hist, emptyList(), null, false, doseOwned = false)
        assertTrue(out.sets <= 2)
        assertTrue((out.reps ?: 99) <= 3)
    }

    // --- Chain inference (web v58) ---

    private fun sweetSpotPower(): List<Int> {
        val power = mutableListOf<Int>()
        repeat(300) { power.add(120) } // warmup
        repeat(600) { power.add(210) } // 10 min at 90% of 233
        repeat(300) { power.add(100) } // rest
        repeat(600) { power.add(210) } // 10 min at 90%
        repeat(300) { power.add(120) } // cooldown
        return power
    }

    @Test fun `power inference reads Sweet spot 2x10 from the blocks, never the title`() {
        val inf = ChainInference.inferChainFromPower(sweetSpotPower(), 233)
        assertEquals("power", inf.source)
        assertEquals(RpeProgressionEngine.CycZone.SWEETSPOT, inf.zone)
        assertEquals(1, inf.rung)
        assertEquals("on-target", inf.verdict)
    }

    @Test fun `power inference - spiky MTB power is unstructured`() {
        val power = List(3600) { i -> if (i % 2 == 0) 0 else 420 }
        val inf = ChainInference.inferChainFromPower(power, 233)
        assertEquals("unstructured", inf.source)
        assertNull(inf.zone)
        assertEquals(-1, inf.rung)
    }

    @Test fun `power inference - short stream has no chain signal`() {
        val inf = ChainInference.inferChainFromPower(List(300) { 200 }, 233)
        assertEquals("unstructured", inf.source)
    }

    @Test fun `objective verdict from blocks - on target, turned down, bailed`() {
        val ftp = 233
        val onTarget = listOf(
            ChainInference.PlannedBlock("Work 1", 210, 210),
            ChainInference.PlannedBlock("Work 2", 210, 208)
        )
        assertEquals("on-target", ChainInference.objectiveVerdictFromBlocks(onTarget, ftp))
        val turnedDown = listOf(
            ChainInference.PlannedBlock("Work 1", 210, 210),
            ChainInference.PlannedBlock("Work 2", 210, 210),
            ChainInference.PlannedBlock("Work 3", 210, 170),
            ChainInference.PlannedBlock("Work 4", 210, 165)
        )
        assertEquals("struggled", ChainInference.objectiveVerdictFromBlocks(turnedDown, ftp))
        val bailed = listOf(
            ChainInference.PlannedBlock("Work 1", 210, null),
            ChainInference.PlannedBlock("Work 2", 210, null),
            ChainInference.PlannedBlock("Work 3", 210, 200)
        )
        assertEquals("bailed", ChainInference.objectiveVerdictFromBlocks(bailed, ftp))
    }

    // --- Dedupe (P0) ---

    @Test fun `dedupe - same date and distance within 0_02 km is the same ride`() {
        val a = RideDedupe.RideIdentity("2026-12-01", 42.10, "09:00")
        val b = RideDedupe.RideIdentity("2026-12-01", 42.11, "09:30")
        assertTrue(RideDedupe.isSameRide(a, b))
        val different = RideDedupe.RideIdentity("2026-12-01", 38.0, "09:00")
        assertTrue(!RideDedupe.isSameRide(a, different))
        val farApart = RideDedupe.RideIdentity("2026-12-01", 42.10, "15:00")
        assertTrue(!RideDedupe.isSameRide(a, farApart))
    }

    // --- Forensic analysis (web v56) ---

    @Test fun `HR drift splits halves at plus-minus 12 W of the reference`() {
        val power = List(1200) { 200 }
        val hr = List(600) { 150 } + List(600) { 155 }
        val drift = FitSessionAnalysis.hrDrift(power, hr, 200)
        assertEquals(150, drift.firstHr)
        assertEquals(155, drift.secondHr)
        assertEquals(5, drift.driftBpm)
    }

    @Test fun `decoupling qualifies only on steady rides`() {
        val power = List(1200) { 200 }
        val hr = List(600) { 150 } + List(600) { 155 }
        val analysis = FitSessionAnalysis.analyse(power, hr, List(1200) { 90 }, 233, 20, 200, 40.0)
        assertTrue(analysis.decoupling.qualifies)
        assertEquals(1.33, analysis.decoupling.firstPwHr ?: 0.0, 0.01)
        assertEquals(1.31, analysis.efficiencyFactor ?: 0.0, 0.02)
        val short = FitSessionAnalysis.analyse(
            List(300) { 200 }, List(300) { 150 }, List(300) { 90 }, 233, 5, 200, 10.0
        )
        assertTrue(!short.decoupling.qualifies)
        assertTrue(short.decoupling.reason.contains("not steady enough", ignoreCase = true))
    }

    @Test fun `mean-max powers come from the stream, short durations are null`() {
        val power = List(300) { 300 }
        val mm = FitSessionAnalysis.meanMaxPowers(power)
        assertEquals(300, mm.first { it.durationSec == 5 }.watts)
        assertEquals(300, mm.first { it.durationSec == 60 }.watts)
        assertNull(mm.first { it.durationSec == 600 }.watts)
    }

    // --- Coach decision voice (web v56) ---

    @Test fun `recommendation text is always You can, never should or must`() {
        listOf(null, 90, 60, 30, 10).forEach { score ->
            val text = ReadinessCalculator.recommendationText(score, false)
            assertTrue(text.startsWith("You can"))
            assertTrue(!text.contains("should", ignoreCase = true))
            assertTrue(!text.contains("must", ignoreCase = true))
        }
        assertEquals("You can go as planned.", ReadinessCalculator.recommendationText(80, false))
        assertEquals("You can rest today and let form come back.", ReadinessCalculator.recommendationText(10, false))
    }

    @Test fun `intervals push external id is deterministic`() {
        val id = com.cadence.app.services.IntervalsPushService.externalId(
            java.time.LocalDate.of(2026, 12, 7), "ride", "Tue · Sweet spot 2×10"
        )
        assertEquals("ftv3-2026-12-07-ride-sweet-spot-2-10", id)
    }

    @Test fun `planned sweet spot ride builds structured zwo from its rung`() {
        val zwo = com.cadence.app.services.IntervalsPushService.zwoForPlannedRide(
            "Sweet spot 2×10", 47, 233
        )
        assertTrue(zwo != null)
        assertTrue(zwo!!.contains("IntervalsT"))
        assertTrue(zwo.contains("Repeat=\"2\""))
        assertTrue(zwo.contains("OnDuration=\"600\""))
        assertTrue(zwo.contains("OnPower=\"0.9\""))
        // No tested FTP, no title match, or no structure: plain calendar entry, never invented.
        assertNull(com.cadence.app.services.IntervalsPushService.zwoForPlannedRide("Sweet spot 2×10", 47, null))
        assertNull(com.cadence.app.services.IntervalsPushService.zwoForPlannedRide("Zwift ride", 47, 233))
    }
}
