// CoachWeekCard.swift
//
// ONE swipeable 3-panel week card (Last week / This week / Next week) with
// a dots indicator (three dots, centre dot active on load). Each panel is
// one combined card: the week summary PLUS its session list, every time —
// summary and sessions are never split across two cards.
//
// - Centre panel (This week): the week summary combined with this week's
//   plan in the same card.
// - Swipe one way (Last week): Cade's review of what worked and what
//   didn't, combined with last week's ride and session history.
// - Swipe the other way (Next week): the preview combined with next
//   week's plan.
// Swiping the card does not change the week selected by the buttons above
// it, and does not scroll the page. "This week" stays clean structured
// bullets/rows — short lines, key points only, never a wall of paragraph.

import SwiftUI

/// One week's panel data: summary lines + its sessions, together.
struct CoachWeekPanelData: Identifiable {
    let id: String // "last" / "this" / "next"
    let title: String
    let summaryLines: [String]
    let sessions: [CoachTodaySessionSummary]
    let footer: String?
}

struct CoachWeekCard: View {
    let panels: [CoachWeekPanelData] // Exactly three: last, this, next.

    @State private var selectedIndex = 1 // Centre dot active on load.

    var body: some View {
        VStack(spacing: 8) {
            TabView(selection: $selectedIndex) {
                ForEach(Array(panels.enumerated()), id: \.element.id) { index, panel in
                    CoachWeekPanel(panel: panel)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 260)

            // Dots indicator: three dots, centre dot active on load.
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(index == selectedIndex ? Color.cadenceAccent : Color(.systemGray4))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityLabel("Week panel \(selectedIndex + 1) of 3: \(panels[selectedIndex].title)")
        }
    }
}

private struct CoachWeekPanel: View {
    let panel: CoachWeekPanelData

    var body: some View {
        CadenceCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(panel.title)
                    .font(.system(size: 17, weight: .bold))
                // Summary: clean structured lines, key points only.
                if panel.summaryLines.isEmpty {
                    Text("Nothing logged yet — this fills in as the week happens.")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(panel.summaryLines, id: \.self) { line in
                            Text("•  \(line)")
                                .font(.system(size: 15))
                        }
                    }
                }
                Divider()
                // Session list in the same card.
                if panel.sessions.isEmpty {
                    Text("No sessions in this week yet.")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(panel.sessions.enumerated()), id: \.offset) { _, session in
                            HStack(alignment: .top, spacing: 8) {
                                Circle()
                                    .fill(session.kind == "strength" ? Color.sportStrength : Color.sportCycling)
                                    .frame(width: 8, height: 8)
                                    .padding(.top, 6)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.title)
                                        .font(.system(size: 15, weight: .semibold))
                                    Text(session.detail)
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                if let footer = panel.footer {
                    Text(footer)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Builds the three week panels from stored rides / strength sessions and
/// the current WeeklyPlan. Last week is history; this week is the summary
/// plus the plan; next week is the preview plus the plan.
func coachBuildWeekPanels(
    rides: [Ride],
    strengthSessions: [StrengthSession],
    weekStart: Date,
    weeklyPlan: WeeklyPlan?,
    readiness: ReadinessResult?,
    formTSB: Double?
) -> [CoachWeekPanelData] {
    // NOTE: `readiness` is accepted for the week review and currently
    // unused — the week panels show the plan and the form, not the
    // readiness score (that lives on the Today card).
    let calendar = Calendar.current
    func sessions(inWeekStarting start: Date) -> [CoachTodaySessionSummary] {
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        var out: [CoachTodaySessionSummary] = []
        for ride in rides where ride.startDate >= start && ride.startDate < end {
            out.append(CoachTodaySessionSummary(
                title: ride.title,
                detail: "\(ride.durationSec / 60) min" + (ride.normalizedPowerW.map { " · NP \($0) W" } ?? ""),
                kind: "cycling"
            ))
        }
        for session in strengthSessions where session.date >= start && session.date < end {
            out.append(CoachTodaySessionSummary(
                title: session.title,
                detail: session.rpe.map { "Session RPE \($0)" } ?? "Logged",
                kind: "strength"
            ))
        }
        return out.sorted { $0.title < $1.title }
    }

    let lastStart = calendar.date(byAdding: .day, value: -7, to: weekStart) ?? weekStart
    let nextStart = calendar.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart

    let lastSessions = sessions(inWeekStarting: lastStart)
    let thisSessions = sessions(inWeekStarting: weekStart)
    let nextSessions = sessions(inWeekStarting: nextStart)

    let lastLines: [String]
    if lastSessions.isEmpty {
        lastLines = ["Nothing logged last week."]
    } else {
        let rideCount = lastSessions.filter { $0.kind == "cycling" }.count
        let strengthCount = lastSessions.filter { $0.kind == "strength" }.count
        lastLines = [
            "\(rideCount) ride\(rideCount == 1 ? "" : "s") and \(strengthCount) strength session\(strengthCount == 1 ? "" : "s") logged.",
            "What worked and what didn't shows here once the week's review is written.",
        ]
    }

    var thisLines: [String] = []
    if let plan = weeklyPlan {
        thisLines.append("Week of \(plan.weekStartDate.formatted(date: .abbreviated, time: .omitted)).")
        if let hours = plan.timeAvailableHours {
            thisLines.append("Time available: \(Int(hours)) hours.")
        }
        if let cycling = plan.cyclingDecision {
            thisLines.append("Cycling: \(cycling.rawValue).")
        }
        if let strength = plan.strengthDecision {
            thisLines.append("Strength: \(strength.rawValue).")
        }
    } else {
        thisLines.append("Your first week builds from your start date.")
    }
    if let tsb = formTSB {
        thisLines.append("Form \(Int(tsb)) TSS · \(coachFormBandLabel(tsb)).")
    }

    let nextLines: [String] = nextSessions.isEmpty
        ? ["Next week's plan appears once this week is reviewed."]
        : ["\(nextSessions.count) session\(nextSessions.count == 1 ? "" : "s") already on the calendar."]

    return [
        CoachWeekPanelData(id: "last", title: "Last week", summaryLines: lastLines, sessions: lastSessions, footer: nil),
        CoachWeekPanelData(id: "this", title: "This week", summaryLines: thisLines, sessions: thisSessions, footer: nil),
        CoachWeekPanelData(id: "next", title: "Next week", summaryLines: nextLines, sessions: nextSessions, footer: nil),
    ]
}
