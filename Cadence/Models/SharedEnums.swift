import Foundation

// MARK: - Shared enums
//
// Enums shared across the Models, Engine and Services layers live here so
// each one is defined exactly once. All raw values are stable strings so
// stored data survives renames of the Swift case names.
//
// NOTE: every value in the app starts empty. Nothing in this file (or
// anywhere in the codebase) seeds a real person's data.

/// Sports the app can track, plan and use in the coaching model.
/// Only SELECTED sports influence the model; a non-selected sport
/// contributes zero. (v3 rebuild prompt §5.)
public enum Sport: String, Codable, CaseIterable, Sendable {
    case cycling
    case running
    case swimming
    case strength
    case other

    /// Locked sport colours (v3 spec §5 / style guide §3).
    /// Kept as names here; the UI layer maps them to colours.
    public var colourName: String {
        switch self {
        case .cycling: return "skyBlue"
        case .running: return "green"
        case .swimming: return "violet"
        case .strength: return "orange"
        case .other: return "grey"
        }
    }
}

/// Muscle groups tracked by the muscle-group budget (§5 of the v3 prompt).
/// Every session writes load into each group it taxes, across all sports.
public enum MuscleGroup: String, Codable, CaseIterable, Sendable {
    case legs
    case armsShoulders
    case backLats
    case chest
    case core

    public var displayName: String {
        switch self {
        case .legs: return "Legs"
        case .armsShoulders: return "Arms / shoulders"
        case .backLats: return "Back / lats"
        case .chest: return "Chest"
        case .core: return "Core"
        }
    }
}

public enum UnitsPreference: String, Codable, Sendable {
    case imperial
    case metric
}

public enum Sex: String, Codable, Sendable {
    case female
    case male
    case other
    case preferNotToSay
}

/// Experience level per sport. Sets beginner gates and warnings per sport.
public enum ExperienceLevel: String, Codable, Sendable {
    case newbie
    case intermediate
    case experienced
}

/// Discipline is a WEIGHTING, never a filter. General fitness is the default.
public enum CyclingDiscipline: String, Codable, CaseIterable, Sendable {
    case generalFitness = "General fitness"
    case road
    case gravel
    case xc = "XC"
    case mtb = "MTB"
    case enduro
}

public enum RunningDiscipline: String, Codable, CaseIterable, Sendable {
    case generalFitness = "General fitness"
    case marathon
    case crossCountry = "Cross-country"
    case trail
}

public enum StrengthDiscipline: String, Codable, CaseIterable, Sendable {
    case generalFitness = "General fitness"
    case powerlifting
    case hypertrophy
    case calisthenics
}

/// Short goal list from onboarding / Settings → My plan.
public enum GoalKind: String, Codable, CaseIterable, Sendable {
    case generalFitness = "General fitness"
    case getFaster = "Get faster"
    case buildToLongerEvents = "Build to longer events"
    case raceSpecific = "Race-specific"
}

/// How the adaptation model applies its decisions.
public enum AdaptationMode: String, Codable, Sendable {
    /// Propose and wait for a tap.
    case suggest
    /// Apply and show why, with undo.
    case automatic
    /// Nothing moves.
    case off
}

/// Race priority. A = peak, B = important but not the peak, C = fun /
/// training race (no taper, no peak, no plan change).
public enum RacePriority: String, Codable, Sendable {
    case a = "A"
    case b = "B"
    case c = "C"
}

public enum RaceType: String, Codable, CaseIterable, Sendable {
    case gravel
    case xc = "XC"
    case road
    case mtb = "MTB"
    case fatBike = "Fat bike"
}

public enum MealType: String, Codable, CaseIterable, Sendable {
    case breakfast = "Breakfast"
    case lunch = "Lunch"
    case dinner = "Dinner"
    case snack = "Snack"
}

public enum EquipmentKind: String, Codable, CaseIterable, Sendable {
    case kettlebell
    case dumbbell
    case band
    case barbell
    case bench
    case pullUpBar = "Pull-up bar"
    case jumpRope = "Jump rope"
    case squatRack = "Squat rack"
    case cableMachine = "Cable machine"
    case legPress = "Leg press"
    case rowingMachine = "Rowing machine"
    case suspensionTrainer = "Suspension trainer"
    case medicineBall = "Medicine ball"
    case foamRoller = "Foam roller"
    case other
}

public enum EquipmentPreset: String, Codable, Sendable {
    case bodyweightOnly = "Bodyweight only"
    case basics = "Basics"
    case fullGym = "Full gym"
    case custom = "Custom"
}

/// Where a ride came from. Drives the Push-to-intervals visibility rule:
/// the push button appears ONLY on rides manually added via a .fit file.
public enum RideSource: String, Codable, Sendable {
    case manual
    case fitFile
    case intervalsImport
    case healthKit
}

/// Sync status shown as a pill on every ride row.
public enum RideSyncStatus: String, Codable, Sendable {
    case notSynced
    case synced
    case pending
    case failed
}

public enum StrengthSessionKind: String, Codable, Sendable {
    case aLegs = "Strength A — Legs"
    case bUpperCore = "Strength B — Upper + core"
    case custom
}

public enum GlucoseContext: String, Codable, Sendable {
    case cgm
    case fingerStick
}

public enum GlucoseSource: String, Codable, Sendable {
    case healthKit
    case clarityCSV
    case manual
    case dexcomShare
}

/// Granularity of a glucose reading. An hourly fallback must be tagged
/// explicitly as hourly and NEVER presented as a 5-minute reading.
public enum GlucoseGranularity: String, Codable, Sendable {
    case fiveMinute = "5-minute"
    case hourly
}

public enum RestfulnessLabel: String, Codable, Sendable {
    case restful = "Restful"
    case ok = "OK"
    case rough = "Rough"
}

public enum SleepSource: String, Codable, Sendable {
    case healthKit
    case manual
}

public enum WeighInSource: String, Codable, Sendable {
    case manual
    case healthKit
}
