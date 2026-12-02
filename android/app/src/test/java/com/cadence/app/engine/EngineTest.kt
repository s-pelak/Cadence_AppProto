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
        assertEquals(2, CapabilityTracker.levelAfterSession(null, true, null))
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
}
