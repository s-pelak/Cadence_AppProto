import Foundation

// MARK: - ModelTuning
//
// The owner's tuning overrides for the coaching model (Settings → Debug
// workbench). Stored as ONE UserDefaults key (`cadence.modelTuning`, JSON)
// holding only the fields the owner changed; everything else falls back
// to the shipped defaults below. Every model consumer reads through
// `ModelTuning.load()`, so an override recomputes readiness, form and
// adaptation decisions everywhere at once. Reset = delete the key (all)
// or one field of it (per-control); after a reset nothing is marked
// changed because nothing is stored.
//
// The shipped defaults are the web app's effective constants, verified
// against the live model (getAdaptationModels / getTrainingReadiness):
// readiness weights sleep 22 / sleepHist 8 / hrv 20 / rhr 10 / load 20 /
// recovery 10 / feel 10 / stacking 10; Banister τCTL 42 d, τATL 7 d;
// ACWR trigger 1.3; form floors {1: −10, 2: −15, 3: −20, 4: −25, 5: −30}.
//
// This is a developer tool in Debug only — the shipped defaults stay the
// defaults for everyone else. Debug itself is hidden from regular users
// (see DebugView: it only appears after the hidden unlock gesture).

public struct ModelTuning: Sendable, Codable, Equatable {

    // MARK: Shipped defaults (the live web model's effective constants)

    public static let defaultReadinessWeights: [String: Double] = [
        "sleep": 22, "sleepHist": 8, "hrv": 20, "rhr": 10,
        "load": 20, "recovery": 10, "feel": 10, "stacking": 10,
    ]
    public static let defaultCtlTauDays: Double = 42
    public static let defaultAtlTauDays: Double = 7
    public static let defaultAcwrTrigger: Double = 1.3
    /// Strength cost divisor: cost (kg) ÷ divisor = session load.
    /// Calibrated on the Dec 2 legs session (3721 kg ÷ 45 load =
    /// 82.7). Single anchor — flagged in Learn, tunable here.
    public static let defaultStrengthCostDivisor: Double = 82.7
    public static let defaultFormFloors: [Int: Double] = [1: -10, 2: -15, 3: -20, 4: -25, 5: -30]
    /// Weekly load-budget push multipliers, push 1–5.
    public static let pushMultipliers: [Double] = [0.8, 0.9, 1.0, 1.1, 1.2]
    /// Week-shape quality factors, push 1–5.
    public static let qualityFactors: [Double] = [0.14, 0.16, 0.18, 0.20, 0.22]
    /// Muscle-group budget splits. Sums to 1.27 by design — groups
    /// overlap, so the split is not a partition.
    public static let muscleSplits: [String: Double] = [
        "legs": 0.50, "core": 0.25, "armsShoulders": 0.22, "backLats": 0.18, "chest": 0.12,
    ]

    public static func pushMultiplier(_ push: Int) -> Double {
        pushMultipliers[max(1, min(5, push)) - 1]
    }

    public static func qualityFactor(_ push: Int) -> Double {
        qualityFactors[max(1, min(5, push)) - 1]
    }

    public static func formFloor(_ push: Int) -> Double {
        defaultFormFloors[max(1, min(5, push))] ?? -20
    }

    // MARK: Stored overrides (nil = shipped default)

    public var ctlTauDays: Double?
    public var atlTauDays: Double?
    public var acwrTrigger: Double?
    public var strengthCostDivisor: Double?
    public var readinessWeights: [String: Double]?
    public var formFloors: [String: Double]?

    public init() {}

    // MARK: Effective values (override or shipped default)

    public var effectiveCtlTauDays: Double { ctlTauDays ?? Self.defaultCtlTauDays }
    public var effectiveAtlTauDays: Double { atlTauDays ?? Self.defaultAtlTauDays }
    public var effectiveAcwrTrigger: Double { acwrTrigger ?? Self.defaultAcwrTrigger }
    public var effectiveStrengthCostDivisor: Double { strengthCostDivisor ?? Self.defaultStrengthCostDivisor }

    public func effectiveReadinessWeight(_ key: String) -> Double {
        readinessWeights?[key] ?? Self.defaultReadinessWeights[key] ?? 0
    }

    public var effectiveReadinessWeights: [String: Double] {
        var out = Self.defaultReadinessWeights
        for (key, value) in readinessWeights ?? [:] { out[key] = value }
        return out
    }

    public func effectiveFormFloor(_ push: Int) -> Double {
        if let stored = formFloors?["\(push)"] { return stored }
        return Self.formFloor(push)
    }

    public var overriddenKeys: [String] {
        var keys: [String] = []
        if ctlTauDays != nil { keys.append("ctlTau") }
        if atlTauDays != nil { keys.append("atlTau") }
        if acwrTrigger != nil { keys.append("acwrTrigger") }
        if strengthCostDivisor != nil { keys.append("strengthCostDivisor") }
        for key in (readinessWeights ?? [:]).keys.sorted() { keys.append("readinessWeights.\(key)") }
        for key in (formFloors ?? [:]).keys.sorted() { keys.append("formFloors.\(key)") }
        return keys
    }

    public var hasOverrides: Bool { !overriddenKeys.isEmpty }

    // MARK: Persistence (UserDefaults, one key)

    private static let storageKey = "cadence.modelTuning"

    public static func load() -> ModelTuning {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let tuning = try? JSONDecoder().decode(ModelTuning.self, from: data) else {
            return ModelTuning()
        }
        return tuning
    }

    public func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    public static func resetAll() {
        UserDefaults.standard.removeObject(forKey: storageKey)
    }

    /// Per-control reset: clears one override field.
    public mutating func reset(_ key: String) {
        switch key {
        case "ctlTau": ctlTauDays = nil
        case "atlTau": atlTauDays = nil
        case "acwrTrigger": acwrTrigger = nil
        case "strengthCostDivisor": strengthCostDivisor = nil
        default:
            if key.hasPrefix("readinessWeights.") {
                readinessWeights?.removeValue(forKey: String(key.dropFirst("readinessWeights.".count)))
                if readinessWeights?.isEmpty == true { readinessWeights = nil }
            } else if key.hasPrefix("formFloors.") {
                formFloors?.removeValue(forKey: String(key.dropFirst("formFloors.".count)))
                if formFloors?.isEmpty == true { formFloors = nil }
            }
        }
    }
}
