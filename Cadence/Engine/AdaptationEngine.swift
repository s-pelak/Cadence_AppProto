import Foundation

// MARK: - AdaptationEngine
//
// The Phase 1 coaching model. Three timescales:
//   (1) DAILY — today's session, ease / harden / keep, from today's
//       readiness, form/TSB, fatigue/ATL, ACWR, sleep, HRV, and the
//       last 48–72h of what actually happened (completion + RPE).
//   (2) MID-TERM weekly re-plan — per-zone capability levels, next
//       week's shape, volume, quality placement, from the previous week.
//   (3) LONG-TERM phase trajectory — base → build → peak, with
//       specificity ramping as a race nears.
//
// Decision order (bidirectional, grounded in metrics, never vibes):
//   fatigue check first (ACWR 0.8–1.3 sweet spot per Gabbett; above →
//   ease/rest; below 0.8 + High/Prime readiness → may push), readiness
//   second (Poor/Low → ease regardless; Moderate → keep; High/Prime →
//   keep or push), capability third. Caps: one change/day, weekly load
//   swing bounded. The plan projects form against a floor set by the
//   push level and eases quality work that would breach it.
//
// Aggressiveness (1–5) sets the RATE of adaptation at every timescale:
// form-floor depth, daily step sizes, capability movement speed, weekly
// load swing caps. It NEVER overrides physiology — post-race recovery
// and beginner gates still apply.
//
// The why is one short line of actual numbers — never "you asked"
// without numbers. Undo is supported on the Today card and every
// adapted row, flowing through to Train and the files.
//
// Hard constraints:
// - "Days I can't train" is a HARD mandatory rest day — nothing is ever
//   scheduled on it. If a preferred day conflicts with a can't-train
//   day, the hard constraint wins and the model says so in one line.
// - Desired rest days are soft: the model can ADD rest when the data
//   says recovery is insufficient, but it never REMOVES a rest day the
//   user selected. If a rest desire matches a can't-train day it is
//   simply a mandatory rest day (no double-counting).
// - Easier/Harder overrides are a small input to the model — considered,
//   small weight — unless the workout data already gives that signal,
//   in which case the data wins. Repeated overrides against the model's
//   calls are flagged in one line (the setting is fighting the body).
// - Gentle warnings are one line, never blocking, never a lecture.
// - Phases and cadence are dictated by the MODEL and SCIENCE, not by
//   user anecdote. No hard-coded calendar bans.

public enum DailyAdaptation: String, Sendable {
    case ease
    case keep
    case harden
    case rest = "Rest"
}

public struct AdaptationInputs: Sendable, Codable {
    public var readinessScore: Int?
    public var readinessBand: String?
    public var formTSB: Double?
    public var atl: Double?
    public var ctl: Double?
    public var acwr: Double?
    public var sleepHours: Double?
    public var hrvMs: Double?
    public var recentLoad48to72h: Double?
    public var lastSessionCompleted: Bool?
    public var lastSessionRPE: Int?
    public var muscleGroupsOverBudget: [String]
    public var userOverride: String?
    public var consecutivePoorReadinessDays: Int
    public var consecutiveFormBelowFloorDays: Int

    public init(
        readinessScore: Int? = nil,
        readinessBand: String? = nil,
        formTSB: Double? = nil,
        atl: Double? = nil,
        ctl: Double? = nil,
        acwr: Double? = nil,
        sleepHours: Double? = nil,
        hrvMs: Double? = nil,
        recentLoad48to72h: Double? = nil,
        lastSessionCompleted: Bool? = nil,
        lastSessionRPE: Int? = nil,
        muscleGroupsOverBudget: [String] = [],
        userOverride: String? = nil,
        consecutivePoorReadinessDays: Int = 0,
        consecutiveFormBelowFloorDays: Int = 0
    ) {
        self.readinessScore = readinessScore
        self.readinessBand = readinessBand
        self.formTSB = formTSB
        self.atl = atl
        self.ctl = ctl
        self.acwr = acwr
        self.sleepHours = sleepHours
        self.hrvMs = hrvMs
        self.recentLoad48to72h = recentLoad48to72h
        self.lastSessionCompleted = lastSessionCompleted
        self.lastSessionRPE = lastSessionRPE
        self.muscleGroupsOverBudget = muscleGroupsOverBudget
        self.userOverride = userOverride
        self.consecutivePoorReadinessDays = consecutivePoorReadinessDays
        self.consecutiveFormBelowFloorDays = consecutiveFormBelowFloorDays
    }
}

public struct DailyDecision: Sendable {
    public let adaptation: DailyAdaptation
    /// One short line of actual numbers.
    public let whyLine: String
    /// Full inputs, for the AdaptationRecord / Debug view.
    public let inputs: AdaptationInputs
}

public enum TrainingPhase: String, Sendable, Codable {
    case preBase = "Pre-base"
    case base = "Base"
    case build1 = "Build 1"
    case build2 = "Build 2"
    case build3 = "Build 3"
    case taper = "Taper"
    case peak = "Peak"
    case recovery = "Recovery"
}

public struct PhaseTrajectory: Sendable {
    public let phase: TrainingPhase
    /// e.g. "Base week 1 of 3".
    public let weekInPhase: Int
    public let weeksInPhase: Int
    public let daysUntilARace: Int?
    public var label: String { "\(phase.rawValue) week \(weekInPhase) of \(weeksInPhase)" }
}

public enum AdaptationEngine {

    // MARK: Aggressiveness-derived parameters

    /// The form floor: quality work that would push form below this
    /// is eased. More aggressive = deeper floor (more negative).
    /// Aggressiveness never overrides physiology — the floor is a
    /// guardrail, not a licence.
    public static func formFloor(aggressiveness: Int) -> Double {
        switch max(1, min(5, aggressiveness)) {
        case 1: return -10
        case 2: return -15
        case 3: return -20
        case 4: return -25
        default: return -30
        }
    }

    /// Weekly load swing caps: ~10% down / ~15% up at the middle,
    /// narrower for beginners, wider for experienced athletes.
    public static func weeklyLoadSwingCaps(aggressiveness: Int) -> (down: Double, up: Double) {
        switch max(1, min(5, aggressiveness)) {
        case 1: return (down: 0.05, up: 0.08)
        case 2: return (down: 0.08, up: 0.12)
        case 3: return (down: 0.10, up: 0.15)
        case 4: return (down: 0.12, up: 0.18)
        default: return (down: 0.15, up: 0.20)
        }
    }

    /// Weekly load budget, the base the muscle budgets and week shape
    /// scale from (verified live model): max(160, hours/week × 55) × push
    /// multiplier {1: 0.8, 2: 0.9, 3: 1.0, 4: 1.1, 5: 1.2}. FLAGGED in
    /// the science check — the model's own calibration, no published source.
    public static func weeklyLoadBudget(hoursPerWeek: Double, push: Int) -> Double {
        MuscleBudget.weeklyLoadBudget(hoursPerWeek: hoursPerWeek, push: push)
    }

    /// Week shape (verified live model — the recommended-week builder):
    /// pool = max(hours × 60 − 45 × strength days, 45 × ride days);
    /// quality minutes = clamp(round5(pool × quality factor), 60, 105),
    /// factor by push {1: 0.14, 2: 0.16, 3: 0.18, 4: 0.20, 5: 0.22};
    /// a second quality ride only when ride days ≥ 4 AND push ≥ 2;
    /// long ride = clamp(round5(pool × 0.35), 90, 300).
    public struct WeekShape: Sendable {
        public let poolMinutes: Int
        public let qualityMinutes: Int
        public let qualityCount: Int
        public let longMinutes: Int
        public let rideDays: Int
        public let strengthDays: Int
        public let restDays: Int
    }

    public static func weekShape(hoursPerWeek: Double, rideDays: Int, strengthDays: Int, push: Int, restDays: Int = 1) -> WeekShape {
        let totalMin = Int((hoursPerWeek * 60).rounded())
        let pool = max(totalMin - 45 * strengthDays, 45 * rideDays)
        let factor = ModelTuning.qualityFactor(push)
        let quality = max(60, min(105, Int((Double(pool) * factor / 5).rounded()) * 5))
        let qualityCount = rideDays >= 4 && push >= 2 ? 2 : 1
        let long = rideDays > 1
            ? max(90, min(300, Int((Double(pool) * 0.35 / 5).rounded()) * 5))
            : Int((Double(pool) / 5).rounded()) * 5
        return WeekShape(poolMinutes: pool, qualityMinutes: quality, qualityCount: qualityCount, longMinutes: long, rideDays: rideDays, strengthDays: strengthDays, restDays: restDays)
    }

    /// Mesocycle position: 4-week blocks from the block start (3 load
    /// weeks + 1 recovery week). Before the start: pre-base.
    public static func mesocyclePosition(weeksSinceBlockStart: Int) -> (block: String, weekInBlock: Int, isRecoveryWeek: Bool) {
        guard weeksSinceBlockStart >= 0 else { return ("Pre-base", 0, false) }
        let blockNames = ["Base", "Build 1", "Build 2", "Build 3"]
        let block = blockNames[min(3, weeksSinceBlockStart / 4)]
        let weekInBlock = weeksSinceBlockStart % 4
        return (block, weekInBlock, weekInBlock == 3)
    }

    /// True when an A race falls in [this Monday, Monday + 13 d]: those
    /// weeks are taper weeks — volume down, sharpness stays.
    public static func taperActive(raceDate: Date?, weekStartMonday: Date) -> Bool {
        guard let raceDate else { return false }
        let calendar = Calendar.current
        let end = calendar.date(byAdding: .day, value: 13, to: weekStartMonday) ?? weekStartMonday
        let day = calendar.startOfDay(for: raceDate)
        return day >= calendar.startOfDay(for: weekStartMonday) && day <= end
    }

    /// True when the week follows an A race: a recovery week — easy
    /// spinning only. Post-race recovery outranks the push level.
    public static func recoveryWeekAfterARace(raceDate: Date?, weekStartMonday: Date) -> Bool {
        guard let raceDate else { return false }
        let calendar = Calendar.current
        let raceWeekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: raceDate)) ?? raceDate
        let nextWeek = calendar.date(byAdding: .day, value: 7, to: raceWeekStart) ?? raceWeekStart
        return calendar.isDate(weekStartMonday, inSameDayAs: nextWeek)
    }

    /// Daily step size (how much a single ease/harden moves a session),
    /// as a fraction of the session's target.
    public static func dailyStepSize(aggressiveness: Int) -> Double {
        switch max(1, min(5, aggressiveness)) {
        case 1: return 0.05
        case 2: return 0.08
        case 3: return 0.10
        case 4: return 0.12
        default: return 0.15
        }
    }

    // MARK: Daily decision

    /// One change per day max is enforced by the caller (the daily pass
    /// runs once). The decision order is fatigue → RPE/load signals →
    /// readiness → capability. The RPE/load layer (ProgressionSignals,
    /// v57) is the two-input plan-adaptation layer: the RPE signal
    /// (two straight 8s → easier; three straight 8s, or an 8 at the
    /// ladder bottom → rest) and the load/fatigue signal (form floor,
    /// ACWR > 1.3, readiness Poor/Low, stacking) are shown side by
    /// side; either fires, and "Both inputs agree" when both do. When
    /// a caller has no RPE history it passes nil and the layer is
    /// skipped — the fatigue check below still fires on its own.
    public static func dailyDecision(
        inputs: AdaptationInputs,
        aggressiveness: Int,
        isBeginner: Bool,
        progressionSignals: RpeProgressionEngine.ProgressionSignals? = nil
    ) -> DailyDecision {
        let floor = formFloor(aggressiveness: aggressiveness)

        // 1) Fatigue check first.
        if let acwr = inputs.acwr, acwr > 1.3 {
            return DailyDecision(
                adaptation: .ease,
                whyLine: "Eased — ACWR \(String(format: "%.1f", acwr)) above 1.3 sweet spot",
                inputs: inputs
            )
        }

        // 1b) RPE/load two-input adaptation layer (v57). Fires on
        // either input; the summary names which one triggered it.
        if let signals = progressionSignals, signals.level != .none {
            let adaptation: DailyAdaptation = signals.level == .rest ? .rest : .ease
            return DailyDecision(
                adaptation: adaptation,
                whyLine: signals.summary,
                inputs: inputs
            )
        }
        if inputs.consecutiveFormBelowFloorDays >= 2,
           let tsb = inputs.formTSB, tsb < floor {
            return DailyDecision(
                adaptation: .rest,
                whyLine: "Rest added — form \(Int(tsb)) below floor \(Int(floor)) two days running",
                inputs: inputs
            )
        }
        if inputs.consecutivePoorReadinessDays >= 2 {
            return DailyDecision(
                adaptation: .rest,
                whyLine: "Rest added — readiness Poor/Low two mornings running",
                inputs: inputs
            )
        }
        if !inputs.muscleGroupsOverBudget.isEmpty {
            return DailyDecision(
                adaptation: .ease,
                whyLine: "Eased — \(inputs.muscleGroupsOverBudget.joined(separator: ", ")) over budget",
                inputs: inputs
            )
        }

        // 2) Readiness second. Poor/Low eases regardless.
        if let band = inputs.readinessBand {
            switch band {
            case "Poor", "Low":
                let score = inputs.readinessScore.map { " (\($0))" } ?? ""
                return DailyDecision(
                    adaptation: .ease,
                    whyLine: "Eased — readiness \(band)\(score)",
                    inputs: inputs
                )
            case "Moderate":
                break // keep, unless fatigue already decided
            case "High", "Prime":
                // May push — but only if fatigue allows and the last
                // session was completed.
                if let acwr = inputs.acwr, acwr < 0.8,
                   inputs.lastSessionCompleted == true {
                    let score = inputs.readinessScore.map { " (\($0))" } ?? ""
                    return DailyDecision(
                        adaptation: .harden,
                        whyLine: "Hardened — readiness \(band)\(score), ACWR \(String(format: "%.1f", acwr)) below 0.8",
                        inputs: inputs
                    )
                }
            default:
                break
            }
        }

        // 3) Capability third: a struggled last session eases today.
        if let rpe = inputs.lastSessionRPE, rpe >= 9 {
            return DailyDecision(
                adaptation: .ease,
                whyLine: "Eased — last session RPE \(rpe)",
                inputs: inputs
            )
        }

        // User override: a small input, considered — unless the workout
        // data already gave that signal, in which case the data wins
        // (handled above). An override on its own moves the session by
        // one small step in the override's direction.
        if let override = inputs.userOverride {
            switch override {
            case "Easier":
                return DailyDecision(
                    adaptation: .ease,
                    whyLine: "Eased — Easier override (small step)",
                    inputs: inputs
                )
            case "Harder":
                // Beginners do not get hardened on an override alone.
                if !isBeginner {
                    return DailyDecision(
                        adaptation: .harden,
                        whyLine: "Hardened — Harder override (small step)",
                        inputs: inputs
                    )
                }
            default:
                break
            }
        }

        let scoreText = inputs.readinessScore.map { "readiness \($0)" } ?? "no readiness input"
        let formText = inputs.formTSB.map { "form \(Int($0))" } ?? "no form input"
        return DailyDecision(
            adaptation: .keep,
            whyLine: "Kept — \(scoreText), \(formText)",
            inputs: inputs
        )
    }

    // MARK: Weekly re-plan

    /// Caps next week's total load inside the aggressiveness swing caps.
    public static func cappedWeeklyLoad(
        proposedLoad: Double,
        lastWeekLoad: Double,
        aggressiveness: Int
    ) -> Double {
        guard lastWeekLoad > 0 else { return proposedLoad }
        let caps = weeklyLoadSwingCaps(aggressiveness: aggressiveness)
        let lower = lastWeekLoad * (1 - caps.down)
        let upper = lastWeekLoad * (1 + caps.up)
        return min(upper, max(lower, proposedLoad))
    }

    // MARK: Phase trajectory

    /// Base → build → peak, with specificity ramping as an A race
    /// nears. Each Build is 3 build weeks + 1 recovery week.
    /// The model decides from data; no hard-coded calendar bans.
    public static func phaseTrajectory(
        weeksUntilARace: Int?,
        currentPhase: TrainingPhase,
        weekInPhase: Int
    ) -> PhaseTrajectory {
        if let weeks = weeksUntilARace {
            if weeks <= 0 {
                return PhaseTrajectory(phase: .peak, weekInPhase: 1, weeksInPhase: 1, daysUntilARace: weeks * 7)
            } else if weeks == 1 {
                return PhaseTrajectory(phase: .taper, weekInPhase: 1, weeksInPhase: 1, daysUntilARace: weeks * 7)
            } else if weeks <= 4 {
                return PhaseTrajectory(phase: .build3, weekInPhase: min(weekInPhase, 3), weeksInPhase: 4, daysUntilARace: weeks * 7)
            } else if weeks <= 8 {
                return PhaseTrajectory(phase: .build2, weekInPhase: min(weekInPhase, 3), weeksInPhase: 4, daysUntilARace: weeks * 7)
            } else if weeks <= 12 {
                return PhaseTrajectory(phase: .build1, weekInPhase: min(weekInPhase, 3), weeksInPhase: 4, daysUntilARace: weeks * 7)
            } else {
                return PhaseTrajectory(phase: .base, weekInPhase: min(weekInPhase, 3), weeksInPhase: 3, daysUntilARace: weeks * 7)
            }
        }
        return PhaseTrajectory(phase: currentPhase, weekInPhase: weekInPhase, weeksInPhase: 3, daysUntilARace: nil)
    }

    // MARK: Hard / soft day rules

    /// True when a session may be scheduled on this weekday.
    /// can't-train days are HARD: nothing is ever scheduled on them.
    public static func maySchedule(weekday: Int, cantTrainDays: [Int]) -> Bool {
        !cantTrainDays.contains(weekday)
    }

    /// One-line note when a preferred day conflicts with a can't-train
    /// day. The hard constraint wins and the model says so.
    public static func preferredDayConflictNote(weekday: Int, cantTrainDays: [Int]) -> String? {
        guard cantTrainDays.contains(weekday) else { return nil }
        return "Preferred day falls on a can't-train day — hard rest wins"
    }

    // MARK: Gentle warnings (one line, never blocking, never a lecture)

    /// Fired on input in onboarding and Plan Setup, re-fired on change.
    public static func warnings(
        experience: ExperienceLevel,
        aggressiveness: Int,
        hoursPerWeek: Double,
        restDaysDesired: Int
    ) -> [String] {
        var warnings: [String] = []
        if experience == .newbie && aggressiveness >= 4 {
            warnings.append("This might be too aggressive")
        }
        if hoursPerWeek > 0 && hoursPerWeek < 3 {
            warnings.append("Suggest more hours")
        }
        if hoursPerWeek >= 20 {
            warnings.append("20 hours a week is a lot — consider less")
        }
        if restDaysDesired == 0 {
            warnings.append("No rest days planned — recovery matters")
        }
        return warnings
    }

    /// Flag repeated overrides against the model's calls in one line:
    /// the setting is fighting the body.
    public static func overrideConflictNote(
        overrideCountAgainstModel: Int,
        windowDays: Int = 14
    ) -> String? {
        guard overrideCountAgainstModel >= 3 else { return nil }
        return "Your Easier/Harder taps keep going against the model's calls — the setting is fighting the body"
    }
}
