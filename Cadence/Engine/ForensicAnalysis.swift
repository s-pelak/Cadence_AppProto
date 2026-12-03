import Foundation

// MARK: - ForensicAnalysis (Montis (c) — forensic session analysis)
//
// "All the stats and data" for one session, in the Activity History
// detail view (and the training-log session detail). This REPLACES
// prose as the session analysis: the numbers live here now. The Coach
// Today card is UNTOUCHED: its paragraph stays 2–3 short number-free
// sentences.
//
// For rides WITH a stored .fit, everything is computed from the same
// .fit record stream — never from Apple Health or intervals.icu
// aggregates, which are never substituted. For rides WITHOUT a stored
// .fit, the view says so plainly and shows the stored summary only.
//
// Mean-max powers: rolling means over the stream with meter spikes
// (> 2000 W, the zone calc's rule) removed; a duration the stream is
// too short for comes back null, never invented.
// Decoupling (Pw:HR): ONLY under the app's steady method — the same
// banding as computeHrDrift (reference power = this ride's NP;
// seconds within ±12 W of NP, HR 100–215 sane, power ≤ 1600; ≥ 45
// matched seconds in EACH half; stream ≥ 600 s). Pw:HR per half =
// average power ÷ average HR over the matched seconds. Anything less
// and it says plainly what was missing instead of forcing a number.
// Efficiency factor: NP ÷ average HR. Work (kJ) + TSS from the same
// rideTss/workKj computation as the ride detail — no new load model.

public struct MeanMaxPower: Sendable {
    public let durationSec: Int
    public let watts: Int?
}

public struct DecouplingRead: Sendable {
    public let qualifies: Bool
    public let firstPwHr: Double?
    public let secondPwHr: Double?
    public let changePct: Double?
    public let reason: String
}

public struct ForensicRideAnalysis: Sendable {
    public let meanMax: [MeanMaxPower]
    public let decoupling: DecouplingRead
    public let efficiencyFactor: Double?
    public let workKj: Int?
    public let tss: Int?
    public let hasPowerStream: Bool
}

public enum ForensicAnalysis {

    /// Durations the forensic view reports, in seconds:
    /// 5s / 1m / 5m / 10m / 20m / 60m.
    public static let meanMaxDurations = [5, 60, 300, 600, 1200, 3600]

    /// Best mean-max powers from one power stream (watts per second,
    /// 1 Hz). Spikes > 2000 W are removed before the rolling means.
    public static func meanMax(power: [Double]) -> [MeanMaxPower] {
        let clean = power.filter { $0 <= 2000 }
        guard !clean.isEmpty else {
            return meanMaxDurations.map { MeanMaxPower(durationSec: $0, watts: nil) }
        }
        var prefix = [Double](repeating: 0, count: clean.count + 1)
        for i in clean.indices { prefix[i + 1] = prefix[i] + clean[i] }
        return meanMaxDurations.map { d in
            guard clean.count >= d else { return MeanMaxPower(durationSec: d, watts: nil) }
            var best = 0.0
            for i in 0...(clean.count - d) {
                let m = (prefix[i + d] - prefix[i]) / Double(d)
                if m > best { best = m }
            }
            return MeanMaxPower(durationSec: d, watts: best > 0 ? Int(best.rounded()) : nil)
        }
    }

    /// Cardiac drift at a fixed power, from one ride's record stream:
    /// splits the records in half by time and averages heart rate over
    /// the seconds ridden within ±12 W of the reference power in each
    /// half. Nulls when either half has under 45 matched seconds —
    /// drift is never estimated from ride averages.
    public static func hrDrift(power: [Double], hr: [Double], refPowerW: Double) -> (firstHr: Int?, secondHr: Int?, driftBpm: Int?, matchedSec: Int) {
        let n = power.count
        guard n >= 600 else { return (nil, nil, nil, 0) }
        let half = n / 2
        func avgNear(from: Int, to: Int) -> (avg: Int?, count: Int) {
            var sum = 0
            var count = 0
            for i in from..<to {
                let p = power[i]
                let h = hr.indices.contains(i) ? hr[i] : 0
                if h >= 100 && h <= 215 && p <= 1600 && abs(p - refPowerW) <= 12 {
                    sum += Int(h)
                    count += 1
                }
            }
            return (count >= 45 ? Int((Double(sum) / Double(count)).rounded()) : nil, count)
        }
        let first = avgNear(from: 0, to: half)
        let second = avgNear(from: half, to: n)
        guard let f = first.avg, let s = second.avg else {
            return (nil, nil, nil, first.count + second.count)
        }
        return (f, s, s - f, first.count + second.count)
    }

    /// Aerobic decoupling (Pw:HR), first half vs second half, ONLY
    /// when the ride qualifies as steady under the app's method.
    /// Reference power is the ride's NP.
    public static func decoupling(power: [Double], hr: [Double], npW: Double?) -> DecouplingRead {
        let empty = { (reason: String) in
            DecouplingRead(qualifies: false, firstPwHr: nil, secondPwHr: nil, changePct: nil, reason: reason)
        }
        guard let npW else {
            return empty("Not steady enough for a decoupling read — no normalised power from the record stream.")
        }
        let n = power.count
        guard n >= 600 else {
            return empty("Not steady enough for a decoupling read — the record stream is \(n) s; the steady method needs at least 600 s.")
        }
        let half = n / 2
        func pwHrNear(from: Int, to: Int) -> (pwHr: Double?, count: Int) {
            var pSum = 0.0
            var hSum = 0.0
            var count = 0
            for i in from..<to {
                let p = power[i]
                let h = hr.indices.contains(i) ? hr[i] : 0
                if h >= 100 && h <= 215 && p <= 1600 && abs(p - npW) <= 12 {
                    pSum += p
                    hSum += h
                    count += 1
                }
            }
            guard count >= 45 else { return (nil, count) }
            let pwHr = ((pSum / Double(count)) / (hSum / Double(count)) * 100).rounded() / 100
            return (pwHr, count)
        }
        let first = pwHrNear(from: 0, to: half)
        let second = pwHrNear(from: half, to: n)
        if let f = first.pwHr, let s = second.pwHr {
            let change = f > 0 ? ((s - f) / f * 1000).rounded() / 10 : nil
            return DecouplingRead(qualifies: true, firstPwHr: f, secondPwHr: s, changePct: change, reason: "")
        }
        let missing: String
        if first.pwHr == nil && second.pwHr == nil {
            missing = "only \(first.count) matched seconds in the first half and \(second.count) in the second (45 needed in each, within ±12 W of NP \(Int(npW)) W)"
        } else if first.pwHr == nil {
            missing = "only \(first.count) matched seconds in the first half (45 needed, within ±12 W of NP \(Int(npW)) W)"
        } else {
            missing = "only \(second.count) matched seconds in the second half (45 needed, within ±12 W of NP \(Int(npW)) W)"
        }
        return empty("Not steady enough for a decoupling read — \(missing).")
    }

    /// Full forensic analysis from a parsed .fit result. Power/HR
    /// streams come from the samples; a sample with no power is
    /// treated as 0 W for the stream (a coasting second), matching
    /// the web stream handling. TSS is nil when no FTP is supplied —
    /// never computed from a guessed FTP.
    public static func analyzeRide(_ parsed: FitParseResult, ftpWatts: Int?) -> ForensicRideAnalysis {
        let power = parsed.samples.map { Double($0.powerWatts ?? 0) }
        let hr = parsed.samples.map { Double($0.heartRateBpm ?? 0) }
        let hasPower = power.contains { $0 > 0 }
        let np = parsed.normalizedPowerWatts.map(Double.init)
        let avgHr = parsed.avgHeartRateBpm.map(Double.init)
        let efficiency = (np != nil && avgHr != nil && avgHr! > 0)
            ? ((np! / avgHr!) * 100).rounded() / 100 : nil
        let workKj: Int? = parsed.avgPowerWatts.map { avg in
            Int(((Double(avg) * Double(parsed.durationSec ?? 0)) / 1000).rounded())
        }
        let tss: Int? = {
            guard let ftpWatts, ftpWatts > 0, let np, let dur = parsed.durationSec else { return nil }
            let intensity = np / Double(ftpWatts)
            return Int(((Double(dur) / 3600) * intensity * intensity * 100).rounded())
        }()
        return ForensicRideAnalysis(
            meanMax: meanMax(power: power),
            decoupling: decoupling(power: power, hr: hr, npW: np),
            efficiencyFactor: efficiency,
            workKj: workKj,
            tss: tss,
            hasPowerStream: hasPower)
    }

    /// Mean-max label for a duration, e.g. "5 s", "1 min", "60 min".
    public static func durationLabel(_ seconds: Int) -> String {
        switch seconds {
        case 5: return "5 s"
        case 60: return "1 min"
        case 300: return "5 min"
        case 600: return "10 min"
        case 1200: return "20 min"
        case 3600: return "60 min"
        default: return "\(seconds) s"
        }
    }
}

// MARK: - Strength forensic detail
//
// For strength sessions the forensic view is the logged workout as it
// stands — per-exercise sets/reps/weights as logged (per-side where
// logged), volume, top weight, RPE, and the per-exercise record
// direction for each exercise (up/down/hold + the named next weight
// or next exercise from the record). No new prose paragraph; the
// numbers are the analysis. A record whose lastSessionId is not this
// session is labelled as from an earlier session — never claimed as
// a move from this session unless the ids match.

public struct StrengthForensicRow: Sendable {
    public let exercise: String
    /// Sets as logged: (reps, seconds, weightKg, perSide, completed).
    public let sets: [(reps: Int?, seconds: Int?, weightKg: Double?, perSide: Bool, completed: Bool)]
    public let volumeKg: Double
    public let topWeightKg: Double?
    public let recordDirection: String?
    public let recordNextWeightKg: Double?
    public let recordNextExercise: String?
    public let recordIsFromThisSession: Bool
    public let recordNote: String?
}
