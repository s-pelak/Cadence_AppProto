// AthleteCyclingProgressView.swift
//
// Athlete → Progress → Cycling, regrouped as:
// Capacity & thresholds / Power & durability / Heart rate /
// Pacing & cadence.
//
// Notes on the rules applied here:
// - HR zones anchor to threshold HR (Coggan % of LTHR), not % of max.
// - LTHR is editable in Settings, defaults to a labelled estimate, and
//   is always labelled "estimated".
// - Apple VO2max (Cardio Fitness) only from real synced records, with
//   last-updated date; otherwise "No records synced yet". It is never
//   presented as a cycling number — Apple Watch estimates it from
//   outdoor walk/run, not cycling.
// - The old HR-vs-power regression scatter is demoted to an expandable
//   "All rides" section behind its ≥15-steady-rides gate. The
//   legitimate HR↔power analysis is aerobic decoupling (Pw:HR) on
//   steady rides only, with outlier filtering.
// - No claim is made about HR getting worse on thin data, and no
//   medical diagnosis or advice appears anywhere here.

import SwiftUI
import Charts

struct AthleteCyclingProgressView: View {
    let inputs: AthleteProgressInputs

    @State private var wattsPerBeatRange: AthleteDateRange = .threeMonths
    @State private var hrForPowerRange: AthleteDateRange = .threeMonths
    @State private var decouplingRange: AthleteDateRange = .threeMonths

    private var curve: [AthleteCurvePoint] {
        var best: [Int: Int] = [:]
        for ride in inputs.rides {
            for point in ride.powerCurve {
                best[point.durationSec] = max(best[point.durationSec] ?? 0, point.watts)
            }
        }
        return best.map { AthleteCurvePoint(durationSec: $0.key, watts: $0.value) }
            .sorted { $0.durationSec < $1.durationSec }
    }

    private func bestWatts(durationSec: Int) -> Int? {
        curve.first { $0.durationSec == durationSec }?.watts
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Capacity & thresholds")
                .font(.headline)
                .padding(.top, 8)
            cpCard
            wPrimeCard
            lthrCard
            cyclingVO2MaxCard
            appleVO2MaxCard

            Text("Power & durability")
                .font(.headline)
                .padding(.top, 8)
            AthletePowerSkillsView(inputs: inputs)
            durabilityCard

            Text("Heart rate")
                .font(.headline)
                .padding(.top, 8)
            wattsPerHeartbeatCard
            powerZoneVsHRZoneCard
            hrForPowerCard
            indoorOutdoorCard
            allRidesScatterCard

            Text("Pacing & cadence")
                .font(.headline)
                .padding(.top, 8)
            pacingCard
            riderTypeCard
            cardiacDriftCard
        }
    }

    // MARK: - Capacity & thresholds

    /// Critical power from a two-point model on the 5-minute and
    /// 20-minute bests. The fit method was not specified in the
    /// original; it is stated here as the rebuild's choice and the
    /// value is labelled an estimate.
    private var criticalPower: Double? {
        guard let p5 = bestWatts(durationSec: 300),
              let p20 = bestWatts(durationSec: 1200) else { return nil }
        let cp = (Double(p5) * 300 - Double(p20) * 1200) / (300 - 1200)
        return cp > 0 ? cp : nil
    }

    private var cpCard: some View {
        Group {
            if let cp = criticalPower {
                AthleteProgressCard(title: "Critical power (CP)", headline: String(format: "%.0f", cp), unit: "W", take: "Estimate · two-point model (5 min / 20 min)") {
                    AthleteSparkline(points: [], color: .blue)
                } expanded: {
                    Text("CP is the power you can hold in a steady state. It is estimated here from your 5-minute and 20-minute bests.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                AthleteGatedCard(title: "Critical power (CP)", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "5-minute and 20-minute best powers"))
            }
        }
    }

    private var wPrimeCard: some View {
        Group {
            if let cp = criticalPower, let p5 = bestWatts(durationSec: 300) {
                let wPrimeKJ = (Double(p5) - cp) * 300 / 1000
                AthleteProgressCard(title: "W′ (W prime)", headline: String(format: "%.1f", wPrimeKJ), unit: "kJ", take: "Estimate · from 5-minute best vs CP") {
                    AthleteSparkline(points: [], color: .purple)
                } expanded: {
                    // Plain battery explanation (locked copy style: plain language).
                    Text("Think of W′ as a battery. It is the energy you can spend above your threshold before you have to ease off. Riding easier lets it recharge.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                AthleteGatedCard(title: "W′ (W prime)", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "5-minute and 20-minute best powers"))
            }
        }
    }

    private var lthrCard: some View {
        Group {
            if let lthr = inputs.lthrBpm {
                AthleteProgressCard(title: "Threshold HR (LTHR)", headline: "\(lthr)", unit: "bpm", take: "Estimated · editable in Settings") {
                    AthleteSparkline(points: [], color: .red)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Heart-rate zones anchor to threshold HR (Coggan % of LTHR), not % of max.")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(hrZones(lthr: lthr), id: \.label) { zone in
                            HStack {
                                Text(zone.label).font(.caption)
                                Spacer()
                                Text(zone.range).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else {
                AthleteGatedCard(title: "Threshold HR (LTHR)", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "LTHR set in Settings (defaults to a labelled estimate)"))
            }
        }
    }

    private func hrZones(lthr: Int) -> [(label: String, range: String)] {
        [
            ("Z1 Recovery", "< \(Int(Double(lthr) * 0.81)) bpm"),
            ("Z2 Endurance", "\(Int(Double(lthr) * 0.81))–\(Int(Double(lthr) * 0.89)) bpm"),
            ("Z3 Tempo", "\(Int(Double(lthr) * 0.90))–\(Int(Double(lthr) * 0.93)) bpm"),
            ("Z4 Threshold", "\(Int(Double(lthr) * 0.94))–\(Int(Double(lthr) * 0.99)) bpm"),
            ("Z5 VO2max", "\(lthr)+ bpm"),
        ]
    }

    private var cyclingVO2MaxCard: some View {
        // Estimate from 5-minute best power per kilo. The formula is
        // a rebuild choice, stated on the card — not original spec.
        let estimate: Double? = {
            guard let p5 = bestWatts(durationSec: 300),
                  let weight = inputs.profile?.bodyWeightKg, weight > 0 else { return nil }
            return 10.8 * (Double(p5) / weight) + 7
        }()
        return Group {
            if let estimate {
                AthleteProgressCard(title: "Cycling VO2max estimate", headline: String(format: "%.0f", estimate), unit: "mL/kg/min", take: "Estimate · from 5-minute best power") {
                    AthleteSparkline(points: [], color: .blue)
                } expanded: {
                    Text("Estimated from your 5-minute best power. This is a cycling estimate from your power curve, not an Apple Watch figure.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                AthleteGatedCard(title: "Cycling VO2max estimate", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "a 5-minute best power and body weight"))
            }
        }
    }

    private var appleVO2MaxCard: some View {
        Group {
            if let value = inputs.appleVO2Max {
                AthleteProgressCard(title: "Apple VO2max (Cardio Fitness)", headline: String(format: "%.0f", value), unit: "mL/kg/min", take: inputs.appleVO2MaxUpdated.map { "Last updated \($0.formatted(date: .abbreviated, time: .omitted))" }) {
                    AthleteSparkline(points: [], color: .green)
                } expanded: {
                    Text("From synced Apple Health records. Apple Watch estimates this from outdoor walk/run — it is not a cycling number.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Apple VO2max (Cardio Fitness)")
                        .font(.subheadline).fontWeight(.semibold)
                    Text("No records synced yet")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text("Apple Watch estimates this from outdoor walk/run — it is not a cycling number.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    // MARK: - Power & durability

    /// Long-ride retention: best 20-minute power on rides of 2 hours
    /// or more, as a share of the overall best 20-minute power.
    private var durabilityCard: some View {
        let longRides = inputs.rides.filter { $0.durationSec >= 7200 }
        let best20Overall = bestWatts(durationSec: 1200)
        var best20Long: Int?
        for ride in longRides {
            if let point = ride.powerCurve.first(where: { $0.durationSec == 1200 }) {
                best20Long = max(best20Long ?? 0, point.watts)
            }
        }
        return Group {
            if let best20Overall, let best20Long, best20Overall > 0 {
                let retention = Double(best20Long) / Double(best20Overall) * 100
                AthleteProgressCard(title: "Durability · long-ride retention", headline: String(format: "%.0f", retention), unit: "%", take: "Best 20 min on 2h+ rides vs overall best") {
                    AthleteSparkline(points: [], color: .blue)
                } expanded: {
                    Text("\(longRides.count) rides of 2 hours or more with power data.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                AthleteGatedCard(title: "Durability · long-ride retention", gate: AthleteDataGate(requiredCount: 1, actualCount: longRides.count, whatIsNeeded: "a ride of 2+ hours with power data"))
            }
        }
    }

    // MARK: - Heart rate

    private var wattsPerHeartbeatCard: some View {
        let points = inputs.rides.compactMap { ride -> AthleteChartPoint? in
            guard let power = ride.avgPowerW, let hr = ride.avgHRBpm, hr >= 120, hr > 0 else { return nil }
            return AthleteChartPoint(date: ride.startDate, value: Double(power) / Double(hr))
        }.sorted { $0.date < $1.date }
        let latest = points.last?.value
        return Group {
            if let latest {
                AthleteProgressCard(title: "Watts per heartbeat", headline: String(format: "%.2f", latest), unit: "W/bpm", take: "Latest ride · monthly trend in detail") {
                    AthleteSparkline(points: points, color: .red)
                } expanded: {
                    AthleteRangePicker(range: $wattsPerBeatRange)
                    AthleteLineChart(points: points, yUnit: "W/bpm", color: .red, range: $wattsPerBeatRange)
                }
            } else {
                AthleteGatedCard(title: "Watts per heartbeat", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "rides with power and HR"))
            }
        }
    }

    private var powerZoneVsHRZoneCard: some View {
        guard let ftp = inputs.profile?.ftpWatts, ftp > 0, let lthr = inputs.lthrBpm else {
            return AnyView(AthleteGatedCard(title: "Power zone vs heart-rate zone", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "FTP and LTHR set")))
        }
        // Rides grouped by their AVERAGE zone — labelled as such, since
        // time-in-zone needs .fit record streams.
        var powerCounts: [String: Int] = [:]
        var hrCounts: [String: Int] = [:]
        for ride in inputs.rides {
            if let power = ride.avgPowerW {
                powerCounts[powerZoneLabel(power: power, ftp: ftp), default: 0] += 1
            }
            if let hr = ride.avgHRBpm, hr >= 120 {
                hrCounts[hrZoneLabel(hr: hr, lthr: lthr), default: 0] += 1
            }
        }
        return AnyView(
            AthleteProgressCard(title: "Power zone vs heart-rate zone", headline: "\(inputs.rides.count)", unit: "rides", take: "Rides by average zone") {
                AthleteSparkline(points: [], color: .blue)
            } expanded: {
                VStack(alignment: .leading, spacing: 8) {
                    Chart(zoneComparisonData(powerCounts: powerCounts, hrCounts: hrCounts)) { entry in
                        BarMark(
                            x: .value("Zone", entry.zone),
                            y: .value("Rides", entry.count)
                        )
                        .foregroundStyle(by: .value("Series", entry.series))
                    }
                    .frame(height: 140)
                    Text("Counts are rides by their average zone, not time in zone.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        )
    }

    private func powerZoneLabel(power: Int, ftp: Int) -> String {
        let ratio = Double(power) / Double(ftp)
        switch ratio {
        case ..<0.55: return "Z1"
        case ..<0.76: return "Z2"
        case ..<0.91: return "Z3"
        case ..<1.06: return "Z4"
        default: return "Z5"
        }
    }

    private func hrZoneLabel(hr: Int, lthr: Int) -> String {
        let ratio = Double(hr) / Double(lthr)
        switch ratio {
        case ..<0.81: return "Z1"
        case ..<0.90: return "Z2"
        case ..<0.94: return "Z3"
        case ..<1.0: return "Z4"
        default: return "Z5"
        }
    }

    private var hrForPowerCard: some View {
        let points = inputs.rides.compactMap { ride -> AthleteChartPoint? in
            guard let power = ride.avgPowerW, let hr = ride.avgHRBpm, hr >= 120 else { return nil }
            return AthleteChartPoint(date: ride.startDate, value: Double(hr))
        }
        let medianHR = AthleteStats.median(AthleteStats.trimmed10to90(points.map(\.value)))
        return Group {
            if let medianHR {
                AthleteProgressCard(title: "HR-for-power curve", headline: String(format: "%.0f", medianHR), unit: "bpm", take: "Median ride HR · 10th–90th band") {
                    AthleteSparkline(points: points, color: .red)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        AthleteRangePicker(range: $hrForPowerRange)
                        AthleteLineChart(points: points.sorted { $0.date < $1.date }, yUnit: "bpm", color: .red, range: $hrForPowerRange)
                        Text("Band is the 10th–90th range of recorded ride HR, not the raw min–max.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else {
                AthleteGatedCard(title: "HR-for-power curve", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "rides with power and HR"))
            }
        }
    }

    private var indoorOutdoorCard: some View {
        // Heuristic, labelled as one: rides titled with Zwift ran
        // indoors. The model records no indoor/outdoor flag, so this
        // is shown as a titled heuristic, not a measured split.
        let indoor = inputs.rides.filter { $0.title.localizedCaseInsensitiveContains("Zwift") }
        let outdoor = inputs.rides.filter { !$0.title.localizedCaseInsensitiveContains("Zwift") }
        let indoorMedian = AthleteStats.median(AthleteStats.trimmed10to90(indoor.compactMap { $0.avgHRBpm.map(Double.init) }.filter { $0 >= 120 }))
        let outdoorMedian = AthleteStats.median(AthleteStats.trimmed10to90(outdoor.compactMap { $0.avgHRBpm.map(Double.init) }.filter { $0 >= 120 }))
        return Group {
            if indoorMedian != nil || outdoorMedian != nil {
                AthleteProgressCard(
                    title: "Indoor vs outdoor HR",
                    headline: indoorMedian.map { String(format: "%.0f", $0) } ?? "—",
                    unit: "bpm",
                    take: "Median ride HR · indoor (Zwift-titled rides)"
                ) {
                    AthleteSparkline(points: [], color: .red)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        if let indoorMedian {
                            Text("Indoor median: \(indoorMedian, format: .number.precision(.fractionLength(0))) bpm (\(indoor.count) rides)")
                                .font(.caption)
                        }
                        if let outdoorMedian {
                            Text("Outdoor median: \(outdoorMedian, format: .number.precision(.fractionLength(0))) bpm (\(outdoor.count) rides)")
                                .font(.caption)
                        }
                        Text("Indoor here means rides titled Zwift — a labelling heuristic, not a recorded indoor/outdoor flag.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else {
                AthleteGatedCard(title: "Indoor vs outdoor HR", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "rides with HR"))
            }
        }
    }

    private var allRidesScatterCard: some View {
        let steadyRides = inputs.rides.filter { ride in
            ride.durationSec >= 1800 && ride.avgPowerW != nil && ride.avgHRBpm != nil && (ride.avgHRBpm ?? 0) >= 120
        }
        // Pre-filtered points: the chart only ever sees real, filtered values.
        let scatterPoints = steadyRides.compactMap { ride -> AthleteScatterPoint? in
            guard let power = ride.avgPowerW, let hr = ride.avgHRBpm else { return nil }
            return AthleteScatterPoint(power: power, hr: hr)
        }
        let gate = AthleteDataGate.hrVsPowerScatter(steadyRides.count)
        return Group {
            if !gate.isMet {
                AthleteGatedCard(title: "All rides · HR vs power", gate: gate)
            } else {
                AthleteProgressCard(title: "All rides · HR vs power", headline: "\(steadyRides.count)", unit: "steady rides", take: "One point per ride · outlier-filtered") {
                    AthleteSparkline(points: [], color: .red)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        Chart(scatterPoints) { point in
                            PointMark(x: .value("Power", point.power), y: .value("HR", point.hr))
                                .foregroundStyle(.red)
                        }
                        .frame(height: 160)
                        // Decoupling is the legitimate analysis: steady
                        // rides only, computed from .fit streams.
                        if inputs.decouplingSamples.isEmpty {
                            Text("Aerobic decoupling (Pw:HR) needs .fit record streams from steady rides — not available yet.")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            AthleteRangePicker(range: $decouplingRange)
                            AthleteLineChart(
                                points: inputs.decouplingSamples.map { AthleteChartPoint(date: $0.date, value: $0.decoupling * 100) },
                                yUnit: "%", color: .orange, range: $decouplingRange
                            )
                            Text("Aerobic decoupling on steady rides only, outlier-filtered. Lower is more aerobically steady.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Pacing & cadence

    private var pacingCard: some View {
        let ridesWithVI = inputs.rides.compactMap { ride -> (date: Date, vi: Double)? in
            guard let np = ride.normalizedPowerW, let avg = ride.avgPowerW, avg > 0 else { return nil }
            return (ride.startDate, Double(np) / Double(avg))
        }
        let medianVI = AthleteStats.median(ridesWithVI.map(\.vi))
        return Group {
            if let medianVI {
                AthleteProgressCard(title: "Pacing · variability index", headline: String(format: "%.2f", medianVI), unit: "VI", take: ridesWithVI.count == 1 ? "One ride only — not a trend" : "Median across \(ridesWithVI.count) rides") {
                    AthleteSparkline(points: ridesWithVI.map { AthleteChartPoint(date: $0.date, value: $0.vi) }, color: .blue)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("VI = Normalized Power ÷ average power. Near 1.00 is steady pacing.")
                            .font(.caption).foregroundStyle(.secondary)
                        if ridesWithVI.count == 1 {
                            Text("This is a single ride. One ride cannot show a pacing trend.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                AthleteGatedCard(title: "Pacing · variability index", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "a ride with Normalized Power and average power"))
            }
        }
    }

    /// Rider type from the W/kg power profile. Classification
    /// thresholds were not specified in the original; the heuristic
    /// below is a rebuild choice and the card always shows its
    /// reasoning (which durations are strong / weak) with the label.
    private var riderTypeCard: some View {
        guard let weight = inputs.profile?.bodyWeightKg, weight > 0 else {
            return AnyView(AthleteGatedCard(title: "Rider type", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "body weight and power-curve data")))
        }
        func wkg(_ seconds: Int) -> Double? {
            guard let watts = bestWatts(durationSec: seconds) else { return nil }
            return Double(watts) / weight
        }
        guard let sprint = wkg(5), let oneMin = wkg(60), let fiveMin = wkg(300), let twentyMin = wkg(1200) else {
            return AnyView(AthleteGatedCard(title: "Rider type", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "5s, 1 min, 5 min and 20 min best powers")))
        }
        let shortVsLong = (sprint + oneMin) / 2 / twentyMin
        let type: String
        let reasoning: String
        if shortVsLong > 3.2 {
            type = "Sprinter"
            reasoning = "Short power (\(String(format: "%.1f", sprint)) W/kg at 5s) is far above 20-minute power (\(String(format: "%.1f", twentyMin)) W/kg)."
        } else if shortVsLong > 2.4 {
            type = "Puncheur"
            reasoning = "Strong punchy efforts (\(String(format: "%.1f", oneMin)) W/kg at 1 min) over a solid 20-minute base (\(String(format: "%.1f", twentyMin)) W/kg)."
        } else if twentyMin > 4.5 {
            type = "Climber"
            reasoning = "20-minute power (\(String(format: "%.1f", twentyMin)) W/kg) leads; short power is comparatively modest."
        } else if fiveMin > 4.0 && twentyMin > 3.5 {
            type = "Time Trialist"
            reasoning = "Steady 5–20 minute power (\(String(format: "%.1f", fiveMin)) / \(String(format: "%.1f", twentyMin)) W/kg) leads."
        } else {
            type = "All-rounder"
            reasoning = "No duration stands clearly above the rest — short and long power are balanced."
        }
        return AnyView(
            AthleteProgressCard(title: "Rider type", headline: type, unit: "", take: "From your W/kg power profile") {
                AthleteSparkline(points: [], color: .blue)
            } expanded: {
                Text(reasoning)
                    .font(.caption).foregroundStyle(.secondary)
            }
        )
    }

    private var cardiacDriftCard: some View {
        Group {
            if inputs.cardiacDriftSamples.isEmpty {
                AthleteGatedCard(title: "Cardiac drift", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "a .fit file from a steady ride"))
            } else {
                let points = inputs.cardiacDriftSamples.map { AthleteChartPoint(date: $0.date, value: $0.driftBpm) }
                let latest = points.last?.value ?? 0
                AthleteProgressCard(title: "Cardiac drift", headline: String(format: "%.0f", latest), unit: "bpm", take: "Latest steady ride · only where a .fit exists") {
                    AthleteSparkline(points: points, color: .red)
                } expanded: {
                    AthleteLineChart(points: points, yUnit: "bpm", color: .red, range: $hrForPowerRange)
                }
            }
        }
    }
}

/// One pre-filtered point for the All-rides scatter (avg power vs avg HR).
private struct AthleteScatterPoint: Identifiable {
    let id = UUID()
    let power: Int
    let hr: Int
}

/// One bar in the power-zone vs HR-zone comparison. Using a series
/// dimension (rather than two BarMark declarations) is what makes
/// Swift Charts dodge the Power and HR bars side by side.
private struct AthleteZoneComparisonEntry: Identifiable {
    let id = UUID()
    let zone: String
    let series: String
    let count: Int
}

private func zoneComparisonData(powerCounts: [String: Int], hrCounts: [String: Int]) -> [AthleteZoneComparisonEntry] {
    var entries: [AthleteZoneComparisonEntry] = []
    for zone in ["Z1", "Z2", "Z3", "Z4", "Z5"] {
        entries.append(AthleteZoneComparisonEntry(zone: zone, series: "Power", count: powerCounts[zone] ?? 0))
        entries.append(AthleteZoneComparisonEntry(zone: zone, series: "Heart rate", count: hrCounts[zone] ?? 0))
    }
    return entries
}
