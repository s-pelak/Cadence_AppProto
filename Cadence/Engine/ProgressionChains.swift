// ProgressionChains.swift — generated from the web app source (fitness-tracker-v3 server/src/actions.ts).
// STRENGTH_LIBRARY (172 entries), CHAIN_OF, NEXT_RUNG, SMALL_DOSE, cycling chains,
// power-inference chain matching, and the RPE derivative replay (cyclingChainState).
// Do not hand-edit the data tables: re-generate from the web source if the library changes.
import Foundation

/// One library exercise, mirroring the web LibExercise shape.
public struct LibraryExercise: Identifiable, Equatable {
    public var id: String { name }
    public let name: String
    public let equip: String
    public let primary: [String]
    public let pattern: String
    public let sets: Int
    public let target: String
    public let reps: Int?
    public let seconds: Int?
    public let perSide: Bool
    public let weighted: Bool
}

/// Web library equipment strings (cable, machine/selectorized, rings/suspension,
/// sandbag, landmine, trap bar, EZ bar, battle ropes, med ball, vest, barbell,
/// dumbbell, kettlebell, band, bodyweight, plus bench/bar/rope/plyo box/full gym).
/// Kept as raw strings — deliberately NOT the native EquipmentKind, which is
/// the user's owned-equipment list, a different concept.

public let strengthLibrary: [LibraryExercise] = [
    LibraryExercise(name: "Plank", equip: "bodyweight", primary: ["Core"], pattern: "core", sets: 3, target: "30–60 sec", reps: nil, seconds: 45, perSide: false, weighted: false),
    LibraryExercise(name: "Bodyweight squat", equip: "bodyweight", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "10–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Glute bridge", equip: "bodyweight", primary: ["Glutes"], pattern: "hinge", sets: 3, target: "10–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Push-up", equip: "bodyweight", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Dead bug", equip: "bodyweight", primary: ["Core"], pattern: "core", sets: 3, target: "8–10 / side", reps: 10, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Bird dog", equip: "bodyweight", primary: ["Core", "Glutes"], pattern: "core", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Side plank", equip: "bodyweight", primary: ["Core"], pattern: "core", sets: 3, target: "30 sec / side", reps: nil, seconds: 30, perSide: true, weighted: false),
    LibraryExercise(name: "Hollow hold", equip: "bodyweight", primary: ["Core"], pattern: "core", sets: 3, target: "20–30 sec", reps: nil, seconds: 25, perSide: false, weighted: false),
    LibraryExercise(name: "Goblet squat", equip: "kettlebell", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Kettlebell deadlift", equip: "kettlebell", primary: ["Glutes", "Hamstrings"], pattern: "hinge", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Kettlebell swing", equip: "kettlebell", primary: ["Glutes", "Hamstrings"], pattern: "power", sets: 4, target: "10–15", reps: 12, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Kettlebell press", equip: "kettlebell", primary: ["Shoulders"], pattern: "push", sets: 3, target: "5–8 / side", reps: 6, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "One-arm KB row", equip: "kettlebell", primary: ["Back"], pattern: "pull", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Farmer carry", equip: "kettlebell", primary: ["Forearms", "Traps"], pattern: "carry", sets: 3, target: "40 m", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Single-leg RDL", equip: "kettlebell", primary: ["Hamstrings", "Glutes"], pattern: "single-leg", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Bulgarian split squat", equip: "kettlebell", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Single-leg calf raise", equip: "kettlebell", primary: ["Calves"], pattern: "isolation", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Kettlebell halo", equip: "kettlebell", primary: ["Shoulders", "Core"], pattern: "core", sets: 2, target: "8 / direction", reps: 8, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Reverse lunge", equip: "bodyweight", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Single-leg glute bridge", equip: "bodyweight", primary: ["Glutes"], pattern: "single-leg", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Pike push-up", equip: "bodyweight", primary: ["Shoulders"], pattern: "push", sets: 3, target: "6–8", reps: 8, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Cossack squat", equip: "bodyweight", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "6 / side", reps: 6, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Wall sit", equip: "bodyweight", primary: ["Quads"], pattern: "isolation", sets: 3, target: "30–45 sec", reps: nil, seconds: 40, perSide: false, weighted: false),
    LibraryExercise(name: "Tibialis raise", equip: "bodyweight", primary: ["Calves"], pattern: "isolation", sets: 3, target: "15", reps: 15, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Kettlebell Romanian deadlift", equip: "kettlebell", primary: ["Hamstrings", "Glutes"], pattern: "hinge", sets: 3, target: "10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Kettlebell clean and press", equip: "kettlebell", primary: ["Shoulders", "Glutes"], pattern: "power", sets: 3, target: "5 / side", reps: 5, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Suitcase carry", equip: "kettlebell", primary: ["Core", "Forearms"], pattern: "carry", sets: 3, target: "30 m / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Band row", equip: "band", primary: ["Back"], pattern: "pull", sets: 3, target: "12–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Band pull-apart", equip: "band", primary: ["Shoulders", "Back"], pattern: "isolation", sets: 3, target: "12–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Pallof press", equip: "band", primary: ["Core"], pattern: "core", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Band face pull", equip: "band", primary: ["Shoulders", "Back"], pattern: "isolation", sets: 3, target: "12–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Band good morning", equip: "band", primary: ["Glutes", "Hamstrings"], pattern: "hinge", sets: 3, target: "12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Band chest press", equip: "band", primary: ["Chest"], pattern: "push", sets: 3, target: "12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Band shoulder press", equip: "band", primary: ["Shoulders"], pattern: "push", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Band bicep curl", equip: "band", primary: ["Biceps"], pattern: "isolation", sets: 3, target: "12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Band lat pulldown", equip: "band", primary: ["Back"], pattern: "pull", sets: 3, target: "12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Band lateral walk", equip: "band", primary: ["Glutes"], pattern: "isolation", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Dead hang", equip: "bar", primary: ["Forearms"], pattern: "isolation", sets: 3, target: "20–40 sec", reps: nil, seconds: 30, perSide: false, weighted: false),
    LibraryExercise(name: "Scap pull", equip: "bar", primary: ["Back", "Shoulders"], pattern: "pull", sets: 3, target: "5–8", reps: 6, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Negative pull-up", equip: "bar", primary: ["Back"], pattern: "pull", sets: 3, target: "3–5", reps: 5, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Pull-up", equip: "bar", primary: ["Back"], pattern: "pull", sets: 3, target: "3–5", reps: 4, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Chin-up", equip: "bar", primary: ["Biceps", "Back"], pattern: "pull", sets: 3, target: "3–5", reps: 5, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Hanging knee raise", equip: "bar", primary: ["Core"], pattern: "core", sets: 3, target: "8", reps: 8, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Jump rope", equip: "rope", primary: ["Calves"], pattern: "power", sets: 3, target: "60 sec", reps: nil, seconds: 60, perSide: false, weighted: false),
    LibraryExercise(name: "Kettlebell floor press", equip: "kettlebell", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Band tricep pushdown", equip: "band", primary: ["Triceps"], pattern: "isolation", sets: 3, target: "12–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Step-up", equip: "kettlebell", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Nordic curl eccentric", equip: "bodyweight", primary: ["Hamstrings"], pattern: "hinge", sets: 3, target: "3–5", reps: 4, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Copenhagen plank", equip: "bodyweight", primary: ["Core"], pattern: "core", sets: 3, target: "20 sec / side", reps: nil, seconds: 20, perSide: true, weighted: false),
    LibraryExercise(name: "Kettlebell Turkish get-up", equip: "kettlebell", primary: ["Shoulders", "Core"], pattern: "core", sets: 2, target: "3 / side", reps: 3, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Superman pull", equip: "bodyweight", primary: ["Back"], pattern: "pull", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Diamond push-up", equip: "bodyweight", primary: ["Triceps", "Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Split squat", equip: "bodyweight", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Bodyweight calf raise", equip: "bodyweight", primary: ["Calves"], pattern: "isolation", sets: 3, target: "15", reps: 15, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Band squat", equip: "band", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Single-unders", equip: "rope", primary: ["Calves"], pattern: "power", sets: 3, target: "60 sec", reps: nil, seconds: 60, perSide: false, weighted: false),
    LibraryExercise(name: "High-knee rope", equip: "rope", primary: ["Calves"], pattern: "power", sets: 3, target: "30 sec", reps: nil, seconds: 30, perSide: false, weighted: false),
    LibraryExercise(name: "Dumbbell goblet squat", equip: "dumbbell", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Dumbbell Romanian deadlift", equip: "dumbbell", primary: ["Hamstrings", "Glutes"], pattern: "hinge", sets: 3, target: "10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Dumbbell floor press", equip: "dumbbell", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "One-arm dumbbell press", equip: "dumbbell", primary: ["Shoulders"], pattern: "push", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "One-arm dumbbell row", equip: "dumbbell", primary: ["Back"], pattern: "pull", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Dumbbell bicep curl", equip: "dumbbell", primary: ["Biceps"], pattern: "isolation", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Dumbbell overhead extension", equip: "dumbbell", primary: ["Triceps"], pattern: "isolation", sets: 3, target: "12", reps: 12, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Dumbbell split squat", equip: "dumbbell", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Dumbbell carry", equip: "dumbbell", primary: ["Forearms", "Traps"], pattern: "carry", sets: 3, target: "40 m", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Dumbbell dead bug", equip: "dumbbell", primary: ["Core"], pattern: "core", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Barbell back squat", equip: "barbell", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "6–8", reps: 8, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Deadlift", equip: "barbell", primary: ["Glutes", "Hamstrings"], pattern: "hinge", sets: 3, target: "5–6", reps: 6, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Barbell row", equip: "barbell", primary: ["Back"], pattern: "pull", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Barbell overhead press", equip: "barbell", primary: ["Shoulders"], pattern: "push", sets: 3, target: "6–8", reps: 8, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Barbell floor press", equip: "barbell", primary: ["Chest"], pattern: "push", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Barbell hip thrust", equip: "barbell", primary: ["Glutes"], pattern: "hinge", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Barbell rollout", equip: "barbell", primary: ["Core"], pattern: "core", sets: 3, target: "8", reps: 8, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Barbell curl", equip: "barbell", primary: ["Biceps"], pattern: "isolation", sets: 3, target: "10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Bench step-up", equip: "bench", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Feet-elevated push-up", equip: "bench", primary: ["Chest", "Triceps"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Bench dip", equip: "bench", primary: ["Triceps"], pattern: "isolation", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Bench hip thrust", equip: "bench", primary: ["Glutes"], pattern: "hinge", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Prone bench Y raise", equip: "bench", primary: ["Back", "Shoulders"], pattern: "pull", sets: 3, target: "10", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Bench leg raise", equip: "bench", primary: ["Core"], pattern: "core", sets: 3, target: "10", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Suspension row", equip: "suspension", primary: ["Back"], pattern: "pull", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Suspension push-up", equip: "suspension", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Suspension fallout", equip: "suspension", primary: ["Core"], pattern: "core", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Suspension hamstring curl", equip: "suspension", primary: ["Hamstrings"], pattern: "hinge", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Suspension bicep curl", equip: "suspension", primary: ["Biceps"], pattern: "isolation", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Suspension squat", equip: "suspension", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Med ball slam", equip: "medicine_ball", primary: ["Shoulders", "Core"], pattern: "power", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Wall ball", equip: "medicine_ball", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Med ball Russian twist", equip: "medicine_ball", primary: ["Core"], pattern: "core", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Rotational throw", equip: "medicine_ball", primary: ["Core"], pattern: "power", sets: 3, target: "6 / side", reps: 6, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Med ball chest pass", equip: "medicine_ball", primary: ["Chest"], pattern: "push", sets: 3, target: "10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Med ball Romanian deadlift", equip: "medicine_ball", primary: ["Hamstrings", "Glutes"], pattern: "hinge", sets: 3, target: "10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Vest push-up", equip: "weight_vest", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Vest squat", equip: "weight_vest", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "10–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Vest lunge", equip: "weight_vest", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Vest walk", equip: "weight_vest", primary: ["Calves", "Core"], pattern: "carry", sets: 3, target: "10 min", reps: nil, seconds: 600, perSide: false, weighted: false),
    LibraryExercise(name: "Vest plank", equip: "weight_vest", primary: ["Core"], pattern: "core", sets: 3, target: "30 sec", reps: nil, seconds: 30, perSide: false, weighted: false),
    LibraryExercise(name: "Vest calf raise", equip: "weight_vest", primary: ["Calves"], pattern: "isolation", sets: 3, target: "12", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Vest dip", equip: "weight_vest", primary: ["Triceps"], pattern: "push", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Box step-up", equip: "plyo_box", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Box jump", equip: "plyo_box", primary: ["Quads", "Glutes"], pattern: "power", sets: 3, target: "5–6", reps: 6, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Box dip", equip: "plyo_box", primary: ["Triceps"], pattern: "isolation", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Feet-on-box push-up", equip: "plyo_box", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Single-leg box squat", equip: "plyo_box", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "6 / side", reps: 6, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Box plank", equip: "plyo_box", primary: ["Core"], pattern: "core", sets: 3, target: "30 sec", reps: nil, seconds: 30, perSide: false, weighted: false),
    LibraryExercise(name: "Leg press", equip: "full_gym", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Cable lat pulldown", equip: "full_gym", primary: ["Back"], pattern: "pull", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Seated cable row", equip: "full_gym", primary: ["Back"], pattern: "pull", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Bench press", equip: "full_gym", primary: ["Chest"], pattern: "push", sets: 3, target: "6–8", reps: 8, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Cable Pallof press", equip: "full_gym", primary: ["Core"], pattern: "core", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Cable fly", equip: "full_gym", primary: ["Chest"], pattern: "isolation", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Lying leg curl", equip: "full_gym", primary: ["Hamstrings"], pattern: "isolation", sets: 3, target: "8–10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Cable triceps pushdown", equip: "full_gym", primary: ["Triceps"], pattern: "isolation", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Cable curl", equip: "full_gym", primary: ["Biceps"], pattern: "isolation", sets: 3, target: "10–12", reps: 12, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Wall push-up", equip: "bodyweight", primary: ["Chest"], pattern: "push", sets: 3, target: "10–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Incline push-up", equip: "bodyweight", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Knee push-up", equip: "bodyweight", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Archer push-up", equip: "bodyweight", primary: ["Chest"], pattern: "push", sets: 3, target: "5–8 / side", reps: 6, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "One-arm push-up", equip: "bodyweight", primary: ["Chest"], pattern: "push", sets: 3, target: "3–5 / side", reps: 4, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Pseudo-planche push-up", equip: "bodyweight", primary: ["Chest", "Shoulders"], pattern: "push", sets: 3, target: "5–8", reps: 6, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Band-assisted pull-up", equip: "band", primary: ["Back"], pattern: "pull", sets: 3, target: "5–8", reps: 6, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Arch hang", equip: "bar", primary: ["Back", "Shoulders"], pattern: "pull", sets: 3, target: "10–20 sec", reps: nil, seconds: 15, perSide: false, weighted: false),
    LibraryExercise(name: "Jackknife pull-up", equip: "bar", primary: ["Back"], pattern: "pull", sets: 3, target: "5–8", reps: 6, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Vest pull-up", equip: "weight_vest", primary: ["Back"], pattern: "pull", sets: 3, target: "3–5", reps: 4, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Vertical row", equip: "bodyweight", primary: ["Back"], pattern: "pull", sets: 3, target: "10–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Incline row", equip: "suspension", primary: ["Back"], pattern: "pull", sets: 3, target: "10–12", reps: 11, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Horizontal row", equip: "bodyweight", primary: ["Back"], pattern: "pull", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Wide row", equip: "bodyweight", primary: ["Back"], pattern: "pull", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Archer row", equip: "bodyweight", primary: ["Back"], pattern: "pull", sets: 3, target: "5–8 / side", reps: 6, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Support hold", equip: "bodyweight", primary: ["Shoulders", "Triceps"], pattern: "push", sets: 3, target: "20–30 sec", reps: nil, seconds: 25, perSide: false, weighted: false),
    LibraryExercise(name: "Negative dip", equip: "bodyweight", primary: ["Triceps", "Chest"], pattern: "push", sets: 3, target: "3–5", reps: 4, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Dip", equip: "bodyweight", primary: ["Triceps", "Chest"], pattern: "push", sets: 3, target: "5–8", reps: 6, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Assisted squat", equip: "bodyweight", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "10–15", reps: 12, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Shrimp squat", equip: "bodyweight", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "5 / side", reps: 5, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Pistol squat", equip: "bodyweight", primary: ["Quads", "Glutes"], pattern: "single-leg", sets: 3, target: "3–5 / side", reps: 4, seconds: nil, perSide: true, weighted: false),
    LibraryExercise(name: "Bodyweight Romanian deadlift", equip: "bodyweight", primary: ["Hamstrings", "Glutes"], pattern: "hinge", sets: 3, target: "10–12", reps: 11, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Nordic curl", equip: "bodyweight", primary: ["Hamstrings"], pattern: "hinge", sets: 3, target: "3–5", reps: 4, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Reverse hyperextension", equip: "bodyweight", primary: ["Glutes", "Back"], pattern: "hinge", sets: 3, target: "10–12", reps: 11, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Kettlebell snatch", equip: "kettlebell", primary: ["Shoulders", "Glutes"], pattern: "power", sets: 3, target: "5 / side", reps: 5, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Kettlebell windmill", equip: "kettlebell", primary: ["Shoulders", "Core"], pattern: "core", sets: 2, target: "3 / side", reps: 3, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Kettlebell push press", equip: "kettlebell", primary: ["Shoulders"], pattern: "push", sets: 3, target: "5 / side", reps: 5, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Kettlebell high pull", equip: "kettlebell", primary: ["Back", "Shoulders"], pattern: "pull", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Cable chest press", equip: "cable", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Cable row", equip: "cable", primary: ["Back"], pattern: "pull", sets: 3, target: "10–12", reps: 11, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Cable woodchop", equip: "cable", primary: ["Core"], pattern: "core", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Cable glute kickback", equip: "cable", primary: ["Glutes"], pattern: "hinge", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Machine chest press", equip: "machine", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Machine shoulder press", equip: "machine", primary: ["Shoulders"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Machine lat pulldown", equip: "machine", primary: ["Back"], pattern: "pull", sets: 3, target: "10–12", reps: 11, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Machine seated row", equip: "machine", primary: ["Back"], pattern: "pull", sets: 3, target: "10–12", reps: 11, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Leg extension", equip: "machine", primary: ["Quads"], pattern: "isolation", sets: 3, target: "10–12", reps: 11, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Machine leg curl", equip: "machine", primary: ["Hamstrings"], pattern: "isolation", sets: 3, target: "8–10", reps: 9, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Ring row", equip: "rings", primary: ["Back"], pattern: "pull", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Ring push-up", equip: "rings", primary: ["Chest"], pattern: "push", sets: 3, target: "8–12", reps: 10, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Ring dip", equip: "rings", primary: ["Triceps", "Chest"], pattern: "push", sets: 3, target: "5–8", reps: 6, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Ring rollout", equip: "rings", primary: ["Core"], pattern: "core", sets: 3, target: "6–8", reps: 7, seconds: nil, perSide: false, weighted: false),
    LibraryExercise(name: "Sandbag squat", equip: "sandbag", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "8–10", reps: 9, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Sandbag carry", equip: "sandbag", primary: ["Forearms", "Traps"], pattern: "carry", sets: 3, target: "40 m", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Sandbag deadlift", equip: "sandbag", primary: ["Glutes", "Hamstrings"], pattern: "hinge", sets: 3, target: "8–10", reps: 9, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Trap bar deadlift", equip: "trap_bar", primary: ["Glutes", "Hamstrings"], pattern: "hinge", sets: 3, target: "5–6", reps: 6, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Trap bar carry", equip: "trap_bar", primary: ["Forearms", "Traps"], pattern: "carry", sets: 3, target: "40 m", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "EZ bar curl", equip: "ez_bar", primary: ["Biceps"], pattern: "isolation", sets: 3, target: "10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "EZ bar skull crusher", equip: "ez_bar", primary: ["Triceps"], pattern: "isolation", sets: 3, target: "10", reps: 10, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Landmine press", equip: "landmine", primary: ["Shoulders"], pattern: "push", sets: 3, target: "8 / side", reps: 8, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Landmine row", equip: "landmine", primary: ["Back"], pattern: "pull", sets: 3, target: "10 / side", reps: 10, seconds: nil, perSide: true, weighted: true),
    LibraryExercise(name: "Landmine squat", equip: "landmine", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "8–10", reps: 9, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Battle rope wave", equip: "battle_rope", primary: ["Shoulders", "Core"], pattern: "power", sets: 3, target: "30 sec", reps: nil, seconds: 30, perSide: false, weighted: false),
    LibraryExercise(name: "Battle rope slam", equip: "battle_rope", primary: ["Shoulders", "Core"], pattern: "power", sets: 3, target: "30 sec", reps: nil, seconds: 30, perSide: false, weighted: false),
    LibraryExercise(name: "Barbell front squat", equip: "barbell", primary: ["Quads", "Glutes"], pattern: "squat", sets: 3, target: "6–8", reps: 8, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Pendlay row", equip: "barbell", primary: ["Back"], pattern: "pull", sets: 3, target: "5–8", reps: 6, seconds: nil, perSide: false, weighted: true),
    LibraryExercise(name: "Barbell push press", equip: "barbell", primary: ["Shoulders"], pattern: "push", sets: 3, target: "5–6", reps: 6, seconds: nil, perSide: false, weighted: true),
]

public func libraryExercise(named name: String) -> LibraryExercise? { strengthLibrary.first { $0.name == name } }

/// Chain + rung per exercise (CHAIN_OF in the web app). Exercises absent here are solo chains at rung 0.
public let chainOfExercise: [String: (chain: String, rung: Int)] = [
    "Wall push-up": ("push-h", 0),
    "Band chest press": ("push-h", 0),
    "Incline push-up": ("push-h", 1),
    "Knee push-up": ("push-h", 2),
    "Push-up": ("push-h", 3),
    "Med ball chest pass": ("push-h", 3),
    "Feet-elevated push-up": ("push-h", 4),
    "Feet-on-box push-up": ("push-h", 4),
    "Suspension push-up": ("push-h", 4),
    "Kettlebell floor press": ("push-h", 4),
    "Dumbbell floor press": ("push-h", 4),
    "Cable chest press": ("push-h", 4),
    "Machine chest press": ("push-h", 4),
    "Ring push-up": ("push-h", 4),
    "Diamond push-up": ("push-h", 4),
    "Barbell floor press": ("push-h", 5),
    "Archer push-up": ("push-h", 6),
    "Pseudo-planche push-up": ("push-h", 5),
    "One-arm push-up": ("push-h", 7),
    "Vest push-up": ("push-h", 8),
    "Bench press": ("push-h", 9),
    "Band shoulder press": ("press-v", 0),
    "Pike push-up": ("press-v", 1),
    "Kettlebell press": ("press-v", 2),
    "One-arm dumbbell press": ("press-v", 2),
    "Kettlebell push press": ("press-v", 2),
    "Landmine press": ("press-v", 2),
    "Kettlebell clean and press": ("press-v", 3),
    "Barbell overhead press": ("press-v", 3),
    "Machine shoulder press": ("press-v", 3),
    "Dead hang": ("pull-v", 0),
    "Scap pull": ("pull-v", 1),
    "Arch hang": ("pull-v", 2),
    "Band lat pulldown": ("pull-v", 2),
    "Cable lat pulldown": ("pull-v", 2),
    "Machine lat pulldown": ("pull-v", 2),
    "Band-assisted pull-up": ("pull-v", 3),
    "Jackknife pull-up": ("pull-v", 3),
    "Negative pull-up": ("pull-v", 4),
    "Pull-up": ("pull-v", 5),
    "Chin-up": ("pull-v", 5),
    "Vest pull-up": ("pull-v", 6),
    "Vertical row": ("row", 0),
    "Superman pull": ("core-ext", 1),
    "Suspension row": ("row", 1),
    "Band row": ("row", 1),
    "Incline row": ("row", 1),
    "Ring row": ("row", 1),
    "Horizontal row": ("row", 2),
    "Wide row": ("row", 2),
    "One-arm KB row": ("row", 3),
    "One-arm dumbbell row": ("row", 3),
    "Kettlebell high pull": ("row", 3),
    "Landmine row": ("row", 3),
    "Prone bench Y raise": ("row", 3),
    "Barbell row": ("row", 4),
    "Seated cable row": ("row", 4),
    "Cable row": ("row", 4),
    "Machine seated row": ("row", 4),
    "Archer row": ("row", 5),
    "Support hold": ("dip", 0),
    "Bench dip": ("dip", 1),
    "Box dip": ("dip", 1),
    "Negative dip": ("dip", 2),
    "Dip": ("dip", 3),
    "Ring dip": ("dip", 3),
    "Vest dip": ("dip", 4),
    "Assisted squat": ("squat", 0),
    "Suspension squat": ("squat", 0),
    "Bodyweight squat": ("squat", 1),
    "Band squat": ("squat", 1),
    "Goblet squat": ("squat", 2),
    "Vest squat": ("squat", 2),
    "Wall ball": ("squat", 2),
    "Sandbag squat": ("squat", 2),
    "Dumbbell goblet squat": ("squat", 3),
    "Landmine squat": ("squat", 3),
    "Barbell front squat": ("squat", 3),
    "Pendlay row": ("row", 4),
    "Barbell push press": ("press-v", 3),
    "Leg press": ("squat", 3),
    "Barbell back squat": ("squat", 4),
    "Split squat": ("squat-single", 0),
    "Reverse lunge": ("squat-single", 0),
    "Step-up": ("squat-single", 1),
    "Bench step-up": ("squat-single", 1),
    "Box step-up": ("squat-single", 1),
    "Vest lunge": ("squat-single", 1),
    "Bulgarian split squat": ("squat-single", 2),
    "Dumbbell split squat": ("squat-single", 2),
    "Cossack squat": ("squat-single", 2),
    "Single-leg box squat": ("squat-single", 3),
    "Shrimp squat": ("squat-single", 3),
    "Pistol squat": ("squat-single", 4),
    "Glute bridge": ("hinge", 0),
    "Bodyweight Romanian deadlift": ("hinge", 0),
    "Single-leg glute bridge": ("hinge", 1),
    "Bench hip thrust": ("hinge", 1),
    "Band good morning": ("hinge", 1),
    "Kettlebell deadlift": ("hinge", 2),
    "Single-leg RDL": ("hinge", 2),
    "Suspension hamstring curl": ("hinge", 2),
    "Lying leg curl": ("hinge", 2),
    "Sandbag deadlift": ("hinge", 2),
    "Cable glute kickback": ("hinge", 2),
    "Kettlebell Romanian deadlift": ("hinge", 3),
    "Dumbbell Romanian deadlift": ("hinge", 3),
    "Med ball Romanian deadlift": ("hinge", 3),
    "Barbell hip thrust": ("hinge", 3),
    "Kettlebell swing": ("hinge", 3),
    "Deadlift": ("hinge", 4),
    "Trap bar deadlift": ("hinge", 4),
    "Nordic curl eccentric": ("hinge", 5),
    "Nordic curl": ("hinge", 6),
    "Dead bug": ("core-ae", 0),
    "Dumbbell dead bug": ("core-ae", 0),
    "Plank": ("core-ae", 1),
    "Box plank": ("core-ae", 1),
    "Side plank": ("core-ae", 2),
    "Copenhagen plank": ("core-ae", 2),
    "Vest plank": ("core-ae", 2),
    "Hollow hold": ("core-ae", 2),
    "Bench leg raise": ("core-ae", 3),
    "Hanging knee raise": ("core-ae", 3),
    "Kettlebell Turkish get-up": ("core-ae", 3),
    "Suspension fallout": ("core-ae", 4),
    "Ring rollout": ("core-ae", 4),
    "Barbell rollout": ("core-ae", 5),
    "Pallof press": ("core-ar", 0),
    "Cable Pallof press": ("core-ar", 0),
    "Cable woodchop": ("core-ar", 1),
    "Med ball Russian twist": ("core-ar", 1),
    "Bird dog": ("core-ext", 0),
    "Reverse hyperextension": ("core-ext", 1),
    "Farmer carry": ("carry", 0),
    "Dumbbell carry": ("carry", 0),
    "Sandbag carry": ("carry", 0),
    "Suitcase carry": ("carry", 1),
    "Trap bar carry": ("carry", 1),
    "Vest walk": ("carry", 2),
]

public func chainOf(_ name: String) -> (chain: String, rung: Int) { chainOfExercise[name] ?? ("solo:\(name)", 0) }

/// NEXT_RUNG: graduation target for an unweighted exercise that tops its range (two owned sessions in a row).
public let nextRung: [String: String] = [
    "Wall push-up": "Incline push-up",
    "Incline push-up": "Knee push-up",
    "Knee push-up": "Push-up",
    "Push-up": "Diamond push-up",
    "Diamond push-up": "Pseudo-planche push-up",
    "Pseudo-planche push-up": "Archer push-up",
    "Archer push-up": "One-arm push-up",
    "Dead hang": "Scap pull",
    "Scap pull": "Band lat pulldown",
    "Band lat pulldown": "Band-assisted pull-up",
    "Band-assisted pull-up": "Negative pull-up",
    "Negative pull-up": "Pull-up",
    "Pull-up": "Vest pull-up",
    "Vertical row": "Suspension row",
    "Suspension row": "Horizontal row",
    "Horizontal row": "One-arm KB row",
    "Support hold": "Bench dip",
    "Bench dip": "Negative dip",
    "Negative dip": "Dip",
    "Dip": "Vest dip",
    "Assisted squat": "Bodyweight squat",
    "Bodyweight squat": "Goblet squat",
    "Split squat": "Step-up",
    "Step-up": "Bulgarian split squat",
    "Bulgarian split squat": "Shrimp squat",
    "Glute bridge": "Single-leg glute bridge",
    "Single-leg glute bridge": "Band good morning",
    "Band good morning": "Kettlebell deadlift",
    "Dead bug": "Plank",
    "Plank": "Hollow hold",
    "Hollow hold": "Suspension fallout",
    "Suspension fallout": "Barbell rollout",
    "Pallof press": "Cable woodchop",
    "Farmer carry": "Suitcase carry",
    "Suitcase carry": "Vest walk",
    "Band shoulder press": "Pike push-up",
    "Pike push-up": "Kettlebell press",
    "Nordic curl eccentric": "Nordic curl",
]

/// High-DOMS eccentric work: capped at 2 x 3 until the strict version is owned.
public let smallDoseExercises: Set<String> = ["Negative pull-up", "Negative dip", "Nordic curl eccentric"]
public let smallDoseMaxSets = 2
public let smallDoseMaxReps = 3

// MARK: - Cycling chains (CYCLING_CHAINS in the web app)
//
// Per-zone interval chains, anchored to the tested FTP (233 W). Every rung
// carries its label, default %FTP, rep count and rep length. Sweet spot
// band 88–94% (default 90%); threshold 95–105% (default 100%); VO2max
// 106–120% (entry 30/30s at 118%); tempo 76–90% (default 80%);
// endurance by duration, no %FTP.

public enum CyclingZone: String, CaseIterable, Sendable {
    case sweetspot, threshold, vo2max, tempo, endurance

    public var label: String {
        switch self {
        case .sweetspot: return "Sweet spot"
        case .threshold: return "Threshold"
        case .vo2max: return "VO2max"
        case .tempo: return "Tempo"
        case .endurance: return "Endurance"
        }
    }

    public var pctLabel: String {
        switch self {
        case .sweetspot: return "88–94% FTP"
        case .threshold: return "95–105% FTP"
        case .vo2max: return "106–120% FTP"
        case .tempo: return "76–90% FTP"
        case .endurance: return "55–75% FTP"
        }
    }

    public var bandLo: Double? {
        switch self {
        case .sweetspot: return 0.88
        case .threshold: return 0.95
        case .vo2max: return 1.05
        case .tempo: return 0.76
        case .endurance: return nil
        }
    }

    public var bandHi: Double? {
        switch self {
        case .sweetspot: return 0.94
        case .threshold: return 1.05
        case .vo2max: return 1.20
        case .tempo: return 0.90
        case .endurance: return nil
        }
    }
}

public struct CyclingRung: Sendable {
    public let label: String
    public let defaultPct: Double?
    public let reps: Int?
    public let repSec: Int?
    public let durMin: Int?

    public init(label: String, defaultPct: Double?, reps: Int? = nil, repSec: Int? = nil, durMin: Int? = nil) {
        self.label = label
        self.defaultPct = defaultPct
        self.reps = reps
        self.repSec = repSec
        self.durMin = durMin
    }
}

public let cyclingChains: [CyclingZone: [CyclingRung]] = [
    .sweetspot: [
        CyclingRung(label: "Sweet spot 2×8", defaultPct: 0.9, reps: 2, repSec: 480),
        CyclingRung(label: "Sweet spot 2×10", defaultPct: 0.9, reps: 2, repSec: 600),
        CyclingRung(label: "Sweet spot 3×8", defaultPct: 0.9, reps: 3, repSec: 480),
        CyclingRung(label: "Sweet spot 2×12", defaultPct: 0.9, reps: 2, repSec: 720),
        CyclingRung(label: "Sweet spot 3×10", defaultPct: 0.9, reps: 3, repSec: 600),
        CyclingRung(label: "Sweet spot 2×15", defaultPct: 0.9, reps: 2, repSec: 900),
        CyclingRung(label: "Sweet spot 3×12", defaultPct: 0.9, reps: 3, repSec: 720),
    ],
    .threshold: [
        CyclingRung(label: "Threshold 2×6", defaultPct: 1.0, reps: 2, repSec: 360),
        CyclingRung(label: "Threshold 2×8", defaultPct: 1.0, reps: 2, repSec: 480),
        CyclingRung(label: "Threshold 3×8", defaultPct: 1.0, reps: 3, repSec: 480),
        CyclingRung(label: "Threshold 2×10", defaultPct: 1.0, reps: 2, repSec: 600),
        CyclingRung(label: "Threshold 3×10", defaultPct: 1.0, reps: 3, repSec: 600),
        CyclingRung(label: "Threshold 2×12", defaultPct: 1.0, reps: 2, repSec: 720),
        CyclingRung(label: "Threshold 2×15", defaultPct: 1.0, reps: 2, repSec: 900),
        CyclingRung(label: "Threshold 3×12", defaultPct: 1.0, reps: 3, repSec: 720),
        CyclingRung(label: "Threshold 2×20", defaultPct: 1.0, reps: 2, repSec: 1200),
    ],
    .vo2max: [
        CyclingRung(label: "VO2 30/30s", defaultPct: 1.18, reps: 16, repSec: 30),
        CyclingRung(label: "VO2max 10×1", defaultPct: 1.12, reps: 10, repSec: 60),
        CyclingRung(label: "VO2max 6×2", defaultPct: 1.12, reps: 6, repSec: 120),
        CyclingRung(label: "VO2max 5×3", defaultPct: 1.12, reps: 5, repSec: 180),
        CyclingRung(label: "VO2max 4×4", defaultPct: 1.1, reps: 4, repSec: 240),
        CyclingRung(label: "VO2max 4×8", defaultPct: 1.05, reps: 4, repSec: 480),
    ],
    .tempo: [
        CyclingRung(label: "Tempo 2×10", defaultPct: 0.8, reps: 2, repSec: 600),
        CyclingRung(label: "Tempo 2×12", defaultPct: 0.8, reps: 2, repSec: 720),
        CyclingRung(label: "Tempo 3×10", defaultPct: 0.8, reps: 3, repSec: 600),
        CyclingRung(label: "Tempo 2×15", defaultPct: 0.8, reps: 2, repSec: 900),
        CyclingRung(label: "Tempo 3×12", defaultPct: 0.8, reps: 3, repSec: 720),
        CyclingRung(label: "Tempo 2×20", defaultPct: 0.8, reps: 2, repSec: 1200),
    ],
    .endurance: [
        CyclingRung(label: "Z2 endurance 45", defaultPct: nil, durMin: 45),
        CyclingRung(label: "Z2 endurance 60", defaultPct: nil, durMin: 60),
        CyclingRung(label: "Z2 endurance 75", defaultPct: nil, durMin: 75),
        CyclingRung(label: "Z2 endurance 90", defaultPct: nil, durMin: 90),
        CyclingRung(label: "Z2 endurance 105", defaultPct: nil, durMin: 105),
        CyclingRung(label: "Z2 endurance 120", defaultPct: nil, durMin: 120),
    ],
]

/// The endurance rung a duration demonstrates (legacy endurance rule).
public func enduranceRungForDuration(_ durationMin: Int) -> Int {
    let rungs = cyclingChains[.endurance] ?? []
    var idx = -1
    for (i, rung) in rungs.enumerated() where (rung.durMin ?? 0) <= durationMin { idx = i }
    return idx
}

/// Which chain rung a logged ride's TITLE demonstrates, per zone. The
/// FALLBACK match, used only for rides whose power stream has never been
/// analyzed — power inference is the primary match and overrides the
/// title whenever it has run. Unmatched titles demonstrate nothing.
public func rungForRideTitle(zone: CyclingZone, title: String) -> Int {
    let stripped = title.replacingOccurrences(of: "^[A-Z][a-z]{2} · ", with: "", options: .regularExpression)
    let rungs = cyclingChains[zone] ?? []
    for (i, rung) in rungs.enumerated() where rung.label == stripped { return i }
    return -1
}

/// The zone a workout/spec name belongs to, or nil when it names none.
public func zoneOfSpecName(_ name: String) -> CyclingZone? {
    let t = name.replacingOccurrences(of: "^[A-Z][a-z]{2} · ", with: "", options: .regularExpression)
    if t.hasPrefix("Sweet spot ") { return .sweetspot }
    if t.hasPrefix("Threshold ") { return .threshold }
    if t.hasPrefix("VO2max ") || t == "VO2 30/30s" { return .vo2max }
    if t.hasPrefix("Tempo ") { return .tempo }
    if t.hasPrefix("Z2 endurance ") || t == "Endurance + cadence drills" { return .endurance }
    return nil
}

// MARK: - Experience seeds

/// Per-sport experience tier. Experience is the PRIOR, logged history is
/// the EVIDENCE: with no logged work in a chain, experience seeds the
/// entry rung — new/amateur at the chain's bottom rung (genuinely
/// doable, never aspirational), experienced at the chain's middle rung,
/// elite one rung below the top. Unset experience seeds as "new".
public enum ExperienceTier: String, Sendable {
    case new, some, experienced, elite

    public init(raw: String?) {
        switch (raw ?? "").lowercased() {
        case "experienced": self = .experienced
        case "elite", "pro", "advanced": self = .elite
        case "some", "amateur", "intermediate": self = .some
        default: self = .new
        }
    }
}

/// Seed rung for one strength chain at a tier.
public func seedRungForChain(_ chain: String, tier: ExperienceTier) -> Int {
    let rungs = chainOfExercise.values.filter { $0.chain == chain }.map(\.rung).sorted()
    guard let lo = rungs.first, let hi = rungs.last else { return 0 }
    switch tier {
    case .elite: return max(lo, hi - 1)
    case .experienced: return rungs[(rungs.count - 1) / 2]
    default: return lo
    }
}

/// Seed rung for one cycling zone at a tier.
public func cyclingSeedRung(zone: CyclingZone, tier: ExperienceTier) -> Int {
    let n = cyclingChains[zone]?.count ?? 0
    switch tier {
    case .elite: return max(0, n - 2)
    case .experienced: return (n - 1) / 2
    default: return 0
    }
}

// MARK: - Strength chain helpers (demonstrated level / ladder gate)

/// Demonstrated level per chain from a history map: the highest rung
/// with a logged performance. A chain absent from the result has NO
/// demonstrated level — its entry rung is the only rung the planner
/// may open as new.
public func demonstratedLevels(history: [String: ExerciseHistory]) -> [String: Int] {
    var out: [String: Int] = [:]
    for (name, _) in history {
        let c = chainOf(name)
        out[c.chain] = max(out[c.chain] ?? Int.min, c.rung)
    }
    return out
}

/// RUNG OWNED — the graduation bar: top of the range on every set, with
/// reps in reserve (session RPE ≤ 7 as the proxy). An UNRATED session
/// never owns a rung: one easy-feeling session with no RPE recorded is
/// not evidence.
public func historyOwned(exercise: LibraryExercise, history: ExerciseHistory) -> Bool {
    let (_, hi) = targetRange(of: exercise)
    let best = exercise.seconds != nil ? history.bestSeconds : history.bestReps
    return history.setsLogged > 0 && history.setsCompleted >= history.setsLogged
        && best != nil && best! >= hi && history.sessionRpe != nil && history.sessionRpe! <= 7
}

/// Whether a small-dose exercise's rung is owned: Negative pull-up →
/// Pull-up best set ≥ 3 strict reps; Negative dip → Dip best set ≥ 3;
/// Nordic curl eccentric → its own top of range (5) hit with all sets
/// done at session RPE ≤ 7.
public func smallDoseOwned(exerciseName: String, history: [String: ExerciseHistory]) -> Bool {
    switch exerciseName {
    case "Negative pull-up":
        guard let h = history["Pull-up"], let lib = libraryExercise(named: "Pull-up") else { return false }
        return h.setsLogged > 0 && h.setsCompleted >= h.setsLogged && (h.bestReps ?? 0) >= 3
            && h.sessionRpe != nil && h.sessionRpe! <= 7 && lib.seconds == nil
    case "Negative dip":
        guard let h = history["Dip"] else { return false }
        return h.setsLogged > 0 && h.setsCompleted >= h.setsLogged && (h.bestReps ?? 0) >= 3
            && h.sessionRpe != nil && h.sessionRpe! <= 7
    case "Nordic curl eccentric":
        guard let h = history["Nordic curl eccentric"], let lib = libraryExercise(named: "Nordic curl eccentric") else { return false }
        let (_, hi) = targetRange(of: lib)
        return h.setsLogged > 0 && h.setsCompleted >= h.setsLogged && (h.bestReps ?? 0) >= hi
            && h.sessionRpe != nil && h.sessionRpe! <= 7
    default:
        return false
    }
}

/// The ladder gate: may this exercise be prescribed? An exercise WITH
/// history is always plannable — it is at or below demonstrated level
/// by construction. Without history, only rungs at or below the
/// experience seed (or the demonstrated level) are plannable, except
/// the small-dose bridge (scap work demonstrated earns capped
/// negatives) and the next rung up once the current rung is owned
/// twice in a row.
public func ladderAllows(
    exercise: LibraryExercise,
    history: [String: ExerciseHistory],
    seeds: [String: Int]? = nil
) -> Bool {
    if history[exercise.name] != nil { return true }
    let c = chainOf(exercise.name)
    let levels = demonstratedLevels(history: history)
    let demonstrated = levels[c.chain]
    let lvl = demonstrated ?? seeds?[c.chain]
    if lvl == nil {
        let minRung = chainOfExercise.values.filter { $0.chain == c.chain }.map(\.rung).min() ?? 0
        return c.rung <= minRung
    }
    if demonstrated == nil { return c.rung <= lvl! }
    if c.rung <= lvl! { return true }
    if smallDoseExercises.contains(exercise.name) && lvl! >= 1 { return true }
    if c.rung == lvl! + 1 {
        for (name, hist) in history {
            let cc = chainOf(name)
            guard cc.chain == c.chain && cc.rung == lvl! else { continue }
            guard let lib = libraryExercise(named: name) else { continue }
            if historyOwned(exercise: lib, history: hist) && hist.prevToppedOwned == true { return true }
        }
    }
    return false
}

// MARK: - Power-inference chain matching (v58)
//
// Chain matching judges what the athlete ACTUALLY rode, read from the
// stored .fit power stream — not the ride's title and not the workout
// planned for that date. The stream is scanned for SUSTAINED BLOCKS
// inside disjoint detection bands just inside the chain bands
// (sweet spot 88–94%, threshold 95–105%, VO2max 106–120%, tempo below
// sweet spot): a block is a run of smoothed power in one band, dips of
// a few seconds merged, long enough to be work rather than a surge.
// The zone with the most block time wins, and the demonstrated rung is
// the highest rung whose rep count and rep length the blocks actually
// cover — at or below the demonstrated effort, never above; blocks
// shorter than the entry rung demonstrate the zone but no rung.
//
// If no zone's blocks qualify, the ride is either steady endurance
// (most of it in the endurance band, low variability, little coasting
// — demonstrated by duration) or UNSTRUCTURED: spiky power, high
// variability, lots of coasting, no sustained blocks. Unstructured is
// a full stop, not a weak signal: the ride counts for load/fatigue
// only, feeds NO chain (not even endurance by duration), and never
// counts as a miss or a failed session for a planned workout it
// replaced — the make-up pass carries the owed quality work to the
// next quality slot instead.

public enum ChainInferenceSource: String, Sendable {
    case power, unstructured
}

public enum ObjectiveVerdict: String, Sendable {
    case onTarget = "on-target"
    case struggled
    case bailed
}

public struct ChainInference: Sendable {
    public let source: ChainInferenceSource
    public let zone: CyclingZone?
    /// -1 = no rung demonstrated.
    public let rung: Int
    public let verdict: ObjectiveVerdict?
    public let note: String
}

private struct ChainBand {
    let zone: CyclingZone
    let lo: Double
    let hi: Double
    let minBlockSec: Int
    let minTotalSec: Int
}

private let chainBands: [ChainBand] = [
    ChainBand(zone: .vo2max, lo: 1.05, hi: 1.35, minBlockSec: 15, minTotalSec: 120),
    ChainBand(zone: .threshold, lo: 0.945, hi: 1.05, minBlockSec: 240, minTotalSec: 480),
    ChainBand(zone: .sweetspot, lo: 0.875, hi: 0.945, minBlockSec: 240, minTotalSec: 480),
    ChainBand(zone: .tempo, lo: 0.755, hi: 0.875, minBlockSec: 240, minTotalSec: 480),
]

public func inferChainFromPower(power: [Double], ftp: Double) -> ChainInference {
    let n = power.count
    func un(_ note: String) -> ChainInference {
        ChainInference(source: .unstructured, zone: nil, rung: -1, verdict: nil, note: note)
    }
    guard ftp > 0, n > 0 else { return un("no readable power stream — no chain signal") }
    guard n >= 600 else {
        return un("record stream is \(n) s — too short to read sustained blocks from, so no chain signal")
    }
    // Spikes over 2000 W are meter noise; cap them before smoothing.
    let clean = power.map { min($0, 2000) }
    var prefix = [Double](repeating: 0, count: n + 1)
    for i in 0..<n { prefix[i + 1] = prefix[i] + clean[i] }
    // 5 s rolling mean.
    var sm = [Double](repeating: 0, count: n)
    for i in 0..<n {
        let a = max(0, i - 4)
        sm[i] = (prefix[i + 1] - prefix[a]) / Double(i + 1 - a)
    }
    let avg = prefix[n] / Double(n)
    var np: Double? = nil
    if n >= 30 {
        var sum4 = 0.0
        var windows = 0
        for i in 0...(n - 30) {
            let m = (prefix[i + 30] - prefix[i]) / 30
            sum4 += pow(m, 4)
            windows += 1
        }
        if windows > 0 && avg > 0 { np = pow(sum4 / Double(windows), 0.25) }
    }
    let vi: Double? = (np != nil && avg > 0) ? (np! / avg).rounded(toPlaces: 2) : nil
    let coastFrac = Double(clean.filter { $0 <= 0 }.count) / Double(n)

    struct Block { let start: Int; let len: Int; let mean: Double }
    func blocksOf(lo: Double, hi: Double, minLen: Int) -> [Block] {
        var runs: [(start: Int, end: Int)] = []
        var start = -1
        for i in 0...n {
            let inBand = i < n && sm[i] >= lo * ftp && sm[i] < hi * ftp
            if inBand && start < 0 { start = i }
            if !inBand && start >= 0 { runs.append((start, i)); start = -1 }
        }
        var merged: [(start: Int, end: Int)] = []
        for r in runs {
            if var last = merged.last, r.start - last.end <= 5 {
                last.end = r.end
                merged[merged.count - 1] = last
            } else {
                merged.append(r)
            }
        }
        return merged.filter { $0.end - $0.start >= minLen }.map { r in
            var s = 0.0
            for i in r.start..<r.end { s += clean[i] }
            return Block(start: r.start, len: r.end - r.start, mean: s / Double(r.end - r.start))
        }
    }

    var best: (zone: CyclingZone, blocks: [Block], total: Int)? = nil
    for b in chainBands {
        var blocks = blocksOf(lo: b.lo, hi: b.hi, minLen: b.minBlockSec)
        if b.zone == .vo2max {
            let long = blocks.filter { $0.len >= 120 }
            let longTotal = long.reduce(0) { $0 + $1.len }
            if long.count >= 3 && longTotal >= 360 {
                blocks = long
            } else {
                let short = blocks.filter { $0.len <= 150 }
                var regular = false
                if short.count >= 8 {
                    let lens = short.map { Double($0.len) }.sorted()
                    let mean = lens.reduce(0, +) / Double(lens.count)
                    let sd = sqrt(lens.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(lens.count))
                    var gaps: [Int] = []
                    for i in 1..<short.count { gaps.append(short[i].start - (short[i - 1].start + short[i - 1].len)) }
                    let medGap = gaps.sorted()[gaps.count / 2]
                    regular = mean > 0 && sd / mean <= 0.5 && medGap <= 150
                }
                blocks = regular ? short : []
            }
        }
        let total = blocks.reduce(0) { $0 + $1.len }
        guard total >= b.minTotalSec else { continue }
        if best == nil || total > best!.total { best = (b.zone, blocks, total) }
    }

    if best == nil {
        let inBand = Double(clean.filter { $0 >= 0.5 * ftp && $0 <= 0.78 * ftp }.count) / Double(n)
        if inBand >= 0.55, let vi, vi <= 1.08, coastFrac <= 0.25 {
            let durMin = n / 60
            let rung = enduranceRungForDuration(durMin)
            return ChainInference(
                source: .power, zone: .endurance, rung: rung, verdict: nil,
                note: "steady endurance read from the power stream — \(Int((inBand * 100).rounded()))% of the ride in the endurance band, variability index \(vi); demonstrates by duration (\(durMin) min)")
        }
        var longest = 0
        var cur = 0
        for i in 0..<n {
            if sm[i] >= 0.755 * ftp { cur += 1; longest = max(longest, cur) } else { cur = 0 }
        }
        var bits = ["no sustained blocks in any zone (longest effort over 76% FTP ≈ \(longest) s)"]
        if let vi { bits.append("variability index \(vi)") }
        bits.append("\(Int((coastFrac * 100).rounded()))% of the ride coasting")
        return un("\(bits.joined(separator: " · ")) — the power doesn't follow a category, so no chain signal; the ride counts for load and fatigue only")
    }

    let chain = cyclingChains[best!.zone] ?? []
    var rung = -1
    for (i, rd) in chain.enumerated() {
        guard let reps = rd.reps, let repSec = rd.repSec else { continue }
        let need = Double(repSec) * (repSec >= 120 ? 0.95 : 0.75)
        if best!.blocks.filter({ Double($0.len) >= need }).count >= reps { rung = i }
    }
    // Objective signal from the blocks: a fade or a cut-short final
    // rep reads struggled; blocks held steady read on-target.
    var verdict: ObjectiveVerdict? = nil
    let bs = best!.blocks
    if bs.count >= 2 {
        let first = bs[0]
        let last = bs[bs.count - 1]
        let med = bs.map(\.len).sorted()[bs.count / 2]
        verdict = (last.mean < first.mean * 0.92 || Double(last.len) < Double(med) * 0.6) ? .struggled : .onTarget
    } else if bs.count == 1 {
        let b = bs[0]
        let half = b.len / 2
        var s1 = 0.0, s2 = 0.0
        for i in b.start..<(b.start + half) { s1 += clean[i] }
        for i in (b.start + half)..<(b.start + b.len) { s2 += clean[i] }
        let m1 = half > 0 ? s1 / Double(half) : 0
        let m2 = b.len - half > 0 ? s2 / Double(b.len - half) : 0
        verdict = (m1 > 0 && m2 < m1 * 0.9) ? .struggled : .onTarget
    }
    let medLen = bs.map(\.len).sorted()[bs.count / 2]
    let meanPct = Int(((bs.reduce(0) { $0 + $1.mean } / Double(max(1, bs.count))) / ftp * 100).rounded())
    let shape = "\(bs.count) sustained block\(bs.count == 1 ? "" : "s") of ~\(String(format: "%.1f", Double(medLen) / 60)) min at ~\(meanPct)% FTP"
    return ChainInference(
        source: .power, zone: best!.zone, rung: rung, verdict: verdict,
        note: rung >= 0
            ? "\(shape) — \(best!.zone.label) structure read from the power stream; demonstrates \(chain[rung].label)"
            : "\(shape) — \(best!.zone.label) structure read from the power stream, below the \(chain.first?.label ?? "entry") entry rung, so no rung is demonstrated")
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let d = pow(10.0, Double(places))
        return (self * d).rounded() / d
    }
}
