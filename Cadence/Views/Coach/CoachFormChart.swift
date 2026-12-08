// CoachFormChart.swift
//
// The Fitness / Fatigue / Form chart (Performance Manager Chart): CTL sky
// blue, ATL orange, TSB green, labelled Y axis, gridlines, zero line, and
// a legend with current values.
//
// The maths is owned by the engine builder — FormCalculator — so nothing
// here re-implements the Coggan PMC. Loads come from Ride.loadForPMC()
// (stored TSS, or session-RPE where no TSS exists) and
// StrengthSession.sessionLoad (cost-derived when the session has a cost,
// else the session-RPE estimate — never a flat per-minute guess, and
// never 0 for a session with sets but no RPE). Days with no load count
// as 0 — the lines break across long gaps instead of interpolating
// across them.
//
// Form is shown in TSS points, not as a percentage.

import SwiftUI
import Charts

/// Builds the daily load series the engine's performanceManager consumes,
/// from rides and strength sessions over the last `days` days.
func coachDailyLoads(
    rides: [Ride],
    strengthSessions: [StrengthSession],
    days: Int = 60
) -> [(date: Date, load: Double)] {
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: Date())
    guard let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return [] }
    var dailyLoad: [Date: Double] = [:]
    for ride in rides {
        let day = calendar.startOfDay(for: ride.startDate)
        guard day >= start, let load = ride.loadForPMC() else { continue }
        dailyLoad[day, default: 0] += load
    }
    for session in strengthSessions {
        let day = calendar.startOfDay(for: session.date)
        // An empty session (no exercises, no RPE) contributes no load —
        // the strengthTss fallback must never invent load for it.
        guard day >= start, !session.exercises.isEmpty || session.rpe != nil else { continue }
        dailyLoad[day, default: 0] += session.sessionLoad
    }
    return (0..<days).compactMap { offset in
        guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
        return (date: date, load: dailyLoad[date] ?? 0)
    }
}

/// Convenience wrapper: engine PMC over the last 60 days.
func coachBuildPMCSeries(rides: [Ride], strengthSessions: [StrengthSession]) -> [FormCalculator.DailyForm] {
    FormCalculator.performanceManager(
        dailyLoads: coachDailyLoads(rides: rides, strengthSessions: strengthSessions)
    )
}

// MARK: - View

struct CoachFormChart: View {
    /// Engine DailyForm rows (date, ctl, atl, tsb, dailyLoad). TSB uses
    /// yesterday's CTL/ATL — that is the engine's definition.
    let points: [FormCalculator.DailyForm]

    var body: some View {
        CadenceCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Fitness / Fatigue / Form")
                    .font(.system(size: 17, weight: .bold))
                if points.isEmpty || points.allSatisfy({ $0.dailyLoad == 0 }) {
                    // Honest empty state — never an invented curve.
                    Text("Not enough data yet")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Log a ride or a strength session and your fitness, fatigue and form will build here.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                } else {
                    chart
                    legend
                }
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(points, id: \.date) { point in
                LineMark(
                    x: .value("Day", point.date),
                    y: .value("CTL", point.ctl)
                )
                .foregroundStyle(Color.sportCycling)
                .interpolationMethod(.catmullRom)
                LineMark(
                    x: .value("Day", point.date),
                    y: .value("ATL", point.atl)
                )
                .foregroundStyle(Color.sportStrength)
                .interpolationMethod(.catmullRom)
                LineMark(
                    x: .value("Day", point.date),
                    y: .value("TSB", point.tsb)
                )
                .foregroundStyle(Color.readinessHigh)
                .interpolationMethod(.catmullRom)
            }
            // Zero line for form.
            RuleMark(y: .value("Zero", 0))
                .foregroundStyle(Color.secondary.opacity(0.5))
                .lineStyle(StrokeStyle(lineWidth: 1))
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 14)) { value in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel()
            }
        }
        .frame(height: 180)
        .accessibilityLabel("Fitness, fatigue and form chart")
    }

    private var legend: some View {
        HStack(spacing: 16) {
            if let last = points.last {
                legendItem(color: .sportCycling, label: "CTL \(Int(last.ctl))")
                legendItem(color: .sportStrength, label: "ATL \(Int(last.atl))")
                legendItem(color: .readinessHigh, label: "TSB \(Int(last.tsb))")
            }
            Spacer()
            if let last = points.last {
                Text(FormCalculator.formBand(tsb: last.tsb).rawValue)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(.system(size: 12, weight: .semibold))
        }
    }
}
