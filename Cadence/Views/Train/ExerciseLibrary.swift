// ExerciseLibrary.swift
//
// The 50-exercise strength library. Data file only — no UI, no persistence.
// Each entry carries exactly what the spec requires: name, muscle group,
// equipment, session kind (A-legs / B-upper+core / custom), bodyweight flag.
//
// Wiring note: ExerciseDefinition is the stored model; this file keeps
// the view-local TrainExercise struct for the library. The mapping lives
// in TrainExerciseMapper below — the coordinator calls it when a logged
// session is saved, so SessionExercise.exerciseDefinitionId always
// points at a real row. Do not invent extra exercises or rename these —
// the names below are the library.

import Foundation
import SwiftData

/// Muscle groups the coaching model budgets across all sports.
public enum TrainMuscleGroup: String, CaseIterable, Hashable, Codable {
    case legs
    case armsShoulders = "arms/shoulders"
    case backLats = "back/lats"
    case chest
    case core

    var displayName: String {
        switch self {
        case .legs: return "Legs"
        case .armsShoulders: return "Arms / shoulders"
        case .backLats: return "Back / lats"
        case .chest: return "Chest"
        case .core: return "Core"
        }
    }
}

/// Which weekly session an exercise belongs to. A-legs and B-upper+core are
/// the user's day-preference setting (Wednesday legs / Friday upper+core by
/// default), not a hard app rule — the kind travels with the exercise so a
/// different day preference still keeps legs out of Session B.
enum TrainSessionKind: String, CaseIterable, Hashable, Identifiable {
    case legs = "A-legs"
    case upperCore = "B-upper+core"
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .legs: return "Session A — Legs"
        case .upperCore: return "Session B — Upper + core"
        case .custom: return "Custom"
        }
    }
}

/// One library entry. Equipment is a plain tag ("Kettlebell", "Band",
/// "Pull-up bar", "Jump rope", "Bodyweight") so the builder's equipment gate
/// can match it against the user's owned-equipment list without depending on
/// the model's EquipmentItem kind enum.
struct TrainExercise: Identifiable, Hashable {
    let id: String
    let name: String
    let muscleGroup: TrainMuscleGroup
    let equipment: String
    let sessionKind: TrainSessionKind
    let isBodyweight: Bool
    /// True when the move is a timed hold (planks) rather than reps.
    let isTimed: Bool

    init(_ name: String, _ muscleGroup: TrainMuscleGroup, _ equipment: String,
         _ sessionKind: TrainSessionKind, isBodyweight: Bool = false, isTimed: Bool = false) {
        self.id = name
        self.name = name
        self.muscleGroup = muscleGroup
        self.equipment = equipment
        self.sessionKind = sessionKind
        self.isBodyweight = isBodyweight
        self.isTimed = isTimed
    }
}

/// The full 50-exercise library.
enum ExerciseLibrary {
    /// The web library bridge: all ~172 chain entries from the web
    /// app's STRENGTH_LIBRARY, mapped onto TrainExercise rows so the
    /// builder can prescribe any gym equipment kind (cable, machine,
    /// rings/suspension, sandbag, landmine, trap bar, EZ bar, battle
    /// ropes, med ball, vest, barbell, dumbbell, kettlebell, band,
    /// bodyweight). Equipment stays the web's raw string — the
    /// builder's equipment gate matches it against the user's owned
    /// list. Muscle group comes from the entry's primary muscles;
    /// session kind from its pattern (squat/hinge/carry → legs,
    /// everything else → upper+core; core patterns land in upper+core
    /// alongside the core work). The 50-exercise `all` stays the
    /// curated home-gym default; `webAll` is the full bridge.
    static let webAll: [TrainExercise] = strengthLibrary.map { entry in
        let primary = entry.primary.first ?? ""
        let group: TrainMuscleGroup
        switch primary {
        case "Quads", "Glutes", "Hamstrings", "Calves", "Adductors", "Hip flexors":
            group = .legs
        case "Back", "Lats", "Biceps":
            group = .backLats
        case "Chest", "Triceps":
            group = .chest
        case "Shoulders":
            group = .armsShoulders
        default:
            group = .core
        }
        let kind: TrainSessionKind
        switch entry.pattern {
        case "squat", "squat-single", "hinge", "carry":
            kind = .legs
        default:
            kind = .upperCore
        }
        return TrainExercise(
            entry.name, group, entry.equip, kind,
            isBodyweight: entry.equip == "bodyweight",
            isTimed: entry.seconds != nil)
    }

    static let all: [TrainExercise] = [
        // Session A — legs (20)
        TrainExercise("Goblet squat", .legs, "Kettlebell", .legs),
        TrainExercise("Kettlebell deadlift", .legs, "Kettlebell", .legs),
        TrainExercise("Single-leg Romanian deadlift", .legs, "Kettlebell", .legs),
        TrainExercise("Bulgarian split squat", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Single-leg calf raise", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Kettlebell swing", .legs, "Kettlebell", .legs),
        TrainExercise("Step-up", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Lateral lunge", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Glute bridge", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Single-leg glute bridge", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Wall sit", .legs, "Bodyweight", .legs, isBodyweight: true, isTimed: true),
        TrainExercise("Bodyweight squat", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Jump squat", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Cossack squat", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Kettlebell front squat", .legs, "Kettlebell", .legs),
        TrainExercise("Band lateral walk", .legs, "Band", .legs),
        TrainExercise("Band hip hinge", .legs, "Band", .legs),
        TrainExercise("Two-leg calf raise", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Reverse lunge", .legs, "Bodyweight", .legs, isBodyweight: true),
        TrainExercise("Hip thrust", .legs, "Band", .legs),
        // Session B — upper + core, no legs (20)
        TrainExercise("One-arm kettlebell row", .backLats, "Kettlebell", .upperCore),
        TrainExercise("Band row", .backLats, "Band", .upperCore),
        TrainExercise("Pull-up", .backLats, "Pull-up bar", .upperCore, isBodyweight: true),
        TrainExercise("Negative pull-up", .backLats, "Pull-up bar", .upperCore, isBodyweight: true),
        TrainExercise("Band-assisted pull-up", .backLats, "Pull-up bar", .upperCore),
        TrainExercise("Push-up", .chest, "Bodyweight", .upperCore, isBodyweight: true),
        TrainExercise("Knee push-up", .chest, "Bodyweight", .upperCore, isBodyweight: true),
        TrainExercise("Incline push-up", .chest, "Bodyweight", .upperCore, isBodyweight: true),
        TrainExercise("Band chest press", .chest, "Band", .upperCore),
        TrainExercise("Kettlebell overhead press", .armsShoulders, "Kettlebell", .upperCore),
        TrainExercise("Band pull-apart", .armsShoulders, "Band", .upperCore),
        TrainExercise("Band face pull", .armsShoulders, "Band", .upperCore),
        TrainExercise("Band biceps curl", .armsShoulders, "Band", .upperCore),
        TrainExercise("Band triceps extension", .armsShoulders, "Band", .upperCore),
        TrainExercise("Side plank", .core, "Bodyweight", .upperCore, isBodyweight: true, isTimed: true),
        TrainExercise("Dead bug", .core, "Bodyweight", .upperCore, isBodyweight: true),
        TrainExercise("Plank", .core, "Bodyweight", .upperCore, isBodyweight: true, isTimed: true),
        TrainExercise("Bird dog", .core, "Bodyweight", .upperCore, isBodyweight: true),
        TrainExercise("Hollow hold", .core, "Bodyweight", .upperCore, isBodyweight: true, isTimed: true),
        TrainExercise("Pallof press", .core, "Band", .upperCore),
        // Custom / conditioning (10)
        TrainExercise("Jump rope", .legs, "Jump rope", .custom),
        TrainExercise("Burpee", .legs, "Bodyweight", .custom, isBodyweight: true),
        TrainExercise("Mountain climber", .core, "Bodyweight", .custom, isBodyweight: true),
        TrainExercise("Bear crawl", .core, "Bodyweight", .custom, isBodyweight: true),
        TrainExercise("Turkish get-up", .core, "Kettlebell", .custom),
        TrainExercise("Kettlebell clean", .armsShoulders, "Kettlebell", .custom),
        TrainExercise("Farmer's carry", .armsShoulders, "Kettlebell", .custom, isTimed: true),
        TrainExercise("Dead hang", .backLats, "Pull-up bar", .custom, isBodyweight: true, isTimed: true),
        TrainExercise("Russian twist", .core, "Bodyweight", .custom, isBodyweight: true),
        TrainExercise("Plank shoulder tap", .core, "Bodyweight", .custom, isBodyweight: true),
    ]

    /// Exercises usable with the equipment the user owns. Bodyweight moves
    /// are always available; anything else needs its equipment tag owned.
    /// Full gym = everything (pass all tags).
    static func available(ownedEquipmentTags: Set<String>) -> [TrainExercise] {
        all.filter { $0.isBodyweight || ownedEquipmentTags.contains($0.equipment) }
    }

    static func forKind(_ kind: TrainSessionKind, ownedEquipmentTags: Set<String>) -> [TrainExercise] {
        available(ownedEquipmentTags: ownedEquipmentTags).filter { $0.sessionKind == kind }
    }
}

// MARK: - TrainExercise → ExerciseDefinition mapping
//
// The view-local TrainExercise (the 50-exercise library) maps onto the
// stored ExerciseDefinition, which is what SessionExercise points at via
// exerciseDefinitionId. Lookup order: stored definition by name
// (case-insensitive) → the built-in library's entry, copied into the
// store → a minimal new definition from the exercise's own fields
// (muscle group, session kind, equipment string, bodyweight flag). The
// returned definition is always in the context, so the id always points
// at a real row. Unknown moves get a bare definition the user can edit
// later — never a dangling id and never a guessed muscle group.

enum TrainExerciseMapper {

    static func definition(
        for exercise: TrainExercise,
        stored: [ExerciseDefinition],
        in context: ModelContext
    ) -> ExerciseDefinition {
        let name = exercise.name.lowercased()
        if let found = stored.first(where: { $0.name.lowercased() == name }) {
            return found
        }
        if let library = ExerciseDefinition.builtInLibrary().first(where: { $0.name.lowercased() == name }) {
            let copy = ExerciseDefinition(
                name: library.name,
                muscleGroup: library.muscleGroup,
                secondaryMuscleGroups: library.secondaryMuscleGroups,
                sessionKind: library.sessionKind,
                requiredEquipmentKinds: library.requiredEquipmentKinds,
                isBodyweight: library.isBodyweight,
                movementPattern: library.movementPattern
            )
            context.insert(copy)
            return copy
        }
        let created = ExerciseDefinition(
            name: exercise.name,
            muscleGroup: muscleGroup(for: exercise.muscleGroup),
            sessionKind: sessionKind(for: exercise.sessionKind),
            requiredEquipmentKinds: equipmentKind(for: exercise.equipment).map { [$0.rawValue] } ?? [],
            isBodyweight: exercise.isBodyweight
        )
        context.insert(created)
        return created
    }

    static func muscleGroup(for group: TrainMuscleGroup) -> MuscleGroup {
        switch group {
        case .legs: return .legs
        case .armsShoulders: return .armsShoulders
        case .backLats: return .backLats
        case .chest: return .chest
        case .core: return .core
        }
    }

    static func sessionKind(for kind: TrainSessionKind) -> StrengthSessionKind {
        switch kind {
        case .legs: return .aLegs
        case .upperCore: return .bUpperCore
        case .custom: return .custom
        }
    }

    /// Equipment tag string → kind. "Bodyweight" and anything unknown
    /// map to nil (no equipment required).
    static func equipmentKind(for equipment: String) -> EquipmentKind? {
        switch equipment.lowercased() {
        case "kettlebell": return .kettlebell
        case "dumbbell": return .dumbbell
        case "resistance band", "resistance bands": return .band
        case "barbell": return .barbell
        case "bench": return .bench
        case "pull-up bar": return .pullUpBar
        case "jump rope": return .jumpRope
        case "squat rack": return .squatRack
        case "cable machine": return .cableMachine
        case "leg press": return .legPress
        case "rowing machine": return .rowingMachine
        case "suspension trainer": return .suspensionTrainer
        case "medicine ball": return .medicineBall
        case "foam roller": return .foamRoller
        default: return nil
        }
    }
}
