// AthleteProgressView.swift
//
// Athlete → Progress: headline cards first, then the expand-only
// sections. Headline cards (locked, v3 spec §10): sleep duration
// (7-night average), HRV/RHR 7-day trends, CTL/ATL/TSB, glucose
// time-in-range, protein vs target, tested FTP, power curve,
// HR at 65% FTP, per-lift estimated-1RM trends, strength session
// count. Everything else is expand-only, in the grouped sections
// below. Numbers, labels and the take only — no explanations here.

import SwiftUI
import Charts

struct AthleteProgressView: View {
    let inputs: AthleteProgressInputs

    @State private var ftpRange: AthleteDateRange = .threeMonths
    @State private var sleepRange: AthleteDateRange = .oneMonth
    @State private var hrvRange: AthleteDateRange = .oneMonth
    @State private var pmcRange: AthleteDateRange = .threeMonths
    @State private var hrRange: AthleteDateRange = .oneMonth

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            sleepCard
            hrvRhrCard
            pmcCard
            glucoseCard
            proteinCard
            testedFTPCard
            ftpOutlookCard
            powerCurveCard
            hrAt65Card
            strengthHeadlineCard

            AthleteCyclingProgressView(inputs: inputs)
            AthleteStrengthProgressView(inputs: inputs)
            AthleteSleepRecoveryView(inputs: inputs)
        }
    }

    // MARK: - Headline cards

    private var sleepCard: some View {
        let recent = inputs.sleepLogs
            .filter { $0.morningDate >= AthleteDateRange.oneWeek.startDate() }
            .sorted { $0.morningDate < $1.morningDate }
        let average = AthleteStats.average(recent.map { Double($0.totalMinutes) })
        let points = recent.map { AthleteChartPoint(date: $0.morningDate, value: Double($0.totalMinutes) / 60.0) }
        return Group {
            if let average {
                AthleteProgressCard(title: "Sleep duration", headline: String(format: "%.1f", average / 60.0), unit: "h", take: "7-night average") {
                    AthleteSparkline(points: points, color: .blue)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        AthleteRangePicker(range: $sleepRange)
                        AthleteLineChart(
                            points: inputs.sleepLogs.map { AthleteChartPoint(date: $0.morningDate, value: Double($0.totalMinutes) / 60.0) },
                            yUnit: "h", color: .blue, range: $sleepRange
                        )
                        Text("\(recent.count) nights in the last 7 days")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else {
                AthleteGatedCard(title: "Sleep duration", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "at least 1 logged night"))
            }
        }
    }

    private var hrvRhrCard: some View {
        let recent = inputs.sleepLogs
            .filter { $0.morningDate >= AthleteDateRange.oneWeek.startDate() }
            .sorted { $0.morningDate < $1.morningDate }
        let hrvValues = recent.compactMap(\.hrvMs)
        let rhrValues = recent.compactMap(\.restingHRBpm)
        let hrvAvg = AthleteStats.average(hrvValues)
        let rhrAvg = AthleteStats.average(rhrValues.map(Double.init))
        let hrvPoints = recent.compactMap { log -> AthleteChartPoint? in
            guard let hrv = log.hrvMs else { return nil }
            return AthleteChartPoint(date: log.morningDate, value: hrv)
        }
        return Group {
            if hrvAvg != nil || rhrAvg != nil {
                AthleteProgressCard(
                    title: "HRV / resting HR",
                    headline: hrvAvg.map { String(format: "%.0f", $0) } ?? "—",
                    unit: "ms",
                    take: rhrAvg.map { "Resting HR \($0, format: .number.precision(.fractionLength(0))) bpm · 7-day trend" }
                ) {
                    AthleteSparkline(points: hrvPoints, color: .green)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        AthleteRangePicker(range: $hrvRange)
                        AthleteLineChart(points: hrvPoints, yUnit: "ms", color: .green, range: $hrvRange)
                        if let rhrAvg {
                            Text("Resting HR 7-day average: \(rhrAvg, format: .number.precision(.fractionLength(0))) bpm")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                AthleteGatedCard(title: "HRV / resting HR", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "at least 1 morning with HRV or resting HR"))
            }
        }
    }

    private var pmcCard: some View {
        let dailyLoads = dailyLoadTotals()
        let series = AthletePMC.series(dailyLoads: dailyLoads)
        let latest = series.last
        return Group {
            if let latest {
                AthleteProgressCard(
                    title: "Fitness / Fatigue / Form",
                    headline: "\(Int(latest.tsb))",
                    unit: "TSB",
                    take: "CTL \(Int(latest.ctl)) · ATL \(Int(latest.atl)) · in TSS points"
                ) {
                    AthleteSparkline(
                        points: series.map { AthleteChartPoint(date: $0.date, value: $0.ctl) },
                        color: .blue
                    )
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        AthleteRangePicker(range: $pmcRange)
                        AthletePMCChart(series: series, range: $pmcRange)
                        Text("CTL sky blue · ATL orange · TSB green. Form is shown in TSS points, not as a %.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else {
                AthleteGatedCard(title: "Fitness / Fatigue / Form", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "at least 1 logged session with load"))
            }
        }
    }

    private var glucoseCard: some View {
        let readings = inputs.glucoseReadings
        let inRange = readings.filter { $0.valueMgDl >= 70 && $0.valueMgDl <= 180 }.count
        return Group {
            if readings.isEmpty {
                AthleteGatedCard(title: "Glucose time in range", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "CGM readings"))
            } else {
                let tir = Double(inRange) / Double(readings.count) * 100
                AthleteProgressCard(title: "Glucose time in range", headline: String(format: "%.0f", tir), unit: "%", take: "70–180 mg/dL · \(readings.count) readings") {
                    AthleteSparkline(points: [], color: .green)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Average glucose: \(inputs.glucoseReadings.map(\.valueMgDl).reduce(0, +) / Double(max(1, inputs.glucoseReadings.count)), format: .number.precision(.fractionLength(0))) mg/dL")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("Time in range uses the 70–180 mg/dL band. Glucose is observational only — it never feeds readiness or any training decision.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var proteinCard: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let todayProtein = inputs.meals
            .filter { Calendar.current.isDate($0.timestamp, inSameDayAs: today) }
            .compactMap(\.proteinGrams)
            .reduce(0, +)
        return Group {
            if let target = inputs.proteinTargetGrams {
                AthleteProgressCard(title: "Protein vs target", headline: "\(Int(todayProtein))", unit: "g", take: "Target \(Int(target)) g today") {
                    AthleteSparkline(points: [], color: .orange)
                } expanded: {
                    Text("Today so far: \(Int(todayProtein)) g of a \(Int(target)) g target.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                AthleteGatedCard(title: "Protein vs target", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "a protein target in Settings"))
            }
        }
    }

    private var testedFTPCard: some View {
        guard let profile = inputs.profile, profile.ftpWatts > 0 else {
            return AnyView(AthleteGatedCard(title: "Tested FTP", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "a logged FTP test")))
        }
        let ftp = profile.ftpWatts
        let testDate = profile.ftpTestDate
        let isCurrent: Bool = {
            guard let testDate else { return false }
            return Calendar.current.dateComponents([.day], from: testDate, to: Date()).day ?? 0 < 60
        }()
        let take: String = {
            if let testDate {
                return isCurrent
                    ? "Tested \(testDate, format: .dateTime.day().month().year())"
                    : "Tested \(testDate, format: .dateTime.day().month().year()) · over 2 months old — retest"
            }
            return "No test date recorded"
        }()
        return AnyView(
            AthleteProgressCard(title: "Tested FTP", headline: "\(ftp)", unit: "W", take: take) {
                AthleteSparkline(points: inputs.ftpTests.map { AthleteChartPoint(date: $0.date, value: Double($0.ftpWatts)) }, color: .blue)
            } expanded: {
                VStack(alignment: .leading, spacing: 8) {
                    AthleteRangePicker(range: $ftpRange)
                    AthleteLineChart(points: inputs.ftpTests.map { AthleteChartPoint(date: $0.date, value: Double($0.ftpWatts)) }, yUnit: "W", color: .blue, range: $ftpRange)
                    if profile.bodyWeightKg > 0 {
                        Text(String(format: "%.2f W/kg", Double(ftp) / profile.bodyWeightKg))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if !isCurrent {
                        Text("Only a test less than 2 months old counts as current.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        )
    }

    private var ftpOutlookCard: some View {
        let tests = inputs.ftpTests.sorted { $0.date < $1.date }
        let spanWeeks: Int = {
            guard let first = tests.first, let last = tests.last else { return 0 }
            return (Calendar.current.dateComponents([.day], from: first.date, to: last.date).day ?? 0) / 7
        }()
        // Gate: ≥3 tests over ≥4 weeks. Rooted only on tested FTP.
        let gate = AthleteDataGate.ftpProjection(tests.count, spanWeeks)
        let meetsSpan = spanWeeks >= 4
        return Group {
            if gate.isMet && meetsSpan {
                AthleteProgressCard(title: "FTP outlook", headline: "Estimate", unit: "", take: "Rooted on tested FTP only") {
                    AthleteSparkline(points: tests.map { AthleteChartPoint(date: $0.date, value: Double($0.ftpWatts)) }, color: .blue)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        AthleteRangePicker(range: $ftpRange)
                        Text("Week-by-week trajectory is a Coach estimate, rooted only on your tested FTP — never on an estimated FTP.")
                            .font(.caption).foregroundStyle(.secondary)
                        AthleteLineChart(points: tests.map { AthleteChartPoint(date: $0.date, value: Double($0.ftpWatts)) }, yUnit: "W", color: .blue, range: $ftpRange)
                    }
                }
            } else {
                AthleteGatedCard(title: "FTP outlook", gate: AthleteDataGate(requiredCount: 3, actualCount: tests.count, whatIsNeeded: "3 FTP tests over 4 weeks"))
            }
        }
    }

    private var powerCurveCard: some View {
        let curve = bestPowerCurve()
        return Group {
            if curve.isEmpty {
                AthleteGatedCard(title: "Power curve", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "at least 1 ride with power data"))
            } else {
                let best20 = curve.first { $0.durationSec == 1200 }?.watts
                AthleteProgressCard(title: "Power curve", headline: best20.map { "\($0)" } ?? "—", unit: "W", take: "Best 20 min power") {
                    AthleteSparkline(points: curve.map { AthleteChartPoint(date: Date(timeIntervalSince1970: Double($0.durationSec)), value: Double($0.watts)) }, color: .blue)
                } expanded: {
                    AthletePowerCurveChart(curve: curve)
                }
            }
        }
    }

    private var hrAt65Card: some View {
        let points = hrAt65Points()
        let median = AthleteStats.median(AthleteStats.trimmed10to90(points.map(\.value)))
        return Group {
            if let median {
                AthleteProgressCard(title: "Heart rate at 65% FTP", headline: String(format: "%.0f", median), unit: "bpm", take: "Median · rides ≥ 30 min near 65% FTP") {
                    AthleteSparkline(points: points, color: .red)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        AthleteRangePicker(range: $hrRange)
                        Text("Median HR at ~65% of FTP, rides of 30 minutes or more. Indoor vs outdoor split is shown in the Heart rate section below.")
                            .font(.caption).foregroundStyle(.secondary)
                        AthleteLineChart(points: points, yUnit: "bpm", color: .red, range: $hrRange)
                    }
                }
            } else {
                AthleteGatedCard(title: "Heart rate at 65% FTP", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "rides of 30+ min with power and HR near 65% FTP"))
            }
        }
    }

    private var strengthHeadlineCard: some View {
        let count = inputs.strengthSessions.count
        return Group {
            if count == 0 {
                AthleteGatedCard(title: "Strength sessions", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "at least 1 logged strength session"))
            } else {
                AthleteProgressCard(title: "Strength sessions", headline: "\(count)", unit: "sessions", take: "Logged sessions") {
                    AthleteSparkline(points: inputs.strengthSessions.map { AthleteChartPoint(date: $0.date, value: 1) }, color: .orange)
                } expanded: {
                    Text("Per-lift estimated-1RM trends, tonnage and progression live in the Strength section below.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Derived data

    private func dailyLoadTotals() -> [(date: Date, load: Double)] {
        var totals: [Date: Double] = [:]
        for ride in inputs.rides {
            let day = Calendar.current.startOfDay(for: ride.startDate)
            totals[day, default: 0] += ride.loadTSS
        }
        // Strength load: session RPE × duration is not available here
        // without a stored duration, so strength contributes only when
        // the engine supplies a load. Rides carry the PMC here.
        return totals.map { (date: $0.key, load: $0.value) }
    }

    /// Best observed average power per duration across all rides.
    /// Mapped into a view-local point so this view never constructs a
    /// model object it does not own.
    private func bestPowerCurve() -> [AthleteCurvePoint] {
        var best: [Int: Int] = [:]
        for ride in inputs.rides {
            for point in ride.powerCurve {
                best[point.durationSec] = max(best[point.durationSec] ?? 0, point.watts)
            }
        }
        return best.map { AthleteCurvePoint(durationSec: $0.key, watts: $0.value) }
            .sorted { $0.durationSec < $1.durationSec }
    }

    /// Median-HR points for rides near 65% of FTP (60–70% band),
    /// ≥30 min, HR filtered below 120 bpm.
    private func hrAt65Points() -> [AthleteChartPoint] {
        guard let ftp = inputs.profile?.ftpWatts, ftp > 0 else { return [] }
        return inputs.rides.compactMap { ride in
            guard ride.durationSec >= 1800,
                  let avgPower = ride.avgPowerW,
                  let avgHR = ride.avgHRBpm,
                  avgHR >= 120 else { return nil }
            let ratio = Double(avgPower) / Double(ftp)
            guard ratio >= 0.60 && ratio <= 0.70 else { return nil }
            return AthleteChartPoint(date: ride.startDate, value: Double(avgHR))
        }.sorted { $0.date < $1.date }
    }
}

// MARK: - PMC chart

private struct AthletePMCChart: View {
    let series: [AthletePMC.DayPoint]
    @Binding var range: AthleteDateRange

    var body: some View {
        let start = range.startDate()
        let visible = series.filter { $0.date >= start }
        let shown = visible.isEmpty ? series : visible
        return Chart(shown) { point in
            LineMark(x: .value("Date", point.date), y: .value("CTL", point.ctl))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(.blue)
            LineMark(x: .value("Date", point.date), y: .value("ATL", point.atl))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(.orange)
            LineMark(x: .value("Date", point.date), y: .value("TSB", point.tsb))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(.green)
        }
        .chartYAxis { AxisMarks(position: .leading) }
        .frame(height: 160)
    }
}

// MARK: - Power curve chart

/// View-local power-curve point (duration → best watts). The model
/// PowerCurvePoint is only read, never constructed here.
struct AthleteCurvePoint: Identifiable, Hashable {
    let id = UUID()
    let durationSec: Int
    let watts: Int
}

struct AthletePowerCurveChart: View {
    let curve: [AthleteCurvePoint]

    private func durationLabel(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3600 { return "\(seconds / 60)m" }
        return "\(seconds / 3600)h"
    }

    var body: some View {
        Chart(curve, id: \.durationSec) { point in
            BarMark(
                x: .value("Duration", durationLabel(point.durationSec)),
                y: .value("Watts", point.watts)
            )
            .foregroundStyle(.blue)
        }
        .frame(height: 160)
    }
}
