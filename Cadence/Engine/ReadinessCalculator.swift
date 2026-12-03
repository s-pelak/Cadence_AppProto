import Foundation

// MARK: - ReadinessCalculator
//
// Composite readiness score 1–100 with a band — the live model, verified
// against the web app's getTrainingReadiness:
//
//   score = Σ (factor score × weight) ÷ Σ (weight) over the factors
//   present. A missing factor drops out and the survivors re-weight.
//   Effective weights (shipped defaults, tunable in Debug via
//   ModelTuning): sleep 22, sleepHist 8, hrv 20, rhr 10, load 20,
//   recovery 10, feel 10, stacking 10.
//
//   Bands: ≥95 Prime, 75–94 High, 50–74 Moderate, 25–49 Low, 1–24 Poor.
//   Confidence: ≥6 factors present = high, ≥4 = medium, else low.
//
// Factor scoring (each 0–100, vs the athlete's own baselines):
//   sleep — last night vs target (goal sleep, else max(7h, 28-night
//     median)): score = clamp((mins − 240) / (target + 30 − 240) × 100).
//   sleepHist — same formula on the 3-night average (needs ≥2 nights).
//   hrv — last HRV vs 28-night median baseline: ratio 0.97–1.1 → 92,
//     ≥0.9 → 72, ≥0.82 → 50, ≥0.72 → 30, else 15.
//   rhr — last resting HR vs baseline: Δ ≤ 0 → 92, ≤2 → 78, ≤4 → 58,
//     ≤6 → 38, else 18.
//   load — form (TSB): −5…12 → 88, >12 → 78, ≥−15 → 62, ≥−25 → 38,
//     else 18; ACWR over the trigger → −12; ACWR < 0.6 with CTL > 10 → −6.
//   recovery — days since last hard session: ≥3 → 95, 2 → 80, 1 → 55,
//     0 → 25; no hard session in the log → 88.
//   feel — today's readiness sliders (1–5): ((sleep + energy +
//     (6 − soreness) + mood) / 4 − 1) / 4 × 100.
//   stacking — back-to-back load: hard ride yesterday + hard today → 30
//     (65 if today is easy); hard legs yesterday + hard ride today → 35
//     (70 if easy); any hard day yesterday → 55; two hard days banked →
//     capped at 20. No hard day yesterday → the factor drops out.
//
// SAFETY — GLUCOSE IS NEVER AN INPUT. Glucose is observational and
// analytical only; it never feeds readiness or any training decision,
// and it never produces dosing advice. There is deliberately no glucose
// field anywhere in the readiness input. Do not add one.
//
// Staleness: a stale input is FLAGGED in Debug, not down-weighted — an
// HRV from three nights ago still counts at full weight today (the web
// model's rule). With NO inputs at all the result is nil and the UI
// shows the honest empty state "Not enough data yet" — never a score.
//
// The factor breakdown (value, weight, contribution, staleness) is
// returned with the result so Settings → Debug can show it. The Coach
// tab shows only the score, the band and the take.

public enum ReadinessBand: String, Sendable, CaseIterable {
    case poor = "Poor"
    case low = "Low"
    case moderate = "Moderate"
    case high = "High"
    case prime = "Prime"

    public static func band(forScore score: Int) -> ReadinessBand {
        switch score {
        case 95...100: return .prime
        case 75...94: return .high
        case 50...74: return .moderate
        case 25...49: return .low
        default: return .poor
        }
    }

    /// Colour name for the band, used consistently everywhere a
    /// readiness/status colour appears. The readiness bar itself is a
    /// SOLID band colour, never a gradient.
    public var colourName: String {
        switch self {
        case .poor: return "red"
        case .low: return "orange"
        case .moderate: return "yellow"
        case .high: return "green"
        case .prime: return "blue"
        }
    }

    /// Hex for the band colour (matches the locked readiness colours).
    public var colorHex: UInt32 {
        switch self {
        case .poor: return 0xEF4444
        case .low: return 0xF97316
        case .moderate: return 0xEAB308
        case .high: return 0x22C55E
        case .prime: return 0x3B82F6
        }
    }

    /// Score range text for the band, e.g. "95–100".
    public var rangeText: String {
        switch self {
        case .poor: return "1–24"
        case .low: return "25–49"
        case .moderate: return "50–74"
        case .high: return "75–94"
        case .prime: return "95–100"
        }
    }
}

public enum ReadinessConfidence: String, Sendable {
    case high, medium, low
}

public enum ReadinessRecommendation: String, Sendable {
    case go, keep, ease, rest
}

/// Back-to-back stacking state: what yesterday actually was, against
/// what today has planned. "Hard" = load ≥ 70, a quality/race ride,
/// RPE ≥ 8 or soreness ≥ 4 for strength.
public enum StackingState: Sendable {
    case none
    /// A hard ride yesterday; whether today plans a hard ride or hard legs.
    case hardRideYesterday(plannedHardToday: Bool)
    /// Hard legs yesterday; whether today plans a hard ride.
    case hardLegsYesterday(plannedHardRideToday: Bool)
    case hardDayYesterday
    /// Two hard days already banked — the factor caps at 20 whatever else.
    case twoHardDays
}

public struct ReadinessInput: Sendable {
    /// Last night's sleep in hours.
    public var sleepHours: Double?
    /// Goal sleep in hours, when the user set one.
    public var sleepGoalHours: Double?
    /// 28-night median sleep in hours, when known.
    public var sleepBaselineMedianHours: Double?
    /// Age of the sleep reading in days (for the stale flag only).
    public var sleepAgeDays: Double
    /// Last 3 nights' sleep in hours (needs ≥2 entries to score).
    public var sleepHistoryHours: [Double]
    /// Last night's HRV (SDNN, ms) and the user's own 28-night median.
    public var hrvMs: Double?
    public var hrvBaselineMs: Double?
    /// Age of the HRV reading in days (for the stale flag only).
    public var hrvAgeDays: Double
    /// Resting HR and 28-night median baseline, if known.
    public var restingHRBpm: Int?
    public var restingHRBaselineBpm: Int?
    /// Age of the resting-HR reading in days (for the stale flag only).
    public var restingHRAgeDays: Double
    /// Form (TSB) in TSS points, ATL and CTL, from the PMC.
    public var formTSB: Double?
    public var atl: Double?
    public var ctl: Double?
    /// Acute:chronic workload ratio, when 28 days of history exist.
    public var acwr: Double?
    /// Days since the last hard session. Nil = no hard session logged.
    public var daysSinceLastHard: Int?
    /// Today's readiness-check sliders (1–5), if the user filled them in.
    public var checkIn: ReadinessCheckIn?
    /// Yesterday's stacking state against today's plan.
    public var stacking: StackingState
    /// Whether today plans hard work (a quality ride or hard legs).
    /// Decides the hard variant of the go/keep/ease readback.
    public var plannedHard: Bool
    /// Date of the newest input each factor read, for Debug provenance.
    /// Keys: "sleep", "sleepHist", "hrv", "rhr", "load", "recovery",
    /// "feel", "stacking".
    public var inputDates: [String: Date]

    public init(
        sleepHours: Double? = nil,
        sleepGoalHours: Double? = nil,
        sleepBaselineMedianHours: Double? = nil,
        sleepAgeDays: Double = .infinity,
        sleepHistoryHours: [Double] = [],
        hrvMs: Double? = nil,
        hrvBaselineMs: Double? = nil,
        hrvAgeDays: Double = .infinity,
        restingHRBpm: Int? = nil,
        restingHRBaselineBpm: Int? = nil,
        restingHRAgeDays: Double = .infinity,
        formTSB: Double? = nil,
        atl: Double? = nil,
        ctl: Double? = nil,
        acwr: Double? = nil,
        daysSinceLastHard: Int? = nil,
        checkIn: ReadinessCheckIn? = nil,
        stacking: StackingState = .none,
        plannedHard: Bool = false,
        inputDates: [String: Date] = [:]
    ) {
        self.sleepHours = sleepHours
        self.sleepGoalHours = sleepGoalHours
        self.sleepBaselineMedianHours = sleepBaselineMedianHours
        self.sleepAgeDays = sleepAgeDays
        self.sleepHistoryHours = sleepHistoryHours
        self.hrvMs = hrvMs
        self.hrvBaselineMs = hrvBaselineMs
        self.hrvAgeDays = hrvAgeDays
        self.restingHRBpm = restingHRBpm
        self.restingHRBaselineBpm = restingHRBaselineBpm
        self.restingHRAgeDays = restingHRAgeDays
        self.formTSB = formTSB
        self.atl = atl
        self.ctl = ctl
        self.acwr = acwr
        self.daysSinceLastHard = daysSinceLastHard
        self.checkIn = checkIn
        self.stacking = stacking
        self.plannedHard = plannedHard
        self.inputDates = inputDates
    }
}

/// Today's readiness-check slider values (Sleep / Energy / Soreness /
/// Mood), 1–5 each. Soreness is inverted in the score: low soreness is good.
public struct ReadinessCheckIn: Sendable {
    public let sleep: Int
    public let energy: Int
    public let soreness: Int
    public let mood: Int

    public init(sleep: Int, energy: Int, soreness: Int, mood: Int) {
        self.sleep = sleep
        self.energy = energy
        self.soreness = soreness
        self.mood = mood
    }
}

public struct ReadinessFactor: Sendable, Identifiable {
    public var id: String { key }
    /// Factor key, e.g. "sleep", "hrv", "stacking".
    public let key: String
    public let name: String
    /// The raw value the factor was computed from.
    public let value: Double?
    /// Weight in the score (the tuned effective weight).
    public let weight: Double
    /// Contribution to the final score (points).
    public let contribution: Double
    /// How much the input was down-weighted for staleness. Always 1.0:
    /// stale inputs are flagged in Debug, never down-weighted.
    public let stalenessMultiplier: Double
    /// Plain-words detail for Debug, e.g. "7h 12m last night vs your usual 7h 30m".
    public let detail: String
    /// Date of the newest input this factor read, for Debug provenance.
    public let inputDate: Date?
    /// True when the input is older than the window the factor is about.
    public let stale: Bool

    /// Effective weight after re-weighting over the factors present.
    /// (Same as `weight` here — the composite divides by the sum of the
    /// present weights; Debug shows the share via `contribution`.)
    public var effectiveWeight: Double { weight }

    public init(
        key: String,
        name: String,
        value: Double?,
        weight: Double,
        contribution: Double,
        stalenessMultiplier: Double = 1.0,
        detail: String = "",
        inputDate: Date? = nil,
        stale: Bool = false
    ) {
        self.key = key
        self.name = name
        self.value = value
        self.weight = weight
        self.contribution = contribution
        self.stalenessMultiplier = stalenessMultiplier
        self.detail = detail
        self.inputDate = inputDate
        self.stale = stale
    }

    /// Display value, e.g. "7.2 h", "52 ms", "—".
    public var valueText: String {
        guard let value else { return "—" }
        switch key {
        case "sleep", "sleepHist": return String(format: "%.1f h", value)
        case "hrv": return "\(Int(value)) ms"
        case "rhr": return "\(Int(value)) bpm"
        case "load": return String(format: "%.0f TSS", value)
        default: return "\(Int(value))"
        }
    }

    /// "Fresh" or "Stale — counted at full weight, flagged here".
    public var stalenessText: String {
        stale ? "Stale — counted at full weight, flagged here" : "Fresh"
    }

    /// Fraction down-weighted for staleness. Always 0: the model flags
    /// stale inputs in Debug instead of down-weighting them.
    public var downWeightedBy: Double { 1.0 - stalenessMultiplier }
}

public struct ReadinessResult: Sendable {
    /// Nil when there is not enough data to score honestly.
    public let score: Int?
    public let band: ReadinessBand?
    public let factors: [ReadinessFactor]
    public let confidence: ReadinessConfidence
    public let recommendation: ReadinessRecommendation
    public let recommendationText: String
    public var isEmptyState: Bool { score == nil }
}

public enum ReadinessCalculator {

    /// Sleep score: clamp((mins − 240) / (target + 30 − 240) × 100).
    /// Target = goal sleep, else max(7h, 28-night median).
    static func sleepScore(minutes: Double, goalHours: Double?, baselineMedianHours: Double?) -> Int {
        let targetMinutes: Double
        if let goalHours { targetMinutes = goalHours * 60 }
        else if let baselineMedianHours { targetMinutes = max(420, baselineMedianHours * 60) }
        else { targetMinutes = 420 }
        let raw = ((minutes - 240) / (targetMinutes + 30 - 240)) * 100
        return min(100, max(1, Int(raw.rounded())))
    }

    public static func calculate(_ input: ReadinessInput, tuning: ModelTuning = ModelTuning.load()) -> ReadinessResult {
        var factors: [ReadinessFactor] = []
        var weightedSum = 0.0
        var totalWeight = 0.0

        func add(key: String, name: String, score: Int?, value: Double?, detail: String, inputDate: Date?, stale: Bool) {
            let weight = tuning.effectiveReadinessWeight(key)
            guard let score else {
                // Missing factor: drops out entirely; the survivors
                // re-weight. Still listed so Debug can say why it is off.
                factors.append(ReadinessFactor(key: key, name: name, value: value, weight: weight, contribution: 0, detail: detail, inputDate: inputDate, stale: stale))
                return
            }
            let contribution = Double(score) * weight
            factors.append(ReadinessFactor(key: key, name: name, value: value, weight: weight, contribution: contribution, detail: detail, inputDate: inputDate, stale: stale))
            weightedSum += contribution
            totalWeight += weight
        }

        // 1 — Sleep last night (weight 22).
        if let sleep = input.sleepHours {
            let score = sleepScore(minutes: sleep * 60, goalHours: input.sleepGoalHours, baselineMedianHours: input.sleepBaselineMedianHours)
            add(key: "sleep", name: "Sleep — last night", score: score, value: sleep,
                detail: "\(Int(sleep))h \(Int((sleep.truncatingRemainder(dividingBy: 1)) * 60))m last night",
                inputDate: input.inputDates["sleep"], stale: input.sleepAgeDays > 1)
        } else {
            add(key: "sleep", name: "Sleep — last night", score: nil, value: nil,
                detail: "No sleep logged for last night", inputDate: nil, stale: false)
        }

        // 2 — Sleep history, last 3 nights (weight 8, needs ≥2 nights).
        if input.sleepHistoryHours.count >= 2 {
            let avg = input.sleepHistoryHours.reduce(0, +) / Double(input.sleepHistoryHours.count)
            let score = sleepScore(minutes: avg * 60, goalHours: input.sleepGoalHours, baselineMedianHours: input.sleepBaselineMedianHours)
            add(key: "sleepHist", name: "Sleep — last 3 nights", score: score, value: avg,
                detail: "Averaging \(String(format: "%.1f", avg))h over the last \(input.sleepHistoryHours.count) nights",
                inputDate: input.inputDates["sleepHist"], stale: false)
        } else {
            add(key: "sleepHist", name: "Sleep — last 3 nights", score: nil, value: nil,
                detail: "Fewer than 2 of the last 3 nights logged", inputDate: nil, stale: false)
        }

        // 3 — HRV vs baseline (weight 20).
        if let hrv = input.hrvMs, let baseline = input.hrvBaselineMs, baseline > 0 {
            let ratio = hrv / baseline
            let score: Int
            switch ratio {
            case 0.97...1.1: score = 92
            case 0.9..<0.97: score = 72
            case 0.82..<0.9: score = 50
            case 0.72..<0.82: score = 30
            default: score = 15
            }
            add(key: "hrv", name: "HRV vs your baseline", score: score, value: hrv,
                detail: "\(Int(hrv)) ms vs baseline \(Int(baseline)) ms",
                inputDate: input.inputDates["hrv"], stale: input.hrvAgeDays > 1)
        } else {
            add(key: "hrv", name: "HRV vs your baseline", score: nil, value: nil,
                detail: "No recent HRV, or the 28-night baseline is still building", inputDate: nil, stale: false)
        }

        // 4 — Resting HR vs baseline (weight 10).
        if let rhr = input.restingHRBpm, let baseline = input.restingHRBaselineBpm {
            let delta = rhr - baseline
            let score: Int
            switch delta {
            case ...0: score = 92
            case 1...2: score = 78
            case 3...4: score = 58
            case 5...6: score = 38
            default: score = 18
            }
            add(key: "rhr", name: "Resting HR vs baseline", score: score, value: Double(rhr),
                detail: "\(rhr) bpm vs baseline \(baseline) bpm (\(delta > 0 ? "+" : "")\(delta))",
                inputDate: input.inputDates["rhr"], stale: input.restingHRAgeDays > 1)
        } else {
            add(key: "rhr", name: "Resting HR vs baseline", score: nil, value: nil,
                detail: "No recent resting HR, or the baseline is still building", inputDate: nil, stale: false)
        }

        // 5 — Acute load & form (weight 20).
        if let tsb = input.formTSB {
            var score: Int
            switch tsb {
            case -5...12: score = 88
            case 12...: score = 78
            case -15..<(-5): score = 62
            case -25..<(-15): score = 38
            default: score = 18
            }
            if let acwr = input.acwr, acwr > tuning.effectiveAcwrTrigger { score -= 12 }
            if let acwr = input.acwr, acwr < 0.6, let ctl = input.ctl, ctl > 10 { score -= 6 }
            score = min(100, max(1, score))
            var detail = "Form (TSB) \(Int(tsb))"
            if let atl = input.atl, let ctl = input.ctl { detail += " · ATL \(Int(atl)) vs CTL \(Int(ctl))" }
            if let acwr = input.acwr { detail += String(format: " · acute:chronic %.2f (sweet spot 0.8–1.3)", acwr) }
            add(key: "load", name: "Acute load & form", score: score, value: tsb,
                detail: detail, inputDate: input.inputDates["load"], stale: false)
        } else {
            add(key: "load", name: "Acute load & form", score: nil, value: nil,
                detail: "No rides with power yet, so there's no load model", inputDate: nil, stale: false)
        }

        // 6 — Recovery since last hard session (weight 10).
        if let days = input.daysSinceLastHard {
            let score = days >= 3 ? 95 : days == 2 ? 80 : days == 1 ? 55 : 25
            add(key: "recovery", name: "Recovery since last hard session", score: score, value: Double(days),
                detail: days == 0 ? "A hard session is logged today already" : "Last hard session was \(days) day\(days == 1 ? "" : "s") ago",
                inputDate: input.inputDates["recovery"], stale: false)
        } else {
            add(key: "recovery", name: "Recovery since last hard session", score: 88, value: nil,
                detail: "No hard session in the log — nothing recent to recover from",
                inputDate: nil, stale: false)
        }

        // 7 — How you feel, readiness sliders 1–5 (weight 10).
        if let checkIn = input.checkIn {
            let feel = Int(((((Double(checkIn.sleep + checkIn.energy + (6 - checkIn.soreness) + checkIn.mood) / 4.0) - 1) / 4.0) * 100).rounded())
            add(key: "feel", name: "How you feel (readiness check)", score: min(100, max(1, feel)), value: Double(feel),
                detail: "Sleep \(checkIn.sleep)/5 · energy \(checkIn.energy)/5 · soreness \(checkIn.soreness)/5 · mood \(checkIn.mood)/5",
                inputDate: input.inputDates["feel"], stale: false)
        } else {
            add(key: "feel", name: "How you feel (readiness check)", score: nil, value: nil,
                detail: "No readiness check logged today", inputDate: nil, stale: false)
        }

        // 8 — Back-to-back load / stacking (weight 10).
        let stackScore: Int?
        let stackDetail: String
        switch input.stacking {
        case .none:
            stackScore = nil
            stackDetail = "No hard session yesterday — nothing to stack onto today."
        case .hardRideYesterday(let plannedHard):
            stackScore = plannedHard ? 30 : 65
            stackDetail = "Hard ride yesterday."
        case .hardLegsYesterday(let plannedHardRide):
            stackScore = plannedHardRide ? 35 : 70
            stackDetail = "Hard legs session yesterday — heavy legs blunt a hard ride today."
        case .hardDayYesterday:
            stackScore = 55
            stackDetail = "Yesterday was a hard day overall."
        case .twoHardDays:
            stackScore = 20
            stackDetail = "Two hard days already banked."
        }
        add(key: "stacking", name: "Back-to-back load", score: stackScore, value: stackScore.map(Double.init),
            detail: stackDetail, inputDate: input.inputDates["stacking"], stale: false)

        // Composite: missing factors drop out, survivors re-weight.
        let present = factors.filter { $0.contribution > 0 || ($0.weight > 0 && $0.value != nil) }
        // A factor is "present" when it scored (contribution > 0 covers
        // every scored factor, since scores are ≥1 and weights > 0 unless
        // the owner tuned a weight to 0 — in which case it is out by choice).
        let presentCount = present.count
        guard totalWeight > 0, presentCount > 0 else {
            return ReadinessResult(score: nil, band: nil, factors: factors, confidence: .low, recommendation: .keep, recommendationText: "You can log today as it comes — there isn't enough logged yet for a call.")
        }
        let score = min(100, max(1, Int((weightedSum / totalWeight).rounded())))
        let band = ReadinessBand.band(forScore: score)
        let confidence: ReadinessConfidence = presentCount >= 6 ? .high : presentCount >= 4 ? .medium : .low
        let recommendation: ReadinessRecommendation
        let recommendationText: String
        // Coach decision voice (Montis (a)): EVERY branch is a single
        // positive "You can…" statement — can, never should/must.
        // The hard variant applies when today plans hard work.
        switch score {
        case 75...:
            recommendation = .go
            recommendationText = input.plannedHard
                ? "You can go as planned — today is a good day to add stress."
                : "You can go as planned."
        case 50..<75:
            recommendation = .keep
            recommendationText = input.plannedHard
                ? "You can ride today as planned, with the top end trimmed."
                : "You can go as planned."
        case 25..<50:
            recommendation = .ease
            recommendationText = input.plannedHard
                ? "You can swap the hard work for easy today."
                : "You can keep it genuinely easy today."
        default:
            recommendation = .rest
            recommendationText = "You can rest today and let form come back."
        }
        return ReadinessResult(score: score, band: band, factors: factors, confidence: confidence, recommendation: recommendation, recommendationText: recommendationText)
    }

    /// "Rule that fired" line for Debug: the readiness band with the
    /// live numbers behind the call — form vs floor, ACWR, and whether
    /// a rest trigger fired. E.g. "Rule: readiness band (Moderate 69)
    /// — form +5 vs floor −25 · ACWR 0.70 · no rest trigger fired".
    public static func ruleFired(
        band: ReadinessBand?, score: Int?,
        formTSB: Double?, formFloor: Double,
        acwr: Double?, acwrTrigger: Double = 1.3,
        restTriggerFired: Bool = false
    ) -> String {
        let bandText: String
        if let band, let score {
            bandText = "readiness band (\(band.rawValue) \(score))"
        } else {
            bandText = "no readiness band — not enough logged yet"
        }
        let formText: String
        if let formTSB {
            let sign = formTSB >= 0 ? "+" : ""
            formText = "form \(sign)\(Int(formTSB.rounded())) vs floor \(Int(formFloor))"
        } else {
            formText = "form unknown vs floor \(Int(formFloor))"
        }
        let acwrText: String
        if let acwr {
            acwrText = String(format: "ACWR %.2f", acwr)
        } else {
            acwrText = "ACWR unknown (needs 28 days)"
        }
        let restText = restTriggerFired ? "rest trigger fired" : "no rest trigger fired"
        return "Rule: \(bandText) — \(formText) · \(acwrText) · \(restText)"
    }
}
