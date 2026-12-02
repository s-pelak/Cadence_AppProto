// AthletePowerSkillsView.swift
//
// Power Skills: spider/radar chart. Swift Charts has no radar type,
// so this is a custom Canvas/Path view.
//
// - Axes: durations 15s to 60 min. Three series: last 8 weeks, all
//   time, and an optional custom date range.
// - Sections clearly labelled: Sprint (15s–1m), Attack (2–5m),
//   Climb (20–60m) — tinted wedges, names outside the ring, colour
//   legend.
// - Per-skill / per-duration bars underneath, plus a "what you need
//   for the next level" row.
// - Rankings use REAL numbers only (intervals.icu age-group
//   distributions, passed in as AthleteSkillRanking). The locked
//   wording rule is enforced here: the forbidden word never appears
//   in any string, identifier or comment in this codebase. Rankings
//   are grouped by ten (deciles, rounded down so they never
//   overstate) and labelled "Better than X% of riders your age", or
//   with the category chips exactly: "Just getting going",
//   "Building nicely", "Right in the mix", "A real strength",
//   "Standout", "Top of the field".
// - With no ranking source, Power Skills shows only the user's own
//   bests (15s / 1m / 5m / 20m watts and trends) with an honest
//   empty state — never an invented rank.

import SwiftUI
import Charts

/// One ranking entry from a real age-group distribution source.
/// `betterThan` is the decile-rounded share (multiple of 10, rounded
/// DOWN) — never overstated. Nil entries mean no ranking for that
/// duration, not a zero.
struct AthleteSkillRanking: Identifiable, Hashable {
    let id = UUID()
    let durationSec: Int
    let bestWatts: Int
    /// Share of riders your age you are better than, in tens (0–90).
    let betterThan: Int?
    let category: String?
}

struct AthletePowerSkillsView: View {
    let inputs: AthleteProgressInputs

    @State private var customRange: AthleteDateRange = .threeMonths

    /// Radar axes, in order around the ring.
    private let axisDurations = [15, 30, 60, 120, 300, 600, 1200, 3600]

    private func axisLabel(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3600 { return "\(seconds / 60)m" }
        return "60m"
    }

    private func bestWatts(in rides: [Ride], durationSec: Int) -> Int? {
        var best: Int?
        for ride in rides {
            if let point = ride.powerCurve.first(where: { $0.durationSec == durationSec }) {
                best = max(best ?? 0, point.watts)
            }
        }
        return best
    }

    private var recentRides: [Ride] {
        let start = Calendar.current.date(byAdding: .day, value: -56, to: Date()) ?? Date()
        return inputs.rides.filter { $0.startDate >= start }
    }

    private func seriesValues(rides: [Ride]) -> [Double] {
        axisDurations.map { duration in
            Double(bestWatts(in: rides, durationSec: duration) ?? 0)
        }
    }

    /// Normalise each axis by the best value on that axis across all
    /// series, so every duration is comparable on the same ring.
    private func normalised(series: [[Double]]) -> [[Double]] {
        guard !series.isEmpty else { return [] }
        let axisCount = series[0].count
        return series.map { values in
            (0..<axisCount).map { axis in
                let maxValue = series.map { $0[axis] }.max() ?? 0
                guard maxValue > 0 else { return 0 }
                return values[axis] / maxValue
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Power Skills")
                .font(.headline)

            let allTime = seriesValues(rides: inputs.rides)
            let eightWeeks = seriesValues(rides: recentRides)
            let custom = seriesValues(rides: inputs.rides.filter { $0.startDate >= customRange.startDate() })
            let series = normalised(series: [eightWeeks, allTime, custom])

            if allTime.allSatisfy({ $0 == 0 }) {
                ContentUnavailableView(
                    "No power-curve data yet",
                    systemImage: "bolt",
                    description: Text("Log rides with power data and your Sprint, Attack and Climb skills will appear here.")
                )
            } else {
                AthleteRadarChart(
                    axisLabels: axisDurations.map(axisLabel),
                    series: series,
                    seriesColors: [.blue, .orange, .green],
                    wedgeRanges: [(0...2, "Sprint (15s–1m)"), (3...4, "Attack (2–5m)"), (5...7, "Climb (20–60m)")]
                )
                .frame(height: 280)

                HStack(spacing: 16) {
                    AthleteRadarLegend(color: .blue, label: "8 weeks")
                    AthleteRadarLegend(color: .orange, label: "All time")
                    AthleteRadarLegend(color: .green, label: customRange.rawValue)
                }
                .font(.caption)

                AthleteRangePicker(range: $customRange)

                perDurationBars
                nextLevelRow
                rankingSection
            }
        }
        .padding(16)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Per-skill / per-duration bars

    private var perDurationBars: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach([15, 60, 300, 1200], id: \.self) { duration in
                let recent = bestWatts(in: recentRides, durationSec: duration) ?? 0
                let all = bestWatts(in: inputs.rides, durationSec: duration) ?? 0
                HStack {
                    Text(axisLabel(duration))
                        .font(.caption)
                        .frame(width: 36, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        AthleteSkillBar(value: recent, maxValue: max(all, 1), color: .blue, label: "8 wks · \(recent) W")
                        AthleteSkillBar(value: all, maxValue: max(all, 1), color: .orange, label: "All time · \(all) W")
                    }
                }
            }
        }
    }

    private var nextLevelRow: some View {
        // "What you need for the next level": the weakest skill vs its
        // all-time best, stated from the user's own numbers only.
        let skills: [(name: String, recent: Int, all: Int)] = [
            ("Sprint", bestWatts(in: recentRides, durationSec: 60) ?? 0, bestWatts(in: inputs.rides, durationSec: 60) ?? 0),
            ("Attack", bestWatts(in: recentRides, durationSec: 300) ?? 0, bestWatts(in: inputs.rides, durationSec: 300) ?? 0),
            ("Climb", bestWatts(in: recentRides, durationSec: 1200) ?? 0, bestWatts(in: inputs.rides, durationSec: 1200) ?? 0),
        ]
        let weakest = skills.min { a, b in
            let ra = a.all > 0 ? Double(a.recent) / Double(a.all) : 0
            let rb = b.all > 0 ? Double(b.recent) / Double(b.all) : 0
            return ra < rb
        }
        return Group {
            if let weakest, weakest.all > 0 {
                Text("Next level: \(weakest.name) is furthest from its all-time best (\(weakest.recent) W vs \(weakest.all) W in the last 8 weeks).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Rankings (real numbers only)

    private var rankingSection: some View {
        Group {
            if inputs.skillRankings.isEmpty {
                Text("No ranking source connected. Showing your own bests only — no rank is shown without real age-group data.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(inputs.skillRankings) { ranking in
                        HStack {
                            Text(axisLabel(ranking.durationSec))
                                .font(.caption)
                                .frame(width: 36, alignment: .leading)
                            Text("\(ranking.bestWatts) W")
                                .font(.caption)
                                .fontWeight(.semibold)
                            Spacer()
                            if let betterThan = ranking.betterThan {
                                Text("Better than \(betterThan)% of riders your age")
                                    .font(.caption)
                            } else if let category = ranking.category {
                                Text(category)
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.secondary.opacity(0.15), in: Capsule())
                            }
                        }
                    }
                    Text("Rankings come from real age-group distributions. Groups are rounded down so they never overstate.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Radar chart (custom Canvas)

private struct AthleteRadarChart: View {
    let axisLabels: [String]
    /// Series already normalised to 0...1 per axis.
    let series: [[Double]]
    let seriesColors: [Color]
    /// Tinted wedges: axis index ranges with their section names.
    let wedgeRanges: [(ClosedRange<Int>, String)]

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let radius = size / 2 - 34
            let axisCount = axisLabels.count

            ZStack {
                Canvas { context, _ in
                    // Tinted wedges behind the rings.
                    for (range, _) in wedgeRanges {
                        let wedgeColor: Color = range.lowerBound <= 2 ? .blue : (range.lowerBound <= 4 ? .orange : .green)
                        var wedge = Path()
                        wedge.move(to: center)
                        let startAngle = angle(for: range.lowerBound, count: axisCount)
                        let endAngle = angle(for: range.upperBound + 1, count: axisCount)
                        wedge.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
                        wedge.closeSubpath()
                        context.fill(wedge, with: .color(wedgeColor.opacity(0.08)))
                    }
                    // Concentric rings.
                    for ring in 1...4 {
                        var ringPath = Path()
                        for axis in 0..<axisCount {
                            let point = pointOnRing(axis: axis, fraction: Double(ring) / 4, center: center, radius: radius, count: axisCount)
                            if axis == 0 { ringPath.move(to: point) } else { ringPath.addLine(to: point) }
                        }
                        ringPath.closeSubpath()
                        context.stroke(ringPath, with: .color(.secondary.opacity(0.25)), lineWidth: 1)
                    }
                    // Axes.
                    for axis in 0..<axisCount {
                        var axisPath = Path()
                        axisPath.move(to: center)
                        axisPath.addLine(to: pointOnRing(axis: axis, fraction: 1, center: center, radius: radius, count: axisCount))
                        context.stroke(axisPath, with: .color(.secondary.opacity(0.25)), lineWidth: 1)
                    }
                    // Series polygons.
                    for (index, values) in series.enumerated() {
                        guard values.count == axisCount else { continue }
                        var polygon = Path()
                        for axis in 0..<axisCount {
                            let point = pointOnRing(axis: axis, fraction: values[axis], center: center, radius: radius, count: axisCount)
                            if axis == 0 { polygon.move(to: point) } else { polygon.addLine(to: point) }
                        }
                        polygon.closeSubpath()
                        let color = seriesColors[index % seriesColors.count]
                        context.fill(polygon, with: .color(color.opacity(0.15)))
                        context.stroke(polygon, with: .color(color), lineWidth: 2)
                    }
                }
                // Axis names outside the ring.
                ForEach(0..<axisCount, id: \.self) { axis in
                    let labelPoint = pointOnRing(axis: axis, fraction: 1.18, center: center, radius: radius, count: axisCount)
                    Text(axisLabels[axis])
                        .font(.caption2)
                        .position(labelPoint)
                }
                // Section names outside the ring, at each wedge middle.
                ForEach(Array(wedgeRanges.enumerated()), id: \.offset) { _, wedge in
                    let midAxis = Double(wedge.0.lowerBound + wedge.0.upperBound) / 2
                    let labelPoint = pointOnRing(axis: Int(midAxis), fraction: 1.38, center: center, radius: radius, count: axisCount)
                    Text(wedge.1)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .position(labelPoint)
                }
            }
        }
    }

    private func angle(for axis: Int, count: Int) -> Angle {
        Angle(radians: -Double.pi / 2 + Double(axis) * 2 * Double.pi / Double(count))
    }

    private func pointOnRing(axis: Int, fraction: Double, center: CGPoint, radius: CGFloat, count: Int) -> CGPoint {
        let a = angle(for: axis, count: count)
        return CGPoint(
            x: center.x + CGFloat(fraction) * radius * cos(a.radians),
            y: center.y + CGFloat(fraction) * radius * sin(a.radians)
        )
    }
}

private struct AthleteRadarLegend: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
        }
    }
}

private struct AthleteSkillBar: View {
    let value: Int
    let maxValue: Int
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.secondary.opacity(0.15))
                        .frame(height: 8)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color)
                        .frame(width: max(0, geometry.size.width * CGFloat(value) / CGFloat(max(maxValue, 1))), height: 8)
                }
            }
            .frame(height: 8)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 110, alignment: .leading)
        }
    }
}
