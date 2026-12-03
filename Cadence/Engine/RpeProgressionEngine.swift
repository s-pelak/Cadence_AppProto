import Foundation

// MARK: - RpeProgressionEngine (v57 — the ONE progression engine)
//
// THE RPE DERIVATIVE MODEL — the ONE progression
// engine for every chained workout. Per chain, the model reads the
// RPE sequence logged AT the demonstrated rung and judges it the way
// a coach reads a trend, not a single number:
//   LEVEL      — where the latest RPE sits.
//   SLOPE      — latest minus previous RPE in the same rung.
//   INFLECTION — the change in slope (needs three rides in the rung).
// Slope negative + level low → progress. Slope ~0 → hold, unless the
// level is extreme (the immediate rules). Slope positive + level high
// → ease off. Missing RPE breaks the derivative → hold.
//
// The discrete table (last two rides in the SAME RUNG, power on
// target; anything not covered = HOLD):
//   RPE ≤2 once            → up a rung immediately.
//   two rides ≤5           → up a rung (owned — the repeatability bar).
//   7 → 5                  → hold the rung, %FTP +2.
//   7 → ≤4                 → up a rung; %FTP = new rung default −2.
//   bouncing 6 ↔ 7         → hold.
//   5 → 7                  → hold the rung, %FTP −2.
//   5 → 8+                 → down a rung; %FTP = new default +2.
//   two 8s                 → hold the rung.
//   three straight 8s      → %FTP −4, rung held — or down a rung when
//                            the −4 crosses the zone floor (bound rule).
//   RPE ≥9 once            → down a rung immediately.
//   anti-yo-yo             → the first ride after a rung drop at RPE
//                            ≤3 keeps the rung and raises %FTP.
// Every rung change resets %FTP to the new rung's default (sweet spot
// 90%); %FTP steps are ±2 (−4 for three 8s), always inside the zone
// band (sweet spot 88–94%). BOUND RULE, generalized: a %FTP move
// that would push past a band bound converts to a rung move instead
// (past the ceiling → up a rung, past the floor → down a rung, %FTP
// resets to the new rung's default). The ceiling-side conversion is
// an upward move, so the form gate applies; the floor-side
// conversion is a decrease, never blocked. The FORM GATE governs
// every upward move (rung up or % bump): TSB at/above the push-level
// floor AND ACWR ≤ 1.3. Decreases are never blocked.
//
// MISSING RPE (corrected rule): completing on target proves
// CAPABILITY, not ease — an objective "on-target" verdict is a
// demonstration and a HOLD, never owned, never a step up; only an RPE
// can move a rung up or bump the %. "Struggled" holds; "bailed"
// steps down. A hold is never silent: after 3 sessions at a rung
// with no move, the model makes the smallest safe move when one
// exists or states plainly why it is holding and what unlocks it —
// a hold caused by missing RPE carries the RPE ask.
//
// The state is computed by REPLAY: the rung's signal sequence is
// walked in date order, each ride applying the table to a running
// (rung offset, %FTP) state, so accumulated % moves and bound
// conversions fall out of the sequence itself rather than being
// case-matched off the last pair alone.
//
// SUPERSEDED — do not re-add: the old cycling owned rule (RPE ≤7
// moves a rung up) is replaced by this table. Strength keeps its own
// ≤7 step-up (per-set RIR, Helms/Zourdos) — that one stands.

public enum CyclingDecision: String, Sendable {
    case up, bump, hold, down, seed
}

public struct CyclingChainState: Sendable {
    public let zone: CyclingZone
    public let demonstratedRung: Int
    public let demonstratedLabel: String?
    public let owned: Bool
    public let ownedSessions: Int
    public let lastRpes: [Int]
    public let lastSignals: [String]
    public let signalSource: String // rpe / objective / mixed / none
    public let trend: String? // falling / flat / rising
    public let decision: CyclingDecision
    public let pctAdj: Double
    public let nextPct: Double?
    public let formOk: Bool
    public let nextRung: Int
    public let nextLabel: String
    public let seedRung: Int
    public let seedLabel: String
    public let level: Int?
    public let slope: Int?
    public let inflection: Int?
    public let currentPct: Double?
    public let sessionsAtRung: Int
    public let consecutiveEights: Int
    public let atFloor: Bool
    public let rule: String
    public let holdReason: String?
    public let holdUnlock: String?
    public let holdCode: String? // missing-rpe / form-gate / table / stuck
}

/// One ride's chain input: title, RPE, duration, date, objective
/// verdict, and the power-inference columns (chainZone/chainRung/
/// chainSource) when the stream was analyzed.
public struct ChainRideInput: Sendable {
    public let title: String
    public let rpe: Int?
    public let durationMin: Int
    public let performedDate: Date
    public let objVerdict: ObjectiveVerdict?
    public let chainZone: CyclingZone?
    public let chainRung: Int?
    public let chainSource: String? // "power" / "unstructured" / nil

    public init(title: String, rpe: Int?, durationMin: Int, performedDate: Date, objVerdict: ObjectiveVerdict? = nil, chainZone: CyclingZone? = nil, chainRung: Int? = nil, chainSource: String? = nil) {
        self.title = title
        self.rpe = rpe
        self.durationMin = durationMin
        self.performedDate = performedDate
        self.objVerdict = objVerdict
        self.chainZone = chainZone
        self.chainRung = chainRung
        self.chainSource = chainSource
    }
}

public enum RpeProgressionEngine {

    public static let ownedRpeMax = 5
    public static let ownedSessions = 2
    public static let bumpPct = 0.02
    /// Form gate on all up moves: ACWR ≤ 1.3 (and TSB ≥ floor, passed
    /// in as formOk by the caller).
    public static let acwrGate = 1.3

    /// The form gate: TSB at/above the push-level floor AND ACWR ≤ 1.3.
    public static func formGateOk(tsb: Double?, floor: Double, acwr: Double?) -> Bool {
        guard let tsb else { return false }
        guard tsb >= floor else { return false }
        if let acwr, acwr > acwrGate { return false }
        return true
    }

    /// "Power on target" = average power within ~5% of the block
    /// target with all planned intervals completed (from the .fit
    /// block-by-block target-vs-actual).
    public static func powerOnTarget(avgPowerW: Double?, blockTargetW: Double?, intervalsCompleted: Bool) -> Bool {
        guard let avg = avgPowerW, let target = blockTargetW, target > 0, intervalsCompleted else { return false }
        return abs(avg - target) / target <= 0.05
    }

    public static func cyclingChainState(
        rides: [ChainRideInput],
        formOk: Bool,
        seeds: [CyclingZone: Int] = [:]
    ) -> [CyclingZone: CyclingChainState] {
        var out: [CyclingZone: CyclingChainState] = [:]
        for zone in CyclingZone.allCases {
            let chain = cyclingChains[zone] ?? []
            let bandLo = zone.bandLo
            let bandHi = zone.bandHi
            func clampRung(_ i: Int) -> Int { max(0, min(chain.count - 1, i)) }
            func defPct(_ i: Int) -> Double? { chain.isEmpty ? nil : chain[clampRung(i)].defaultPct }
            let seedRung = min(seeds[zone] ?? 0, max(0, chain.count - 1))

            enum Sig: Equatable { case rpe(Int); case objective(ObjectiveVerdict) }
            func rungOf(_ r: ChainRideInput) -> Int {
                // Power inference first; unstructured demonstrates
                // nothing anywhere — not even endurance by duration.
                if r.chainSource == "unstructured" { return -1 }
                if r.chainSource == "power", let cz = r.chainZone {
                    if zone == cz { return r.chainRung ?? -1 }
                    if zone == .endurance { return enduranceRungForDuration(r.durationMin) }
                    return -1
                }
                if zone == .endurance { return enduranceRungForDuration(r.durationMin) }
                return rungForRideTitle(zone: zone, title: r.title)
            }
            func sigOf(_ r: ChainRideInput) -> Sig? {
                if let rpe = r.rpe { return .rpe(rpe) }
                if let v = r.objVerdict {
                    // An objective verdict judges the blocks of ONE
                    // workout, so it speaks only in that workout's
                    // zone — never in another zone the ride happens
                    // to demonstrate alongside it.
                    let verdictZone = zoneOfSpecName(r.title) ?? (r.chainSource == "power" ? r.chainZone : nil)
                    guard verdictZone == zone else { return nil }
                    return .objective(v)
                }
                return nil
            }

            var best = -1
            var byRung: [Int: [(ride: ChainRideInput, sig: Sig)]] = [:]
            var countsByRung: [Int: Int] = [:]
            for r in rides {
                let idx = rungOf(r)
                guard idx >= 0 else { continue }
                best = max(best, idx)
                countsByRung[idx, default: 0] += 1
                if let sg = sigOf(r) {
                    byRung[idx, default: []].append((r, sg))
                }
            }
            for key in byRung.keys { byRung[key]?.sort { $0.ride.performedDate < $1.ride.performedDate } }
            var cur = best
            var curLatest = Date.distantPast
            for (idx, arr) in byRung {
                guard let lastD = arr.last?.ride.performedDate, !arr.isEmpty, lastD >= curLatest else { continue }
                curLatest = lastD
                cur = idx
            }

            // Replay one stint's signal sequence through the table.
            struct ReplayOut {
                var rungDelta: Int; var pct: Double?; var decision: CyclingDecision
                var rule: String; var eights: Int
                var lastSnap: (rungDelta: Int, pct: Double?)?; var lastStepUpward: Bool
            }
            func replay(base: Int, entries: [(ride: ChainRideInput, sig: Sig)], seedPrevDown: Bool) -> ReplayOut {
                var rungDelta = 0
                var pct: Double? = defPct(base)
                var decision: CyclingDecision = .hold
                var rule = "hold — no signals logged at this rung yet"
                var prevRpe: Int? = nil
                var eights = 0
                var prevWasDown = seedPrevDown
                var lastSnap: (rungDelta: Int, pct: Double?)? = nil
                var lastStepUpward = false
                for entry in entries {
                    let snap = (rungDelta, pct)
                    var step: CyclingDecision = .hold
                    var stepRule = "hold — not covered by the table"
                    switch entry.sig {
                    case .objective(let v):
                        eights = 0
                        if v == .bailed {
                            rungDelta -= 1
                            pct = defPct(base + rungDelta)
                            step = .down
                            stepRule = "objective fallback: bailed (failed intervals / cut short) → down a rung"
                            prevWasDown = true
                        } else {
                            step = .hold
                            stepRule = v == .onTarget
                                ? "objective fallback: completed on target with no RPE → hold — completion proves capability, not ease; only an RPE can move a rung up"
                                : "objective fallback: turned the target down / struggled → hold"
                            prevWasDown = false
                        }
                    case .rpe(let v):
                        let prev = prevRpe
                        eights = v == 8 ? eights + 1 : 0
                        func applyPct(_ deltaPts: Double) -> String {
                            guard let p = pct, let lo = bandLo, let hi = bandHi else { return "ok" }
                            let cand = ((p + deltaPts / 100) * 1000).rounded() / 1000
                            if cand > hi + 1e-9 { rungDelta += 1; pct = defPct(base + rungDelta); return "up-converted" }
                            if cand < lo - 1e-9 { rungDelta -= 1; pct = defPct(base + rungDelta); return "down-converted" }
                            pct = cand
                            return "ok"
                        }
                        if prevWasDown && v <= 3 {
                            let r = applyPct(2)
                            step = r == "up-converted" ? .up : (pct == nil ? .hold : .bump)
                            stepRule = "anti-yo-yo: first ride after a rung drop at RPE ≤3 — the rung is kept and %FTP rises instead of bouncing back up"
                            prevWasDown = false
                        } else if v >= 9 || (v >= 8 && prev == 5) {
                            rungDelta -= 1
                            let d = defPct(base + rungDelta)
                            pct = d == nil ? nil : (prev == 5 && bandHi != nil ? min(bandHi!, ((d! + 0.02) * 1000).rounded() / 1000) : d)
                            step = .down
                            stepRule = v >= 9 ? "RPE ≥9 once → down a rung immediately" : "5 → 8+ (slope +3 or steeper, level high) → down a rung, %FTP resets to the new rung's default +2"
                            prevWasDown = true
                        } else if v <= 2 {
                            rungDelta += 1
                            pct = defPct(base + rungDelta)
                            step = .up
                            stepRule = "RPE ≤2 once → up a rung immediately"
                            prevWasDown = false
                        } else if eights >= 3 {
                            if let p = pct, let lo = bandLo, p <= lo + 1e-9 {
                                rungDelta -= 1
                                pct = defPct(base + rungDelta)
                                step = .down
                                stepRule = "three straight 8s with %FTP already at the zone floor → down a rung"
                                prevWasDown = true
                            } else {
                                let r = applyPct(-4)
                                step = r == "down-converted" ? .down : .hold
                                stepRule = r == "down-converted"
                                    ? "three straight 8s: %FTP −4 would cross the zone floor → down a rung instead (bound rule)"
                                    : "three straight 8s → %FTP −4, rung held"
                                prevWasDown = r == "down-converted"
                            }
                        } else if let prev, prev == 7 && v <= 4 {
                            rungDelta += 1
                            let d = defPct(base + rungDelta)
                            pct = d == nil || bandLo == nil ? d : max(bandLo!, ((d! - 0.02) * 1000).rounded() / 1000)
                            step = .up
                            stepRule = "7 → ≤4 (steep falling slope, level now low) → up a rung, %FTP resets to the new rung's default −2"
                            prevWasDown = false
                        } else if let prev, prev <= 5 && v <= 5 {
                            rungDelta += 1
                            pct = defPct(base + rungDelta)
                            step = .up
                            stepRule = "two rides ≤5 in the same rung → up a rung (owned: the repeatability bar)"
                            prevWasDown = false
                        } else if prev == 7 && v == 5 {
                            let r = applyPct(2)
                            step = r == "up-converted" ? .up : (pct == nil ? .hold : .bump)
                            stepRule = r == "up-converted"
                                ? "7 → 5: %FTP +2 would cross the zone ceiling → up a rung instead (bound rule)"
                                : "7 → 5 (slope −2) → hold the rung, %FTP +2"
                            prevWasDown = false
                        } else if prev == 5 && v == 7 {
                            let r = applyPct(-2)
                            step = r == "down-converted" ? .down : .hold
                            stepRule = r == "down-converted"
                                ? "5 → 7: %FTP −2 would cross the zone floor → down a rung instead (bound rule)"
                                : "5 → 7 (slope +2) → hold the rung, %FTP −2"
                            prevWasDown = r == "down-converted"
                        } else if let prev, (prev == 6 && v == 7) || (prev == 7 && v == 6) {
                            step = .hold
                            stepRule = "bouncing 6 ↔ 7 (slope oscillating around hard) → hold"
                            prevWasDown = false
                        } else if prev == 8 && v == 8 {
                            step = .hold
                            stepRule = "two 8s → hold the rung — a third straight 8 moves the %FTP, and the plan-adaptation layer answers persistent 8s with an easier session or rest"
                            prevWasDown = false
                        } else if prev == 7 && v == 7 {
                            step = .hold
                            stepRule = "7 flat (slope 0, level hard) → hold"
                            prevWasDown = false
                        } else {
                            step = .hold
                            stepRule = "not covered by the table → hold"
                            prevWasDown = false
                        }
                        prevRpe = v
                    }
                    decision = step
                    rule = stepRule
                    lastSnap = snap
                    lastStepUpward = step == .up || step == .bump
                }
                return ReplayOut(rungDelta: rungDelta, pct: pct, decision: decision, rule: rule, eights: eights, lastSnap: lastSnap, lastStepUpward: lastStepUpward)
            }

            let sigEntries = byRung[cur] ?? []
            var seedPrevDown = false
            if cur + 1 <= best {
                let above = byRung[cur + 1] ?? []
                let curFirst = sigEntries.first?.ride.performedDate ?? .distantFuture
                let aboveLast = above.last?.ride.performedDate ?? .distantPast
                if !above.isEmpty && aboveLast < curFirst {
                    seedPrevDown = replay(base: cur + 1, entries: above, seedPrevDown: false).decision == .down
                }
            }
            let rep = best < 0 ? nil : replay(base: cur, entries: sigEntries, seedPrevDown: seedPrevDown)
            var rungDelta = rep?.rungDelta ?? 0
            var pct: Double? = rep?.pct
            var decision: CyclingDecision = best < 0 ? .seed : rep!.decision
            var rule = best < 0 ? "no demonstrated rung yet — the experience seed serves the entry rung" : rep!.rule
            let eights = rep?.eights ?? 0
            let lastTwoSigs = sigEntries.suffix(2).map(\.sig)
            let lastSignals = lastTwoSigs.map { sg -> String in
                switch sg { case .rpe(let v): return "rpe:\(v)"; case .objective(let v): return "objective:\(v.rawValue)" }
            }
            let signalSource: String = lastTwoSigs.isEmpty ? "none"
                : lastTwoSigs.allSatisfy { if case .rpe = $0 { return true } else { return false } } ? "rpe"
                : lastTwoSigs.allSatisfy { if case .objective = $0 { return true } else { return false } } ? "objective" : "mixed"
            let rpeSeq = sigEntries.compactMap { entry -> Int? in
                if case .rpe(let v) = entry.sig { return v } else { return nil }
            }
            let lastRpes = Array(rpeSeq.suffix(3))
            let level = rpeSeq.last
            let slope = rpeSeq.count >= 2 ? rpeSeq[rpeSeq.count - 1] - rpeSeq[rpeSeq.count - 2] : nil
            let inflection = rpeSeq.count >= 3
                ? (rpeSeq[rpeSeq.count - 1] - rpeSeq[rpeSeq.count - 2]) - (rpeSeq[rpeSeq.count - 2] - rpeSeq[rpeSeq.count - 3])
                : nil
            let trend: String? = slope == nil ? nil : slope! < 0 ? "falling" : slope! > 0 ? "rising" : "flat"
            let ownedSessions = rpeSeq.filter { $0 <= ownedRpeMax }.count
            let owned = rpeSeq.count >= 2 && rpeSeq.suffix(2).allSatisfy { $0 <= ownedRpeMax }
            let sessionsAtRung = countsByRung[cur] ?? 0

            // The form gate governs the FINAL upward move: when it is
            // closed, the last step is rewound and the hold says why.
            // Decreases are never blocked, and historical steps stand.
            var gated = false
            if let rep, rep.lastStepUpward, !formOk, let snap = rep.lastSnap {
                rungDelta = snap.rungDelta
                pct = snap.pct
                decision = .hold
                gated = true
                rule = "form gate closed — the move the RPE table earned is held: \(rule)"
            }
            let nextRung = best < 0 ? seedRung : clampRung(cur + rungDelta)
            let nextDef = defPct(nextRung)
            let nextPct: Double? = best < 0 ? nextDef : pct == nil ? nil : (pct! * 100).rounded() / 100
            let pctAdj = (nextPct != nil && nextDef != nil) ? ((nextPct! - nextDef!) * 100).rounded() / 100 : 0
            let currentPct: Double? = best < 0 ? nil : rungDelta == 0 ? nextPct : defPct(cur)
            let atFloor = bandLo != nil && nextPct != nil && nextPct! <= bandLo! + 1e-9

            var holdReason: String? = nil
            var holdUnlock: String? = nil
            var holdCode: String? = nil
            if best >= 0 && decision == .hold {
                let latestSig = sigEntries.last?.sig
                if gated {
                    holdCode = "form-gate"
                    holdReason = "form is below the push floor or ACWR is over 1.3, so upward moves wait"
                    holdUnlock = "an easier week brings form back to the floor — the earned move lands then, no new evidence needed"
                } else if sigEntries.isEmpty || (latestSig != nil && { if case .objective = latestSig! { return true } else { return false } }()) {
                    holdCode = "missing-rpe"
                    holdReason = sigEntries.isEmpty
                        ? "rides at this rung carry no RPE yet — completion alone cannot move a rung"
                        : "the latest ride at this rung was completed on target with no RPE logged"
                    holdUnlock = "log an RPE on the next ride in this zone — only an RPE can move the rung up or bump the %FTP"
                } else if sessionsAtRung >= 3 {
                    holdCode = "stuck"
                    holdReason = "\(sessionsAtRung) sessions at this rung with no move — the recent RPE pattern (\(rpeSeq.suffix(3).map(String.init).joined(separator: ", "))) is one the table holds on"
                    holdUnlock = (level ?? 0) >= 8
                        ? "the plan-adaptation layer answers persistent 8s with an easier session or a rest day; the rung itself moves when a ride lands under 8"
                        : "a ride at RPE 5 or under starts the move up; a ride at 8+ starts the move down"
                } else {
                    holdCode = "table"
                    holdReason = rule
                    holdUnlock = "the next ride in this zone re-reads the table with its RPE"
                }
            }

            // Anti-stuck smallest safe move: a rung that has not moved
            // in 3+ sessions on a low, non-rising trend with the gate
            // open takes the smallest safe step — a %FTP bump.
            if best >= 0 && decision == .hold && holdCode == "stuck" && formOk
                && level != nil && level! <= 6 && (slope ?? 0) <= 0
                && pct != nil && bandLo != nil && bandHi != nil {
                let cand = ((pct! + bumpPct) * 100).rounded() / 100
                if cand <= bandHi! + 1e-9 {
                    out[zone] = CyclingChainState(
                        zone: zone, demonstratedRung: best, demonstratedLabel: chain[best].label,
                        owned: owned, ownedSessions: ownedSessions, lastRpes: lastRpes, lastSignals: lastSignals,
                        signalSource: signalSource, trend: trend, decision: .bump, pctAdj: bumpPct, nextPct: cand,
                        formOk: formOk, nextRung: cur, nextLabel: chain[cur].label,
                        seedRung: seedRung, seedLabel: chain[seedRung].label,
                        level: level, slope: slope, inflection: inflection, currentPct: cand,
                        sessionsAtRung: sessionsAtRung, consecutiveEights: eights,
                        atFloor: bandLo != nil && cand <= bandLo! + 1e-9,
                        rule: "\(rule) · anti-stuck: no move in \(sessionsAtRung) sessions on a low, non-rising trend — smallest safe move, %FTP +2",
                        holdReason: nil, holdUnlock: nil, holdCode: nil)
                    continue
                }
            }

            out[zone] = CyclingChainState(
                zone: zone, demonstratedRung: best,
                demonstratedLabel: best >= 0 ? chain[best].label : nil,
                owned: owned, ownedSessions: ownedSessions, lastRpes: lastRpes, lastSignals: lastSignals,
                signalSource: signalSource, trend: trend, decision: decision, pctAdj: pctAdj, nextPct: nextPct,
                formOk: formOk, nextRung: nextRung,
                nextLabel: chain[nextRung].label,
                seedRung: seedRung, seedLabel: chain[seedRung].label,
                level: level, slope: slope, inflection: inflection, currentPct: currentPct,
                sessionsAtRung: sessionsAtRung, consecutiveEights: eights, atFloor: atFloor,
                rule: rule, holdReason: holdReason, holdUnlock: holdUnlock, holdCode: holdCode)
        }
        return out
    }

    // MARK: - Strength chain state (getStrengthChains equivalent)

    public struct StrengthChainState: Sendable {
        public let chain: String
        public let demonstratedRung: Int
        public let demonstratedExercise: String?
        public let nextExercise: String?
        public let seedRung: Int
    }

    /// Per-chain demonstrated rung from logged history, plus the next
    /// exercise the planner may serve (the rung above, only once the
    /// current rung is owned twice in a row — see ladderAllows).
    public static func strengthChainStates(
        history: [String: ExerciseHistory],
        tier: ExperienceTier = .new
    ) -> [StrengthChainState] {
        let chains = Set(chainOfExercise.values.map(\.chain))
        return chains.sorted().map { chain in
            let inChain = chainOfExercise.filter { $0.value.chain == chain }
            let demonstrated = inChain.filter { history[$0.key] != nil }.map(\.value.rung).max() ?? -1
            let demonstratedExercise = demonstrated >= 0
                ? inChain.first { $0.value.rung == demonstrated }?.key : nil
            let nextExercise: String? = {
                guard demonstrated >= 0, let current = demonstratedExercise else { return nil }
                return nextRung[current]
            }()
            return StrengthChainState(
                chain: chain, demonstratedRung: demonstrated,
                demonstratedExercise: demonstratedExercise, nextExercise: nextExercise,
                seedRung: seedRungForChain(chain, tier: tier))
        }
    }

    // MARK: - Per-ride chain signals (Debug)

    public struct RideChainSignal: Sendable {
        public let rideId: UUID
        public let date: Date
        public let title: String
        public let source: String // power / title / unstructured / none
        public let zone: CyclingZone?
        public let rung: Int
        public let rungLabel: String?
        public let effect: String // fed / held / no-signal
        public let note: String
    }

    /// Every recent ride with the zone/rung it demonstrated, where
    /// that read came from, whether it fed the chain, held it, or
    /// gave no signal at all, and why. Unstructured rides carry
    /// their inference reason verbatim.
    public static func rideChainSignals(
        rides: [(id: UUID, date: Date, title: String, durationMin: Int, rpe: Int?, objVerdict: ObjectiveVerdict?, chainZone: CyclingZone?, chainRung: Int?, chainSource: String?, chainNote: String?)],
        limit: Int = 24
    ) -> [RideChainSignal] {
        let sorted = rides.sorted { $0.date > $1.date }.prefix(limit)
        return sorted.map { r in
            if r.chainSource == "unstructured" {
                return RideChainSignal(rideId: r.id, date: r.date, title: r.title, source: "unstructured", zone: nil, rung: -1, rungLabel: nil, effect: "no-signal", note: r.chainNote ?? "unstructured — no chain signal; counts for load and fatigue only")
            }
            var zone: CyclingZone? = nil
            var rung = -1
            var source = "none"
            if r.chainSource == "power", let cz = r.chainZone {
                zone = cz
                rung = r.chainRung ?? -1
                source = "power"
            } else {
                for z in [CyclingZone.sweetspot, .threshold, .vo2max, .tempo] {
                    let idx = rungForRideTitle(zone: z, title: r.title)
                    if idx >= 0 { zone = z; rung = idx; source = "title"; break }
                }
                if zone == nil && r.durationMin >= 45 {
                    zone = .endurance
                    rung = enduranceRungForDuration(r.durationMin)
                }
            }
            let chain = zone.flatMap { cyclingChains[$0] }
            let rungLabel = (chain != nil && rung >= 0) ? chain![rung].label : nil
            var effect = "no-signal"
            var note = r.chainNote ?? ""
            if let zone, rung >= 0 {
                if let rpe = r.rpe {
                    effect = "fed"
                    if note.isEmpty { note = "RPE \(rpe) logged at \(rungLabel ?? "") — feeds the RPE decision table for \(zone.label)" }
                } else if let v = r.objVerdict {
                    effect = v == .bailed ? "fed" : "held"
                    if note.isEmpty {
                        note = "objective verdict “\(v.rawValue)” at \(rungLabel ?? "") — a demonstration; \(v == .bailed ? "a bail steps the chain down" : "completion holds the rung, only an RPE can move it")"
                    }
                }
            }
            return RideChainSignal(rideId: r.id, date: r.date, title: r.title, source: source, zone: zone, rung: rung, rungLabel: rungLabel, effect: effect, note: note)
        }
    }

    // MARK: - Plan-adaptation layer: two inputs, side by side
    //
    // On top of the chain: 2 straight RPE 8s in a quality chain → the
    // next quality session adapts to easier; 3 straight 8s, or an 8 at
    // rung 1 with %FTP at the zone floor → a rest day is suggested
    // instead. INDEPENDENTLY, load/fatigue fires the same layer: form
    // below its floor, ACWR over the trigger, readiness Poor/Low, or
    // hard-day stacking → easier; form below the floor 2 days running,
    // or below the floor with ACWR also over → rest. Either input
    // firing is enough; both at the same level = both inputs agree.

    public enum AdaptationLevel: String, Sendable {
        case none, easier, rest
    }

    public struct ProgressionSignals: Sendable {
        public let rpeLevel: AdaptationLevel
        public let rpeDetail: String
        public let consecutiveEights: Int
        public let rpeZoneLabel: String?
        public let loadLevel: AdaptationLevel
        public let loadDetail: String
        public let loadReasons: [String]
        public let level: AdaptationLevel
        public let triggeredBy: String // rpe / load / both / none
        public let bothAgree: Bool
        /// A missing-RPE hold triggers the RPE ask, not a silent freeze.
        public let rpeAsk: Bool

        public var summary: String {
            "RPE signal: \(rpeLevel.rawValue) — \(rpeDetail) · Load/fatigue: \(loadLevel.rawValue) — \(loadDetail) · combined: \(level.rawValue) (triggered by \(triggeredBy)\(bothAgree ? " — both inputs agree" : ""))"
        }
    }

    public static func progressionSignals(
        chainStates: [CyclingZone: CyclingChainState],
        formTSB: Double?, formFloor: Double, formBelowFloorDays: Int,
        acwr: Double?, acwrTrigger: Double,
        readinessBand: ReadinessBand?,
        stackingHard: Bool,
        anyMissingRpeHold: Bool
    ) -> ProgressionSignals {
        // RPE input: the worst quality chain (sweet spot / threshold /
        // VO2max) by consecutive 8s.
        var rpeLevel: AdaptationLevel = .none
        var rpeDetail = "no persistent 8s in any quality chain"
        var eights = 0
        var zoneLabel: String? = nil
        for zone in [CyclingZone.sweetspot, .threshold, .vo2max] {
            guard let st = chainStates[zone] else { continue }
            let atBottom = st.demonstratedRung <= 0 && st.atFloor
            if st.consecutiveEights >= 3 || (st.consecutiveEights >= 1 && atBottom) {
                rpeLevel = .rest
                eights = st.consecutiveEights
                zoneLabel = zone.label
                rpeDetail = st.consecutiveEights >= 3
                    ? "\(st.consecutiveEights) straight RPE 8s in \(zone.label)"
                    : "RPE 8 at the bottom of the \(zone.label) ladder (rung 1, %FTP at the zone floor)"
                break
            }
            if st.consecutiveEights >= 2 && rpeLevel == .none {
                rpeLevel = .easier
                eights = st.consecutiveEights
                zoneLabel = zone.label
                rpeDetail = "2 straight RPE 8s in \(zone.label)"
            }
        }
        // Load/fatigue input.
        var loadReasons: [String] = []
        if let tsb = formTSB, tsb < formFloor { loadReasons.append("form \(Int(tsb)) below floor \(Int(formFloor))") }
        if let acwr, acwr > acwrTrigger { loadReasons.append("ACWR \(String(format: "%.2f", acwr)) over \(acwrTrigger)") }
        if let band = readinessBand, band == .poor || band == .low { loadReasons.append("readiness \(band.rawValue)") }
        if stackingHard { loadReasons.append("hard-day stacking") }
        var loadLevel: AdaptationLevel = .none
        var loadDetail = "steady — form, ACWR and readiness inside their lines"
        if !loadReasons.isEmpty {
            loadLevel = .easier
            loadDetail = loadReasons.joined(separator: " · ")
        }
        let restByLoad = (formBelowFloorDays >= 2 && (formTSB ?? 0) < formFloor)
            || ((formTSB ?? 0) < formFloor && (acwr ?? 0) > acwrTrigger)
        if restByLoad {
            loadLevel = .rest
            loadDetail = formBelowFloorDays >= 2
                ? "form below the floor 2 days running"
                : "form below the floor with ACWR also over the trigger"
        }
        let level: AdaptationLevel
        let triggeredBy: String
        let bothAgree: Bool
        switch (rpeLevel, loadLevel) {
        case (.none, .none):
            level = .none; triggeredBy = "none"; bothAgree = false
        case (.rest, _), (_, .rest):
            level = .rest
            triggeredBy = (rpeLevel == .rest && loadLevel == .rest) ? "both" : (rpeLevel == .rest ? "rpe" : "load")
            bothAgree = rpeLevel == .rest && loadLevel == .rest
        case (.easier, .easier):
            level = .easier; triggeredBy = "both"; bothAgree = true
        case (.easier, .none):
            level = .easier; triggeredBy = "rpe"; bothAgree = false
        case (.none, .easier):
            level = .easier; triggeredBy = "load"; bothAgree = false
        }
        return ProgressionSignals(
            rpeLevel: rpeLevel, rpeDetail: rpeDetail, consecutiveEights: eights, rpeZoneLabel: zoneLabel,
            loadLevel: loadLevel, loadDetail: loadDetail, loadReasons: loadReasons,
            level: level, triggeredBy: triggeredBy, bothAgree: bothAgree,
            rpeAsk: anyMissingRpeHold)
    }

    // MARK: - Owed quality work (make-up rule)
    //
    // A skipped planned quality session that an unstructured ride
    // replaced does NOT count as a miss or a failed session. The
    // missed quality work stays owed — the NEXT quality ride adapts
    // to cover it (same-week slot or slight extension if form and
    // budget allow), never by stacking two hard days to catch up.

    public struct OwedQuality: Sendable {
        public let zone: CyclingZone
        public let rungLabel: String
        public let owedDate: Date
        public let replacedByUnstructured: Bool
    }

    /// Carries owed quality work to the next quality slot: returns the
    /// adapted next rung (same rung, or one rung up when the owed work
    /// is the same zone and form/budget allow) — never a second hard
    /// day stacked next to the owed one.
    public static func carryOwedQuality(
        owed: OwedQuality?,
        nextState: CyclingChainState,
        formOk: Bool,
        budgetAllows: Bool
    ) -> (rung: Int, pct: Double?, note: String?) {
        guard let owed else {
            return (nextState.nextRung, nextState.nextPct, nil)
        }
        guard owed.zone == nextState.zone, formOk, budgetAllows else {
            return (nextState.nextRung, nextState.nextPct,
                    "Quality work from \(owed.owedDate.formatted(date: .abbreviated, time: .omitted)) stays owed — form or budget doesn't allow covering it this slot.")
        }
        return (nextState.nextRung, nextState.nextPct,
                "Covers the owed \(owed.rungLabel) work from \(owed.owedDate.formatted(date: .abbreviated, time: .omitted)) — same quality slot, no extra hard day stacked.")
    }
}
