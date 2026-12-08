import Foundation
import SwiftData

// MARK: - ExerciseProgression (migration 0029–0032 in the web app)
//
// The persisted per-exercise progression record: one row per exercise,
// rebuilt from actually logged sets every time a session is written, so
// progression lives in the DATA MODEL — each exercise carries its own
// last performance, its best in the current 3-month block, where the
// last performance landed against its library target range, and the
// next prescription the shared decision core (progressionFromHistory)
// derives from that record alone. Nothing here is invented: an
// exercise with no logged sets has NO row, and deleting its last
// session deletes the row.
//
// OVERRIDE PRECEDENCE (decided explicitly, binding on planner and
// record): the RECORD is the planning source of truth. Its next
// weight, direction and note are derived from logged history ALONE —
// a coach override is never baked into the record's derivation (the
// record recompute calls progressionFromHistory with overrideKg =
// nil). When a live override exists for the exercise, the record's
// note names the weight it pins, so the pin is visible rather than
// silent. A live, unexpired override still wins for the PLANNED
// weight at plan time only: progressionFor keeps receiving it. It
// changes what the plan shows, never what the record learned.
// Light/deload weeks are also plan-time only: the record stores the
// non-light derivation, and a light week steps down FROM the record's
// next weight when the plan is built.

@Model
public final class ExerciseProgression {
    public var id: UUID
    var exercise: String
    var lastSessionId: UUID?
    var lastDate: Date?
    var lastTopWeightKg: Double?
    var lastBestReps: Int?
    var lastBestSeconds: Int?
    var lastSetsLogged: Int
    var lastSetsCompleted: Int
    var lastSessionRpe: Int?
    var bestWeightKg: Double?
    var bestRepsAtBestWeight: Int?
    var targetLo: Int?
    var targetHi: Int?
    var targetLabel: String
    /// below / at / above, from the MOST RECENT performance.
    var vsTarget: String?
    var nextWeightKg: Double?
    var nextReps: Int?
    var nextSets: Int?
    /// up / down / hold / new.
    var direction: String
    var nextExercise: String?
    var note: String
    var costKg: Double?
    /// The session BEFORE the last one also owned the exercise (topped
    /// the range at RPE ≤ 7) — the two-session repeatability gate.
    var prevOwned: Bool
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        exercise: String,
        lastSessionId: UUID? = nil,
        lastDate: Date? = nil,
        lastTopWeightKg: Double? = nil,
        lastBestReps: Int? = nil,
        lastBestSeconds: Int? = nil,
        lastSetsLogged: Int = 0,
        lastSetsCompleted: Int = 0,
        lastSessionRpe: Int? = nil,
        bestWeightKg: Double? = nil,
        bestRepsAtBestWeight: Int? = nil,
        targetLo: Int? = nil,
        targetHi: Int? = nil,
        targetLabel: String = "",
        vsTarget: String? = nil,
        nextWeightKg: Double? = nil,
        nextReps: Int? = nil,
        nextSets: Int? = nil,
        direction: String = "new",
        nextExercise: String? = nil,
        note: String = "",
        costKg: Double? = nil,
        prevOwned: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.exercise = exercise
        self.lastSessionId = lastSessionId
        self.lastDate = lastDate
        self.lastTopWeightKg = lastTopWeightKg
        self.lastBestReps = lastBestReps
        self.lastBestSeconds = lastBestSeconds
        self.lastSetsLogged = lastSetsLogged
        self.lastSetsCompleted = lastSetsCompleted
        self.lastSessionRpe = lastSessionRpe
        self.bestWeightKg = bestWeightKg
        self.bestRepsAtBestWeight = bestRepsAtBestWeight
        self.targetLo = targetLo
        self.targetHi = targetHi
        self.targetLabel = targetLabel
        self.vsTarget = vsTarget
        self.nextWeightKg = nextWeightKg
        self.nextReps = nextReps
        self.nextSets = nextSets
        self.direction = direction
        self.nextExercise = nextExercise
        self.note = note
        self.costKg = costKg
        self.prevOwned = prevOwned
        self.updatedAt = updatedAt
    }
}

// MARK: - ExerciseHistory (one past exposure of an exercise)

/// What the log actually shows. A session whose sets were saved with
/// no completion ticks at all counts its sets as done — so progression
/// never punishes a logging habit.
public struct ExerciseHistory: Sendable {
    public let date: Date
    public let sessionRpe: Int?
    public let topWeightKg: Double?
    public let setsLogged: Int
    public let setsCompleted: Int
    public let bestReps: Int?
    public let bestSeconds: Int?
    /// The session BEFORE this one also owned the exercise.
    public let prevToppedOwned: Bool?

    public init(date: Date, sessionRpe: Int?, topWeightKg: Double?, setsLogged: Int, setsCompleted: Int, bestReps: Int?, bestSeconds: Int?, prevToppedOwned: Bool? = nil) {
        self.date = date
        self.sessionRpe = sessionRpe
        self.topWeightKg = topWeightKg
        self.setsLogged = setsLogged
        self.setsCompleted = setsCompleted
        self.bestReps = bestReps
        self.bestSeconds = bestSeconds
        self.prevToppedOwned = prevToppedOwned
    }
}

// MARK: - Target range

/// Target range from the library target string: the first two numbers
/// in it. Timed exercises use the seconds target the same way.
/// "8–10" → (8, 10); "10 / side" → (10, 10); "30–60 sec" → (30, 60).
public func targetRange(of exercise: LibraryExercise) -> (lo: Int, hi: Int) {
    let numbers = exercise.target.components(separatedBy: CharacterSet.decimalDigits.inverted)
        .compactMap { Int($0) }
    let first = numbers.first
    let second = numbers.count > 1 ? numbers[1] : nil
    if exercise.seconds != nil {
        return (lo: first ?? exercise.seconds!, hi: second ?? first ?? exercise.seconds!)
    }
    return (lo: first ?? exercise.reps ?? 1, hi: second ?? first ?? exercise.reps ?? 1)
}

public func targetLabel(of exercise: LibraryExercise, reps: Int?, seconds: Int?) -> String {
    if let seconds { return "\(seconds) sec\(exercise.perSide ? " / side" : "")" }
    if let reps { return "\(reps)\(exercise.perSide ? " / side" : "")" }
    return exercise.target
}

// MARK: - The ONE volume function (P0)
//
// THE one session-volume function. Every surface that reports how much
// a strength session lifted sums through here, so the number can never
// diverge between views again (it once read 3,181 kg in one place and
// 3,721 kg in another for the same session). Per-side sets count BOTH
// sides. Only completed sets with a rep count and a resolvable load
// (logged weight, or body weight for bodyweight sets) contribute;
// anything else contributes zero rather than an invented load.
// Timed rows contribute no volume (no reps).

public struct LoggedSetInput: Sendable {
    public let weightKg: Double?
    public let bodyweight: Bool
    public let reps: Int?
    public let perSide: Bool
    public let completed: Bool

    public init(weightKg: Double?, bodyweight: Bool, reps: Int?, perSide: Bool, completed: Bool) {
        self.weightKg = weightKg
        self.bodyweight = bodyweight
        self.reps = reps
        self.perSide = perSide
        self.completed = completed
    }
}

public enum StrengthVolume {
    /// The load a set actually moved: its logged weight, or — for a set
    /// logged bodyweight (weight left blank on purpose) — the athlete's
    /// own body weight. Nil when neither exists.
    public static func effectiveSetWeightKg(_ set: LoggedSetInput, bodyKg: Double?) -> Double? {
        if let w = set.weightKg { return w }
        if set.bodyweight, let bodyKg, bodyKg > 0 { return bodyKg }
        return nil
    }

    public static func volumeKg(of sets: [LoggedSetInput], bodyKg: Double?) -> Double {
        var total = 0.0
        for set in sets where set.completed {
            guard let effKg = effectiveSetWeightKg(set, bodyKg: bodyKg), let reps = set.reps else { continue }
            total += effKg * Double(reps) * (set.perSide ? 2 : 1)
        }
        return total
    }

    /// Volume of logged SwiftData sets — the same single function,
    /// mapping SessionExercise/SetEntry rows onto LoggedSetInput.
    /// Body weight default is the athlete's 70.3 kg.
    public static func volumeKgOf(exercises: [SessionExercise], bodyKg: Double? = 70.3) -> Double {
        let sets = exercises.flatMap(\.sets).map { set in
            LoggedSetInput(
                weightKg: set.weightKg, bodyweight: set.isBodyweight,
                reps: set.reps, perSide: set.perSide, completed: set.isDone)
        }
        return volumeKg(of: sets, bodyKg: bodyKg)
    }

    // MARK: Per-exercise cost & cost-derived session load

    /// A prescription's COST is the planned counterpart of volume:
    /// cost = sets × reps × effectiveWeightKg, doubled when per-side.
    /// The effective weight is the row's own weight, or the band's
    /// linked weight for a band row whose weight isn't stated yet. A
    /// row counts as a "bodyweight row" only when its sets carry the
    /// bodyweight flag — planned rows carry no flag, so an unweighted
    /// planned row has NO cost (null), never an invented one. Timed
    /// rows use hold seconds in place of reps, and only when they
    /// carry a weight; an unweighted timed row (a plank) has no cost.
    public static func prescriptionCostKg(
        sets: Int, reps: Int?, seconds: Int?, perSide: Bool,
        weightKg: Double?, isBand: Bool, bandWeightKg: Double?
    ) -> Double? {
        let effW = weightKg ?? (isBand ? bandWeightKg : nil)
        guard let effW else { return nil }
        guard let count = reps ?? seconds else { return nil }
        return (Double(sets * count) * effW * (perSide ? 2 : 1) * 100).rounded() / 100
    }

    /// The cost divisor: session load = total cost ÷ divisor.
    /// Calibrated on a real anchor, not picked: the Dec 2, 2026 legs
    /// session's logged cost (its volume, the one number P0 settled)
    /// is 3,721 kg, and the RPE×duration estimate (strengthTss) for
    /// that same session — 47 min, no RPE — is 47 × 0.95 ≈ 45 load.
    /// 3721 ÷ 45 ≈ 82.7 kg of cost per load unit. (The pre-P0 anchor
    /// of 3,181 kg would have given ~70 and inflated every
    /// cost-derived load by ~18% — do not resurrect it.) Tunable in
    /// Debug → Model tuning.
    public static let costDivisorDefault: Double = 82.7

    public static func strengthLoadFromCost(_ totalCostKg: Double, divisor: Double) -> Double {
        ((totalCostKg / divisor) * 10).rounded() / 10
    }

    /// strengthTss: RPE × duration fallback. perMin = 0.45 + RPE × 0.08
    /// with an RPE, else 0.95 (the no-RPE fallback rate). Duration
    /// defaults to 40 min when unknown.
    public static func strengthTss(durationMin: Double?, rpe: Int?) -> Double {
        let dur = durationMin ?? 40
        let perMin = rpe != nil ? 0.45 + Double(rpe!) * 0.08 : 0.95
        return (dur * perMin * 10).rounded() / 10
    }

    /// A strength session's load from its summed exercise costs.
    /// Sessions WITH sets read their load from the work actually in
    /// them; sessions WITHOUT sets keep strengthTss exactly as before
    /// — strengthTss stays the fallback and the cross-check, never a
    /// second model running alongside.
    public static func strengthSessionLoad(durationMin: Double?, rpe: Int?, costKg: Double?, divisor: Double) -> Double {
        if let costKg, costKg > 0 { return strengthLoadFromCost(costKg, divisor: divisor) }
        return strengthTss(durationMin: durationMin, rpe: rpe)
    }

    /// loadEstimated — the exact web rule (P0): a session WITH a
    /// cost-derived load is NOT estimated (cost > 0 → false); a
    /// session WITHOUT cost is estimated exactly when its RPE is
    /// missing. Session 24 (47 min, 17 sets, 3721 kg, RPE null) has
    /// load 45 with loadEstimated FALSE — its load comes from cost,
    /// not from the RPE fallback — while a no-cost, no-RPE session
    /// reads loadEstimated TRUE.
    public static func loadEstimated(costKg: Double?, rpe: Int?) -> Bool {
        if let costKg, costKg > 0 { return false }
        return rpe == nil
    }
}

// MARK: - The decision core (progressionFromHistory)
//
// The ONE decision core: the planner and the persisted progression
// record both call it with identical inputs, so the record and the
// plan can never drift into two different rules. Reps-vs-target
// primary, RPE secondary; missed (not all sets done, or best under
// the range) steps DOWN one rack step; topped (all done, best at/over
// the range top) at RPE ≤ 7 or no RPE steps UP one rack step; topped
// at RPE 8 holds the load and nudges reps +1; light weeks step down /
// drop a set. Graduation to the NEXT RUNG and the small-dose cap live
// in progressionFromHistory, on top of the core.

public struct ProgResult: Sendable {
    public let weightKg: Double?
    public let reps: Int?
    public let seconds: Int?
    public let sets: Int
    public let target: String
    /// up / down / hold / new.
    public let direction: String
    public let note: String
    public let nextExercise: String?

    public init(weightKg: Double?, reps: Int?, seconds: Int?, sets: Int, target: String, direction: String, note: String, nextExercise: String? = nil) {
        self.weightKg = weightKg
        self.reps = reps
        self.seconds = seconds
        self.sets = sets
        self.target = target
        self.direction = direction
        self.note = note
        self.nextExercise = nextExercise
    }
}

public enum ProgressionFromHistory {

    public static func progressionCore(
        exercise: LibraryExercise,
        history: ExerciseHistory?,
        rack: [Double],
        overrideKg: Double?,
        light: Bool,
        bandWeightKg: Double? = nil,
        bandRangeKg: (minKg: Double?, maxKg: Double?)? = nil
    ) -> ProgResult {
        let base = (reps: exercise.reps, seconds: exercise.seconds, sets: exercise.sets, target: exercise.target)
        let isBand = exercise.equip == "band"
        guard let hist = history else {
            return ProgResult(
                weightKg: overrideKg ?? (isBand ? bandWeightKg : nil),
                reps: base.reps, seconds: base.seconds, sets: base.sets, target: base.target,
                direction: "new", note: "New — start light, 2–3 reps in reserve.")
        }
        let (lo, hi) = targetRange(of: exercise)
        let timed = exercise.seconds != nil
        let best = timed ? hist.bestSeconds : hist.bestReps
        let allDone = hist.setsLogged > 0 && hist.setsCompleted >= hist.setsLogged
        let missed = !allDone || (best != nil && best! < lo)
        let topped = allDone && best != nil && best! >= hi
        let rpe = hist.sessionRpe
        // The planned weight is the weight actually used last time (or
        // the override, or a band's linked weight) — never forced onto
        // the rack. The rack only supplies the next step.
        let rawWeightKg = overrideKg ?? hist.topWeightKg ?? (isBand ? bandWeightKg : nil)
        let bandLo = isBand ? bandRangeKg?.minKg : nil
        let bandHi = isBand ? bandRangeKg?.maxKg : nil
        var weightKg = rawWeightKg
        if let w = rawWeightKg, bandLo != nil || bandHi != nil {
            weightKg = min(bandHi ?? .infinity, max(bandLo ?? -.infinity, w))
        }
        let stepRack: [Double]
        if isBand, bandLo != nil || bandHi != nil {
            stepRack = rack.filter { (bandLo == nil || $0 >= bandLo! - 0.001) && (bandHi == nil || $0 <= bandHi! + 0.001) }
        } else {
            stepRack = rack
        }
        let stepUp = weightKg.flatMap { w in stepRack.first { $0 > w + 0.001 } }
        let stepDown = weightKg.flatMap { w in stepRack.reversed().first { $0 < w - 0.001 } }
        let canLoad = (exercise.weighted || isBand) && weightKg != nil
        if light {
            let w = (canLoad && stepDown != nil) ? stepDown : weightKg
            return ProgResult(
                weightKg: w, reps: exercise.reps, seconds: exercise.seconds,
                sets: max(2, exercise.sets - 1), target: exercise.target,
                direction: w != weightKg ? "down" : "hold",
                note: w != weightKg ? "Deload — load a step down this week." : "Deload — a set fewer, same movement.")
        }
        if missed || (rpe != nil && rpe! >= 9 && !topped) {
            let whyMiss: String
            if !allDone {
                whyMiss = "only \(hist.setsCompleted) of \(hist.setsLogged) sets were completed last time"
            } else if let best, best < lo {
                whyMiss = "the best set last time was \(best) against a \(lo)–\(hi) target"
            } else {
                whyMiss = "the session ran RPE \(rpe ?? 0) — work at RPE 9–10 gets held or eased, never pushed"
            }
            if canLoad, let down = stepDown {
                return ProgResult(weightKg: down, reps: exercise.reps, seconds: exercise.seconds, sets: exercise.sets, target: exercise.target, direction: "down", note: "Down \(fmtKg(weightKg)) → \(fmtKg(down)) kg: \(whyMiss). Earn it back with clean sets.")
            }
            if !timed, let reps = exercise.reps, reps > lo {
                return ProgResult(weightKg: weightKg, reps: lo, seconds: nil, sets: exercise.sets, target: targetLabel(of: exercise, reps: lo, seconds: nil), direction: "down", note: "Reps eased to \(lo): \(whyMiss). Clean reps at the bottom of the range first.")
            }
            return ProgResult(weightKg: weightKg, reps: base.reps, seconds: base.seconds, sets: base.sets, target: base.target, direction: "down", note: "Eased this week: \(whyMiss). Same prescription — finish it cleanly and it progresses next time.")
        }
        if topped && (rpe == nil || rpe! <= 7) {
            let rpeTxt = rpe != nil ? " at session RPE \(rpe!)" : ""
            if canLoad, let up = stepUp {
                return ProgResult(weightKg: up, reps: exercise.reps, seconds: exercise.seconds, sets: exercise.sets, target: exercise.target, direction: "up", note: "Up \(fmtKg(weightKg)) → \(fmtKg(up)) kg: every set topped the range (\(best ?? 0) vs \(hi))\(rpeTxt) — one rack step, the smallest increment.")
            }
            if !timed, let reps = exercise.reps, reps < hi + 4 {
                let nr = min(hi + 4, reps + 2)
                return ProgResult(weightKg: weightKg, reps: nr, seconds: nil, sets: exercise.sets, target: targetLabel(of: exercise, reps: nr, seconds: nil), direction: "up", note: "Reps up to \(nr): every set topped the range\(rpeTxt) and there's no heavier step to take — volume is the overload dial here.")
            }
            if timed, let seconds = exercise.seconds, seconds < hi + 30 {
                let ns = min(hi + 30, seconds + 10)
                return ProgResult(weightKg: weightKg, reps: nil, seconds: ns, sets: exercise.sets, target: targetLabel(of: exercise, reps: nil, seconds: ns), direction: "up", note: "Holds up to \(ns) sec: every set topped the range\(rpeTxt) — time under tension is the overload dial here.")
            }
            if exercise.sets < 5 {
                return ProgResult(weightKg: weightKg, reps: exercise.reps, seconds: exercise.seconds, sets: exercise.sets + 1, target: exercise.target, direction: "up", note: "A set added (\(exercise.sets) → \(exercise.sets + 1)): reps are maxed at this load, so volume steps up.")
            }
            return ProgResult(weightKg: weightKg, reps: base.reps, seconds: base.seconds, sets: base.sets, target: base.target, direction: "hold", note: "Top of what's available — hold and keep the reps clean.")
        }
        if topped && rpe == 8 && !timed, let reps = exercise.reps, reps < hi + 4 {
            let nr = reps + 1
            return ProgResult(weightKg: weightKg, reps: nr, seconds: nil, sets: exercise.sets, target: targetLabel(of: exercise, reps: nr, seconds: nil), direction: "up", note: "Reps nudge to \(nr), load held: the range was topped at RPE 8 — the load is right, so volume inches up instead.")
        }
        return ProgResult(weightKg: weightKg, reps: base.reps, seconds: base.seconds, sets: base.sets, target: base.target, direction: "hold", note: "")
    }

    /// The decision core plus the ladder: graduation to the next rung
    /// and the small-dose cap. Graduation: an unweighted, non-band
    /// exercise that TOPPED its range moves to the NEXT RUNG — a
    /// different exercise — instead of just adding reps, and only on
    /// the SECOND straight owned session (repeatability gate). One
    /// topped session demonstrates the rung; graduation waits for the
    /// second in a row. The in-rung dial (reps) still moves; only the
    /// rung change waits.
    public static func progressionFromHistory(
        exercise: LibraryExercise,
        history: ExerciseHistory?,
        rack: [Double],
        overrideKg: Double?,
        light: Bool,
        bandWeightKg: Double? = nil,
        bandRangeKg: (minKg: Double?, maxKg: Double?)? = nil,
        doseOwned: Bool = true
    ) -> ProgResult {
        let core = progressionCore(exercise: exercise, history: history, rack: rack, overrideKg: overrideKg, light: light, bandWeightKg: bandWeightKg, bandRangeKg: bandRangeKg)
        var out = ProgResult(weightKg: core.weightKg, reps: core.reps, seconds: core.seconds, sets: core.sets, target: core.target, direction: core.direction, note: core.note, nextExercise: nil)
        if let hist = history, !light, !exercise.weighted, exercise.equip != "band", core.direction == "up" {
            if let nxtName = nextRung[exercise.name],
               let nxtLib = libraryExercise(named: nxtName),
               historyOwned(exercise: exercise, history: hist) {
                if hist.prevToppedOwned == true {
                    out = ProgResult(
                        weightKg: nil, reps: nxtLib.reps, seconds: nxtLib.seconds, sets: nxtLib.sets, target: nxtLib.target,
                        direction: "up",
                        note: "Graduated to \(nxtName): \(exercise.name) topped the range two sessions in a row — the next rung is a harder variation, not just more reps. Start it light, 2–3 reps in reserve.",
                        nextExercise: nxtName)
                } else {
                    out = ProgResult(
                        weightKg: out.weightKg, reps: out.reps, seconds: out.seconds, sets: out.sets, target: out.target,
                        direction: out.direction,
                        note: "\(out.note)\(out.note.isEmpty ? "" : " ")One more topped session at RPE ≤ 7 in a row earns \(nxtName) — graduation takes two in a row, not one.",
                        nextExercise: nil)
                }
            }
        }
        if smallDoseExercises.contains(exercise.name) && !doseOwned {
            let sets = min(out.sets, smallDoseMaxSets)
            let reps = out.reps.map { min($0, smallDoseMaxReps) }
            out = ProgResult(
                weightKg: out.weightKg, reps: reps, seconds: out.seconds, sets: sets,
                target: reps != nil ? targetLabel(of: exercise, reps: reps, seconds: nil) : out.target,
                direction: out.direction,
                note: "\(out.note)\(out.note.isEmpty ? "" : " ")Small dose while this rung is being built — eccentrics stay capped at \(smallDoseMaxSets) × \(smallDoseMaxReps) until the strict version is owned.",
                nextExercise: out.nextExercise)
        }
        return out
    }

    private static func fmtKg(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))" : String(format: "%.2f", value)
    }
}

// MARK: - Record rebuild (recomputeExerciseProgression)
//
// Rebuilds ONE exercise's record row from logged sets: most recent
// session containing it = "last"; best across the current 3-month
// block = "best"; target range from the library; direction/next
// weight via progressionFromHistory with overrideKg = nil (an
// override never writes into the record). Call from every session
// write path (create / update / delete / import) for every exercise
// in the old and the new set list, and from the backfill that rebuilds
// all rows from existing logged sets. An exercise with no logged sets
// has NO row.

public struct LoggedExercisePerformance: Sendable {
    public let exercise: String
    public let sessionId: UUID
    public let date: Date
    public let sessionRpe: Int?
    /// Completed sets only, in order: (reps, seconds, weightKg, perSide).
    public let sets: [(reps: Int?, seconds: Int?, weightKg: Double?, perSide: Bool, completed: Bool)]
    public let bodyKg: Double?

    public init(exercise: String, sessionId: UUID, date: Date, sessionRpe: Int?, sets: [(reps: Int?, seconds: Int?, weightKg: Double?, perSide: Bool, completed: Bool)], bodyKg: Double? = nil) {
        self.exercise = exercise
        self.sessionId = sessionId
        self.date = date
        self.sessionRpe = sessionRpe
        self.sets = sets
        self.bodyKg = bodyKg
    }
}

public enum ExerciseProgressionRecord {

    /// History for one performance (one session's sets for one exercise).
    public static func history(of performance: LoggedExercisePerformance) -> ExerciseHistory {
        let completed = performance.sets.filter(\.completed)
        let logged = performance.sets
        // A session whose sets were saved with no completion ticks at
        // all counts its sets as done.
        let anyCompletedMarked = logged.contains { $0.completed }
        let doneCount = anyCompletedMarked ? completed.count : logged.count
        let topWeight = performance.sets.compactMap(\.weightKg).max()
        let bestReps = performance.sets.compactMap(\.reps).max()
        let bestSeconds = performance.sets.compactMap(\.seconds).max()
        return ExerciseHistory(
            date: performance.date, sessionRpe: performance.sessionRpe,
            topWeightKg: topWeight, setsLogged: logged.count, setsCompleted: doneCount,
            bestReps: bestReps, bestSeconds: bestSeconds)
    }

    /// Rebuilds the record fields for one exercise from its logged
    /// performances (newest first). Returns nil when there are no
    /// logged sets — the exercise has no row.
    public static func rebuild(
        exercise: String,
        performances: [LoggedExercisePerformance],
        rack: [Double],
        bandWeightKg: Double? = nil,
        bandRangeKg: (minKg: Double?, maxKg: Double?)? = nil,
        today: Date = Date()
    ) -> ExerciseProgression? {
        guard let lib = libraryExercise(named: exercise) else { return nil }
        let sorted = performances.sorted { $0.date > $1.date }
        guard let last = sorted.first else { return nil }
        let lastHist = history(of: last)
        // Best in the current 3-month block.
        let blockStart = Calendar.current.date(byAdding: .month, value: -3, to: today) ?? today
        let block = sorted.filter { $0.date >= blockStart }
        let bestWeight = block.compactMap { history(of: $0).topWeightKg }.max()
        let bestRepsAtBest = block
            .filter { history(of: $0).topWeightKg == bestWeight }
            .compactMap { history(of: $0).bestReps }.max()
        // prevToppedOwned: the session BEFORE the last one also owned it.
        var prevOwned = false
        if sorted.count >= 2 {
            let prev = sorted[1]
            prevOwned = historyOwned(exercise: lib, history: history(of: prev))
        }
        var histWithPrev = lastHist
        histWithPrev = ExerciseHistory(
            date: lastHist.date, sessionRpe: lastHist.sessionRpe, topWeightKg: lastHist.topWeightKg,
            setsLogged: lastHist.setsLogged, setsCompleted: lastHist.setsCompleted,
            bestReps: lastHist.bestReps, bestSeconds: lastHist.bestSeconds,
            prevToppedOwned: prevOwned)
        let (lo, hi) = targetRange(of: lib)
        let best = lib.seconds != nil ? lastHist.bestSeconds : lastHist.bestReps
        let vsTarget: String?
        if let best {
            vsTarget = best < lo ? "below" : best > hi ? "above" : "at"
        } else {
            vsTarget = nil
        }
        let doseOwned = smallDoseOwned(exerciseName: exercise, history: Dictionary(uniqueKeysWithValues: sorted.map { ($0.exercise, history(of: $0)) }))
        let prog = ProgressionFromHistory.progressionFromHistory(
            exercise: lib, history: histWithPrev, rack: rack, overrideKg: nil, light: false,
            bandWeightKg: bandWeightKg, bandRangeKg: bandRangeKg, doseOwned: doseOwned)
        let nextCost = StrengthVolume.prescriptionCostKg(
            sets: prog.sets, reps: prog.reps, seconds: prog.seconds,
            perSide: lib.perSide, weightKg: prog.weightKg,
            isBand: lib.equip == "band", bandWeightKg: bandWeightKg)
        return ExerciseProgression(
            exercise: exercise,
            lastSessionId: last.sessionId,
            lastDate: last.date,
            lastTopWeightKg: lastHist.topWeightKg,
            lastBestReps: lastHist.bestReps,
            lastBestSeconds: lastHist.bestSeconds,
            lastSetsLogged: lastHist.setsLogged,
            lastSetsCompleted: lastHist.setsCompleted,
            lastSessionRpe: lastHist.sessionRpe,
            bestWeightKg: bestWeight,
            bestRepsAtBestWeight: bestRepsAtBest,
            targetLo: lo, targetHi: hi, targetLabel: lib.target,
            vsTarget: vsTarget,
            nextWeightKg: prog.weightKg,
            nextReps: prog.reps,
            nextSets: prog.sets,
            direction: prog.direction,
            nextExercise: prog.nextExercise,
            note: prog.note,
            costKg: nextCost,
            prevOwned: prevOwned)
    }

    /// The goblet judgment test, stated not encoded: Nov 25 14 kg 3×10
    /// (volume 420 kg, Epley e1RM ≈ 18.7 kg) → Dec 2 24 kg 3×5/5/4
    /// (volume 336 kg, Epley e1RM ≈ 28 kg). Maximal strength
    /// progressed, but the reps at the new weight are BELOW target
    /// (best set 5 vs 8–10) — so the reps-vs-target rule steps down
    /// one notch to 22 kg to consolidate the gain at a reppable
    /// weight. No "weight up + reps down = progress/regress" rule is
    /// encoded anywhere.
    public static func gobletJudgmentRead(e1rmBefore: Double, e1rmAfter: Double) -> String {
        "Maximal strength progressed (e1RM \(Int(e1rmBefore.rounded())) → \(Int(e1rmAfter.rounded())) kg), but the reps at the new weight are below target — the record steps down one notch to consolidate at a reppable weight."
    }
}

// MARK: - Session sub-budgets & fit-to-budget
//
// Weekly budget → per-session sub-budget: the week's budget split
// across that week's planned sessions in proportion to their
// planned-load shares. Rides use their planned-load estimates (long
// 115, quality 80, easy 55, recovery/easy-spin 30); strength uses its
// cost-derived load estimate (flat 40 only when a strength session
// has no cost to read). Sub-budget = weeklyBudget × (session planned
// load ÷ week total planned load); if the week's total planned load
// exceeds the budget, all sub-budgets scale down proportionally —
// the budget is the cap, never exceeded silently.

public enum SessionSubBudget {
    /// Planned-load estimate for a ride kind, from the web planner.
    public static func plannedLoadOfRide(kind: String) -> Double {
        switch kind {
        case "long": return 115
        case "quality": return 80
        case "easy": return 55
        case "recovery", "easy-spin": return 30
        default: return 55
        }
    }

    /// Sub-budgets for a week's planned sessions, in load units.
    /// `plannedLoads` are the per-session planned loads in the same
    /// order as the sessions; returns the sub-budget per session.
    public static func subBudgets(weeklyBudget: Double, plannedLoads: [Double]) -> [Double] {
        let total = plannedLoads.reduce(0, +)
        guard total > 0 else { return plannedLoads.map { _ in 0 } }
        return plannedLoads.map { ((weeklyBudget * $0 / total) * 10).rounded() / 10 }
    }
}

/// One planned strength row, for fit-to-budget. Mutable: the fitter
/// trims sets/reps or swaps the exercise in place and says so on the
/// row's note — never silently.
public struct FittableStrengthRow: Sendable {
    public var exercise: String
    public var sets: Int
    public var reps: Int?
    public var seconds: Int?
    public var perSide: Bool
    public var weightKg: Double?
    public var target: String
    public var direction: String
    public var note: String
    public var costKg: Double?

    public init(exercise: String, sets: Int, reps: Int?, seconds: Int?, perSide: Bool, weightKg: Double?, target: String, direction: String, note: String, costKg: Double?) {
        self.exercise = exercise
        self.sets = sets
        self.reps = reps
        self.seconds = seconds
        self.perSide = perSide
        self.weightKg = weightKg
        self.target = target
        self.direction = direction
        self.note = note
        self.costKg = costKg
    }
}

public enum FitStrengthToBudget {
    /// Fits a built strength session inside its sub-budget, in this
    /// order: (1) trim sets on the lowest-priority (non-anchor) rows
    /// first — never the session's anchor/main lift first; (2) trim
    /// reps toward the bottom of the target range on accessory rows;
    /// (3) swap an exercise for a lighter same-pattern alternative
    /// from the library. Never raise load to "use up" budget, and
    /// never exceed the sub-budget silently. When a cost FALLS (a
    /// step down), the freed headroom is simply left unused.
    public static func fit(
        rows: inout [FittableStrengthRow],
        subBudget: Double,
        divisor: Double,
        history: [String: ExerciseHistory],
        seedLevels: [String: Int],
        rack: [Double],
        overrides: [String: Double],
        bandWeightKg: Double? = nil,
        bandRangeKg: (minKg: Double?, maxKg: Double?)? = nil
    ) -> (plannedCostKg: Double?, loadEstimate: Double?) {
        func totalCost() -> Double? {
            let cs = rows.map(\.costKg)
            guard cs.contains(where: { $0 != nil }) else { return nil }
            return (cs.reduce(0) { $0 + ($1 ?? 0) } * 100).rounded() / 100
        }
        func loadOf() -> Double? {
            guard let c = totalCost(), c > 0 else { return nil }
            return StrengthVolume.strengthLoadFromCost(c, divisor: divisor)
        }
        func recost(_ row: inout FittableStrengthRow) {
            let lib = libraryExercise(named: row.exercise)
            row.costKg = StrengthVolume.prescriptionCostKg(
                sets: row.sets, reps: row.reps, seconds: row.seconds, perSide: row.perSide,
                weightKg: row.weightKg, isBand: lib?.equip == "band", bandWeightKg: bandWeightKg)
        }
        func noteTrim(_ row: inout FittableStrengthRow, _ what: String) {
            row.note = "\(row.note)\(row.note.isEmpty ? "" : " ")\(what) to fit this week's sub-budget."
        }
        var load = loadOf()
        if load == nil || load! <= subBudget { return (totalCost(), load) }
        // (1) Sets off the lowest-priority rows first (never row 0).
        if rows.count > 1 {
            for i in stride(from: rows.count - 1, through: 1, by: -1) {
                if (load ?? 0) <= subBudget { break }
                let before = rows[i].sets
                while rows[i].sets > 2 && (load ?? 0) > subBudget {
                    rows[i].sets -= 1
                    recost(&rows[i])
                    load = loadOf()
                }
                if rows[i].sets < before { noteTrim(&rows[i], "Sets trimmed \(before) → \(rows[i].sets)") }
            }
        }
        // (2) Reps toward the bottom of the range on accessory rows.
        if rows.count > 1 {
            for i in stride(from: rows.count - 1, through: 1, by: -1) {
                if (load ?? 0) <= subBudget { break }
                guard let lib = libraryExercise(named: rows[i].exercise), let reps = rows[i].reps else { continue }
                let (lo, _) = targetRange(of: lib)
                let before = reps
                while (rows[i].reps ?? lo) > lo && (load ?? 0) > subBudget {
                    rows[i].reps = (rows[i].reps ?? lo) - 1
                    recost(&rows[i])
                    load = loadOf()
                }
                if (rows[i].reps ?? before) < before {
                    rows[i].target = targetLabel(of: lib, reps: rows[i].reps, seconds: nil)
                    noteTrim(&rows[i], "Reps trimmed \(before) → \(rows[i].reps ?? before)")
                }
            }
        }
        // (3) Swap for a lighter same-pattern alternative.
        if (load ?? 0) > subBudget, rows.count > 1 {
            for i in stride(from: rows.count - 1, through: 1, by: -1) {
                if (load ?? 0) <= subBudget { break }
                guard let lib = libraryExercise(named: rows[i].exercise) else { continue }
                let inSession = Set(rows.map(\.exercise))
                let alts = strengthLibrary
                    .filter { $0.pattern == lib.pattern && $0.name != lib.name && !inSession.contains($0.name)
                        && ladderAllows(exercise: $0, history: history, seeds: seedLevels) }
                    .map { e -> (e: LibraryExercise, c: Double?) in
                        (e, StrengthVolume.prescriptionCostKg(sets: e.sets, reps: e.reps, seconds: e.seconds, perSide: e.perSide, weightKg: nil, isBand: e.equip == "band", bandWeightKg: bandWeightKg))
                    }
                    .filter { ($0.c ?? 0) < (rows[i].costKg ?? .infinity) }
                    .sorted { ($0.c ?? 0) > ($1.c ?? 0) }
                guard let alt = alts.first else { continue }
                let p = ProgressionFromHistory.progressionFromHistory(
                    exercise: alt.e, history: history[alt.e.name], rack: rack,
                    overrideKg: overrides[alt.e.name], light: false,
                    bandWeightKg: bandWeightKg, bandRangeKg: bandRangeKg)
                let oldName = rows[i].exercise
                rows[i] = FittableStrengthRow(
                    exercise: alt.e.name, sets: p.sets, reps: p.reps, seconds: p.seconds,
                    perSide: alt.e.perSide, weightKg: p.weightKg, target: p.target,
                    direction: p.direction,
                    note: "\(p.note)\(p.note.isEmpty ? "" : " ")Swapped in for \(oldName) to fit this week's sub-budget.",
                    costKg: StrengthVolume.prescriptionCostKg(
                        sets: p.sets, reps: p.reps, seconds: p.seconds, perSide: alt.e.perSide,
                        weightKg: p.weightKg, isBand: alt.e.equip == "band", bandWeightKg: bandWeightKg))
                load = loadOf()
            }
        }
        return (totalCost(), loadOf())
    }
}

// MARK: - Override re-validation (P0)
//
// Overrides are checked against logged history on every plan read:
// an override is STALE when the logged weight has moved past it by
// more than one rack step (logged top > the next rack step above the
// override), or when its exercise name is not in the library. Stale
// overrides expire — the record, not the override, is the planning
// source. setCoachOverride rejects non-library names and
// canonicalizes ("one-arm kb row" → "One-arm KB row").

public enum CoachOverrideValidation {
    /// The rack the re-validation steps through.
    public static let overrideRackKg: [Double] = [8, 14, 16, 18, 20, 22, 24, 28, 32]

    /// Canonical library name for a typed name, or nil when the name
    /// is not in the library (case-insensitive match).
    public static func canonicalName(_ typed: String) -> String? {
        let lower = typed.trimmingCharacters(in: .whitespaces).lowercased()
        return strengthLibrary.first { $0.name.lowercased() == lower }?.name
    }

    /// True when the override is still live against the latest logged
    /// top weight. Expires when the name is not in the library, or
    /// when the logged top weight is more than one rack step above
    /// the override.
    public static func isLive(overrideKg: Double, exercise: String, latestTopWeightKg: Double?) -> Bool {
        guard canonicalName(exercise) != nil else { return false }
        guard let top = latestTopWeightKg else { return true }
        guard let oneStepUp = overrideRackKg.first(where: { $0 > overrideKg + 0.001 }) else { return true }
        return !(top > oneStepUp + 0.001)
    }

    /// Splits overrides into live and expired, given the latest logged
    /// top weight per exercise.
    public static func revalidate(
        overrides: [(exercise: String, weightKg: Double)],
        latestTopByExercise: [String: Double]
    ) -> (live: [(exercise: String, weightKg: Double)], expired: [String]) {
        var live: [(exercise: String, weightKg: Double)] = []
        var expired: [String] = []
        for o in overrides {
            if isLive(overrideKg: o.weightKg, exercise: o.exercise, latestTopWeightKg: latestTopByExercise[o.exercise]) {
                live.append(o)
            } else {
                expired.append(o.exercise)
            }
        }
        return (live, expired)
    }
}

// MARK: - Ride dedupe (P0 — the ONE dedupe rule)
//
// Cross-source ride identity, checked by every import path before
// inserting, so a re-import can never recreate a duplicate the merge
// removed. Same performedDate AND distance within 0.02 km (a rounding
// tolerance — sources round to different precisions, 5.39 vs 5.4 km),
// AND, when BOTH rows carry a start time, starts within 75 minutes
// (two genuinely different rides of the same distance on one day
// start hours apart; the same ride's copies never do). Never merge
// distinct same-day rides differing in distance.

public enum RideDedupe {
    public struct Candidate: Sendable {
        public let performedDate: Date
        public let distanceKm: Double?
        public let startTimeMinutes: Int?

        public init(performedDate: Date, distanceKm: Double?, startTimeMinutes: Int? = nil) {
            self.performedDate = performedDate
            self.distanceKm = distanceKm
            self.startTimeMinutes = startTimeMinutes
        }
    }

    public static func isSameRide(_ a: Candidate, _ b: Candidate) -> Bool {
        guard Calendar.current.isDate(a.performedDate, inSameDayAs: b.performedDate) else { return false }
        guard let da = a.distanceKm, let db = b.distanceKm else { return false }
        guard abs(da - db) <= 0.02 else { return false }
        if let sa = a.startTimeMinutes, let sb = b.startTimeMinutes, abs(sa - sb) > 75 { return false }
        return true
    }

    public static func findDuplicate(in rows: [Candidate], candidate: Candidate) -> Candidate? {
        rows.first { isSameRide($0, candidate) }
    }

    /// Richness order for the keeper row when copies merge: a .fit
    /// row first, then an intervals row with power/NP, then Apple
    /// Health. The keeper takes its start time from the Apple twin
    /// when it has none.
    public enum Richness: Int, Comparable {
        case appleHealth = 0
        case intervalsNoPower = 1
        case intervalsWithPower = 2
        case fitFile = 3

        public static func < (a: Richness, b: Richness) -> Bool { a.rawValue < b.rawValue }
    }
}
