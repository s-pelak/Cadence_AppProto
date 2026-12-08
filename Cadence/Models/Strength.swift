import Foundation
import SwiftData

// MARK: - StrengthSession
//
// One logged strength session. Sessions are built weekly from the
// dynamic builder (gaps in the last logged week, ranked strength goals,
// the week's on-bike demands, owned equipment) — not from a fixed
// rotation. Session A (Wednesday) is legs; Session B (Friday) is upper
// body + core with NO leg exercises. That sequencing is the user's own
// locked resolution: upper work the day before the Saturday long ride
// must not wreck the legs.
//
// Readiness and pain are captured near the END of the logger, not on
// Coach. Pain flags are labelled "Pain & discomfort".

@Model
public final class StrengthSession {
    public var id: UUID
    var date: Date
    var title: String
    var sessionKind: StrengthSessionKind
    /// Session RPE, entered near the end of the logger.
    var rpe: Int?
    /// Readiness / how-you-feel check, entered near the end.
    var readinessNote: String?
    /// Pain & discomfort log (free text + exercise association).
    var painInjuryNote: String?
    var source: RideSource
    /// Elapsed seconds of the session clock. Stopping a workout never
    /// wipes elapsed time.
    var elapsedSec: Int?

    @Relationship(deleteRule: .cascade)
    var exercises: [SessionExercise]

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        title: String = "",
        sessionKind: StrengthSessionKind = .custom,
        rpe: Int? = nil,
        readinessNote: String? = nil,
        painInjuryNote: String? = nil,
        source: RideSource = .manual,
        elapsedSec: Int? = nil,
        exercises: [SessionExercise] = []
    ) {
        self.id = id
        self.date = date
        self.title = title
        self.sessionKind = sessionKind
        self.rpe = rpe
        self.readinessNote = readinessNote
        self.painInjuryNote = painInjuryNote
        self.source = source
        self.elapsedSec = elapsedSec
        self.exercises = exercises
    }

    /// Session-RPE load (Foster): RPE × minutes. The FALLBACK load
    /// only — used when the session has no cost (no completed sets
    /// with a resolvable load). The cost-derived load below is the
    /// primary path. Kept for the fallback and for sessions with no
    /// sets at all.
    var sessionRPELoad: Double? {
        guard let rpe, let elapsedSec else { return nil }
        return FormCalculator.sessionRPELoad(rpe: rpe, minutes: Double(elapsedSec) / 60.0)
    }

    /// Total tonnage (weight × reps) across completed sets — the
    /// SINGLE volume function (StrengthVolume.volumeKgOf): only
    /// completed sets with reps and a resolvable load (logged weight,
    /// or body weight for bodyweight-flagged sets); per-side sets
    /// doubled. Timed rows contribute no volume.
    var tonnageKg: Double {
        StrengthVolume.volumeKgOf(exercises: exercises)
    }

    /// Prescribed-vs-logged cost of this session (sets × reps ×
    /// weight, per-side doubled), for the cost-derived load. For a
    /// logged session the cost IS its volume; nil when no row carries
    /// a cost.
    var sessionCostKg: Double? {
        tonnageKg > 0 ? tonnageKg : nil
    }

    /// Session load — cost-derived (cost ÷ 82.7) when a cost exists,
    /// else the session-RPE estimate. The ONE strength load model.
    var sessionLoad: Double {
        StrengthVolume.strengthSessionLoad(
            durationMin: elapsedSec.map { Double($0) / 60.0 }, rpe: rpe,
            costKg: sessionCostKg, divisor: ModelTuning.load().effectiveStrengthCostDivisor)
    }

    /// True only when RPE is missing AND there is no cost. A session
    /// with sets but no RPE still has a real cost-derived load.
    var loadEstimated: Bool {
        StrengthVolume.loadEstimated(costKg: sessionCostKg, rpe: rpe)
    }
}

// MARK: - SessionExercise and SetEntry

@Model
public final class SessionExercise {
    public var id: UUID
    /// Foreign key to ExerciseDefinition; nil for a one-off custom move.
    var exerciseDefinitionId: UUID?
    /// Denormalised name so history survives definition edits.
    var exerciseName: String
    /// Stable lift identity for charts/grouping: the linked definition's
    /// id, or the denormalised name for a one-off custom move.
    var exerciseId: String { exerciseDefinitionId?.uuidString ?? exerciseName }
    var order: Int
    /// Target reps set by the coach for this exercise (actuals are per set).
    var targetReps: Int?
    /// One-line reason for the ↑/↓ shown on the row.
    var progressionNote: String?

    @Relationship(deleteRule: .cascade)
    var sets: [SetEntry]

    init(
        id: UUID = UUID(),
        exerciseDefinitionId: UUID? = nil,
        exerciseName: String = "",
        order: Int = 0,
        targetReps: Int? = nil,
        progressionNote: String? = nil,
        sets: [SetEntry] = []
    ) {
        self.id = id
        self.exerciseDefinitionId = exerciseDefinitionId
        self.exerciseName = exerciseName
        self.order = order
        self.targetReps = targetReps
        self.progressionNote = progressionNote
        self.sets = sets
    }

    /// An incomplete set is flagged and repeated rather than progressed.
    var hasIncompleteSet: Bool {
        sets.contains { $0.isDone == false }
    }
}

@Model
final class SetEntry {
    var id: UUID
    var setNumber: Int
    /// Suggested weight (kg), pre-filled and snapped to owned equipment.
    var suggestedWeightKg: Double?
    var weightKg: Double?
    var reps: Int?
    /// For timed holds (e.g. side plank), seconds instead of reps.
    var durationSec: Int?
    var isDone: Bool
    var restDurationSec: Int?
    /// True when the weight/reps are per side (e.g. Bulgarian split
    /// squat, one-arm row). Volume and cost double per-side sets.
    var perSide: Bool
    /// True when this set is bodyweight (no added load): volume uses
    /// the athlete's body weight (70.3 kg).
    var isBodyweight: Bool

    init(
        id: UUID = UUID(),
        setNumber: Int = 1,
        suggestedWeightKg: Double? = nil,
        weightKg: Double? = nil,
        reps: Int? = nil,
        durationSec: Int? = nil,
        isDone: Bool = false,
        restDurationSec: Int? = nil,
        perSide: Bool = false,
        isBodyweight: Bool = false
    ) {
        self.id = id
        self.setNumber = setNumber
        self.suggestedWeightKg = suggestedWeightKg
        self.weightKg = weightKg
        self.reps = reps
        self.durationSec = durationSec
        self.isDone = isDone
        self.restDurationSec = restDurationSec
        self.perSide = perSide
        self.isBodyweight = isBodyweight
    }
}

// MARK: - ExerciseDefinition
//
// Reference data for the exercise library. The library is broad (~50
// exercises); the equipment gate decides what is prescribable:
// if the user selects "Full gym", the full library is used. Otherwise
// ONLY exercises using equipment on their list may be prescribed.

@Model
public final class ExerciseDefinition {
    public var id: UUID
    var name: String
    var muscleGroup: MuscleGroup
    /// Secondary muscle groups this exercise taxes (the +1.5-per-set
    /// writes in the muscle budget). The primary group is `muscleGroup`
    /// (+3 per completed set). Mapped from the web model's
    /// exercise→muscle table; groups only, not individual muscles.
    var secondaryMuscleGroups: [MuscleGroup]
    var sessionKind: StrengthSessionKind
    /// Raw EquipmentKind values required to perform this exercise.
    /// Empty means bodyweight only.
    var requiredEquipmentKinds: [String]
    var isBodyweight: Bool
    /// Push / pull / legs classification, used for push/pull balance.
    var movementPattern: String?

    init(
        id: UUID = UUID(),
        name: String,
        muscleGroup: MuscleGroup,
        secondaryMuscleGroups: [MuscleGroup] = [],
        sessionKind: StrengthSessionKind,
        requiredEquipmentKinds: [String] = [],
        isBodyweight: Bool = false,
        movementPattern: String? = nil
    ) {
        self.id = id
        self.name = name
        self.muscleGroup = muscleGroup
        self.secondaryMuscleGroups = secondaryMuscleGroups
        self.sessionKind = sessionKind
        self.requiredEquipmentKinds = requiredEquipmentKinds
        self.isBodyweight = isBodyweight
        self.movementPattern = movementPattern
    }

    /// True when the user owns everything this exercise needs.
    /// Full gym unlocks everything; otherwise only listed equipment.
    func isAvailable(ownedKinds: Set<EquipmentKind>, preset: EquipmentPreset) -> Bool {
        if preset == .fullGym { return true }
        if isBodyweight || requiredEquipmentKinds.isEmpty { return true }
        let required = Set(requiredEquipmentKinds.compactMap { EquipmentKind(rawValue: $0) })
        return required.isSubset(of: ownedKinds)
    }

    /// Built-in library for the two locked weekly sessions plus the
    /// wider dynamic-builder pool. Names match the locked sessions.
    /// No personal data: these are generic exercise names only.
    static func builtInLibrary() -> [ExerciseDefinition] {
        [
            // Session A — legs (Wednesday)
            ExerciseDefinition(name: "Goblet squat", muscleGroup: .legs, secondaryMuscleGroups: [.core], sessionKind: .aLegs, requiredEquipmentKinds: [EquipmentKind.kettlebell.rawValue], movementPattern: "legs"),
            ExerciseDefinition(name: "Kettlebell deadlift", muscleGroup: .legs, secondaryMuscleGroups: [.backLats], sessionKind: .aLegs, requiredEquipmentKinds: [EquipmentKind.kettlebell.rawValue], movementPattern: "legs"),
            ExerciseDefinition(name: "Single-leg Romanian deadlift", muscleGroup: .legs, secondaryMuscleGroups: [.core], sessionKind: .aLegs, requiredEquipmentKinds: [EquipmentKind.kettlebell.rawValue], movementPattern: "legs"),
            ExerciseDefinition(name: "Bulgarian split squat", muscleGroup: .legs, secondaryMuscleGroups: [.legs], sessionKind: .aLegs, requiredEquipmentKinds: [EquipmentKind.kettlebell.rawValue], movementPattern: "legs"),
            ExerciseDefinition(name: "Single-leg calf raise", muscleGroup: .legs, sessionKind: .aLegs, requiredEquipmentKinds: [], isBodyweight: true, movementPattern: "legs"),
            ExerciseDefinition(name: "Dead bug", muscleGroup: .core, sessionKind: .aLegs, requiredEquipmentKinds: [], isBodyweight: true, movementPattern: "core"),
            // Session B — upper + core, no legs (Friday)
            ExerciseDefinition(name: "One-arm kettlebell row", muscleGroup: .backLats, secondaryMuscleGroups: [.armsShoulders], sessionKind: .bUpperCore, requiredEquipmentKinds: [EquipmentKind.kettlebell.rawValue], movementPattern: "pull"),
            ExerciseDefinition(name: "One-arm band row", muscleGroup: .backLats, secondaryMuscleGroups: [.armsShoulders], sessionKind: .bUpperCore, requiredEquipmentKinds: [EquipmentKind.band.rawValue], movementPattern: "pull"),
            ExerciseDefinition(name: "Pull-up", muscleGroup: .backLats, secondaryMuscleGroups: [.armsShoulders], sessionKind: .bUpperCore, requiredEquipmentKinds: [EquipmentKind.pullUpBar.rawValue], movementPattern: "pull"),
            ExerciseDefinition(name: "Negative pull-up", muscleGroup: .backLats, secondaryMuscleGroups: [.armsShoulders], sessionKind: .bUpperCore, requiredEquipmentKinds: [EquipmentKind.pullUpBar.rawValue], movementPattern: "pull"),
            ExerciseDefinition(name: "Push-up", muscleGroup: .chest, secondaryMuscleGroups: [.armsShoulders], sessionKind: .bUpperCore, requiredEquipmentKinds: [], isBodyweight: true, movementPattern: "push"),
            ExerciseDefinition(name: "Side plank", muscleGroup: .core, sessionKind: .bUpperCore, requiredEquipmentKinds: [], isBodyweight: true, movementPattern: "core"),
            // Wider pool (dynamic builder)
            ExerciseDefinition(name: "Kettlebell swing", muscleGroup: .legs, secondaryMuscleGroups: [.backLats], sessionKind: .aLegs, requiredEquipmentKinds: [EquipmentKind.kettlebell.rawValue], movementPattern: "legs"),
            ExerciseDefinition(name: "Step-up", muscleGroup: .legs, secondaryMuscleGroups: [.core], sessionKind: .aLegs, requiredEquipmentKinds: [EquipmentKind.kettlebell.rawValue], movementPattern: "legs"),
            ExerciseDefinition(name: "Band hip hinge", muscleGroup: .legs, secondaryMuscleGroups: [.backLats], sessionKind: .aLegs, requiredEquipmentKinds: [EquipmentKind.band.rawValue], movementPattern: "legs"),
            ExerciseDefinition(name: "Overhead press", muscleGroup: .armsShoulders, secondaryMuscleGroups: [.core], sessionKind: .bUpperCore, requiredEquipmentKinds: [EquipmentKind.kettlebell.rawValue], movementPattern: "push"),
            ExerciseDefinition(name: "Band pull-apart", muscleGroup: .backLats, secondaryMuscleGroups: [.armsShoulders], sessionKind: .bUpperCore, requiredEquipmentKinds: [EquipmentKind.band.rawValue], movementPattern: "pull"),
            ExerciseDefinition(name: "Farmer's carry", muscleGroup: .core, secondaryMuscleGroups: [.armsShoulders], sessionKind: .aLegs, requiredEquipmentKinds: [EquipmentKind.kettlebell.rawValue], movementPattern: "core"),
        ]
    }
}

// MARK: - EquipmentItem
//
// One owned piece of equipment. Weight suggestions snap to owned
// weights only — never suggest a weight the user does not own.

@Model
final class EquipmentItem {
    var id: UUID
    var name: String
    var kind: EquipmentKind
    /// Weight in kg, for kettlebells / dumbbells / plates.
    var weightKg: Double?
    /// Resistance label, for bands.
    var resistance: String?

    init(
        id: UUID = UUID(),
        name: String = "",
        kind: EquipmentKind = .other,
        weightKg: Double? = nil,
        resistance: String? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.weightKg = weightKg
        self.resistance = resistance
    }
}
