import Foundation
import SwiftData

// MARK: - TrainingPlanSettings
//
// Plan Setup (Settings → My plan). Stored; generated plans are stored
// as WeeklyPlan so Coach can display what was prescribed vs what was
// done. Changing these immediately affects Coach prescriptions, strength
// weight suggestions and exercise selection.

@Model
final class TrainingPlanSettings {
    var id: UUID
    var restDaysPerWeek: Int
    var strengthDaysPerWeek: Int
    var rideDaysPerWeek: Int
    /// Training load as a RANGE (min/max steppers in UI), so coaching
    /// can be flexible. Hours per week.
    var minHoursPerWeek: Double
    var maxHoursPerWeek: Double
    /// 1 = total beginner / just starting out; 5 = experienced athlete.
    /// Sets the RATE of adaptation, never overrides physiology.
    var aggressiveness: Int
    /// Targeted = focused workouts for a specific quality;
    /// overall = general training.
    var targetedVsOverall: String
    /// Split design, e.g. "legs / upper+core" for 2 strength days.
    var splitPreference: String?
    /// Hours available this week (also set per-week in Coach).
    var timeAvailableHoursPerWeek: Double?
    /// Multi-select cycling priorities. Raw GoalKind / priority strings.
    var cyclingPriorities: [String]
    /// Multi-select strength priorities.
    var strengthPriorities: [String]
    /// Ranked goals across cycling + strength together. Ranking is
    /// emphasis/ordering only, NOT a hard cap — selected cycling AND
    /// strength goals can both progress at the same time.
    var rankedGoals: [String]

    init(
        id: UUID = UUID(),
        restDaysPerWeek: Int = 1,
        strengthDaysPerWeek: Int = 2,
        rideDaysPerWeek: Int = 4,
        minHoursPerWeek: Double = 5,
        maxHoursPerWeek: Double = 8,
        aggressiveness: Int = 3,
        targetedVsOverall: String = "overall",
        splitPreference: String? = nil,
        timeAvailableHoursPerWeek: Double? = nil,
        cyclingPriorities: [String] = [],
        strengthPriorities: [String] = [],
        rankedGoals: [String] = []
    ) {
        self.id = id
        self.restDaysPerWeek = restDaysPerWeek
        self.strengthDaysPerWeek = strengthDaysPerWeek
        self.rideDaysPerWeek = rideDaysPerWeek
        self.minHoursPerWeek = minHoursPerWeek
        self.maxHoursPerWeek = maxHoursPerWeek
        self.aggressiveness = aggressiveness
        self.targetedVsOverall = targetedVsOverall
        self.splitPreference = splitPreference
        self.timeAvailableHoursPerWeek = timeAvailableHoursPerWeek
        self.cyclingPriorities = cyclingPriorities
        self.strengthPriorities = strengthPriorities
        self.rankedGoals = rankedGoals
    }
}

// MARK: - WeeklyPlan and PlannedSession
//
// A generated week. Stored so the Coach tab can show what was prescribed
// vs what was done, and so Easier/Harder and Keep/Lower/Raise decisions
// mutate the prescription in place.

public enum WeeklyStrengthDecision: String, Codable, Sendable {
    case keep = "Keep"
    case lower = "Lower"
    case raise = "Raise"
}

public enum WeeklyCyclingDecision: String, Codable, Sendable {
    case easier = "Easier"
    case keep = "keep"
    case harder = "harder"
}

public enum PlannedSessionStatus: String, Codable, Sendable {
    case planned
    case done
    case missed
    case skipped
    /// User overrode this session's difficulty for the model.
    case overridden
}

public enum SessionOverride: String, Codable, Sendable {
    case none
    case easier = "Easier"
    case harder = "Harder"
}

@Model
final class WeeklyPlan {
    var id: UUID
    var weekStartDate: Date
    var timeAvailableHours: Double?
    var strengthDecision: WeeklyStrengthDecision?
    var cyclingDecision: WeeklyCyclingDecision?
    /// Macro tweaks for the week, each with its reason (JSON-encoded).
    var macroTweaksJSON: String?
    /// Generated .zwo file names for this week's trainer rides.
    var zwoFileNames: [String]
    /// Phase label, e.g. "Base week 1 of 3".
    var phaseLabel: String?

    @Relationship(deleteRule: .cascade)
    var plannedSessions: [PlannedSession]

    init(
        id: UUID = UUID(),
        weekStartDate: Date = Date(),
        timeAvailableHours: Double? = nil,
        strengthDecision: WeeklyStrengthDecision? = nil,
        cyclingDecision: WeeklyCyclingDecision? = nil,
        macroTweaksJSON: String? = nil,
        zwoFileNames: [String] = [],
        phaseLabel: String? = nil,
        plannedSessions: [PlannedSession] = []
    ) {
        self.id = id
        self.weekStartDate = weekStartDate
        self.timeAvailableHours = timeAvailableHours
        self.strengthDecision = strengthDecision
        self.cyclingDecision = cyclingDecision
        self.macroTweaksJSON = macroTweaksJSON
        self.zwoFileNames = zwoFileNames
        self.phaseLabel = phaseLabel
        self.plannedSessions = plannedSessions
    }

    /// Today's planned session, if any. "Missed a session?" applies
    /// only to the session planned for TODAY, current week only.
    func sessionPlanned(on date: Date) -> PlannedSession? {
        let calendar = Calendar.current
        return plannedSessions.first { calendar.isDate($0.date, inSameDayAs: date) }
    }
}

@Model
final class PlannedSession {
    var id: UUID
    var date: Date
    var title: String
    var sport: Sport
    var sessionKind: String
    var plannedDurationMin: Int
    /// Planned NP target in watts, for cycling quality sessions.
    var plannedNPWatts: Int?
    /// Planned sets, for strength sessions.
    var plannedSets: Int?
    var status: PlannedSessionStatus
    var override: SessionOverride
    /// Actual load once completed (TSS, or session-RPE load).
    var actualLoad: Double?
    /// Linked logged ride / strength session, once done.
    var loggedRecordId: UUID?
    // MARK: Sub-budget (v53 — SessionSubBudget)
    //
    /// This session's share of the weekly load budget (484 at push 4,
    /// 8 h/week), split by planned-load share. Nil until the week is
    /// (re)planned.
    var subBudget: Double?
    /// Planned cost (kg) for a strength session, from its prescribed
    /// rows (sets × reps × weight, per-side doubled). Nil for rides
    /// and for unweighted rows.
    var plannedCostKg: Double?
    /// Planned load estimate for this session (long 115, quality 80,
    /// easy 55, recovery/easy-spin 30; strength = cost ÷ 82.7 else
    /// flat 40). Drives the sub-budget split.
    var loadEstimate: Double?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        title: String = "",
        sport: Sport = .cycling,
        sessionKind: String = "",
        plannedDurationMin: Int = 0,
        plannedNPWatts: Int? = nil,
        plannedSets: Int? = nil,
        status: PlannedSessionStatus = .planned,
        override: SessionOverride = .none,
        actualLoad: Double? = nil,
        loggedRecordId: UUID? = nil,
        subBudget: Double? = nil,
        plannedCostKg: Double? = nil,
        loadEstimate: Double? = nil
    ) {
        self.id = id
        self.date = date
        self.title = title
        self.sport = sport
        self.sessionKind = sessionKind
        self.plannedDurationMin = plannedDurationMin
        self.plannedNPWatts = plannedNPWatts
        self.plannedSets = plannedSets
        self.status = status
        self.override = override
        self.actualLoad = actualLoad
        self.loggedRecordId = loggedRecordId
        self.subBudget = subBudget
        self.plannedCostKg = plannedCostKg
        self.loadEstimate = loadEstimate
    }
}

// MARK: - BadgeDefinition
//
// ~390 badges across cycling, power, strength, consistency, recovery
// and races & places, tiered bronze / silver / gold / platinum, with
// platinum reserved for the hardest. Secret achievements stay masked
// until earned — no title or progress leaks before they are earned.
//
// HONESTY RULE: awards are earned ONLY from actual logged activity.
// Never from a number typed in onboarding. Entering an FTP in
// onboarding earns ZERO awards. A wiped app shows ZERO earned awards.
// earnedDate stays nil until the badge is genuinely earned from a
// logged record; nothing in onboarding or settings may set it.

public enum BadgeTier: String, Codable, Sendable {
    case bronze
    case silver
    case gold
    case platinum
}

public enum BadgeCategory: String, Codable, Sendable {
    case cycling
    case power
    case strength
    case consistency
    case recovery
    case racing
}

@Model
final class BadgeDefinition {
    var id: UUID
    var name: String
    var category: BadgeCategory
    var tier: BadgeTier
    /// Numeric threshold and its unit, e.g. 100 + "km".
    var thresholdValue: Double
    var thresholdUnit: String
    /// Secret achievements are masked until earned.
    var isSecret: Bool
    /// Nil until earned from logged activity. Never set by onboarding.
    var earnedDate: Date?

    init(
        id: UUID = UUID(),
        name: String,
        category: BadgeCategory,
        tier: BadgeTier,
        thresholdValue: Double,
        thresholdUnit: String,
        isSecret: Bool = false,
        earnedDate: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.tier = tier
        self.thresholdValue = thresholdValue
        self.thresholdUnit = thresholdUnit
        self.isSecret = isSecret
        self.earnedDate = earnedDate
    }

    var isEarned: Bool { earnedDate != nil }
}

// MARK: - ReadinessCheck
//
// The readiness check: sliders for Sleep / Energy / Soreness / Mood,
// kept exactly as sliders. Saved checks persist and collapse.
// The numeric readiness score itself is computed by ReadinessCalculator;
// with no inputs it shows an honest empty state ("Not enough data yet"),
// never a score.

@Model
final class ReadinessCheck {
    var id: UUID
    var date: Date
    var sleepSlider: Int
    var energySlider: Int
    var sorenessSlider: Int
    var moodSlider: Int
    /// Computed composite score 1–100, or nil when there is not
    /// enough data to score honestly.
    var computedScore: Int?
    var computedBand: String?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        sleepSlider: Int = 50,
        energySlider: Int = 50,
        sorenessSlider: Int = 50,
        moodSlider: Int = 50,
        computedScore: Int? = nil,
        computedBand: String? = nil
    ) {
        self.id = id
        self.date = date
        self.sleepSlider = sleepSlider
        self.energySlider = energySlider
        self.sorenessSlider = sorenessSlider
        self.moodSlider = moodSlider
        self.computedScore = computedScore
        self.computedBand = computedBand
    }
}

// MARK: - AdaptationRecord
//
// The undoable record behind one adaptation decision. The Coach tab
// shows only the decision and the one-line why; the full inputs live
// here (and in Settings → Debug) as JSON so the owner can inspect
// exactly what the model saw. Undo restores the prior prescription.

public enum AdaptationDecisionKind: String, Codable, Sendable {
    case ease
    case keep
    case harden
    case restAdded = "Rest added"
}

@Model
final class AdaptationRecord {
    var id: UUID
    var date: Date
    var decision: AdaptationDecisionKind
    /// One short line of actual numbers — never "you asked" without
    /// numbers. Example: "Eased — readiness Low (52), form −18 vs
    /// floor −15, ACWR 1.4".
    var whyLine: String
    /// Full inputs behind the decision (readiness, form/TSB, fatigue/
    /// ATL, ACWR, sleep, HRV, recent completion and RPE, muscle-group
    /// load, any Easier/Harder override considered), JSON-encoded.
    var inputsJSON: String?
    /// Snapshot of the prescription before the change, for undo.
    var previousPlanSnapshotJSON: String?
    var undone: Bool
    /// Whether the user overrode this decision (Easier / Harder).
    var userOverride: SessionOverride

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        decision: AdaptationDecisionKind = .keep,
        whyLine: String = "",
        inputsJSON: String? = nil,
        previousPlanSnapshotJSON: String? = nil,
        undone: Bool = false,
        userOverride: SessionOverride = .none
    ) {
        self.id = id
        self.date = date
        self.decision = decision
        self.whyLine = whyLine
        self.inputsJSON = inputsJSON
        self.previousPlanSnapshotJSON = previousPlanSnapshotJSON
        self.undone = undone
        self.userOverride = userOverride
    }
}

// MARK: - AppSettings
//
// The Settings model inputs (v3 rebuild prompt §11). Settings is the
// weights, constants and inputs into the coach engine and model.
// Every group is a set of model inputs; non-inputs (Connected Apps,
// Units, Notifications, Data & export, Learn, Debug) sit in a separate
// lower section in the UI, not in this model.
//
// All defaults are empty / nil. Onboarding collects the values.
// Nothing here seeds a real person's data.

@Model
final class AppSettings {
    var id: UUID

    // MARK: About me
    var displayName: String?
    var dateOfBirth: Date?
    var sex: Sex?
    var heightCm: Double?
    var weightKg: Double?
    /// Max / resting HR if known (optional — the model derives them
    /// if left blank).
    var maxHRBpm: Int?
    var restingHRBpm: Int?
    /// Lactate threshold HR. Editable; defaults to a labelled estimate,
    /// always labelled "estimated", never a silently wrong auto-estimate.
    var lthrBpm: Int?
    var lthrIsEstimate: Bool

    // MARK: My sports
    /// Multi-select of the sports the app will track, plan and use.
    var selectedSports: [String]
    /// Priority order, rank 1–2–3 (raw Sport values, in order).
    var sportPriorityOrder: [String]
    /// Discipline per sport, JSON-encoded [Sport raw value: discipline].
    var disciplinePerSportJSON: String?
    /// Experience per sport, JSON-encoded [Sport raw value: level].
    var experiencePerSportJSON: String?
    /// Equipment preset per sport, JSON-encoded.
    var equipmentPresetPerSportJSON: String?

    // MARK: My plan
    var goal: GoalKind?
    /// A events ONLY — one shared list with Calendar.
    var aEventIds: [UUID]
    var minHoursPerWeek: Double
    var maxHoursPerWeek: Double
    /// Aggressiveness, 1–5. One name everywhere.
    var aggressiveness: Int
    var adaptationMode: AdaptationMode
    var planStartDate: Date?

    // MARK: My week
    /// Tap-the-days per sport (soft preference), JSON-encoded.
    var preferredDaysPerSportJSON: String?
    /// Rest days desired (soft — the model can ADD rest, never removes
    /// a selected rest day). A COUNT of days per week, 0–3.
    var restDaysDesired: Int
    /// Days I can't train — HARD mandatory rest. Nothing is ever
    /// scheduled on them. Weekday numbers 1–7.
    var cantTrainDays: [Int]

    // MARK: My food
    var dietStyle: String?
    var dietaryExclusions: [String]
    var allergies: [String]
    var dislikes: [String]
    var favouriteCuisines: [String]
    /// Cooking for how many people (stepper, default 1). Recipes and
    /// shopping lists scale to this.
    var cookingForCount: Int
    /// Batch-cooking preference; the batch day is called "prep day".
    var prepWeekday: Int?
    var hasAirFryer: Bool
    var hasDutchOven: Bool
    var organicProduce: Bool
    /// Protein goal in grams/day; carb rules such as work lunch under 40g.
    var proteinTargetGrams: Double?
    var carbTargetGrams: Double?
    var fatTargetGrams: Double?
    var caloriesTargetKcal: Double?
    var workLunchCarbCapGrams: Double?
    /// Favourite meal themes (not literal dishes) from onboarding.
    var favouriteMealThemes: [String]
    /// Drinks limit per week, set by the user.
    var drinksLimitPerWeek: Int?

    // MARK: My glucose (opt-in feature)
    var glucoseEnabled: Bool
    /// Dexcom Share / Apple Health / manual entry.
    var glucoseSource: String?
    /// Personal target range. Standard 70–180 mg/dL is the default;
    /// the model needs the user's range to know what "stable" means.
    var glucoseTargetLowMgDl: Double
    var glucoseTargetHighMgDl: Double

    // MARK: Features (turn picked/skipped features on/off)
    var featureTrainingEnabled: Bool
    var featureMealsEnabled: Bool
    var featureGlucoseEnabled: Bool

    // MARK: Non-input preferences
    var coachChatEnabled: Bool
    var unitsPreference: UnitsPreference
    var notificationFrequency: String?

    init(
        id: UUID = UUID(),
        displayName: String? = nil,
        dateOfBirth: Date? = nil,
        sex: Sex? = nil,
        heightCm: Double? = nil,
        weightKg: Double? = nil,
        maxHRBpm: Int? = nil,
        restingHRBpm: Int? = nil,
        lthrBpm: Int? = nil,
        lthrIsEstimate: Bool = true,
        selectedSports: [String] = [],
        sportPriorityOrder: [String] = [],
        disciplinePerSportJSON: String? = nil,
        experiencePerSportJSON: String? = nil,
        equipmentPresetPerSportJSON: String? = nil,
        goal: GoalKind? = nil,
        aEventIds: [UUID] = [],
        minHoursPerWeek: Double = 0,
        maxHoursPerWeek: Double = 0,
        aggressiveness: Int = 3,
        adaptationMode: AdaptationMode = .suggest,
        planStartDate: Date? = nil,
        preferredDaysPerSportJSON: String? = nil,
        restDaysDesired: Int = 1,
        cantTrainDays: [Int] = [],
        dietStyle: String? = nil,
        dietaryExclusions: [String] = [],
        allergies: [String] = [],
        dislikes: [String] = [],
        favouriteCuisines: [String] = [],
        cookingForCount: Int = 1,
        prepWeekday: Int? = nil,
        hasAirFryer: Bool = false,
        hasDutchOven: Bool = false,
        organicProduce: Bool = false,
        proteinTargetGrams: Double? = nil,
        carbTargetGrams: Double? = nil,
        fatTargetGrams: Double? = nil,
        caloriesTargetKcal: Double? = nil,
        workLunchCarbCapGrams: Double? = nil,
        favouriteMealThemes: [String] = [],
        drinksLimitPerWeek: Int? = nil,
        glucoseEnabled: Bool = false,
        glucoseSource: String? = nil,
        glucoseTargetLowMgDl: Double = 70,
        glucoseTargetHighMgDl: Double = 180,
        featureTrainingEnabled: Bool = true,
        featureMealsEnabled: Bool = false,
        featureGlucoseEnabled: Bool = false,
        coachChatEnabled: Bool = true,
        unitsPreference: UnitsPreference = .imperial,
        notificationFrequency: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.dateOfBirth = dateOfBirth
        self.sex = sex
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.maxHRBpm = maxHRBpm
        self.restingHRBpm = restingHRBpm
        self.lthrBpm = lthrBpm
        self.lthrIsEstimate = lthrIsEstimate
        self.selectedSports = selectedSports
        self.sportPriorityOrder = sportPriorityOrder
        self.disciplinePerSportJSON = disciplinePerSportJSON
        self.experiencePerSportJSON = experiencePerSportJSON
        self.equipmentPresetPerSportJSON = equipmentPresetPerSportJSON
        self.goal = goal
        self.aEventIds = aEventIds
        self.minHoursPerWeek = minHoursPerWeek
        self.maxHoursPerWeek = maxHoursPerWeek
        self.aggressiveness = aggressiveness
        self.adaptationMode = adaptationMode
        self.planStartDate = planStartDate
        self.preferredDaysPerSportJSON = preferredDaysPerSportJSON
        self.restDaysDesired = restDaysDesired
        self.cantTrainDays = cantTrainDays
        self.dietStyle = dietStyle
        self.dietaryExclusions = dietaryExclusions
        self.allergies = allergies
        self.dislikes = dislikes
        self.favouriteCuisines = favouriteCuisines
        self.cookingForCount = cookingForCount
        self.prepWeekday = prepWeekday
        self.hasAirFryer = hasAirFryer
        self.hasDutchOven = hasDutchOven
        self.organicProduce = organicProduce
        self.proteinTargetGrams = proteinTargetGrams
        self.carbTargetGrams = carbTargetGrams
        self.fatTargetGrams = fatTargetGrams
        self.caloriesTargetKcal = caloriesTargetKcal
        self.workLunchCarbCapGrams = workLunchCarbCapGrams
        self.favouriteMealThemes = favouriteMealThemes
        self.drinksLimitPerWeek = drinksLimitPerWeek
        self.glucoseEnabled = glucoseEnabled
        self.glucoseSource = glucoseSource
        self.glucoseTargetLowMgDl = glucoseTargetLowMgDl
        self.glucoseTargetHighMgDl = glucoseTargetHighMgDl
        self.featureTrainingEnabled = featureTrainingEnabled
        self.featureMealsEnabled = featureMealsEnabled
        self.featureGlucoseEnabled = featureGlucoseEnabled
        self.coachChatEnabled = coachChatEnabled
        self.unitsPreference = unitsPreference
        self.notificationFrequency = notificationFrequency
    }
}
