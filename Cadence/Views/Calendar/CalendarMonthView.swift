// CalendarMonthView.swift
//
// The real month calendar at the top of Calendar → Training.
// Each day cell shows: training-phase colour, workout-type colour,
// expected load, actual load once completed, and a marker for scheduled
// workouts. The phase is shown on Mondays and in the header above the
// grid. Tapping a day reports it to the parent, which filters the
// combined list underneath.

import SwiftUI

/// Everything one day cell needs to draw. Built by the parent from
/// rides, strength sessions, events and planned items.
struct CalendarDayCell: Identifiable, Hashable {
    let id: Date
    let date: Date
    let isCurrentMonth: Bool
    let isToday: Bool
    let phase: CalendarPhase
    let weekInPhase: Int
    let isMonday: Bool
    /// Kinds with a logged/completed item that day (solid dots).
    let completedKinds: [CalendarKind]
    /// Kinds with a planned (not yet done) item that day (hollow dots).
    let plannedKinds: [CalendarKind]
    let expectedLoad: Double?
    let actualLoad: Double?

    var hasItems: Bool { !completedKinds.isEmpty || !plannedKinds.isEmpty }
}

struct CalendarMonthView: View {
    let month: Date
    let cells: [CalendarDayCell]
    let phaseResolver: CalendarPhaseResolver
    @Binding var selectedDate: Date?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
    private let weekdaySymbols = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Phase header for the visible month.
            HStack {
                Text(phaseResolver.mondayLabel(for: CalendarDateHelper.startOfMonth(month)))
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Spacer()
                Text(CalendarDateHelper.monthTitle(month))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)

            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                ForEach(cells) { cell in
                    CalendarMonthDayCell(
                        cell: cell,
                        isSelected: selectedDate.map { CalendarDateHelper.isSameDay($0, cell.date) } ?? false
                    )
                    .onTapGesture {
                        if selectedDate.map({ CalendarDateHelper.isSameDay($0, cell.date) }) ?? false {
                            selectedDate = nil
                        } else {
                            selectedDate = cell.date
                        }
                    }
                }
            }
        }
    }
}

private struct CalendarMonthDayCell: View {
    let cell: CalendarDayCell
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 2) {
            // Day number. Mondays carry the phase label instead of a bare number.
            if cell.isMonday {
                Text(cell.phase.rawValue)
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundStyle(cell.phase.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                Text(CalendarDateHelper.dayNumber(cell.date))
                    .font(.caption)
                    .fontWeight(cell.isToday ? .bold : .regular)
                    .foregroundStyle(cell.isCurrentMonth ? .primary : .tertiary)
            }
            if cell.isMonday {
                Text(CalendarDateHelper.dayNumber(cell.date))
                    .font(.caption2)
                    .foregroundStyle(cell.isCurrentMonth ? .secondary : .tertiary)
            }
            // Dots: solid for completed, hollow for planned.
            HStack(spacing: 3) {
                ForEach(cell.completedKinds, id: \.self) { kind in
                    Circle()
                        .fill(kind.color)
                        .frame(width: 6, height: 6)
                }
                ForEach(cell.plannedKinds, id: \.self) { kind in
                    Circle()
                        .stroke(kind.color, lineWidth: 1.5)
                        .frame(width: 6, height: 6)
                }
            }
            .frame(height: 6)
            // Load: actual once completed, otherwise expected.
            if let actual = cell.actualLoad {
                Text("\(Int(actual))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else if let expected = cell.expectedLoad {
                Text("\(Int(expected))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } else {
                Text(" ")
                    .font(.caption2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.15) : (cell.isToday ? Color.secondary.opacity(0.12) : Color.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
        )
        // Phase tint along the top edge of the cell.
        .overlay(alignment: .top) {
            Rectangle()
                .fill(cell.phase.color)
                .frame(height: 2)
                .opacity(cell.hasItems || cell.isMonday ? 0.8 : 0.25)
        }
        .opacity(cell.isCurrentMonth ? 1 : 0.45)
        .accessibilityLabel("\(CalendarDateHelper.shortDate(cell.date)), \(cell.phase.rawValue)")
    }
}
