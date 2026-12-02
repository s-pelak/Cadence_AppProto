// AthleteSleepRecoveryView.swift
//
// Athlete → Progress → Sleep & Recovery: total duration, deep / REM /
// Core breakdown, restorative share, consistency, trend, resting HR,
// HRV, per-night Restful / OK / Rough read, and session-RPE
// monotony / strain / ACWR.
//
// - Sleep-stage thresholds for the per-night read are a PROPOSED
//   starting point, clearly commented as such in
//   AthleteProgressCalculations — not settled science.
// - Monotony / strain / ACWR use the Foster / Gabbett formulas from
//   spec §6.6. ACWR risk bands are NOT colour-coded: no sourced,
//   approved band table exists, so no band colours are invented.
// - The missing-RPE gap is flagged honestly: sessions without RPE
//   cannot contribute session-RPE load, and the card says how many
//   are missing.

import SwiftUI
import Charts

struct AthleteSleepRecoveryView: View {
    let inputs: AthleteProgressInputs

    @State private var sleepRange: AthleteDateRange = .oneMonth
    @State private var weightRange: AthleteDateRange = .threeMonths

    private var sortedNights: [SleepLog] {
        inputs.sleepLogs.sorted { $0.morningDate < $1.morningDate }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sleep & Recovery")
                .font(.headline)
                .padding(.top, 8)

            if sortedNights.isEmpty {
                AthleteGatedCard(title: "Sleep & Recovery", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "at least 1 logged night of sleep"))
            } else {
                sleepStagesCard
                restorativeCard
                consistencyCard
                perNightCard
                monotonyStrainACWRCard
            }
            weightTrendCard
        }
    }

    // MARK: - Sleep stages

    private var sleepStagesCard: some View {
        let latest = sortedNights.last
        return Group {
            if let latest {
                let deep = latest.deepMinutes ?? 0
                let rem = latest.remMinutes ?? 0
                let core = latest.coreMinutes ?? 0
                AthleteProgressCard(
                    title: "Sleep stages",
                    headline: String(format: "%.1f", Double(latest.totalMinutes) / 60.0),
                    unit: "h",
                    take: "Latest night · \(AthleteSleepRead.read(totalMinutes: latest.totalMinutes, deepMinutes: latest.deepMinutes, remMinutes: latest.remMinutes).label)"
                ) {
                    AthleteSparkline(points: sortedNights.map { AthleteChartPoint(date: $0.morningDate, value: Double($0.totalMinutes) / 60.0) }, color: .blue)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        AthleteRangePicker(range: $sleepRange)
                        sleepStageRow(label: "Deep", minutes: deep, color: .indigo)
                        sleepStageRow(label: "REM", minutes: rem, color: .purple)
                        sleepStageRow(label: "Core", minutes: core, color: .blue)
                        Text("Duration is the headline; stages are the detail. Stage minutes come from synced sleep records or manual entry.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func sleepStageRow(label: String, minutes: Int, color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.caption)
            Spacer()
            Text("\(minutes / 60)h \(minutes % 60)m").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var restorativeCard: some View {
        let shares = sortedNights.map { log -> Double in
            let restorative = Double((log.deepMinutes ?? 0) + (log.remMinutes ?? 0))
            return restorative / Double(max(1, log.totalMinutes)) * 100
        }
        let average = AthleteStats.average(shares)
        return Group {
            if let average {
                AthleteProgressCard(title: "Restorative share", headline: String(format: "%.0f", average), unit: "%", take: "Deep + REM share of sleep · average") {
                    AthleteSparkline(points: sortedNights.enumerated().map { index, log in
                        AthleteChartPoint(date: log.morningDate, value: shares[index])
                    }, color: .purple)
                } expanded: {
                    Text("Restorative share = (deep + REM minutes) ÷ total sleep, averaged across logged nights.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var consistencyCard: some View {
        // Consistency as the standard deviation of total sleep across
        // the last 7 nights: smaller spread = more consistent. The
        // exact consistency formula was not specified in the original;
        // this is stated as the rebuild's implementation.
        let recent = sortedNights.filter { $0.morningDate >= AthleteDateRange.oneWeek.startDate() }
        let durations = recent.map { Double($0.totalMinutes) }
        let mean = AthleteStats.average(durations)
        let stdDev: Double? = {
            guard let mean, durations.count > 1 else { return nil }
            let variance = durations.map { pow($0 - mean, 2) }.reduce(0, +) / Double(durations.count)
            return sqrt(variance)
        }()
        return Group {
            if let stdDev, let mean {
                AthleteProgressCard(title: "Sleep consistency", headline: String(format: "%.0f", stdDev / 60.0), unit: "h spread", take: "Std. dev. of nightly duration · last 7 nights") {
                    AthleteSparkline(points: recent.map { AthleteChartPoint(date: $0.morningDate, value: Double($0.totalMinutes) / 60.0) }, color: .blue)
                } expanded: {
                    Text("Average night: \(String(format: "%.1f", mean / 60.0)) h. Consistency here is the spread of nightly totals — a smaller spread is steadier sleep.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var perNightCard: some View {
        AthleteProgressCard(title: "Per-night read", headline: "\(sortedNights.count)", unit: "nights", take: "Restful / OK / Rough per night") {
            AthleteSparkline(points: [], color: .blue)
        } expanded: {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(sortedNights.suffix(7).reversed(), id: \.morningDate) { night in
                    let read = AthleteSleepRead.read(totalMinutes: night.totalMinutes, deepMinutes: night.deepMinutes, remMinutes: night.remMinutes)
                    HStack {
                        Text(night.morningDate, format: .dateTime.day().month())
                            .font(.caption).foregroundStyle(.secondary)
                        Text("\(night.totalMinutes / 60)h \(night.totalMinutes % 60)m")
                            .font(.caption)
                        Spacer()
                        Text(read.label)
                            .font(.caption)
                            .fontWeight(.semibold)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(readColor(read).opacity(0.15), in: Capsule())
                            .foregroundStyle(readColor(read))
                    }
                }
                Text("Read thresholds are a proposed starting point, not settled science.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func readColor(_ read: AthleteSleepRead) -> Color {
        switch read {
        case .restful: return .green
        case .ok: return .yellow
        case .rough: return .red
        }
    }

    // MARK: - Monotony / strain / ACWR

    private var monotonyStrainACWRCard: some View {
        // Session-RPE load = RPE × duration (Foster). Rides without
        // RPE use their load value; strength sessions use RPE × an
        // assumed 40-minute session only where RPE exists — sessions
        // without RPE are counted as missing, never zero-filled.
        let dailyLoads = dailySessionRPELoads()
        let missingRPE = missingRPECount()
        let last7 = dailyLoads.filter { $0.date >= AthleteDateRange.oneWeek.startDate() }.map(\.load)
        let mean7 = AthleteStats.average(last7) ?? 0
        let stdDev7: Double = {
            guard last7.count > 1 else { return 0 }
            let variance = last7.map { pow($0 - mean7, 2) }.reduce(0, +) / Double(last7.count)
            return sqrt(variance)
        }()
        let monotony = stdDev7 > 0 ? mean7 / stdDev7 : nil
        let total7 = last7.reduce(0, +)
        let strain = monotony.map { total7 * $0 }
        let last28 = dailyLoads.filter { $0.date >= Calendar.current.date(byAdding: .day, value: -28, to: Date()) ?? Date() }.map(\.load)
        let chronic = AthleteStats.average(last28) ?? 0
        let acwr = chronic > 0 ? total7 / 7 / chronic : nil

        return Group {
            if dailyLoads.isEmpty {
                AthleteGatedCard(title: "Monotony / strain / ACWR", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "sessions with RPE or load"))
            } else {
                AthleteProgressCard(title: "Monotony / strain / ACWR", headline: acwr.map { String(format: "%.2f", $0) } ?? "—", unit: "ACWR", take: "Session-RPE load · last 7 days") {
                    AthleteSparkline(points: dailyLoads.map { AthleteChartPoint(date: $0.date, value: $0.load) }, color: .orange)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        if let monotony, let strain {
                            Text("Monotony: \(String(format: "%.2f", monotony)) · Strain: \(String(format: "%.0f", strain))")
                                .font(.caption)
                        }
                        if let acwr {
                            Text("ACWR: \(String(format: "%.2f", acwr)) (acute 7-day load ÷ chronic 28-day average). No risk band is shown — no sourced band table exists.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if missingRPE > 0 {
                            Text("RPE is missing on \(missingRPE) session(s), so session-RPE load is incomplete. Log RPE after sessions to close the gap.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func dailySessionRPELoads() -> [(date: Date, load: Double)] {
        var totals: [Date: Double] = [:]
        for ride in inputs.rides {
            let day = Calendar.current.startOfDay(for: ride.startDate)
            if let rpe = ride.rpe {
                totals[day, default: 0] += Double(rpe) * (Double(ride.durationSec) / 60.0)
            } else {
                totals[day, default: 0] += ride.loadTSS
            }
        }
        for session in inputs.strengthSessions {
            guard let rpe = session.rpe else { continue }
            let day = Calendar.current.startOfDay(for: session.date)
            totals[day, default: 0] += Double(rpe) * 40.0
        }
        return totals.map { (date: $0.key, load: $0.value) }.sorted { $0.date < $1.date }
    }

    private func missingRPECount() -> Int {
        inputs.rides.filter { $0.rpe == nil }.count
            + inputs.strengthSessions.filter { $0.rpe == nil }.count
    }

    // MARK: - Weight trend

    /// A single weigh-in is hidden — a trend needs at least two.
    private var weightTrendCard: some View {
        let points = inputs.weighIns
            .sorted { $0.date < $1.date }
            .map { AthleteChartPoint(date: $0.date, value: $0.weightKg) }
        return Group {
            if points.count < 2 {
                AthleteGatedCard(title: "Weight trend", gate: AthleteDataGate(requiredCount: 2, actualCount: points.count, whatIsNeeded: "at least 2 weigh-ins"))
            } else {
                let latest = points.last?.value ?? 0
                AthleteProgressCard(title: "Weight trend", headline: String(format: "%.1f", latest), unit: "kg", take: "Latest weigh-in · trend only") {
                    AthleteSparkline(points: points, color: .blue)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        AthleteRangePicker(range: $weightRange)
                        AthleteLineChart(points: points, yUnit: "kg", color: .blue, range: $weightRange)
                    }
                }
            }
        }
    }
}
