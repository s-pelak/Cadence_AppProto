package com.cadence.app.model

/**
 * ExerciseLibrary — the 50-exercise dynamic strength library.
 *
 * Hand-port of Swift `Cadence/Models/Strength.swift` `builtInLibrary()`
 * (the first 18 entries, Session A legs / Session B upper+core / wider
 * pool) extended to 50 exercises with the same shape: name, muscle
 * group, session kind, required equipment, bodyweight flag, movement
 * pattern. The dynamic strength builder picks from this pool based on
 * last week's gaps, the bike work, and the user's selected goals — a
 * broad library, not a fixed rotation — and only shows exercises the
 * user can do with the equipment they own (see
 * [ExerciseDefinition.isAvailable]).
 */
object ExerciseLibrary {

    fun builtInLibrary(): List<ExerciseDefinition> = listOf(
        // Session A — legs
        ExerciseDefinition("Goblet squat", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Kettlebell deadlift", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Single-leg Romanian deadlift", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Bulgarian split squat", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Single-leg calf raise", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, emptyList(), isBodyweight = true, movementPattern = "legs"),
        ExerciseDefinition("Dead bug", MuscleGroup.CORE, StrengthSessionKind.A_LEGS, emptyList(), isBodyweight = true, movementPattern = "core"),
        // Session B — upper + core, no legs
        ExerciseDefinition("One-arm kettlebell row", MuscleGroup.BACK_LATS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "pull"),
        ExerciseDefinition("One-arm band row", MuscleGroup.BACK_LATS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.BAND.rawValue), movementPattern = "pull"),
        ExerciseDefinition("Pull-up", MuscleGroup.BACK_LATS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.PULL_UP_BAR.rawValue), movementPattern = "pull"),
        ExerciseDefinition("Negative pull-up", MuscleGroup.BACK_LATS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.PULL_UP_BAR.rawValue), movementPattern = "pull"),
        ExerciseDefinition("Push-up", MuscleGroup.CHEST, StrengthSessionKind.B_UPPER_CORE, emptyList(), isBodyweight = true, movementPattern = "push"),
        ExerciseDefinition("Side plank", MuscleGroup.CORE, StrengthSessionKind.B_UPPER_CORE, emptyList(), isBodyweight = true, movementPattern = "core"),
        // Wider pool (dynamic builder)
        ExerciseDefinition("Kettlebell swing", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Step-up", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Band hip hinge", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.BAND.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Overhead press", MuscleGroup.ARMS_SHOULDERS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "push"),
        ExerciseDefinition("Band pull-apart", MuscleGroup.BACK_LATS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.BAND.rawValue), movementPattern = "pull"),
        ExerciseDefinition("Farmer's carry", MuscleGroup.CORE, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "core"),
        // Extended pool — legs
        ExerciseDefinition("Front squat", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.BARBELL.rawValue, EquipmentKind.SQUAT_RACK.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Back squat", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.BARBELL.rawValue, EquipmentKind.SQUAT_RACK.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Romanian deadlift", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.BARBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Leg press", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.LEG_PRESS.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Walking lunge", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.DUMBBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Reverse lunge", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Glute bridge", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, emptyList(), isBodyweight = true, movementPattern = "legs"),
        ExerciseDefinition("Single-leg glute bridge", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, emptyList(), isBodyweight = true, movementPattern = "legs"),
        ExerciseDefinition("Hip thrust", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.BARBELL.rawValue, EquipmentKind.BENCH.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Calf raise", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, listOf(EquipmentKind.DUMBBELL.rawValue), movementPattern = "legs"),
        ExerciseDefinition("Lateral lunge", MuscleGroup.LEGS, StrengthSessionKind.A_LEGS, emptyList(), isBodyweight = true, movementPattern = "legs"),
        // Extended pool — upper
        ExerciseDefinition("Dumbbell bench press", MuscleGroup.CHEST, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.DUMBBELL.rawValue, EquipmentKind.BENCH.rawValue), movementPattern = "push"),
        ExerciseDefinition("Barbell bench press", MuscleGroup.CHEST, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.BARBELL.rawValue, EquipmentKind.BENCH.rawValue), movementPattern = "push"),
        ExerciseDefinition("Incline push-up", MuscleGroup.CHEST, StrengthSessionKind.B_UPPER_CORE, emptyList(), isBodyweight = true, movementPattern = "push"),
        ExerciseDefinition("Dumbbell row", MuscleGroup.BACK_LATS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.DUMBBELL.rawValue), movementPattern = "pull"),
        ExerciseDefinition("Seated cable row", MuscleGroup.BACK_LATS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.CABLE_MACHINE.rawValue), movementPattern = "pull"),
        ExerciseDefinition("Lat pulldown", MuscleGroup.BACK_LATS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.CABLE_MACHINE.rawValue), movementPattern = "pull"),
        ExerciseDefinition("Face pull", MuscleGroup.ARMS_SHOULDERS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.BAND.rawValue), movementPattern = "pull"),
        ExerciseDefinition("Lateral raise", MuscleGroup.ARMS_SHOULDERS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.DUMBBELL.rawValue), movementPattern = "push"),
        ExerciseDefinition("Dumbbell shoulder press", MuscleGroup.ARMS_SHOULDERS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.DUMBBELL.rawValue), movementPattern = "push"),
        ExerciseDefinition("Band overhead press", MuscleGroup.ARMS_SHOULDERS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.BAND.rawValue), movementPattern = "push"),
        ExerciseDefinition("Triceps dip", MuscleGroup.ARMS_SHOULDERS, StrengthSessionKind.B_UPPER_CORE, emptyList(), isBodyweight = true, movementPattern = "push"),
        ExerciseDefinition("Hammer curl", MuscleGroup.ARMS_SHOULDERS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.DUMBBELL.rawValue), movementPattern = "pull"),
        ExerciseDefinition("Suspension row", MuscleGroup.BACK_LATS, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.SUSPENSION_TRAINER.rawValue), movementPattern = "pull"),
        // Extended pool — core
        ExerciseDefinition("Plank", MuscleGroup.CORE, StrengthSessionKind.B_UPPER_CORE, emptyList(), isBodyweight = true, movementPattern = "core"),
        ExerciseDefinition("Bird dog", MuscleGroup.CORE, StrengthSessionKind.B_UPPER_CORE, emptyList(), isBodyweight = true, movementPattern = "core"),
        ExerciseDefinition("Pallof press", MuscleGroup.CORE, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.BAND.rawValue), movementPattern = "core"),
        ExerciseDefinition("Hollow hold", MuscleGroup.CORE, StrengthSessionKind.B_UPPER_CORE, emptyList(), isBodyweight = true, movementPattern = "core"),
        ExerciseDefinition("Russian twist", MuscleGroup.CORE, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.MEDICINE_BALL.rawValue), movementPattern = "core"),
        ExerciseDefinition("Mountain climber", MuscleGroup.CORE, StrengthSessionKind.A_LEGS, emptyList(), isBodyweight = true, movementPattern = "core"),
        ExerciseDefinition("Suitcase carry", MuscleGroup.CORE, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.KETTLEBELL.rawValue), movementPattern = "core"),
        ExerciseDefinition("Cable woodchop", MuscleGroup.CORE, StrengthSessionKind.B_UPPER_CORE, listOf(EquipmentKind.CABLE_MACHINE.rawValue), movementPattern = "core")
    )

    /** Exercises the user can do with the equipment they own. */
    fun availableExercises(
        ownedKinds: Set<EquipmentKind>,
        preset: EquipmentPreset
    ): List<ExerciseDefinition> =
        builtInLibrary().filter { it.isAvailable(ownedKinds, preset) }

    /**
     * Dynamic session builder: pick exercises for a session kind,
     * favouring muscle groups that were under-trained last week
     * (lowest utilisation first), then the rest of the pool. Broad
     * library, not a fixed rotation.
     */
    fun buildSession(
        kind: StrengthSessionKind,
        ownedKinds: Set<EquipmentKind>,
        preset: EquipmentPreset,
        /** Muscle groups ordered least-trained first. */
        underTrainedFirst: List<MuscleGroup>,
        count: Int = 5
    ): List<ExerciseDefinition> {
        val pool = availableExercises(ownedKinds, preset)
            .filter { it.sessionKind == kind }
        if (pool.isEmpty()) return emptyList()
        val ranked = pool.sortedBy { ex ->
            val idx = underTrainedFirst.indexOf(ex.muscleGroup)
            if (idx < 0) Int.MAX_VALUE else idx
        }
        return ranked.take(count)
    }
}
