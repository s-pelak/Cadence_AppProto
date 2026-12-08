// CalendarTrainingView.swift
//
// Calendar → Training: month calendar at the top, combined chronological
// list underneath, and a read-only plan summary with the link
// "Edit plan in Settings →". The editor is canonical in Settings;
// Calendar only shows the summary. The calendar opens on the user's
// start week, never on a past week: the initial month is the month of
// the later of the start date and today.

import SwiftUI

/// Read-only plan summary, mapped in by the parent from Settings /
/// WeeklyPlan. Calendar never edits these values.
struct CalendarPlanSummary: Hashable {
    var goal: String?
    var rideDaysPerWeek: Int?
    var strengthDaysPerWeek: Int?
    var restDaysPerWeek: Int?
    var hoursPerWeek: Double?
    var aggressiveness: Int?
}

struct CalendarTrainingView: View {
    let rides: [Ride]
    let strengthSessions: [StrengthSession]
    let events: [RaceEvent]
    let plannedItems: [CalendarPlannedItem]
    let planSummary: CalendarPlanSummary
    let startDate: Date?
    let onTapEvent: (RaceEvent) -> Void
    let onEditPlanInSettings: () -> Void

    @State private var displayedMonth: Date
    @State private var selectedDate: Date?

    init(
        rides: [Ride],
        strengthSessions: [StrengthSession],
        events: [RaceEvent],
        plannedItems: [CalendarPlannedItem],
        planSummary: CalendarPlanSummary,
        startDate: Date?,
        onTapEvent: @escaping (RaceEvent) -> Void,
        onEditPlanInSettings: @escaping () -> Void
    ) {
        self.rides = rides
        self.strengthSessions = strengthSessions
        self.events = events
        self.plannedItems = plannedItems
        self.planSummary = planSummary
        self.startDate = startDate
        self.onTapEvent = onTapEvent
        self.onEditPlanInSettings = onEditPlanInSettings
        // Open on the start week, never a past week.
        let anchor = [startDate ?? Date(), Date()].compactMap { $0 }.max() ?? Date()
        _displayedMonth = State(initialValue: CalendarDateHelper.startOfMonth(anchor))
    }

    private var phaseResolver: CalendarPhaseResolver {
        CalendarPhaseResolver(
            startDate: startDate,
            aRaceDates: events.filter { $0.priority == .a }.map(\.date)
        )
    }

    private var cells: [CalendarDayCell] {
        CalendarDateHelper.gridDays(for: displayedMonth).enumerated().map { index, day in
            guard let date = day else {
                // Blank grid slot before the 1st: a sentinel cell the
                // grid renders faded. Unique id from its grid position.
                let sentinel = Date(timeIntervalSince1970: -Double(index + 1))
                return CalendarDayCell(
                    id: sentinel,
                    date: sentinel, isCurrentMonth: false, isToday: false,
                    phase: .base, weekInPhase: 1, isMonday: false,
                    completedKinds: [], plannedKinds: [],
                    expectedLoad: nil, actualLoad: nil
                )
            }
            return cell(for: date)
        }
    }

    private func cell(for date: Date) -> CalendarDayCell {
        let dayRides = rides.filter { CalendarDateHelper.isSameDay($0.startDate, date) }
        let dayStrength = strengthSessions.filter { CalendarDateHelper.isSameDay($0.date, date) }
        let dayPlanned = plannedItems.filter { CalendarDateHelper.isSameDay($0.date, date) }
        let phase = phaseResolver.phase(for: date)
        let weekday = Calendar.current.component(.weekday, from: date)
        return CalendarDayCell(
            id: date,
            date: date,
            isCurrentMonth: Calendar.current.isDate(date, equalTo: displayedMonth, toGranularity: .month),
            isToday: Calendar.current.isDateInToday(date),
            phase: phase.phase,
            weekInPhase: phase.weekInPhase,
            isMonday: weekday == 2,
            completedKinds: (dayRides.isEmpty ? [] : [CalendarKind.ride]) + (dayStrength.isEmpty ? [] : [CalendarKind.strength]),
            plannedKinds: Array(Set(dayPlanned.map(\.kind))),
            expectedLoad: dayPlanned.isEmpty ? nil : dayPlanned.compactMap(\.expectedLoad).reduce(0, +),
            // Actual load once completed: ride load only. Strength load
            // comes from session RPE and is shown in the list row, not
            // as a day total here.
            actualLoad: dayRides.isEmpty ? nil : dayRides.compactMap(\.loadTSS).reduce(0, +)
        )
    }

    private var combinedRows: [CalendarListRow] {
        var rows: [CalendarListRow] = []
        rows += rides.map { ride in
            CalendarListRow.ride(
                id: ride.id, date: ride.startDate, title: ride.title,
                load: ride.loadTSS,
                detail: ride.normalizedPowerW.map { "NP \($0) W" } ?? "Logged ride"
            )
        }
        rows += strengthSessions.map { session in
            CalendarListRow.strength(id: session.id, date: session.date, title: session.title, load: nil)
        }
        rows += plannedItems.map { item in
            CalendarListRow.planned(id: item.id, date: item.date, title: item.title, kind: item.kind, expectedLoad: item.expectedLoad)
        }
        rows += events.map { CalendarListRow.event($0) }
        let sorted = rows.sorted { $0.date < $1.date }
        if let selectedDate {
            return sorted.filter { CalendarDateHelper.isSameDay($0.date, selectedDate) }
        }
        return sorted
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button { shiftMonth(by: -1) } label: {
                        Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44)
                    }
                    Spacer()
                    Text(CalendarDateHelper.monthTitle(displayedMonth))
                        .font(.headline)
                    Spacer()
                    Button { shiftMonth(by: 1) } label: {
                        Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44)
                    }
                }

                CalendarMonthView(
                    month: displayedMonth,
                    cells: cells,
                    phaseResolver: phaseResolver,
                    selectedDate: $selectedDate
                )

                CalendarLegendView()

                CalendarEventListView(
                    rows: combinedRows,
                    selectedDate: selectedDate,
                    onClearDateFilter: { selectedDate = nil },
                    onTapEvent: onTapEvent
                )

                planSummaryCard
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }

    private var planSummaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your plan")
                .font(.headline)
            if let goal = planSummary.goal {
                summaryRow(label: "Goal", value: goal)
            }
            if let rides = planSummary.rideDaysPerWeek {
                summaryRow(label: "Rides per week", value: "\(rides)")
            }
            if let strength = planSummary.strengthDaysPerWeek {
                summaryRow(label: "Strength per week", value: "\(strength)")
            }
            if let rest = planSummary.restDaysPerWeek {
                summaryRow(label: "Rest days per week", value: "\(rest)")
            }
            if let hours = planSummary.hoursPerWeek {
                summaryRow(label: "Hours per week", value: String(format: "%.1f", hours))
            }
            if let aggressiveness = planSummary.aggressiveness {
                summaryRow(label: "Aggressiveness", value: "\(aggressiveness) of 5")
            }
            if planSummary.goal == nil && planSummary.rideDaysPerWeek == nil {
                Text("No plan set up yet. Your plan appears here once onboarding is complete.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Button("Edit plan in Settings →") {
                onEditPlanInSettings()
            }
            .font(.subheadline)
            .fontWeight(.semibold)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }

    private func summaryRow(label: String, value: String) -> some View {
        HStack {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.subheadline).fontWeight(.semibold)
        }
    }

    private func shiftMonth(by months: Int) {
        if let next = Calendar.current.date(byAdding: .month, value: months, to: displayedMonth) {
            displayedMonth = next
        }
    }
}

private struct CalendarLegendView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach([CalendarKind.ride, .strength, .aRace, .bRace], id: \.self) { kind in
                HStack(spacing: 8) {
                    Circle().fill(kind.color).frame(width: 8, height: 8)
                    Text(kind.label).font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 8) {
                Circle().stroke(Color.teal, lineWidth: 1.5).frame(width: 8, height: 8)
                Text("Planned (hollow dot)").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
