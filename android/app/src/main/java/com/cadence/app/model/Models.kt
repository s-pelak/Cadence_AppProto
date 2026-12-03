package com.cadence.app.model

import com.cadence.app.engine.FormCalculator
import java.time.LocalDate
import java.time.LocalDateTime
import java.util.UUID

/**
 * Data models — hand-port of Swift `Cadence/Models/*.swift`
 * (AthleteProfile, Ride, Strength, Food, GlucoseSleep, RaceEvent,
 * Planning). Room entities live in `data/AppDatabase.kt` and mirror
 * these classes field for field; these are the in-memory models the
 * UI and engine use.
 *
 * The app ships EMPTY: every list starts empty, every optional starts
 * null, FTP starts unset (0 = unset, never invented).
 */

// MARK: - Athlete profile

data class AthleteProfile(
    val id: String = UUID.randomUUID().toString(),
    val name: String? = null,
    val sex: Sex? = null,
    val birthYear: Int? = null,
    val bodyWeightKg: Double? = null,
    val ftpWatts: Int? = null,
    /** FTP test date; FTP outlook uses a tested FTP only if <2 months old. */
    val ftpTestDate: LocalDate? = null,
    val lthrBpm: Int? = null,
    /** LTHR labelled "estimated" unless tested. */
    val lthrTested: Boolean = false,
    val units: UnitsPreference = UnitsPreference.IMPERIAL,
    val experience: ExperienceLevel = ExperienceLevel.NEWBIE,
    val selectedSports: Set<Sport> = emptySet(),
    val cyclingDiscipline: CyclingDiscipline = CyclingDiscipline.GENERAL_FITNESS,
    val runningDiscipline: RunningDiscipline = RunningDiscipline.GENERAL_FITNESS,
    val strengthDiscipline: StrengthDiscipline = StrengthDiscipline.GENERAL_FITNESS,
    val riderType: RiderType? = null
) {
    /** W/kg = FTP / body weight (kg). Always W/kg, never W/lb. */
    val wattsPerKg: Double?
        get() = if (ftpWatts != null && bodyWeightKg != null && bodyWeightKg > 0) {
            ftpWatts / bodyWeightKg
        } else null

    /** FTP outlook uses a tested FTP only if it is less than 2 months old. */
    fun hasFreshTestedFtp(today: LocalDate = LocalDate.now()): Boolean {
        if (ftpWatts == null || ftpTestDate == null) return false
        return !ftpTestDate.isBefore(today.minusMonths(2))
    }
}

data class FTPTest(
    val id: String = UUID.randomUUID().toString(),
    val date: LocalDate,
    val ftpWatts: Int,
    val method: String // e.g. "Ramp test", "20-min test"
)

data class WeighIn(
    val id: String = UUID.randomUUID().toString(),
    val date: LocalDate,
    val weightKg: Double,
    val source: WeighInSource = WeighInSource.MANUAL
)

// MARK: - Ride

/**
 * A cycling activity. The .fit file is the source of truth for ride
 * analysis: a ride's power, HR and cadence come ONLY from its stored
 * .fit record stream — never from Health Connect aggregates and never
 * from intervals.icu aggregates. A ride with no stored .fit says so
 * plainly and substitutes nothing, and a file with no power stream is
 * never read off HR.
 *
 * Power fields are null when there is no power meter — never zero-filled.
 */
data class Ride(
    val id: String = UUID.randomUUID().toString(),
    /** intervals.icu activity ID, when imported from there. Dedupe key. */
    val externalActivityId: String? = null,
    val startDate: LocalDateTime,
    val endDate: LocalDateTime? = null,
    val title: String = "",
    val sport: Sport = Sport.CYCLING,
    /** Moving / elapsed seconds as parsed; both stored when available. */
    val durationSec: Int = 0,
    val elapsedSec: Int? = null,
    /** Stored metric (km). */
    val distanceKm: Double? = null,
    val avgPowerW: Int? = null,
    val maxPowerW: Int? = null,
    val normalizedPowerW: Int? = null,
    val avgHRBpm: Int? = null,
    val maxHRBpm: Int? = null,
    val avgCadenceRpm: Int? = null,
    /** "Load" in intervals.icu terminology (TSS). */
    val loadTSS: Double? = null,
    val rpe: Int? = null,
    val readinessNote: String? = null,
    val source: RideSource = RideSource.MANUAL,
    val syncStatus: RideSyncStatus = RideSyncStatus.NOT_SYNCED,
    /** True when the Zwift 2094 local_timestamp fix was applied on import. */
    val timestampFixed: Boolean = false,
    /** Path to the stored .fit file bytes, for re-analysis and for the manual Push-to-intervals upload. */
    val fitFilePath: String? = null,
    /** Power-inference chain match (web v58): zone demonstrated by the .fit power stream, never the title. */
    val chainZone: String? = null,
    val chainRung: Int? = null,
    /** "power" | "unstructured" | null (never analysed). */
    val chainSource: String? = null,
    val chainNote: String = "",
    /** Objective verdict for the missing-RPE fallback: "on-target" | "struggled" | "bailed". */
    val objVerdict: String? = null
) {
    /** True when this ride may show the "Sync to intervals" button: ONLY rides the user manually added via a .fit file, future files only. Never on imported / synced rides. Never auto-pushed. */
    val canPushToIntervals: Boolean get() = source == RideSource.FIT_FILE && fitFilePath != null

    /** True when this ride has a stored .fit record stream to analyse. */
    val hasFitRecordStream: Boolean get() = fitFilePath != null

    /** Load for the PMC, preferring power-based TSS and falling back to session-RPE load when there is no power. Null only when neither exists. */
    fun loadForPMC(): Double? {
        if (loadTSS != null) return loadTSS
        if (rpe != null) return FormCalculator.sessionRPELoad(rpe, durationSec / 60.0)
        return null
    }

    /** Cross-source identity for dedupe (P0): same date + distance within 0.02 km, starts within 75 min when both carry one. */
    fun identity(): com.cadence.app.engine.RideDedupe.RideIdentity {
        val date = startDate.toLocalDate().toString()
        val hhmm = "%02d:%02d".format(startDate.hour, startDate.minute)
        return com.cadence.app.engine.RideDedupe.RideIdentity(date, distanceKm, hhmm)
    }
}

data class PowerCurvePoint(
    val id: String = UUID.randomUUID().toString(),
    val durationSec: Int,
    val watts: Int,
    /** Null for an aggregated (per-period) point that belongs to no single ride. */
    val rideId: String? = null
)

data class FuelingEntry(
    val id: String = UUID.randomUUID().toString(),
    val timestamp: LocalDateTime,
    val description: String = "",
    val carbsGrams: Double = 0.0,
    val rideId: String? = null
)

// MARK: - Strength

data class StrengthSession(
    val id: String = UUID.randomUUID().toString(),
    val date: LocalDateTime,
    val kind: StrengthSessionKind,
    val durationMin: Int = 0,
    val rpe: Int? = null,
    val exercises: List<SessionExercise> = emptyList(),
    val notes: String? = null
) {
    /** Session-RPE load for the PMC / muscle budget. */
    fun loadForPMC(): Double? =
        rpe?.let { FormCalculator.sessionRPELoad(it, durationMin.toDouble()) }

    /**
     * Summed exercise cost of the logged sets (ONE volume function —
     * see FormCalculator.volumeKgOf). A session saved with no completion
     * ticks at all counts its sets as done (same fallback as the web).
     */
    fun sessionCostKg(bodyKg: Double?): Double? {
        val sets = exercises.flatMap { ex ->
            ex.sets.map { set ->
                FormCalculator.VolumeSet(
                    weightKg = set.weightKg, bodyweight = set.weightKg == null,
                    reps = set.actualReps, seconds = null,
                    perSide = false, completed = set.completed
                )
            }
        }
        if (sets.isEmpty()) return null
        val anyTick = sets.any { it.completed }
        val effective = if (anyTick) sets else sets.map { it.copy(completed = true) }
        return FormCalculator.volumeKgOf(effective, bodyKg)
    }

    /** Cost-derived load for the PMC (cost ÷ 82.7), falling back to strengthTss when the session has no sets. */
    fun loadForPMCWithCost(bodyKg: Double?, divisor: Double = com.cadence.app.engine.ModelConstants.STRENGTH_COST_DIVISOR_DEFAULT): Double =
        FormCalculator.strengthSessionLoad(durationMin, rpe, sessionCostKg(bodyKg), divisor)

    /** loadEstimated (P0): true ONLY when RPE is missing AND there is no cost. */
    fun loadEstimated(bodyKg: Double?): Boolean =
        FormCalculator.loadEstimated(sessionCostKg(bodyKg), rpe)
}

data class SessionExercise(
    val id: String = UUID.randomUUID().toString(),
    val exerciseName: String,
    val sets: List<SetEntry> = emptyList()
)

data class SetEntry(
    val id: String = UUID.randomUUID().toString(),
    /** Target reps set by the coach. */
    val targetReps: Int? = null,
    /** Actual reps logged by the user. An incomplete set is flagged and repeated rather than progressed. */
    val actualReps: Int? = null,
    val weightKg: Double? = null,
    val rpe: Int? = null,
    val completed: Boolean = false
) {
    val isIncomplete: Boolean get() = completed && actualReps != null && targetReps != null && actualReps < targetReps
}

data class ExerciseDefinition(
    val name: String,
    val muscleGroup: MuscleGroup,
    val sessionKind: StrengthSessionKind,
    val requiredEquipmentKinds: List<String> = emptyList(),
    val isBodyweight: Boolean = false,
    val movementPattern: String
) {
    /** True when the exercise can be done with the equipment the user owns. */
    fun isAvailable(ownedKinds: Set<EquipmentKind>, preset: EquipmentPreset): Boolean {
        if (preset == EquipmentPreset.FULL_GYM) return true
        if (isBodyweight) return true
        if (requiredEquipmentKinds.isEmpty()) return true
        return requiredEquipmentKinds.any { raw ->
            ownedKinds.any { it.rawValue == raw }
        }
    }
}

data class EquipmentItem(
    val id: String = UUID.randomUUID().toString(),
    val kind: EquipmentKind,
    val label: String,
    /** Owned weight in kg, for kettlebells / dumbbells / barbells. */
    val weightKg: Double? = null
)

// MARK: - Food

data class Meal(
    val id: String = UUID.randomUUID().toString(),
    val date: LocalDate,
    val type: MealType,
    val title: String = "",
    val carbsGrams: Double? = null,
    val proteinGrams: Double? = null,
    val fatGrams: Double? = null,
    val calories: Int? = null,
    val insulinUnits: Double? = null,
    /** Insulin is logged for the user's own retrospective only. Never dosing advice. */
    val notes: String? = null
)

data class SupplementItem(
    val name: String,
    val dose: String,
    val taken: Boolean = false
) {
    companion object {
        /** The core five supplements tracked by the app. */
        fun coreFive(): List<SupplementItem> = listOf(
            SupplementItem("Creatine", "5 g"),
            SupplementItem("Vitamin D", "2000 IU"),
            SupplementItem("Omega-3", "1 g"),
            SupplementItem("Magnesium", "400 mg"),
            SupplementItem("Protein", "1 scoop")
        )
    }
}

data class SupplementLog(
    val id: String = UUID.randomUUID().toString(),
    val date: LocalDate,
    val items: List<SupplementItem> = SupplementItem.coreFive()
)

data class AlcoholLog(
    val id: String = UUID.randomUUID().toString(),
    val date: LocalDate,
    val drinks: Int = 0,
    val note: String? = null
)

// MARK: - Glucose & sleep

data class GlucoseReading(
    val id: String = UUID.randomUUID().toString(),
    val timestamp: LocalDateTime,
    val valueMgDl: Double,
    val context: GlucoseContext = GlucoseContext.CGM,
    val source: GlucoseSource = GlucoseSource.DEXCOM_SHARE,
    val granularity: GlucoseGranularity = GlucoseGranularity.FIVE_MINUTE,
    val trend: String? = null
)

object GlucoseStats {
    /** Time in range (70-180 mg/dL) as a fraction 0-1. Null with no readings. */
    fun timeInRange(readings: List<GlucoseReading>, low: Double = 70.0, high: Double = 180.0): Double? {
        if (readings.isEmpty()) return null
        return readings.count { it.valueMgDl in low..high }.toDouble() / readings.size
    }

    fun averageMgDl(readings: List<GlucoseReading>): Double? {
        if (readings.isEmpty()) return null
        return readings.sumOf { it.valueMgDl } / readings.size
    }

    /** Glucose Management Indicator from mean glucose. */
    fun gmi(meanMgDl: Double): Double = 3.31 + 0.02392 * meanMgDl

    fun coefficientOfVariation(readings: List<GlucoseReading>): Double? {
        val mean = averageMgDl(readings) ?: return null
        if (mean <= 0) return null
        val variance = readings.sumOf { (it.valueMgDl - mean) * (it.valueMgDl - mean) } / readings.size
        return kotlin.math.sqrt(variance) / mean * 100.0
    }

    /** True when the readings cover the window at 5-minute granularity (no gaps > 10 min). */
    fun hasFiveMinuteCoverage(readings: List<GlucoseReading>, window: ClosedRange<LocalDateTime>): Boolean {
        val inWindow = readings.filter { it.timestamp in window }.sortedBy { it.timestamp }
        if (inWindow.size < 2) return false
        for (i in 1 until inWindow.size) {
            val gapMin = java.time.Duration.between(inWindow[i - 1].timestamp, inWindow[i].timestamp).toMinutes()
            if (gapMin > 10) return false
        }
        return true
    }
}

data class SleepLog(
    val id: String = UUID.randomUUID().toString(),
    val morningDate: LocalDate,
    val hours: Double,
    val restfulness: RestfulnessLabel? = null,
    val source: SleepSource = SleepSource.HEALTH_CONNECT
)

// MARK: - Race events

data class RaceEvent(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val date: LocalDate,
    val priority: RacePriority,
    val type: RaceType,
    val distanceMiles: Double? = null,
    val notes: String? = null
)

// MARK: - Planning

data class TrainingPlanSettings(
    val id: String = UUID.randomUUID().toString(),
    val restDaysPerWeek: Int = 1,
    val strengthDaysPerWeek: Int = 2,
    val rideDaysPerWeek: Int = 3,
    /** Training load as a RANGE (min/max), in hours per week. */
    val minHoursPerWeek: Double = 5.0,
    val maxHoursPerWeek: Double = 8.0,
    /** 1 = total beginner / just starting out; 5 = experienced athlete. Sets the RATE of adaptation, never overrides physiology. */
    val aggressiveness: Int = 3,
    val targetedVsOverall: String = "overall",
    val splitPreference: String? = null,
    /** Hours available this week (also set per-week in Coach). */
    val timeAvailableHoursPerWeek: Double? = null,
    /** Multi-select cycling priorities. */
    val cyclingPriorities: List<String> = emptyList(),
    /** Multi-select strength priorities. */
    val strengthPriorities: List<String> = emptyList(),
    /** Ranked goals across cycling + strength together. Ranking is emphasis/ordering only, NOT a hard cap. */
    val rankedGoals: List<String> = emptyList(),
    /** Weekdays (1=Mon..7=Sun) the user cannot train — HARD mandatory rest. */
    val cantTrainDays: List<Int> = emptyList(),
    val adaptationMode: AdaptationMode = AdaptationMode.SUGGEST
)

enum class WeeklyStrengthDecision { KEEP, LOWER, RAISE }
enum class WeeklyCyclingDecision { EASIER, KEEP, HARDER }
enum class PlannedSessionStatus { PLANNED, DONE, MISSED, SKIPPED, OVERRIDDEN }
enum class SessionOverride { NONE, EASIER, HARDER }

data class PlannedSession(
    val id: String = UUID.randomUUID().toString(),
    val date: LocalDate,
    val title: String = "",
    val sport: Sport = Sport.CYCLING,
    val sessionKind: String = "",
    val plannedDurationMin: Int = 0,
    /** Planned NP target in watts, for cycling quality sessions. */
    val plannedNPWatts: Int? = null,
    /** Planned sets, for strength sessions. */
    val plannedSets: Int? = null,
    val status: PlannedSessionStatus = PlannedSessionStatus.PLANNED,
    val override: SessionOverride = SessionOverride.NONE,
    /** Actual load once completed (TSS, or session-RPE load). */
    val actualLoad: Double? = null,
    /** Linked logged ride / strength session, once done. */
    val loggedRecordId: String? = null
)

data class WeeklyPlan(
    val id: String = UUID.randomUUID().toString(),
    val weekStartDate: LocalDate,
    val timeAvailableHours: Double? = null,
    val strengthDecision: WeeklyStrengthDecision? = null,
    val cyclingDecision: WeeklyCyclingDecision? = null,
    val macroTweaksJson: String? = null,
    /** Generated .zwo file names for this week's trainer rides. */
    val zwoFileNames: List<String> = emptyList(),
    /** Phase label, e.g. "Base week 1 of 3". */
    val phaseLabel: String? = null,
    val plannedSessions: List<PlannedSession> = emptyList()
) {
    /** Today's planned session, if any. "Missed a session?" applies only to the session planned for TODAY, current week only. */
    fun sessionPlannedOn(date: LocalDate): PlannedSession? =
        plannedSessions.firstOrNull { it.date == date }
}

// MARK: - Badges / awards

enum class BadgeTier { BRONZE, SILVER, GOLD, PLATINUM }
enum class BadgeCategory { CYCLING, POWER, STRENGTH, CONSISTENCY, RECOVERY, RACING }

/**
 * HONESTY RULE: awards are earned ONLY from actual logged activity.
 * Never from a number typed in onboarding. Entering an FTP in
 * onboarding earns ZERO awards. A wiped app shows ZERO earned awards.
 * earnedDate stays null until the badge is genuinely earned from a
 * logged record; nothing in onboarding or settings may set it.
 */
data class BadgeDefinition(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val category: BadgeCategory,
    val tier: BadgeTier,
    /** Numeric threshold and its unit, e.g. 100 + "km". */
    val thresholdValue: Double,
    val thresholdUnit: String,
    /** Secret achievements are masked until earned. */
    val isSecret: Boolean = false,
    /** Null until earned from logged activity. Never set by onboarding. */
    val earnedDate: LocalDate? = null
)

// MARK: - Adaptation record (Debug / undo)

data class AdaptationRecord(
    val id: String = UUID.randomUUID().toString(),
    val date: LocalDate,
    val title: String,
    val decision: String,
    val whyLine: String,
    val inputsSummary: String,
    val undone: Boolean = false
)
