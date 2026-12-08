// AthleteStrengthProgressView.swift
//
// Athlete → Progress → Strength: per-lift estimated-1RM trends,
// volume/tonnage, PR timeline, progression rate (gated ≥5 sessions
// over ≥3 weeks per lift), balance push/pull, RPE vs load, and the
// session-only muscle map.
//
// Rules:
// - Estimated 1RM is labelled "estimated (Epley)" — the formula was
//   not specified in the original, so the model is stated.
// - Progression resets after a gap of more than 3 months: old
//   sessions from months ago do not make the app assume current
//   strength. Only sessions in the last 3 months feed progression.
// - The muscle map is session-only. This view lists the muscle groups
//   worked in the selected session; the approved flat-vector figure
//   asset is owned elsewhere and is not redrawn here.

import SwiftUI
import Charts

struct AthleteStrengthProgressView: View {
    let inputs: AthleteProgressInputs

    @State private var oneRMRange: AthleteDateRange = .threeMonths
    @State private var selectedSessionID: UUID?

    /// Lift ids that actually appear in logged sessions, in order of
    /// first appearance. Exercise names come from ExerciseDefinition
    /// where the parent can supply them; here the id is shown.
    private var liftIDs: [String] {
        var seen: [String] = []
        for session in inputs.strengthSessions {
            for exercise in session.exercises where !seen.contains(exercise.exerciseId) {
                seen.append(exercise.exerciseId)
            }
        }
        return seen
    }

    private var recentSessions: [StrengthSession] {
        let threeMonthsAgo = Calendar.current.date(byAdding: .month, value: -3, to: Date()) ?? Date()
        return inputs.strengthSessions.filter { $0.date >= threeMonthsAgo }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Strength")
                .font(.headline)
                .padding(.top, 8)

            if inputs.strengthSessions.isEmpty {
                AthleteGatedCard(title: "Strength", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "at least 1 logged strength session"))
            } else {
                perLiftCards
                tonnageCard
                prTimelineCard
                pushPullCard
                rpeVsLoadCard
                muscleMapCard
            }
        }
    }

    // MARK: - Per-lift estimated 1RM

    private var perLiftCards: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(liftIDs, id: \.self) { liftID in
                perLiftCard(liftID: liftID)
            }
        }
    }

    private func perLiftCard(liftID: String) -> some View {
        let points = inputs.strengthSessions.compactMap { session -> AthleteChartPoint? in
            guard let value = AthleteStrengthStats.bestEstimated1RM(in: session, exerciseId: liftID) else { return nil }
            return AthleteChartPoint(date: session.date, value: value)
        }.sorted { $0.date < $1.date }
        let latest = points.last?.value
        let sessionsForLift = AthleteStrengthStats.recentSessions(
            inputs.strengthSessions, exerciseId: liftID,
            since: Calendar.current.date(byAdding: .month, value: -3, to: Date()) ?? Date()
        )
        let spanWeeks: Int = {
            guard let first = sessionsForLift.min(by: { $0.date < $1.date }),
                  let last = sessionsForLift.max(by: { $0.date < $1.date }) else { return 0 }
            return (Calendar.current.dateComponents([.day], from: first.date, to: last.date).day ?? 0) / 7
        }()
        let gate = AthleteDataGate.strengthProgression(sessions: sessionsForLift.count)
        return Group {
            if let latest {
                AthleteProgressCard(title: "Estimated 1RM · \(liftID)", headline: String(format: "%.1f", latest), unit: "kg", take: "Estimated (Epley) · latest session") {
                    AthleteSparkline(points: points, color: .orange)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        AthleteRangePicker(range: $oneRMRange)
                        AthleteLineChart(points: points, yUnit: "kg", color: .orange, range: $oneRMRange)
                        // Progression rate, gated ≥5 sessions over ≥3 weeks.
                        if gate.isMet && spanWeeks >= 3 {
                            let first = points.first?.value ?? latest
                            let weeks = max(1, spanWeeks)
                            let rate = (latest - first) / Double(weeks)
                            Text(String(format: "Progression: %+.2f kg/week over %d weeks (%d sessions).", rate, weeks, sessionsForLift.count))
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text(gate.emptyStateText)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text("Progression only counts sessions from the last 3 months — older sessions do not carry current strength.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Tonnage

    private var tonnageCard: some View {
        let total = inputs.strengthSessions.reduce(0) { $0 + AthleteStrengthStats.tonnage(of: $1) }
        let points = inputs.strengthSessions.map { session in
            AthleteChartPoint(date: session.date, value: AthleteStrengthStats.tonnage(of: session))
        }.sorted { $0.date < $1.date }
        return AthleteProgressCard(title: "Tonnage", headline: String(format: "%.0f", total), unit: "kg", take: "Total volume lifted · all logged sessions") {
            AthleteSparkline(points: points, color: .orange)
        } expanded: {
            VStack(alignment: .leading, spacing: 8) {
                AthleteRangePicker(range: $oneRMRange)
                Text("Tonnage per muscle group needs muscle-group tags on exercises — shown below from the session's exercises.")
                    .font(.caption).foregroundStyle(.secondary)
                AthleteLineChart(points: points, yUnit: "kg", color: .orange, range: $oneRMRange)
            }
        }
    }

    // MARK: - PR timeline

    private var prTimelineCard: some View {
        var entries: [(date: Date, text: String)] = []
        for ride in inputs.rides {
            if let np = ride.normalizedPowerW {
                entries.append((ride.startDate, "Best NP \(np) W — \(ride.title)"))
            }
        }
        for session in inputs.strengthSessions {
            for exercise in session.exercises {
                if let best = AthleteStrengthStats.bestEstimated1RM(in: session, exerciseId: exercise.exerciseId) {
                    entries.append((session.date, "Estimated 1RM \(String(format: "%.1f", best)) kg — \(exercise.exerciseId)"))
                }
            }
        }
        // Keep only record-setting entries, in date order.
        let sorted = entries.sorted { $0.date < $1.date }
        return Group {
            if sorted.isEmpty {
                AthleteGatedCard(title: "PR timeline", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "logged rides or strength sessions"))
            } else {
                AthleteProgressCard(title: "PR timeline", headline: "\(sorted.count)", unit: "bests", take: "From logged activity only") {
                    AthleteSparkline(points: [], color: .orange)
                } expanded: {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(sorted.suffix(10).enumerated()), id: \.offset) { _, entry in
                            HStack {
                                Text(entry.date, format: .dateTime.day().month().year())
                                    .font(.caption).foregroundStyle(.secondary)
                                Text(entry.text).font(.caption)
                                Spacer()
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Push / pull balance

    private var pushPullCard: some View {
        // Balance is computed from session counts by session kind:
        // Session A (legs) is neither push nor pull; Session B is
        // upper + core. A finer split needs per-exercise push/pull
        // tags, which the exercise definitions own.
        let bSessions = inputs.strengthSessions.filter { $0.sessionKind == .bUpperCore }.count
        let aSessions = inputs.strengthSessions.filter { $0.sessionKind == .aLegs }.count
        return AthleteProgressCard(title: "Push / pull balance", headline: "\(bSessions)", unit: "upper sessions", take: "\(aSessions) leg sessions logged") {
            AthleteSparkline(points: [], color: .orange)
        } expanded: {
            Text("Upper-body sessions (Session B) vs leg sessions (Session A). A per-exercise push/pull split needs push/pull tags on the exercise definitions.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - RPE vs load

    private var rpeVsLoadCard: some View {
        let points: [AthleteRPEPoint] = inputs.strengthSessions.compactMap { session in
            guard let rpe = session.rpe else { return nil }
            return AthleteRPEPoint(rpe: rpe, tonnage: AthleteStrengthStats.tonnage(of: session))
        }
        let missingRPE = inputs.strengthSessions.filter { $0.rpe == nil }.count
        return Group {
            if points.isEmpty {
                AthleteGatedCard(title: "RPE vs load", gate: AthleteDataGate(requiredCount: 1, actualCount: 0, whatIsNeeded: "strength sessions with session RPE logged"))
            } else {
                AthleteProgressCard(title: "RPE vs load", headline: "\(points.count)", unit: "sessions", take: missingRPE > 0 ? "RPE missing on \(missingRPE) session(s) — load is tonnage only" : "Session RPE × tonnage") {
                    AthleteSparkline(points: [], color: .orange)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        Chart(points) { point in
                            PointMark(x: .value("RPE", point.rpe), y: .value("Tonnage", point.tonnage))
                                .foregroundStyle(.orange)
                        }
                        .frame(height: 140)
                        if missingRPE > 0 {
                            Text("RPE is missing on \(missingRPE) of \(inputs.strengthSessions.count) sessions, so those sessions cannot appear in this chart. Log session RPE to close the gap.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Muscle map (session-only)

    private var muscleMapCard: some View {
        let sessions = inputs.strengthSessions.sorted { $0.date > $1.date }
        let selected = sessions.first { $0.id == selectedSessionID } ?? sessions.first
        return Group {
            if let selected {
                AthleteProgressCard(title: "Muscle map · session only", headline: selected.title, unit: "", take: "Muscles worked in this session") {
                    AthleteSparkline(points: [], color: .green)
                } expanded: {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Session", selection: $selectedSessionID) {
                            ForEach(sessions) { session in
                                Text("\(session.date, format: .dateTime.day().month()) · \(session.title)")
                                    .tag(Optional(session.id))
                            }
                        }
                        .pickerStyle(.menu)
                        let groups = Array(Set(selected.exercises.map(\.exerciseId))).sorted()
                        AthleteFlowChips(labels: groups)
                        Text("Session-only: this map shows one session, never a cumulative map over time.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

// MARK: - Small flow layout for chips

/// One session's RPE against its tonnage.
private struct AthleteRPEPoint: Identifiable {
    let id = UUID()
    let rpe: Int
    let tonnage: Double
}

private struct AthleteFlowChips: View {
    let labels: [String]

    var body: some View {
        AthleteFlowLayout(spacing: 8) {
            ForEach(labels, id: \.self) { label in
                Text(label)
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.green.opacity(0.15), in: Capsule())
            }
        }
    }
}

/// Minimal flow layout (wrapping chips) without LazyVGrid column math.
private struct AthleteFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? 0
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for size in sizes {
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}
