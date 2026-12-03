import Foundation

// MARK: - FormCalculator
//
// Coggan Performance Manager (PMC) + Foster session-RPE load model.
//
// CTL (fitness): 42-day exponentially weighted average of daily load.
// ATL (fatigue): 7-day exponentially weighted average of daily load.
// TSB (form) = CTL_yesterday − ATL_yesterday, shown in TSS points,
// never as a %.
//
//   CTL_today = CTL_yesterday + (TSS_today − CTL_yesterday) × (1 − exp(−1/42))
//   ATL_today = ATL_yesterday + (TSS_today − ATL_yesterday) × (1 − exp(−1/7))
//
// TSS for a ride with power: TSS = (durationSec × NP × IF) / (FTP × 3600) × 100,
// where IF = NP / FTP. Rides without power get their load from
// session-RPE (Foster): load = RPE × minutes. Strength load is
// cost-derived — sets × reps × weight, per-side doubled, ÷ the
// cost divisor (82.7) — whenever a cost exists, and falls back to
// the session-RPE estimate only when it doesn't. The cost-derived
// path is the single strength load model (StrengthVolume); this
// file never computes strength load on its own. TSS is not perfectly
// comparable across sports, and that conversion is stated wherever
// the number is shown.

public enum FormCalculator {

    /// Banister time constants, from the owner's tuning (Debug workbench)
    /// or the shipped defaults: τCTL 42 d, τATL 7 d.
    public static var ctlTimeConstantDays: Double { ModelTuning.load().effectiveCtlTauDays }
    public static var atlTimeConstantDays: Double { ModelTuning.load().effectiveAtlTauDays }

    private static var ctlLambda: Double { 1 - exp(-1 / ctlTimeConstantDays) }
    private static var atlLambda: Double { 1 - exp(-1 / atlTimeConstantDays) }

    // MARK: TSS

    /// Training Stress Score from a power-based ride.
    /// Returns nil when any input is missing or invalid — never a
    /// fabricated load.
    public static func tss(durationSec: Double, normalizedPowerW: Double, ftpWatts: Double) -> Double? {
        guard durationSec > 0, normalizedPowerW > 0, ftpWatts > 0 else { return nil }
        let intensityFactor = normalizedPowerW / ftpWatts
        return (durationSec * normalizedPowerW * intensityFactor) / (ftpWatts * 3600) * 100
    }

    /// Foster session-RPE load: RPE × duration in minutes. Used for
    /// sessions without power (including strength sessions with no
    /// cost — the fallback in StrengthVolume.strengthSessionLoad).
    public static func sessionRPELoad(rpe: Int, minutes: Double) -> Double {
        max(0, Double(rpe)) * max(0, minutes)
    }

    /// Strength session load — the ONE strength load path, delegated
    /// to StrengthVolume: cost-derived when a cost exists (sets ×
    /// reps × weight, per-side doubled, ÷ 82.7), else the session-RPE
    /// estimate (RPE × minutes, 40-min default when no duration is
    /// stored). Never computed here.
    public static func strengthSessionLoad(costKg: Double?, rpe: Int?, durationMin: Double?) -> Double {
        StrengthVolume.strengthSessionLoad(durationMin: durationMin, rpe: rpe, costKg: costKg, divisor: ModelTuning.load().effectiveStrengthCostDivisor)
    }

    /// Whether a strength session's load is an estimate: true only
    /// when RPE is missing AND there is no cost. (A session with
    /// sets but no RPE still has a real cost-derived load.)
    public static func strengthLoadEstimated(costKg: Double?, rpe: Int?) -> Bool {
        StrengthVolume.loadEstimated(costKg: costKg, rpe: rpe)
    }

    // MARK: PMC

    public struct DailyForm: Sendable {
        public let date: Date
        public let ctl: Double
        public let atl: Double
        public let tsb: Double
        public let dailyLoad: Double
    }

    /// Runs the PMC over a chronologically sorted series of daily loads.
    /// Days with no training contribute 0 load (the decay still applies).
    /// The series is filled day-by-day between the first and last dates
    /// so gaps decay honestly instead of being skipped.
    public static func performanceManager(dailyLoads: [(date: Date, load: Double)]) -> [DailyForm] {
        guard !dailyLoads.isEmpty else { return [] }
        let calendar = Calendar.current
        let sorted = dailyLoads.sorted { $0.date < $1.date }
        let startDay = calendar.startOfDay(for: sorted.first!.date)
        let endDay = calendar.startOfDay(for: sorted.last!.date)

        var loadByDay: [Date: Double] = [:]
        for entry in sorted {
            let day = calendar.startOfDay(for: entry.date)
            loadByDay[day, default: 0] += entry.load
        }

        var results: [DailyForm] = []
        var ctl = 0.0
        var atl = 0.0
        var day = startDay
        while day <= endDay {
            let load = loadByDay[day] ?? 0
            // TSB uses yesterday's CTL/ATL (form is the balance going
            // into the day, not after today's load).
            let tsb = ctl - atl
            results.append(DailyForm(date: day, ctl: ctl, atl: atl, tsb: tsb, dailyLoad: load))
            ctl = ctl + (load - ctl) * ctlLambda
            atl = atl + (load - atl) * atlLambda
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return results
    }

    // MARK: Monotony, strain, ACWR (Foster / Gabbett)

    /// Monotony = mean daily load over 7 days / SD of daily load over
    /// 7 days. Nil when the SD is 0 or there are no loads (a perfectly
    /// flat week has no meaningful monotony — say so, don't invent one).
    public static func monotony(dailyLoads: [Double]) -> Double? {
        guard !dailyLoads.isEmpty else { return nil }
        let mean = dailyLoads.reduce(0, +) / Double(dailyLoads.count)
        let variance = dailyLoads.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(dailyLoads.count)
        let sd = variance.squareRoot()
        guard sd > 0 else { return nil }
        return mean / sd
    }

    /// Strain = total weekly load × monotony.
    public static func strain(weeklyLoad: Double, monotony: Double?) -> Double? {
        guard let monotony else { return nil }
        return weeklyLoad * monotony
    }

    /// Acute:chronic workload ratio = acute workload (last 7 days) /
    /// chronic workload (rolling average of the last 28 days, typically
    /// a 4-week average). Gabbett's sweet spot is 0.8–1.3; above it the
    /// model eases. No risk-band colouring is applied here — the
    /// thresholds for colour-coded risk bands were never specified.
    public static func acwr(acute7DayLoad: Double, chronic28DayAverageDailyLoad: Double) -> Double? {
        guard chronic28DayAverageDailyLoad > 0 else { return nil }
        return (acute7DayLoad / 7.0) / chronic28DayAverageDailyLoad
    }

    /// ACWR from a full daily-load series: acute = mean of the last 7
    /// days, chronic = mean of the last 28 days. Nil until 28 days of
    /// history exist — do not compute it on thin data.
    public static func acwr(dailyLoads: [Double]) -> Double? {
        guard dailyLoads.count >= 28 else { return nil }
        let acute = dailyLoads.suffix(7).reduce(0, +) / 7.0
        let chronic = dailyLoads.suffix(28).reduce(0, +) / 28.0
        guard chronic > 0 else { return nil }
        return acute / chronic
    }

    // MARK: Form bands (TSB, in TSS points)

    public enum FormBand: String, Sendable {
        case recharging = "Recharging / detraining"
        case fresh = "Fresh / optimal"
        case maintaining = "Maintaining / transition"
        case optimalTraining = "Optimal training"
        case overloading = "Overloading"
    }

    /// Form bands: +30 or more recharging/detraining; +5 to +29
    /// fresh/optimal; −10 to +4 maintaining/transition; −11 to −29
    /// optimal training; −30 or lower overloading.
    public static func formBand(tsb: Double) -> FormBand {
        switch tsb {
        case 30...: return .recharging
        case 5..<30: return .fresh
        case -10..<5: return .maintaining
        case -29..<(-10): return .optimalTraining
        default: return .overloading
        }
    }

    /// Outlier filtering (global rule): remove outliers from ALL
    /// trendlines and ranges before every chart/range/average/trend.
    /// Uses the 10th–90th band instead of raw min–max, so a spotty
    /// sensor or power-meter dropout cannot skew the app.
    public static func trimmedBand(_ values: [Double]) -> (low: Double, high: Double)? {
        guard values.count >= 5 else { return nil }
        let sorted = values.sorted()
        let lowIndex = Int(Double(sorted.count - 1) * 0.10)
        let highIndex = Int(Double(sorted.count - 1) * 0.90)
        return (sorted[lowIndex], sorted[highIndex])
    }
}
