// AthleteProgressCard.swift
//
// The reusable expandable card template — built once, reused for every
// stat in Athlete → Progress (v3 spec §10, style guide §6).
//
// Collapsed: headline number + graph only, details hidden.
// Tap the card or the corner chevron to expand IN PLACE (the card
// grows; no open-then-back-button navigation). Tap again to shrink.
// Expanded: bigger Y-scale, date + value readout for the selected
// point, changeable date ranges, more stats. Graph lines are smoothed.
//
// Chart rules enforced by the helpers here:
// - All points plotted as themselves at every range (one point per
//   ride, joined in date order). Tooltip copy is exactly
//   "Recorded value — no averaging".
// - The selected-point readout sits in a text row under the chart so
//   it can never bleed off the edge of the screen.
// - X-axis spans only dates with data. Y-axis is data-derived with
//   room, labels never clipped.

import SwiftUI
import Charts

// MARK: - Expandable card

/// Reusable expandable card. `collapsed` draws the headline graph;
/// `expanded` draws the larger chart, range picker and extra stats.
/// Numbers, labels and the take only — no explanations outside Coach
/// and Learn.
struct AthleteProgressCard<Collapsed: View, Expanded: View>: View {
    let title: String
    let headline: String
    let unit: String
    let take: String?
    @ViewBuilder var collapsed: () -> Collapsed
    @ViewBuilder var expanded: () -> Expanded

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(headline)
                            .font(.system(size: 34, weight: .bold, design: .default))
                        if !unit.isEmpty {
                            Text(unit)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let take {
                        Text(take)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.spring(response: 0.3)) { isExpanded.toggle() } }

            collapsed()
                .frame(height: isExpanded ? 0 : 64)
                .clipped()
                .opacity(isExpanded ? 0 : 1)

            if isExpanded {
                expanded()
            }
        }
        .padding(16)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Gated card

/// Honest empty state while a metric is behind its data gate. The
/// metric is hidden, not cut, and no fake number is shown.
struct AthleteGatedCard: View {
    let title: String
    let gate: AthleteDataGate

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)
            Text(gate.emptyStateText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Date-range picker

struct AthleteRangePicker: View {
    @Binding var range: AthleteDateRange

    var body: some View {
        Picker("Range", selection: $range) {
            ForEach(AthleteDateRange.allCases) { range in
                Text(range.rawValue).tag(range)
            }
        }
        .pickerStyle(.segmented)
    }
}

// MARK: - Line chart with contained selection readout

/// Smoothed line chart over recorded points. Selection is shown as a
/// text row under the chart (date + value + "Recorded value — no
/// averaging") so the readout can never bleed off the screen edge.
struct AthleteLineChart: View {
    let points: [AthleteChartPoint]
    let yUnit: String
    let color: Color
    @Binding var range: AthleteDateRange
    @State private var selectedDate: Date?

    private var visiblePoints: [AthleteChartPoint] {
        AthleteStats.points(in: range, from: points)
    }

    private var yDomain: ClosedRange<Double> {
        AthleteStats.yDomain(for: visiblePoints.map(\.value))
    }

    private var selectedPoint: AthleteChartPoint? {
        guard let selectedDate else { return nil }
        return visiblePoints.min { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if visiblePoints.isEmpty {
                ContentUnavailableView(
                    "No data in this range",
                    systemImage: "chart.line.downtrend.xyaxis",
                    description: Text("Try a longer range.")
                )
                .frame(height: 140)
            } else {
                Chart(visiblePoints) { point in
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Value", point.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(color)
                    PointMark(
                        x: .value("Date", point.date),
                        y: .value("Value", point.value)
                    )
                    .foregroundStyle(color)
                    if let selectedPoint, Calendar.current.isDate(selectedPoint.date, inSameDayAs: point.date) {
                        RuleMark(x: .value("Selected", selectedPoint.date))
                            .foregroundStyle(.secondary)
                    }
                }
                .chartYScale(domain: yDomain)
                .chartXSelection(value: $selectedDate)
                .frame(height: 160)
            }
            // Contained readout: never an overlay, never off-screen.
            if let selectedPoint {
                Text("\(selectedPoint.date, format: .dateTime.day().month().year()) · \(selectedPoint.value, format: .number.precision(.fractionLength(0))) \(yUnit) — Recorded value — no averaging")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Tap a point to see its date and value — Recorded value — no averaging")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Small headline sparkline

struct AthleteSparkline: View {
    let points: [AthleteChartPoint]
    let color: Color

    var body: some View {
        if points.isEmpty {
            Rectangle().fill(Color.clear)
        } else {
            Chart(points) { point in
                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Value", point.value)
                )
                .interpolationMethod(.catmullRom)
                .foregroundStyle(color)
            }
            .chartYScale(domain: AthleteStats.yDomain(for: points.map(\.value)))
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
        }
    }
}
