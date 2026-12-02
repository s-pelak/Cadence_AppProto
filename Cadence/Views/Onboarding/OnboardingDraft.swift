// OnboardingDraft.swift
//
// The onboarding draft: everything the user answers in the first-run flow,
// collected locally and persisted once via AppStore.completeOnboarding.
// Nothing here is a model type — AthleteProfile / AppSettings /
// TrainingPlanSettings are owned by the model builder; this draft maps
// onto them at completion via AppStore.completeOnboarding.
//
// Units are stored metric underneath (height cm, weight kg). Displayed
// values convert live on unit swap and are never cleared.

import Foundation

// MARK: - Sports

/// Sports the app can track, plan, and use in the model. Only selected
/// sports influence the model; a non-selected sport contributes zero.
enum OnboardingSport: String, CaseIterable, Identifiable {
    case cycling, running, swimming, strength, rowing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cycling: return "Cycling"
        case .running: return "Running"
        case .swimming: return "Swimming"
        case .strength: return "Strength"
        case .rowing: return "Rowing"
        }
    }

    var iconName: String {
        switch self {
        case .cycling: return "bicycle"
        case .running: return "figure.run"
        case .swimming: return "figure.pool.swim"
        case .strength: return "dumbbell"
        case .rowing: return "figure.rower"
        }
    }

    /// One-tap disciplines per sport. "General fitness" is the default.
    /// Discipline is a weighting, never a filter.
    var disciplines: [String] {
        switch self {
        case .cycling: return ["General fitness", "Road", "Gravel", "XC", "MTB", "Enduro"]
        case .running: return ["General fitness", "Marathon", "Cross-country", "Trail"]
        case .swimming: return ["General fitness", "Pool", "Open water", "Triathlon"]
        case .strength: return ["General fitness", "Overall strength", "Power", "Muscle building"]
        case .rowing: return ["General fitness", "Endurance", "Sprint"]
        }
    }

    /// Sport colour, matching the locked sport colour system.
    var colorHex: UInt32 {
        switch self {
        case .cycling: return 0x38BDF8
        case .running: return 0x22C55E
        case .swimming: return 0x8B5CF6
        case .strength: return 0xF97316
        case .rowing: return 0x14B8A6
        }
    }
}

/// Experience level per sport. Sets beginner gates and warnings per sport.
enum OnboardingExperience: String, CaseIterable {
    case newbie, intermediate, experienced

    var title: String {
        switch self {
        case .newbie: return "Newbie"
        case .intermediate: return "Intermediate"
        case .experienced: return "Experienced"
        }
    }
}

// MARK: - Goals

/// The goal short list.
enum OnboardingGoal: String, CaseIterable {
    case generalFitness = "general fitness"
    case getFaster = "get faster"
    case longerEvents = "build to longer events"
    case raceSpecific = "race-specific"

    var title: String {
        switch self {
        case .generalFitness: return "General fitness"
        case .getFaster: return "Get faster"
        case .longerEvents: return "Build to longer events"
        case .raceSpecific: return "Race-specific"
        }
    }
}

/// Cycling priorities (exact list from the spec).
enum OnboardingCyclingGoal: String, CaseIterable {
    case overallFitness = "overall fitness"
    case endurance, raiseFTP = "raise FTP"
    case mtbFitness = "MTB fitness"
    case xcRacing = "XC racing"
    case gravelRacing = "gravel racing"
    case roadRacing = "road racing"
    case climbing = "climbing & W/kg"
    case sprintPower = "sprint power"
    case centuryReady = "century ready"
}

/// Strength priorities (exact list from the spec).
enum OnboardingStrengthGoal: String, CaseIterable {
    case overallStrength = "overall strength"
    case buildMuscle = "build muscle"
    case powerForCycling = "power for cycling"
    case coreStability = "core & stability"
    case durability = "durability / injury resilience"
    case upperBody = "upper body"
    case mobility
    case boneHealth = "bone health"
    case bodyweightSkills = "bodyweight skills"
}

// MARK: - Equipment

/// Equipment presets. Picking a preset fills the list in one tap; adding
/// or removing an individual item flips the stored preset to Custom.
enum OnboardingEquipmentPreset: String, CaseIterable {
    case bodyweightOnly = "Bodyweight only"
    case basics = "Basics"
    case fullGym = "Full gym"
    case custom = "Custom"

    /// PROPOSED contents for "Basics" (the spec leaves this UNDECIDED).
    /// A reasonable starting set; needs sign-off before it is locked.
    var items: [String] {
        switch self {
        case .bodyweightOnly:
            return ["Pull-up bar", "Foam roller"]
        case .basics:
            return ["Kettlebells", "Dumbbells", "Resistance bands", "Pull-up bar", "Bench", "Foam roller"]
        case .fullGym:
            return ["Barbell + plates", "Squat rack", "Bench", "Cable machine", "Leg press",
                    "Dumbbells", "Kettlebells", "Resistance bands", "Pull-up bar",
                    "Rowing machine", "Suspension trainer", "Medicine ball", "Jump rope", "Foam roller"]
        case .custom:
            return []
        }
    }
}

/// Full equipment catalogue to choose from, item by item.
enum OnboardingEquipmentCatalogue {
    static let items: [String] = [
        "Kettlebells", "Dumbbells", "Resistance bands", "Barbell + plates",
        "Bench", "Pull-up bar", "Jump rope", "Squat rack", "Cable machine",
        "Leg press", "Rowing machine", "Suspension trainer", "Medicine ball",
        "Foam roller",
    ]
    /// Kettlebell weights offered as tap-to-add chips.
    static let kettlebellWeightsKg: [Int] = [8, 12, 16, 20, 24, 28, 32]
}

// MARK: - Meal themes

/// The locked alphabetical meal-plan theme list. Favourites entered in
/// onboarding are used to extract themes from this list — never to cook
/// every favourite literally in week one.
enum OnboardingMealTheme {
    static let cuisines: [String] = [
        "American / Comfort", "East Asian", "Eastern European", "French",
        "Indian / South Asian", "Italian", "Mediterranean", "Mexican",
        "Middle Eastern", "Spanish", "Western European",
    ]
    static let styles: [String] = [
        "Air fryer", "BBQ / grill", "Curry", "Fish", "Meatless / plant-based",
        "One-pot", "Pasta", "Roast", "Sheet pan", "Slow cooker", "Soup & stew",
        "Stir-fry", "Taco / burrito bowl",
    ]
    static let all: [String] = cuisines + styles

    /// Simple keyword mapping from a favourite meal to its themes. Used
    /// only to show the user which themes their favourites point at; the
    /// meal-plan engine owns the real theme extraction.
    static func themes(for favourite: String) -> [String] {
        let lower = favourite.lowercased()
        var found: [String] = []
        let keywords: [(String, String)] = [
            ("taco", "Mexican"), ("burrito", "Taco / burrito bowl"),
            ("sushi", "East Asian"), ("pad thai", "East Asian"),
            ("ramen", "East Asian"), ("stir", "Stir-fry"),
            ("curry", "Curry"), ("butter chicken", "Indian / South Asian"),
            ("tikka", "Indian / South Asian"), ("pasta", "Pasta"),
            ("spaghetti", "Italian"), ("pizza", "Italian"),
            ("shawarma", "Middle Eastern"), ("falafel", "Middle Eastern"),
            ("goulash", "Eastern European"), ("paprikash", "Eastern European"),
            ("pierogi", "Eastern European"), ("soup", "Soup & stew"),
            ("stew", "Soup & stew"), ("roast", "Roast"),
            ("bbq", "BBQ / grill"), ("grill", "BBQ / grill"),
            ("salmon", "Fish"), ("fish", "Fish"),
            ("salad", "Mediterranean"), ("bowl", "Taco / burrito bowl"),
            ("air fryer", "Air fryer"), ("slow cooker", "Slow cooker"),
            ("sheet pan", "Sheet pan"), ("one-pot", "One-pot"),
            ("one pot", "One-pot"),
        ]
        for (keyword, theme) in keywords where lower.contains(keyword) {
            if !found.contains(theme) { found.append(theme) }
        }
        return found
    }
}

// MARK: - Draft

/// Everything onboarding collects. All values start empty / unset — the
/// app opens EMPTY and the user sets it up from scratch.
struct OnboardingDraft {
    // Features (picker first — the big rule).
    var wantsTraining: Bool = true
    var wantsMeals: Bool = false
    var wantsGlucose: Bool = false

    // About you.
    var name: String = ""
    var dateOfBirth: Date? = nil
    var sex: String = "" // e.g. Female / Male / Another identity / Prefer not to say
    var heightCm: Double? = nil
    var weightKg: Double? = nil
    var unitsImperial: Bool = true

    // Sports & experience.
    var sports: [OnboardingSport] = [.cycling, .strength]
    var disciplines: [OnboardingSport: String] = [:] // default General fitness
    var experience: [OnboardingSport: OnboardingExperience] = [:]
    var ftpEstimateWatts: Int? = nil // Optional estimate — never a test.
    var maxHRBpm: Int? = nil
    var restingHRBpm: Int? = nil
    var insulinToCarbRatio: String? = nil // Stored as data only, e.g. "1:8".

    // Goals & your week (ranges, not hard numbers).
    var primaryGoal: OnboardingGoal = .generalFitness
    var cyclingGoals: Set<String> = []
    var strengthGoals: Set<String> = []
    var sessionsPerWeekMin: Int = 3
    var sessionsPerWeekMax: Int = 4
    var strengthSessionsMin: Int = 2
    var strengthSessionsMax: Int = 3
    var hoursPerWeekMin: Int = 5
    var hoursPerWeekMax: Int = 8
    var restDaysDesired: Int = 1
    var cantTrainWeekdays: Set<Int> = []
    var preferredDaysBySport: [OnboardingSport: Set<Int>] = [:]
    var aggressiveness: Int = 3 // 1-5, "Aggressiveness" everywhere.
    /// Adaptation mode: "suggest" (default), "auto", or "off".
    var adaptationModeString: String = "suggest"

    // Fuel & health.
    var dietStyle: String = "No specific diet"
    var exclusions: [String] = []
    var drinksLimitPerWeek: Int = 1
    var supplements: [String] = []

    // Equipment.
    var equipmentPreset: OnboardingEquipmentPreset = .custom
    var equipmentItems: [String] = []

    // Meals you love (only if Meals & fuel was picked).
    var favouriteMeals: [String] = []
    var cookingForCount: Int = 1

    // Glucose (only if Glucose was picked).
    var glucoseSource: String = "none"
    var glucoseTargetLowMgDl: Double = 70
    var glucoseTargetHighMgDl: Double = 180

    // Start date.
    var startDate: Date = Date()

    // MARK: Warnings (gentle, one line, never blocking)

    /// One-line warnings for risky inputs, fired on input and re-fired on
    /// change. Grounded in science plus good judgement.
    var warnings: [String] {
        var out: [String] = []
        let isNewbie = sports.contains { experience[$0] == .newbie }
        if isNewbie && aggressiveness >= 4 {
            out.append("This might be too aggressive for a first block.")
        }
        if hoursPerWeekMax < 3 {
            out.append("Very few hours — progress will be slow.")
        }
        if hoursPerWeekMax >= 15 {
            out.append("That's a lot of hours — make sure recovery fits.")
        }
        if restDaysDesired == 0 {
            out.append("No rest days makes recovery hard.")
        }
        return out
    }

    /// Themes extracted from the user's favourite meals.
    var favouriteMealThemes: [String] {
        var themes: [String] = []
        for meal in favouriteMeals {
            for theme in OnboardingMealTheme.themes(for: meal) where !themes.contains(theme) {
                themes.append(theme)
            }
        }
        return themes
    }

}
